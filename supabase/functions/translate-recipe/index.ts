// translate-recipe: a recipe's texts in another language, by DeepL (never an LLM).
//
// POST, as a logged-in user: JSON { recipe_id, language: "it"|"en"|"es"|"fr", source_hint? }
// -> { status: "translated", source_language, description, fork_note, ingredients, steps, cached }
//  | { status: "same_language", source_language }
// Translations are saved in recipe_translations and reused until the recipe changes.
// source_hint (the app's guess) only short-cuts "already in your language"; the saved
// source language is always DeepL's detection (handler.ts).
// Hidden recipes (hidden_at set) are skipped: they answer not_found, like a missing recipe.
//
// Privacy: recipe texts go to DeepL and the database only; the logs get error codes only.

import { createClient } from "npm:@supabase/supabase-js@2.120.0";
import { CORS, Fail, json, requireUser } from "../_shared/server.ts";
import { translateTexts } from "./deepl.ts";
import { type Deps, handleTranslate, type SavedRow } from "./handler.ts";
import { parseLang } from "./texts.ts";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function dbDeps(key: string): Deps {
  const db = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    { auth: { persistSession: false, autoRefreshToken: false } },
  );
  const fail = () => new Fail(500, "database_error", "Something went wrong.");
  return {
    async loadRecipe(id) {
      // Hidden recipes (hidden_at set by a moderator) count as missing: the service key bypasses RLS.
      const { data: r, error } = await db.from("recipes").select("description, fork_note").eq("id", id)
        .is("hidden_at", null).maybeSingle();
      if (error) throw fail();
      if (!r) return null;
      const [ing, steps] = await Promise.all([
        db.from("recipe_ingredients").select("line").eq("recipe_id", id).order("position", { ascending: true }),
        db.from("recipe_steps").select("body").eq("recipe_id", id).order("position", { ascending: true }),
      ]);
      if (ing.error || steps.error) throw fail();
      return {
        description: r.description ?? null,
        fork_note: r.fork_note ?? null,
        ingredients: (ing.data ?? []).map((x) => x.line as string),
        steps: (steps.data ?? []).map((x) => x.body as string),
      };
    },
    async loadSaved(id, lang) {
      const { data, error } = await db.from("recipe_translations").select(
        "source_fingerprint, source_language, same_language, description, fork_note, ingredients, steps",
      ).eq("recipe_id", id).eq("language", lang).maybeSingle();
      if (error) throw fail();
      return (data as SavedRow | null) ?? null;
    },
    async save(id, lang, row) {
      const { error } = await db.from("recipe_translations").upsert(
        { recipe_id: id, language: lang, ...row },
        { onConflict: "recipe_id,language" },
      );
      if (error) throw fail();
    },
    translate: (texts, target, source) => translateTexts(key, texts, target, source),
  };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json(405, { error: "method_not_allowed", message: "Use POST." });

  try {
    await requireUser(req);
    const key = Deno.env.get("DEEPL_API_KEY");
    if (!key) throw new Fail(500, "missing_key", "Set DEEPL_API_KEY for this function.");

    let body: Record<string, unknown> = {};
    try {
      const parsed = await req.json();
      if (parsed && typeof parsed === "object") body = parsed;
    } catch { /* falls through to bad_request */ }
    const id = body.recipe_id;
    const lang = parseLang(body.language);
    const hint = body.source_hint == null ? null : parseLang(body.source_hint);
    if (typeof id !== "string" || !UUID.test(id) || !lang || (body.source_hint != null && !hint)) {
      throw new Fail(400, "bad_request", "Send a recipe_id and a language (it, en, es or fr).");
    }

    return json(200, await handleTranslate(id, lang, hint, dbDeps(key)));
  } catch (e) {
    if (e instanceof Fail) {
      console.error(`translate-recipe: ${e.code} (${e.status})`);
      return json(e.status, { error: e.code, message: e.message });
    }
    console.error(`translate-recipe: unexpected ${e instanceof Error ? e.name : typeof e}`);
    return json(500, { error: "internal_error", message: "Something went wrong." });
  }
});
