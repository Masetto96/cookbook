// translate-recipe logic, apart from HTTP and storage so it can be tested.

import { Fail } from "../_shared/server.ts";
import type { Translated } from "./deepl.ts";
import { fingerprint, flatten, type Lang, majorityLanguage, type SourceTexts, unflatten } from "./texts.ts";

export interface SavedRow {
  source_fingerprint: string;
  source_language: Lang;
  same_language: boolean;
  description: string | null;
  fork_note: string | null;
  ingredients: string[];
  steps: string[];
}

export interface Deps {
  loadRecipe(id: string): Promise<SourceTexts | null>;
  loadSaved(id: string, lang: Lang): Promise<SavedRow | null>;
  /** Upsert on (recipe_id, language). */
  save(id: string, lang: Lang, row: SavedRow): Promise<void>;
  translate(texts: string[], target: Lang, source: Lang | null): Promise<Translated[]>;
}

export type Answer =
  | ({ status: "translated"; source_language: Lang; cached: boolean } & SourceTexts)
  | { status: "same_language"; source_language: Lang };

export async function handleTranslate(
  recipeId: string,
  lang: Lang,
  hint: Lang | null,
  deps: Deps,
): Promise<Answer> {
  const recipe = await deps.loadRecipe(recipeId);
  if (!recipe) throw new Fail(404, "not_found", "Recipe not found.");
  // DeepL refuses identical source and target.
  if (hint === lang) return { status: "same_language", source_language: lang };

  const fp = await fingerprint(recipe);
  const saved = await deps.loadSaved(recipeId, lang);
  if (saved && saved.source_fingerprint === fp) {
    if (saved.same_language) return { status: "same_language", source_language: saved.source_language };
    return {
      status: "translated",
      source_language: saved.source_language,
      cached: true,
      description: saved.description,
      fork_note: saved.fork_note,
      ingredients: saved.ingredients,
      steps: saved.steps,
    };
  }

  const texts = flatten(recipe);
  // Nothing to translate: not worth a call or a row.
  if (texts.length === 0) return { status: "same_language", source_language: hint ?? lang };

  const results = await deps.translate(texts, lang, hint);
  const source = hint ?? majorityLanguage(texts, results.map((r) => r.detected));
  if (!source) throw new Fail(502, "translator_error", "The translator is not available.");

  if (source === lang) {
    await deps.save(recipeId, lang, {
      source_fingerprint: fp,
      source_language: source,
      same_language: true,
      description: null,
      fork_note: null,
      ingredients: [],
      steps: [],
    });
    return { status: "same_language", source_language: source };
  }

  const out = unflatten(recipe, results.map((r) => r.text));
  await deps.save(recipeId, lang, {
    source_fingerprint: fp,
    source_language: source,
    same_language: false,
    ...out,
  });
  return { status: "translated", source_language: source, cached: false, ...out };
}
