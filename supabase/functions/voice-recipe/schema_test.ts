import { assertEquals } from "jsr:@std/assert@1";
import {
  draftSchema,
  LIMITS,
  normalizeDraft,
  pickProvider,
  truncate,
  UTENSILS,
  whisperFileName,
} from "./schema.ts";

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

Deno.test("whisperFileName maps MIME types and extensions", () => {
  assertEquals(whisperFileName("audio/webm;codecs=opus", "blob"), "audio.webm");
  assertEquals(whisperFileName("audio/mp4", ""), "audio.m4a");
  assertEquals(whisperFileName("application/octet-stream", "recording.m4a"), "audio.m4a");
  assertEquals(whisperFileName("", "x.opus"), "audio.ogg");
  assertEquals(whisperFileName("audio/wav", "x"), "audio.wav");
  assertEquals(whisperFileName("image/png", "x.png"), null);
  assertEquals(whisperFileName("application/octet-stream", "noext"), null);
});

Deno.test("pickProvider prefers DeepInfra, then Groq, else null", () => {
  const env = (vars: Record<string, string>) => (name: string) => vars[name];

  const both = pickProvider(env({ DEEPINFRA_API_KEY: "di", GROQ_API_KEY: "gq" }));
  assertEquals(both, {
    name: "deepinfra",
    baseUrl: "https://api.deepinfra.com/v1/openai",
    key: "di",
    whisperModel: "openai/whisper-large-v3-turbo",
    chatModel: "mistralai/Mistral-Small-3.2-24B-Instruct-2506",
  });

  const groq = pickProvider(env({ GROQ_API_KEY: "gq" }));
  assertEquals(groq, {
    name: "groq",
    baseUrl: "https://api.groq.com/openai/v1",
    key: "gq",
    whisperModel: "whisper-large-v3-turbo",
    chatModel: "openai/gpt-oss-120b",
  });

  assertEquals(pickProvider(env({ DEEPINFRA_API_KEY: "  ", GROQ_API_KEY: "gq" }))?.name, "groq");
  assertEquals(pickProvider(env({})), null);
  assertEquals(pickProvider(env({ DEEPINFRA_API_KEY: "", GROQ_API_KEY: "" })), null);
});
