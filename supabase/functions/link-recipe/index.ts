// link-recipe: turns a recipe found online into a draft for the editor.
//
// POST, as a logged-in user, one of:
//   JSON { url }              read the page (blog, recipe site, Instagram post)
//   JSON { text, url? }       pasted text, e.g. an Instagram caption
//   multipart image ×1–3, url?  screenshots, read by a vision model
//   multipart pdf             a recipe someone typed (e.g. Word saved as PDF)
// -> { title, kind, servings, total_minutes, description, ingredients, steps, utensils,
//      source_url }. From the web the method is always rewritten (see
// prompt.ts), description is "" and the link, when given, is returned as the
// source to credit. From a PDF the writer's words are kept (FAMILY_PROMPT)
// and there is no source.
//
// Provider: as voice-recipe (../_shared/provider.ts).
//
// Privacy: pages, text, screenshots and PDFs live only in this request's memory.
// Nothing is written to storage, the database or the logs (only error codes).

import type { ModelOutput } from "../_shared/draft.ts";
import { pickProvider, type Provider } from "../_shared/provider.ts";
import { CORS, Fail, json, requireUser, structureDraft, type UserContent } from "../_shared/server.ts";
import { dropRepeatedBrackets } from "./brackets.ts";
import { type Input, readInput } from "./input.ts";
import { readLink } from "./link.ts";
import { pdfText } from "./pdf.ts";
import { FAMILY_PROMPT, SYSTEM_PROMPT } from "./prompt.ts";

const MAX_SOURCE_URL = 2000;

function base64(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(binary);
}

/** The draft, and the page to credit (where a link really led), if any. */
async function draftFrom(input: Input, p: Provider): Promise<[ModelOutput, URL | null]> {
  if (input.kind === "pdf") {
    const text = await pdfText(input.pdf!);
    return [await structureDraft(p, p.chatModel, FAMILY_PROMPT, `Document:\n"""\n${text}\n"""`), null];
  }
  if (input.kind === "images") {
    const content: UserContent = [
      { type: "text", text: "Screenshots of a recipe:" },
      ...input.images.map((img) => ({
        type: "image_url" as const,
        image_url: { url: `data:${img.mime};base64,${base64(img.bytes)}` },
      })),
    ];
    return [await structureDraft(p, p.visionModel, SYSTEM_PROMPT, content), input.url];
  }
  const { text, sourceUrl } = input.kind === "link"
    ? await readLink(input.url!)
    : { text: input.text, sourceUrl: input.url };
  return [await structureDraft(p, p.chatModel, SYSTEM_PROMPT, `Content:\n"""\n${text}\n"""`), sourceUrl];
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json(405, { error: "method_not_allowed", message: "Use POST." });

  try {
    await requireUser(req);
    const provider = pickProvider((name) => Deno.env.get(name));
    if (!provider) {
      throw new Fail(500, "missing_key", "Set DEEPINFRA_API_KEY or GROQ_API_KEY for this function.");
    }

    const input = await readInput(req);
    const [{ is_recipe, ...draft }, sourceUrl] = await draftFrom(input, provider);
    if (!is_recipe) throw new Fail(422, "not_a_recipe", "That doesn't look like a recipe.");

    const source = sourceUrl?.href ?? "";
    // Web imports convert units (prompt.ts); a family document keeps its words.
    const tidy = (lines: string[]) => input.kind === "pdf" ? lines : lines.map(dropRepeatedBrackets);
    return json(200, {
      ...draft,
      ingredients: tidy(draft.ingredients),
      steps: tidy(draft.steps),
      // We don't paraphrase a blogger's intro; a family writer's is theirs.
      description: input.kind === "pdf" ? draft.description : "",
      source_url: source.length <= MAX_SOURCE_URL ? source : "",
    });
  } catch (e) {
    if (e instanceof Fail) {
      console.error(`link-recipe: ${e.code} (${e.status})`);
      return json(e.status, { error: e.code, message: e.message });
    }
    // Log the error type only: messages could carry request content.
    console.error(`link-recipe: unexpected ${e instanceof Error ? e.name : typeof e}`);
    return json(500, { error: "provider_error", message: "Something went wrong." });
  }
});
