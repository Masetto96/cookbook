// Runs a recording through the two steps of the voice-recipe function and
// prints what each one produced: the transcript (Whisper), then the draft
// (chat model). For checking a prompt or model change against real audio.
//
//   deno run --env-file=supabase/functions/.env --allow-env --allow-net --allow-read \
//     scripts/voice_try.ts it recording.m4a [more.wav ...]
//
// The language is it, en, es or fr, or "auto" to let Whisper detect it. With
// --transcript=FILE instead of recordings, only the second step runs, on that text.
//
// A test recording on a Mac, without a microphone:
//   say -v Alice -o recipe.wav --data-format=LEI16@16000 "Oggi facciamo la pasta al pomodoro. ..."
//
// The audio goes to the provider in supabase/functions/.env (DeepInfra or
// Groq), as it does from the app. Nothing is saved.

import { pickProvider } from "../supabase/functions/_shared/provider.ts";
import { structure, transcribe } from "../supabase/functions/voice-recipe/pipeline.ts";
import { parseLanguage } from "../supabase/functions/voice-recipe/prompts.ts";
import { whisperFileName } from "../supabase/functions/voice-recipe/schema.ts";

function stop(message: string): never {
  console.error(message);
  Deno.exit(1);
}

const [languageArg, ...rest] = Deno.args;
const language = parseLanguage(languageArg);
if (!languageArg || (!language && languageArg !== "auto")) {
  stop("Usage: voice_try.ts <it|en|es|fr|auto> <recording ...> | --transcript=FILE");
}
const provider = pickProvider((name) => Deno.env.get(name));
if (!provider) stop("Set DEEPINFRA_API_KEY or GROQ_API_KEY in supabase/functions/.env.");
console.log(`Provider: ${provider.name} (${provider.whisperModel}, ${provider.chatModel})`);

async function draftFrom(transcript: string) {
  console.log(`\nTranscript:\n${transcript}`);
  const started = performance.now();
  const draft = await structure(transcript, provider!, language);
  console.log(`\nDraft (${Math.round(performance.now() - started)} ms):`);
  console.log(JSON.stringify(draft, null, 2));
}

const textFile = rest.find((a) => a.startsWith("--transcript="))?.slice("--transcript=".length);
if (textFile) {
  await draftFrom((await Deno.readTextFile(textFile)).trim());
} else {
  if (rest.length === 0) stop("Give at least one recording.");
  for (const path of rest) {
    const name = whisperFileName("", path);
    if (!name) stop(`${path}: not an audio format Whisper reads.`);
    console.log(`\n=== ${path} ===`);
    const started = performance.now();
    const transcript = await transcribe(new Blob([await Deno.readFile(path)]), name, provider, language);
    console.log(`Whisper: ${Math.round(performance.now() - started)} ms`);
    await draftFrom(transcript);
  }
}
