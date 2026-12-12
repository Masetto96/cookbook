// The translatable texts of a recipe: flattened for DeepL, put back afterwards.

import { sameNumbers } from "./numbers.ts";

export const LANGUAGES = ["it", "en", "es", "fr"] as const;
export type Lang = typeof LANGUAGES[number];

export function parseLang(v: unknown): Lang | null {
  if (typeof v !== "string") return null;
  const s = v.trim().toLowerCase();
  return (LANGUAGES as readonly string[]).includes(s) ? (s as Lang) : null;
}

export interface SourceTexts {
  description: string | null;
  fork_note: string | null;
  ingredients: string[];
  steps: string[];
}

/** SHA-256 hex of the texts: a stored translation is stale when it changes. */
export async function fingerprint(s: SourceTexts): Promise<string> {
  const data = new TextEncoder().encode(
    JSON.stringify([s.description ?? "", s.fork_note ?? "", s.ingredients, s.steps]),
  );
  const hash = new Uint8Array(await crypto.subtle.digest("SHA-256", data));
  return Array.from(hash, (b) => b.toString(16).padStart(2, "0")).join("");
}

const filled = (v: string | null) => v !== null && v.trim() !== "";

/** Description and fork note when not empty, then every ingredient, then every step. */
export function flatten(s: SourceTexts): string[] {
  return [
    ...(filled(s.description) ? [s.description!] : []),
    ...(filled(s.fork_note) ? [s.fork_note!] : []),
    ...s.ingredients,
    ...s.steps,
  ];
}

/** [translated] (same order as [flatten]) back in place; a line whose numbers changed keeps its original. */
export function unflatten(s: SourceTexts, translated: string[]): SourceTexts {
  const originals = flatten(s);
  let i = 0;
  const next = (): string => {
    const original = originals[i];
    const t = translated[i++];
    return t !== undefined && t.trim() !== "" && sameNumbers(original, t) ? t : original;
  };
  const description = filled(s.description) ? next() : null;
  const fork_note = filled(s.fork_note) ? next() : null;
  const ingredients = s.ingredients.map(next);
  const steps = s.steps.map(next);
  return { description, fork_note, ingredients, steps };
}

/** DeepL's detected language ("EN", "EN-GB") as a bare lower-case code; "" when missing. */
export function detectedLang(d: string | undefined): string {
  return (d ?? "").trim().toLowerCase().split("-")[0];
}

/** The detected language holding most characters of [texts]; null when not one of ours. */
export function majorityLanguage(texts: string[], detected: string[]): Lang | null {
  const weight = new Map<string, number>();
  texts.forEach((t, i) => {
    const lang = detectedLang(detected[i]);
    if (lang === "") return;
    weight.set(lang, (weight.get(lang) ?? 0) + t.length);
  });
  let best: string | null = null;
  for (const [lang, w] of weight) if (best === null || w > weight.get(best)!) best = lang;
  return best === null ? null : parseLang(best);
}
