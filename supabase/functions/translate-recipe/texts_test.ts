import { assert, assertEquals, assertNotEquals } from "jsr:@std/assert@1";
import { fingerprint, flatten, majorityLanguage, parseLang, unflatten } from "./texts.ts";

const base = { description: null, fork_note: "", ingredients: ["2 eggs"], steps: ["Mix."] };

Deno.test("flatten skips empty fields and unflatten puts lines back", () => {
  assertEquals(flatten(base), ["2 eggs", "Mix."]);
  assertEquals(unflatten(base, ["2 uova", "Mescola."]), {
    description: null,
    fork_note: null,
    ingredients: ["2 uova"],
    steps: ["Mescola."],
  });
});

Deno.test("unflatten keeps the original line when numbers differ", () => {
  assertEquals(unflatten(base, ["3 uova", "Mescola."]).ingredients, ["2 eggs"]);
});

Deno.test("flatten order: description, fork note, ingredients, steps", () => {
  const s = { description: "Nice", fork_note: "Less sugar", ingredients: ["a", "b"], steps: ["c"] };
  assertEquals(flatten(s), ["Nice", "Less sugar", "a", "b", "c"]);
  assertEquals(
    unflatten(s, ["Bello", "Meno zucchero", "a", "b", "c"]),
    { description: "Bello", fork_note: "Meno zucchero", ingredients: ["a", "b"], steps: ["c"] },
  );
});

Deno.test("fingerprint follows the texts", async () => {
  assertEquals(await fingerprint(base), await fingerprint({ ...base }));
  assertNotEquals(await fingerprint(base), await fingerprint({ ...base, steps: ["Mix well."] }));
});

Deno.test("majorityLanguage", () => {
  const texts = ["Mix the flour with the eggs and the milk.", "sale"];
  assertEquals(majorityLanguage(texts, ["EN", "IT"]), "en");
  assertEquals(majorityLanguage(texts, ["EN-GB", "IT"]), "en");
  assertEquals(majorityLanguage(texts, ["DE"]), null);
});

Deno.test("parseLang", () => {
  assertEquals(parseLang(" FR "), "fr");
  assertEquals(parseLang("de"), null);
  assert(parseLang(5) === null);
});

Deno.test("unflatten keeps the original when the translation is empty", () => {
  assertEquals(unflatten(base, ["  ", ""]), { ...base, fork_note: null });
});

Deno.test("majorityLanguage ignores empty detected values", () => {
  const texts = ["A long line that DeepL did not label at all.", "sale"];
  assertEquals(majorityLanguage(texts, ["", "IT"]), "it");
  assertEquals(majorityLanguage(texts, ["", ""]), null);
});
