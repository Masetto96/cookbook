// link-recipe: turns a recipe found online into a draft for the editor.
//
// POST, as a logged-in user, one of:
//   JSON { url }              read the page (blog, recipe site, Instagram post)
//   JSON { text, url? }       pasted text, e.g. an Instagram caption
//   multipart image ×1–3, url?  screenshots, read by a vision model
// -> { title, kind, servings, description: "", ingredients, steps, utensils,
//      source_url }. The method is always rewritten (see prompt.ts) and the
// link, when given, is returned as the source to credit.
//
// Provider: as voice-recipe (../_shared/provider.ts).
//
// Privacy: pages, text and screenshots live only in this request's memory.
// Nothing is written to storage, the database or the logs (only error codes).

import { pickProvider, type Provider } from "../_shared/provider.ts";
import { CORS, Fail, json, requireUser, structureDraft, type UserContent } from "../_shared/server.ts";
import { fetchHtml } from "./fetch.ts";
import { type Input, readInput } from "./input.ts";
import { extractJsonLdRecipe, htmlToText, instagramCaption, sourceToPrompt } from "./page.ts";
import { SYSTEM_PROMPT } from "./prompt.ts";
import { isInstagramPost } from "./url.ts";

/** Fewer letters than this on a page without a recipe: nothing to read. */
const MIN_PAGE_LETTERS = 200;
const MAX_SOURCE_URL = 2000;

const cantRead = () => new Fail(422, "cant_read", "Couldn't find a recipe to read on this page.");

/** The page's recipe content, as text for the model. */
async function readLink(url: URL): Promise<string> {
  const { html, finalUrl } = await fetchHtml(url);
  if (isInstagramPost(url) || isInstagramPost(finalUrl)) {
    const caption = instagramCaption(html);
    if (!caption) throw cantRead();
    return caption;
  }
  const recipe = extractJsonLdRecipe(html);
  if (recipe) return sourceToPrompt(recipe);
  const text = htmlToText(html);
  if ((text.match(/\p{L}/gu)?.length ?? 0) < MIN_PAGE_LETTERS) throw cantRead();
  return text;
}

function base64(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(binary);
}

async function draftFrom(input: Input, p: Provider) {
  if (input.kind === "images") {
    const content: UserContent = [
      { type: "text", text: "Screenshots of a recipe:" },
      ...input.images.map((img) => ({
        type: "image_url" as const,
        image_url: { url: `data:${img.mime};base64,${base64(img.bytes)}` },
      })),
    ];
    return structureDraft(p, p.visionModel, SYSTEM_PROMPT, content);
  }
  const text = input.kind === "link" ? await readLink(input.url!) : input.text;
  return structureDraft(p, p.chatModel, SYSTEM_PROMPT, `Content:\n"""\n${text}\n"""`);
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
    const { is_recipe, ...draft } = await draftFrom(input, provider);
    if (!is_recipe) throw new Fail(422, "not_a_recipe", "That doesn't look like a recipe.");

    const source = input.url?.href ?? "";
    return json(200, {
      ...draft,
      description: "",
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
