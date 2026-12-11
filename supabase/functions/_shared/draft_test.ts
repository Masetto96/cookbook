import { assertEquals } from "jsr:@std/assert@1";
import { draftSchema, LIMITS, normalizeDraft, truncate, UTENSILS } from "./draft.ts";

Deno.test("schema is strict: every property required, no extras", () => {
  assertEquals(draftSchema.additionalProperties, false);
  assertEquals([...draftSchema.required].sort(), Object.keys(draftSchema.properties).sort());
  assertEquals(draftSchema.properties.utensils.items.enum, [...UTENSILS]);
  assertEquals(UTENSILS.length, 10);
  assertEquals("icon" in draftSchema.properties, false); // the user picks the icon
});

Deno.test("normalizeDraft trims, drops blanks and keeps order", () => {
  const d = normalizeDraft({
    is_recipe: true,
    title: "  Torta di mele \n",
    kind: "sweet",
    servings: 8,
    total_minutes: 75,
    description: "  ",
    ingredients: ["200 g farina ", "", "   ", " sale q.b."],
    steps: ["Accendi il forno.", "\n", " Mescola tutto. "],
    utensils: ["oven", "whisk"],
  });
  assertEquals(d, {
    is_recipe: true,
    title: "Torta di mele",
    kind: "sweet",
    servings: 8,
    total_minutes: 75,
    description: "",
    ingredients: ["200 g farina", "sale q.b."],
    steps: ["Accendi il forno.", "Mescola tutto."],
    utensils: ["oven", "whisk"],
  });
});

Deno.test("normalizeDraft clamps servings and defaults to 4", () => {
  assertEquals(normalizeDraft({ servings: 0 }).servings, 1);
  assertEquals(normalizeDraft({ servings: -3 }).servings, 1);
  assertEquals(normalizeDraft({ servings: 500 }).servings, 100);
  assertEquals(normalizeDraft({ servings: 2.6 }).servings, 3);
  assertEquals(normalizeDraft({ servings: "6" }).servings, 6);
  assertEquals(normalizeDraft({ servings: "tante" }).servings, 4);
  assertEquals(normalizeDraft({}).servings, 4);
});

Deno.test("normalizeDraft keeps a time of 1 minute to a week, else none", () => {
  assertEquals(normalizeDraft({ total_minutes: 45 }).total_minutes, 45);
  assertEquals(normalizeDraft({ total_minutes: 1 }).total_minutes, 1);
  assertEquals(normalizeDraft({ total_minutes: 10080 }).total_minutes, 10080);
  assertEquals(normalizeDraft({ total_minutes: 29.6 }).total_minutes, 30);
  assertEquals(normalizeDraft({ total_minutes: "90" }).total_minutes, 90);
  assertEquals(normalizeDraft({ total_minutes: 0 }).total_minutes, null); // "not stated"
  assertEquals(normalizeDraft({ total_minutes: -10 }).total_minutes, null);
  assertEquals(normalizeDraft({ total_minutes: 10081 }).total_minutes, null);
  assertEquals(normalizeDraft({ total_minutes: "un'ora" }).total_minutes, null);
  assertEquals(normalizeDraft({}).total_minutes, null);
});

Deno.test("normalizeDraft truncates lines to the database limits", () => {
  const long = "a".repeat(250);
  const d = normalizeDraft({ title: long, ingredients: [long], steps: ["b".repeat(5000)] });
  assertEquals(d.title.length, LIMITS.title);
  assertEquals(d.ingredients[0].length, LIMITS.ingredientLine);
  assertEquals(d.steps[0].length, LIMITS.step);
});

Deno.test("truncate counts characters, not UTF-16 units", () => {
  assertEquals(truncate("àèìòù😀x", 6), "àèìòù😀");
  assertEquals(truncate("ciao", 10), "ciao");
});

Deno.test("normalizeDraft keeps only known utensils, once each", () => {
  const d = normalizeDraft({ utensils: ["oven", "microwave", "oven", 3, "rolling_pin"] });
  assertEquals(d.utensils, ["oven", "rolling_pin"]);
});

Deno.test("normalizeDraft survives garbage", () => {
  for (const raw of [null, undefined, 42, "text", [], { ingredients: "200 g farina" }]) {
    const d = normalizeDraft(raw);
    assertEquals(d.is_recipe, false);
    assertEquals(d.kind, "savoury");
    assertEquals(d.ingredients, []);
    assertEquals(d.utensils, []);
  }
  assertEquals(normalizeDraft({ is_recipe: "yes" }).is_recipe, false);
  assertEquals(normalizeDraft({ kind: "dolce" }).kind, "savoury");
});

Deno.test("schema descriptions fit any source, not only speech", () => {
  const text = JSON.stringify(draftSchema).toLowerCase();
  for (const word of ["speaker", " said", "spoken"]) assertEquals(text.includes(word), false, word);
});
