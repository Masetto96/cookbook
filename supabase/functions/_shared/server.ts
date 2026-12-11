// HTTP plumbing shared by the recipe functions: errors with stable codes,
// CORS, the logged-in check, and calls to the AI provider.

// An exact version, so a deploy does not bundle a release nobody here has looked at
// ("@2" would). It fixes this package and its @supabase/* parts, not what those depend
// on in turn. Nothing updates it automatically: look for new releases now and then, and
// run the tests after changing it.
import { createClient } from "npm:@supabase/supabase-js@2.120.0";
import { draftSchema, type ModelOutput, normalizeDraft } from "./draft.ts";
import type { Provider } from "./provider.ts";

export const PROVIDER_TIMEOUT_MS = 60_000;

export const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

/** An error with an HTTP status and a stable code the app understands. */
export class Fail extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    message: string,
    /** The provider's HTTP status, when the provider refused the request. */
    readonly providerStatus?: number,
  ) {
    super(message);
  }
}

export function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}

export async function requireUser(req: Request): Promise<void> {
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "").trim();
  if (!token) throw new Fail(401, "unauthorized", "Please sign in.");
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_ANON_KEY") ?? "",
    { auth: { persistSession: false, autoRefreshToken: false } },
  );
  const { data, error } = await supabase.auth.getUser(token);
  if (error || !data.user) throw new Fail(401, "unauthorized", "Please sign in.");
}

/**
 * POSTs to the provider; maps failures to [Fail] without echoing its body.
 * Each call gets PROVIDER_TIMEOUT_MS; [deadline], when given, also bounds it
 * (one budget for all the calls of a request).
 */
export async function callProvider(
  p: Provider,
  path: string,
  body: BodyInit,
  isJson = false,
  deadline?: AbortSignal,
): Promise<unknown> {
  const timeout = AbortSignal.timeout(PROVIDER_TIMEOUT_MS);
  let res: Response;
  try {
    res = await fetch(`${p.baseUrl}${path}`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${p.key}`,
        ...(isJson ? { "Content-Type": "application/json" } : {}),
      },
      body,
      signal: deadline ? AbortSignal.any([deadline, timeout]) : timeout,
    });
  } catch {
    throw new Fail(502, "provider_error", "The recipe service did not answer.");
  }
  if (res.status === 413) {
    await res.body?.cancel();
    throw new Fail(413, "too_large", "That is too much to read at once.");
  }
  if (!res.ok) {
    // The body may echo our input: drop it, keep only the status.
    await res.body?.cancel();
    throw new Fail(502, "provider_error", `The recipe service failed (${res.status}).`, res.status);
  }
  try {
    return await res.json();
  } catch {
    throw new Fail(502, "provider_error", "The recipe service sent an unreadable answer.");
  }
}

/** A chat user message: plain text, or text and images (vision models). */
export type UserContent =
  | string
  | Array<
    | { type: "text"; text: string }
    | { type: "image_url"; image_url: { url: string } }
  >;

/**
 * Asks [model] for a recipe draft following the shared JSON schema, then
 * cleans it with normalizeDraft. Tries strict structured output first; some
 * models refuse strict schemas (400/422), then it retries in plain JSON mode.
 * [deadline], when given, bounds both attempts together.
 */
export async function structureDraft(
  p: Provider,
  model: string,
  systemPrompt: string,
  user: UserContent,
  deadline?: AbortSignal,
): Promise<ModelOutput> {
  const ask = (strict: boolean) =>
    callProvider(p, "/chat/completions", JSON.stringify({
      model,
      temperature: 0.2,
      messages: [
        {
          role: "system",
          // Without strict mode the model only sees the schema in the prompt.
          content: strict
            ? systemPrompt
            : `${systemPrompt}\n\nAnswer with one JSON object matching this JSON Schema:\n${JSON.stringify(draftSchema)}`,
        },
        { role: "user", content: user },
      ],
      response_format: strict
        ? { type: "json_schema", json_schema: { name: "recipe_draft", strict: true, schema: draftSchema } }
        : { type: "json_object" },
    }), true, deadline);

  type Chat = { choices?: { message?: { content?: unknown } }[] };
  let out: Chat;
  try {
    out = await ask(true) as Chat;
  } catch (e) {
    if (!(e instanceof Fail) || (e.providerStatus !== 400 && e.providerStatus !== 422)) throw e;
    out = await ask(false) as Chat;
  }
  const content = out.choices?.[0]?.message?.content;
  try {
    return normalizeDraft(JSON.parse(typeof content === "string" ? content : ""));
  } catch {
    throw new Fail(502, "provider_error", "The recipe service sent an unreadable answer.");
  }
}
