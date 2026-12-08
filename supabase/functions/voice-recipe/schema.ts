// Pure helpers for the voice-recipe function: upload limits and the audio
// file names Whisper accepts. The draft schema lives in ../_shared/draft.ts.

/** Largest accepted upload: 3 minutes of 16 kHz mono WAV (web) is about 5.8 MB; compressed audio is far smaller. */
export const MAX_AUDIO_BYTES = 10 * 1024 * 1024;

/** Audio types Whisper accepts, by file extension. */
const AUDIO_EXTENSIONS: Record<string, string> = {
  webm: "audio/webm",
  ogg: "audio/ogg",
  opus: "audio/ogg",
  mp4: "audio/mp4",
  m4a: "audio/mp4",
  aac: "audio/mp4",
  mp3: "audio/mpeg",
  mpeg: "audio/mpeg",
  mpga: "audio/mpeg",
  wav: "audio/wav",
};

/**
 * Picks a file name Whisper will recognise, from the upload's MIME type or
 * name. Returns null for anything that isn't a supported audio format.
 */
export function whisperFileName(mimeType: string, fileName: string): string | null {
  const mime = mimeType.split(";")[0].trim().toLowerCase();
  const byMime: Record<string, string> = {
    "audio/webm": "webm",
    "video/webm": "webm",
    "audio/ogg": "ogg",
    "audio/opus": "ogg",
    "audio/mp4": "m4a",
    "audio/x-m4a": "m4a",
    "audio/m4a": "m4a",
    "audio/aac": "m4a",
    "video/mp4": "mp4",
    "audio/mpeg": "mp3",
    "audio/mp3": "mp3",
    "audio/wav": "wav",
    "audio/x-wav": "wav",
    "audio/wave": "wav",
    "audio/vnd.wave": "wav",
  };
  if (byMime[mime]) return `audio.${byMime[mime]}`;
  const ext = fileName.split(".").pop()?.toLowerCase() ?? "";
  if (!AUDIO_EXTENSIONS[ext]) return null;
  // Whisper knows these by extension; map the aliases it may not.
  const safe = ext === "opus" ? "ogg" : ext === "aac" ? "m4a" : ext;
  return `audio.${safe}`;
}
