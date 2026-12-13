// The two provider calls of voice-recipe: audio -> transcript -> draft.
// Apart from index.ts so scripts/voice_try.ts can run exactly the same steps.

import type { Provider } from "../_shared/provider.ts";
import { callProvider, structureDraft } from "../_shared/server.ts";
import { systemPrompt, type VoiceLanguage, whisperPrompt } from "./prompts.ts";

/** The recording as text (Whisper). [name] must end in an extension Whisper knows. */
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
  form.append("prompt", whisperPrompt(language));
  const out = await callProvider(p, "/audio/transcriptions", form, false, deadline) as { text?: unknown };
  return typeof out.text === "string" ? out.text.trim() : "";
}

/** The transcript as a recipe draft (chat model). */
export function structure(
  transcript: string,
  p: Provider,
  language: VoiceLanguage | null,
  deadline?: AbortSignal,
) {
  return structureDraft(p, p.chatModel, systemPrompt(language), `Transcript:\n"""\n${transcript}\n"""`, deadline);
}
