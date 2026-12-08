// voice-recipe: turns a short spoken recipe into a draft for the editor.
//
// POST multipart/form-data with one `audio` file (≤ 10 MB) and an optional
// `language` (it, en, es, fr: the recipe's language), as a logged-in user.
// Without a language, Whisper detects it and the model keeps the speaker's.
//
// Audio -> Whisper (transcript) -> a chat model (JSON schema) -> { title,
// kind, servings, description, ingredients, steps, utensils, transcript }.
// The recipe icon is not guessed: the user picks it.
//
// Provider: DeepInfra if the DEEPINFRA_API_KEY secret is set, else Groq if
// GROQ_API_KEY is set (both OpenAI-compatible; see pickProvider in schema.ts).
//
// Privacy: audio and transcript live only in this request's memory. Nothing is
// written to storage, the database or the logs (only error codes are logged).

import { createClient } from "npm:@supabase/supabase-js@2";
import {
  draftSchema,
  MAX_AUDIO_BYTES,
  normalizeDraft,
  pickProvider,
  type Provider,
  whisperFileName,
} from "./schema.ts";
import { parseLanguage, systemPrompt, type VoiceLanguage, whisperPrompt } from "./prompts.ts";

const PROVIDER_TIMEOUT_MS = 60_000;
// All provider calls of one request share this budget: Supabase gives up on a
// request after 150 s, and Whisper plus a strict and a retried chat call could
// otherwise take 3 × 60 s.
const REQUEST_TIMEOUT_MS = 140_000;

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

/** An error with an HTTP status and a stable code the app understands. */
class Fail extends Error {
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

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}

async function requireUser(req: Request): Promise<void> {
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

async function readAudio(
  req: Request,
): Promise<{ file: File; name: string; language: VoiceLanguage | null }> {
  // Cheap early refusal before buffering anything (multipart adds ~1 KB).
  const declared = Number(req.headers.get("Content-Length") ?? "0");
  if (declared > MAX_AUDIO_BYTES + 64 * 1024) {
    throw new Fail(413, "too_large", "The recording is too long.");
  }
  if (!(req.headers.get("Content-Type") ?? "").includes("multipart/form-data")) {
    throw new Fail(400, "no_audio", "Send the recording as multipart/form-data.");
  }
  let form: FormData;
  try {
    form = await req.formData();
  } catch {
    throw new Fail(400, "no_audio", "Could not read the upload.");
  }
  const file = form.get("audio");
  if (!(file instanceof File) || file.size === 0) {
    throw new Fail(400, "no_audio", "No recording received.");
  }
  if (file.size > MAX_AUDIO_BYTES) {
    throw new Fail(413, "too_large", "The recording is too long.");
  }
  const name = whisperFileName(file.type, file.name);
  if (!name) throw new Fail(400, "no_audio", "Unsupported audio format.");
  return { file, name, language: parseLanguage(form.get("language")) };
}

async function call(
  p: Provider,
  path: string,
  body: BodyInit,
  deadline: AbortSignal,
  isJson = false,
): Promise<unknown> {
  let res: Response;
  try {
    res = await fetch(`${p.baseUrl}${path}`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${p.key}`,
        ...(isJson ? { "Content-Type": "application/json" } : {}),
      },
      body,
      signal: AbortSignal.any([deadline, AbortSignal.timeout(PROVIDER_TIMEOUT_MS)]),
    });
  } catch {
    throw new Fail(502, "provider_error", "The voice service did not answer.");
  }
  if (res.status === 413) {
    await res.body?.cancel();
    throw new Fail(413, "too_large", "The recording is too long.");
  }
  if (!res.ok) {
    // The body may echo our input: drop it, keep only the status.
    await res.body?.cancel();
    throw new Fail(502, "provider_error", `The voice service failed (${res.status}).`, res.status);
  }
  try {
    return await res.json();
  } catch {
    throw new Fail(502, "provider_error", "The voice service sent an unreadable answer.");
  }
}

async function transcribe(
  file: File,
  name: string,
  p: Provider,
  language: VoiceLanguage | null,
  deadline: AbortSignal,
): Promise<string> {
  const form = new FormData();
  form.append("file", file, name);
  form.append("model", p.whisperModel);
  form.append("response_format", "json");
  if (language) form.append("language", language);
  form.append("prompt", whisperPrompt(language));
  const out = await call(p, "/audio/transcriptions", form, deadline) as { text?: unknown };
  return typeof out.text === "string" ? out.text.trim() : "";
}

async function structure(
  transcript: string,
  p: Provider,
  language: VoiceLanguage | null,
  deadline: AbortSignal,
) {
  const system = systemPrompt(language);
  const ask = (strict: boolean) =>
    call(p, "/chat/completions", JSON.stringify({
      model: p.chatModel,
      temperature: 0.2,
      messages: [
        {
          role: "system",
          // Without strict mode the model only sees the schema in the prompt.
          content: strict
            ? system
            : `${system}\n\nAnswer with one JSON object matching this JSON Schema:\n${JSON.stringify(draftSchema)}`,
        },
        { role: "user", content: `Transcript:\n"""\n${transcript}\n"""` },
      ],
      response_format: strict
        ? { type: "json_schema", json_schema: { name: "recipe_draft", strict: true, schema: draftSchema } }
        : { type: "json_object" },
    }), deadline, true);

  type Chat = { choices?: { message?: { content?: unknown } }[] };
  let out: Chat;
  try {
    out = await ask(true) as Chat;
  } catch (e) {
    // Some models refuse strict schemas (400/422): retry in plain JSON mode;
    // normalizeDraft below cleans whatever comes back.
    if (!(e instanceof Fail) || (e.providerStatus !== 400 && e.providerStatus !== 422)) throw e;
    out = await ask(false) as Chat;
  }
  const content = out.choices?.[0]?.message?.content;
  try {
    return normalizeDraft(JSON.parse(typeof content === "string" ? content : ""));
  } catch {
    throw new Fail(502, "provider_error", "The voice service sent an unreadable answer.");
  }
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

    const { file, name, language } = await readAudio(req);
    const deadline = AbortSignal.timeout(REQUEST_TIMEOUT_MS);
    const transcript = await transcribe(file, name, provider, language, deadline);
    // No letters or digits at all: silence, or only noise/punctuation.
    if (!/[\p{L}\p{N}]/u.test(transcript)) {
      throw new Fail(422, "no_speech", "No speech was heard in the recording.");
    }

    const { is_recipe, ...draft } = await structure(transcript, provider, language, deadline);
    if (!is_recipe) throw new Fail(422, "not_a_recipe", "That didn't sound like a recipe.");

    return json(200, { ...draft, transcript });
  } catch (e) {
    if (e instanceof Fail) {
      console.error(`voice-recipe: ${e.code} (${e.status})`);
      return json(e.status, { error: e.code, message: e.message });
    }
    // Log the error type only: messages could carry request content.
    console.error(`voice-recipe: unexpected ${e instanceof Error ? e.name : typeof e}`);
    return json(500, { error: "provider_error", message: "Something went wrong." });
  }
});
