// The recipe draft shared by voice-recipe and link-recipe: the JSON schema the
// model must follow, and the clean-up applied to whatever it returns. No I/O.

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
  maxMinutes: 10080, // a week
} as const;

/** Strict JSON schema for structured outputs (all fields required). */
export const draftSchema = {
  type: "object",
  properties: {
    is_recipe: {
      type: "boolean",
      description: "True only if the content describes a recipe.",
    },
    title: { type: "string", description: "Short recipe title." },
    kind: { type: "string", enum: [...KINDS] },
    servings: { type: "integer", description: "Servings given, else 4." },
    total_minutes: {
      type: "integer",
      description: "Total time in minutes (preparation and cooking together) if stated, else 0.",
    },
    description: {
      type: "string",
      description: "One short sentence about the dish, or empty (see the rules).",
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
    "total_minutes",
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
  /** Preparation and cooking together; null when the source gives no time. */
  total_minutes: number | null;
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
 * lines, truncates to the database limits, clamps servings, drops a time
 * that isn't 1 minute to a week, and keeps only known utensils (once each).
 * Never throws.
 */
export function normalizeDraft(raw: unknown): ModelOutput {
  const o = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>;

  const n = typeof o.servings === "number" ? o.servings : Number(o.servings);
  const servings = Number.isFinite(n)
    ? Math.min(LIMITS.maxServings, Math.max(LIMITS.minServings, Math.round(n)))
    : LIMITS.defaultServings;

  const m = typeof o.total_minutes === "number" ? o.total_minutes : Number(o.total_minutes);
  const minutes = Number.isFinite(m) ? Math.round(m) : 0;
  const total_minutes = minutes >= 1 && minutes <= LIMITS.maxMinutes ? minutes : null;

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
    total_minutes,
    description: cleanText(o.description, LIMITS.description),
    ingredients: cleanLines(o.ingredients, LIMITS.ingredientLine, LIMITS.ingredients),
    steps: cleanLines(o.steps, LIMITS.step, LIMITS.steps),
    utensils,
  };
}

