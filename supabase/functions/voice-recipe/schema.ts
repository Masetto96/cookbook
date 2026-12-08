// Pure helpers for the voice-recipe function: the JSON schema the model must
// follow, and the clean-up applied to whatever it returns. No I/O here.

/** Utensil keys (spec decision 6). Must match the recipes.utensils check. */
export const UTENSILS = [
  "oven",
  "stove",
  "pot",
  "pan",
  "baking_tin",
  "mixer",
  "blender",
  "whisk",
  "rolling_pin",
  "scale",
] as const;
export type Utensil = (typeof UTENSILS)[number];

export const KINDS = ["savoury", "sweet"] as const;
export type Kind = (typeof KINDS)[number];

/** Limits mirror the database checks, so a draft can always be saved. */
export const LIMITS = {
  title: 120,
  description: 2000,
  ingredientLine: 200,
  step: 4000,
  ingredients: 100,
  steps: 50,
  minServings: 1,
  maxServings: 100,
  defaultServings: 4,
} as const;

/** Largest accepted upload: 3 minutes of 16 kHz mono WAV (web) is about 5.8 MB; compressed audio is far smaller. */
export const MAX_AUDIO_BYTES = 10 * 1024 * 1024;

/** Strict JSON schema for structured outputs (all fields required). */
export const draftSchema = {
  type: "object",
  properties: {
    is_recipe: {
      type: "boolean",
      description: "True only if the speaker is describing a recipe.",
    },
    title: { type: "string", description: "Short recipe title." },
    kind: { type: "string", enum: [...KINDS] },
    servings: { type: "integer", description: "Servings said, else 4." },
    description: {
      type: "string",
      description: "One short sentence about the dish, or empty if nothing was said.",
    },
    ingredients: {
      type: "array",
      items: { type: "string" },
      description: "One ingredient per item: quantity, unit, ingredient.",
    },
    steps: {
      type: "array",
      items: { type: "string" },
      description: "One method step per item, as a short paragraph.",
    },
    utensils: {
      type: "array",
      items: { type: "string", enum: [...UTENSILS] },
    },
  },
  required: [
    "is_recipe",
    "title",
    "kind",
    "servings",
    "description",
    "ingredients",
    "steps",
    "utensils",
  ],
  additionalProperties: false,
} as const;

export interface Draft {
  title: string;
  kind: Kind;
  servings: number;
  description: string;
  ingredients: string[];
  steps: string[];
  utensils: Utensil[];
}

export interface ModelOutput extends Draft {
  is_recipe: boolean;
}

/** Cut to [max] characters (code points, like Postgres char_length). */
export function truncate(text: string, max: number): string {
  const chars = Array.from(text);
  return chars.length <= max ? text : chars.slice(0, max).join("").trimEnd();
}

function cleanText(value: unknown, max: number): string {
  return typeof value === "string" ? truncate(value.trim(), max) : "";
}

function cleanLines(value: unknown, maxLen: number, maxCount: number): string[] {
  if (!Array.isArray(value)) return [];
  return value
    .map((v) => cleanText(v, maxLen))
    .filter((v) => v.length > 0)
    .slice(0, maxCount);
}

/**
 * Makes model output safe to hand to the editor: trims text, drops blank
 * lines, truncates to the database limits, clamps servings and keeps only
 * known utensils (once each). Never throws.
 */
export function normalizeDraft(raw: unknown): ModelOutput {
  const o = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>;

  const n = typeof o.servings === "number" ? o.servings : Number(o.servings);
  const servings = Number.isFinite(n)
    ? Math.min(LIMITS.maxServings, Math.max(LIMITS.minServings, Math.round(n)))
    : LIMITS.defaultServings;

  const utensils = Array.isArray(o.utensils)
    ? [...new Set(o.utensils)].filter((u): u is Utensil =>
      (UTENSILS as readonly unknown[]).includes(u)
    )
    : [];

  return {
    is_recipe: o.is_recipe === true,
    title: cleanText(o.title, LIMITS.title),
    kind: o.kind === "sweet" ? "sweet" : "savoury",
    servings,
    description: cleanText(o.description, LIMITS.description),
    ingredients: cleanLines(o.ingredients, LIMITS.ingredientLine, LIMITS.ingredients),
    steps: cleanLines(o.steps, LIMITS.step, LIMITS.steps),
    utensils,
  };
}

/** Where audio and transcript go: an OpenAI-compatible API and its models. */
export interface Provider {
  name: "deepinfra" | "groq";
  baseUrl: string;
  key: string;
  whisperModel: string;
  chatModel: string;
}

/**
 * DeepInfra if DEEPINFRA_API_KEY is set, else Groq if GROQ_API_KEY is set,
 * else null. Both speak the same OpenAI-compatible API.
 */
export function pickProvider(env: (name: string) => string | undefined): Provider | null {
  const deepinfra = env("DEEPINFRA_API_KEY")?.trim();
  if (deepinfra) {
    return {
      name: "deepinfra",
      baseUrl: "https://api.deepinfra.com/v1/openai",
      key: deepinfra,
      // Models that handle it/en/es/fr (DeepInfra prices, Dec 2026):
      // Whisper turbo $0.0002/min; Mistral Small 3.2 $0.075 in / $0.20 out per
      // 1M tokens (a recording is a few thousand tokens: well under a cent).
      whisperModel: "openai/whisper-large-v3-turbo",
      chatModel: "mistralai/Mistral-Small-3.2-24B-Instruct-2506",
    };
  }
  const groq = env("GROQ_API_KEY")?.trim();
  if (groq) {
    return {
      name: "groq",
      baseUrl: "https://api.groq.com/openai/v1",
      key: groq,
      whisperModel: "whisper-large-v3-turbo",
      chatModel: "openai/gpt-oss-120b",
    };
  }
  return null;
}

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
