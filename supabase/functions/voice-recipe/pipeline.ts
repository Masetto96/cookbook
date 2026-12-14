// The two provider calls of voice-recipe: audio -> transcript -> draft.
// Apart from index.ts so scripts/voice_try.ts can run exactly the same steps.

import type { Provider } from "../_shared/provider.ts";
import { callProvider, structureDraft } from "../_shared/server.ts";
import { systemPrompt, type VoiceLanguage } from "./prompts.ts";

/**
 * The recording as text (Whisper). [name] must end in an extension Whisper knows.
 *
 * No `prompt` is sent. With a vocabulary hint, Whisper large-v3-turbo on
 * DeepInfra stopped the transcript at the first pause of a second or more and
 * garbled words (6 recordings of 6, Dec 2026); without one all 6 were whole.
 * A hint can also come back as words nobody said.
 */
export async function transcribe(
  file: Blob,
  name: string,
  p: Provider,
  language: VoiceLanguage | null,
  deadline?: AbortSignal,
): Promise<string> {
  const form = new FormData();
  form.append("file", file, name);
  form.append("model", p.whisperModel);
  form.append("response_format", "json");
  if (language) form.append("language", language);
  const out = await callProvider(p, "/audio/transcriptions", form, false, deadline) as { text?: unknown };
  return typeof out.text === "string" ? out.text.trim() : "";
}

/**
 * "q.b. di sale" -> "sale q.b.": the chat model often puts "q.b." first,
 * whatever its instructions say. Other lines come back unchanged.
 */
export function tidyIngredient(line: string): string {
  const m = /^q\.\s?b\.?\s+(?:di\s+|d['’]\s?)?(\S.*)$/iu.exec(line);
  return m ? `${m[1]} q.b.` : line;
}

/** The transcript as a recipe draft (chat model). */
export async function structure(
  transcript: string,
  p: Provider,
  language: VoiceLanguage | null,
  deadline?: AbortSignal,
) {
  const draft = await structureDraft(
    p,
    p.chatModel,
    systemPrompt(language),
    `Transcript:\n"""\n${transcript}\n"""`,
    deadline,
  );
  return { ...draft, ingredients: draft.ingredients.map(tidyIngredient) };
}
