import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1";
import { Fail } from "../_shared/server.ts";
import { type Deps, handleTranslate, type SavedRow } from "./handler.ts";
import type { Translated } from "./deepl.ts";
import { fingerprint, type Lang, type SourceTexts } from "./texts.ts";

function setup(
  opts: {
    recipe?: SourceTexts | null;
    detected?: string | ((text: string) => string);
    out?: (text: string, source: Lang | null) => string;
  } = {},
) {
  const state = {
    recipe: opts.recipe === undefined
      ? { description: "Soft cake.", fork_note: null, ingredients: ["2 eggs"], steps: ["Mix.", "Bake 30 min."] }
      : opts.recipe,
    saved: new Map<string, SavedRow>(),
    calls: [] as { texts: string[]; target: Lang; source: Lang | null }[],
  };
  const detect = typeof opts.detected === "function" ? opts.detected : () => (opts.detected as string) ?? "EN";
  const deps: Deps = {
    loadRecipe: () => Promise.resolve(state.recipe),
    loadSaved: (id, lang) => Promise.resolve(state.saved.get(`${id}/${lang}`) ?? null),
    save: (id, lang, row) => {
      state.saved.set(`${id}/${lang}`, row);
      return Promise.resolve();
    },
    translate: (texts, target, source) => {
      state.calls.push({ texts, target, source });
      return Promise.resolve(
        texts.map((t): Translated => ({ text: (opts.out ?? ((x) => `T:${x}`))(t, source), detected: detect(t) })),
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

Deno.test("a forged hint changes nothing sent to DeepL or saved", async () => {
  const { state, deps } = setup();
  const a = await handleTranslate("r", "it", "es", deps);
  assertEquals(a.source_language, "en");
  assertEquals(state.calls.map((c) => c.source), [null]);
  assertEquals(state.saved.get("r/it")!.source_language, "en");
  // The same as asking with no hint at all.
  const { state: plain, deps: plainDeps } = setup();
  await handleTranslate("r", "it", null, plainDeps);
  assertEquals(state.saved.get("r/it"), plain.saved.get("r/it"));
});

Deno.test("a line detected apart from the rest is translated again from the recipe's language", async () => {
  const { state, deps } = setup({
    detected: (t) => t === "2 eggs" ? "DE" : "EN",
    out: (t, source) => source ? `${source}>${t}` : `T:${t}`,
  });
  const a = await handleTranslate("r", "it", null, deps);
  assert(a.status === "translated");
  assertEquals(a.source_language, "en");
  assertEquals(state.calls.map((c) => [c.texts, c.source]), [
    [["Soft cake.", "2 eggs", "Mix.", "Bake 30 min."], null],
    [["2 eggs"], "en"],
  ]);
  assertEquals(a.ingredients, ["en>2 eggs"]);
  assertEquals(a.steps, ["T:Mix.", "T:Bake 30 min."]);
  assertEquals(state.saved.get("r/it")!.ingredients, ["en>2 eggs"]);
});

Deno.test("every line detected alike: one request only", async () => {
  const { state, deps } = setup({ detected: "EN-GB" });
  const a = await handleTranslate("r", "it", null, deps);
  assert(a.status === "translated");
  assertEquals(state.calls.length, 1);
  assertEquals(state.calls[0].source, null);
});

Deno.test("nothing to translate: same_language, no call, nothing saved", async () => {
  const { state, deps } = setup({ recipe: { description: "  ", fork_note: null, ingredients: [], steps: [] } });
  assertEquals(await handleTranslate("r", "it", null, deps), { status: "same_language", source_language: "it" });
  assertEquals(state.calls.length, 0);
  assertEquals(state.saved.size, 0);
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
