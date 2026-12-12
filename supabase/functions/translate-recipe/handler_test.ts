import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1";
import { Fail } from "../_shared/server.ts";
import { type Deps, handleTranslate, type SavedRow } from "./handler.ts";
import type { Translated } from "./deepl.ts";
import { fingerprint, type Lang, type SourceTexts } from "./texts.ts";

function setup(opts: { recipe?: SourceTexts | null; detected?: string; out?: (t: string) => string } = {}) {
  const state = {
    recipe: opts.recipe === undefined
      ? { description: "Soft cake.", fork_note: null, ingredients: ["2 eggs"], steps: ["Mix.", "Bake 30 min."] }
      : opts.recipe,
    saved: new Map<string, SavedRow>(),
    calls: [] as { target: Lang; source: Lang | null }[],
  };
  const deps: Deps = {
    loadRecipe: () => Promise.resolve(state.recipe),
    loadSaved: (id, lang) => Promise.resolve(state.saved.get(`${id}/${lang}`) ?? null),
    save: (id, lang, row) => {
      state.saved.set(`${id}/${lang}`, row);
      return Promise.resolve();
    },
    translate: (texts, target, source) => {
      state.calls.push({ target, source });
      return Promise.resolve(
        texts.map((t): Translated => ({ text: (opts.out ?? ((x) => `T:${x}`))(t), detected: opts.detected ?? "EN" })),
      );
    },
  };
  return { state, deps };
}

Deno.test("no recipe: not_found", async () => {
  const { deps } = setup({ recipe: null });
  const e = await assertRejects(() => handleTranslate("r", "it", null, deps), Fail);
  assertEquals([e.status, e.code], [404, "not_found"]);
});

Deno.test("translates once, then answers from the saved row", async () => {
  const { state, deps } = setup();
  const a = await handleTranslate("r", "it", null, deps);
  assertEquals(a.status, "translated");
  if (a.status !== "translated") return;
  assertEquals(a.cached, false);
  assertEquals(a.source_language, "en");
  assertEquals(a.steps, ["T:Mix.", "T:Bake 30 min."]);
  assertEquals(state.saved.get("r/it")!.source_fingerprint, await fingerprint(state.recipe!));
  const b = await handleTranslate("r", "it", null, deps);
  assert(b.status === "translated" && b.cached);
  assertEquals(state.calls.length, 1);
});

Deno.test("edited after translation: translates again with the new fingerprint", async () => {
  const { state, deps } = setup();
  await handleTranslate("r", "it", null, deps);
  state.recipe = { ...state.recipe!, steps: ["Mix.", "Bake 40 min."] };
  const a = await handleTranslate("r", "it", null, deps);
  assert(a.status === "translated" && !a.cached);
  assertEquals(state.calls.length, 2);
  assertEquals(state.saved.get("r/it")!.source_fingerprint, await fingerprint(state.recipe));
});

Deno.test("the hint is the source passed to DeepL", async () => {
  const { state, deps } = setup();
  const a = await handleTranslate("r", "it", "en", deps);
  assertEquals(a.source_language, "en");
  assertEquals(state.calls, [{ target: "it", source: "en" }]);
});

Deno.test("detected language equal to the target: same_language, saved, then no call", async () => {
  const { state, deps } = setup({ detected: "IT" });
  assertEquals(await handleTranslate("r", "it", null, deps), { status: "same_language", source_language: "it" });
  assertEquals(state.saved.get("r/it")!.same_language, true);
  assertEquals(await handleTranslate("r", "it", null, deps), { status: "same_language", source_language: "it" });
  assertEquals(state.calls.length, 1);
});

Deno.test("hint equal to the target: same_language without DeepL or saving", async () => {
  const { state, deps } = setup();
  assertEquals(await handleTranslate("r", "fr", "fr", deps), { status: "same_language", source_language: "fr" });
  assertEquals(state.calls.length, 0);
  assertEquals(state.saved.size, 0);
});

Deno.test("a line whose numbers changed comes back as the original", async () => {
  const { deps } = setup({ out: (t) => t === "2 eggs" ? "3 uova" : `T:${t}` });
  const a = await handleTranslate("r", "it", null, deps);
  assert(a.status === "translated");
  assertEquals(a.ingredients, ["2 eggs"]);
});

Deno.test("majority language not ours: translator_error, nothing saved", async () => {
  const { state, deps } = setup({ detected: "DE" });
  const e = await assertRejects(() => handleTranslate("r", "it", null, deps), Fail);
  assertEquals([e.status, e.code], [502, "translator_error"]);
  assertEquals(state.saved.size, 0);
});
