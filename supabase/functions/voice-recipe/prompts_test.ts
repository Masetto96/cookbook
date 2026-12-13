import { assertEquals, assertStringIncludes } from "jsr:@std/assert@1";
import { parseLanguage, systemPrompt, VOICE_LANGUAGES, whisperPrompt } from "./prompts.ts";
import { UTENSILS } from "../_shared/draft.ts";
import { MAX_AUDIO_BYTES } from "./schema.ts";

Deno.test("parseLanguage accepts the four codes only", () => {
  assertEquals(parseLanguage("fr"), "fr");
  assertEquals(parseLanguage(" ES "), "es");
  for (const bad of ["de", "el", "", "french", null, undefined, 3, new Blob()]) {
    assertEquals(parseLanguage(bad), null);
  }
});

Deno.test("systemPrompt is written in the recipe's language", () => {
  // Phrases each prompt must contain, in its own language.
  const phrases = {
    it: ["Scrivi in italiano", "Non tradurre", "nomi dei piatti", "q.b.", "forno"],
    en: ["Write in English", "Do not translate", "dish names", "to taste", "oven"],
    es: ["Escribe en español", "No traduzcas", "nombres de los platos", "al gusto", "horno"],
    fr: ["Écris en français", "Ne traduis pas", "noms des plats", "au goût", "four"],
  } as const;
  for (const lang of VOICE_LANGUAGES) {
    const p = systemPrompt(lang);
    for (const phrase of phrases[lang]) assertStringIncludes(p, phrase);
    // The JSON contract stays the same in every language.
    for (const key of [...UTENSILS, "is_recipe", '"savoury"', '"sweet"']) assertStringIncludes(p, key);
  }
  // Only the English prompt is in English.
  for (const lang of ["it", "es", "fr"] as const) {
    for (const english of ["Never invent", "Do not translate", "the speaker said"]) {
      assertEquals(systemPrompt(lang).includes(english), false, `${lang} prompt has "${english}"`);
    }
  }
  assertEquals(systemPrompt("fr").includes("q.b."), false);
});

Deno.test("systemPrompt without a language keeps the speaker's language", () => {
  const p = systemPrompt(null);
  assertStringIncludes(p, "Write in the speaker's language");
  assertEquals(p.includes("usually Italian"), false);
  assertEquals(VOICE_LANGUAGES.some((l) => systemPrompt(l) === p), false);
});

Deno.test("whisperPrompt differs per language and falls back to the bilingual hint", () => {
  const all = VOICE_LANGUAGES.map(whisperPrompt);
  assertEquals(new Set(all).size, 4);
  assertStringIncludes(whisperPrompt(null), "Ricetta dettata a voce");
});

Deno.test("3 minutes of 16 kHz mono WAV fits the upload limit", () => {
  assertEquals(3 * 60 * 16000 * 2 + 44 < MAX_AUDIO_BYTES, true);
});

// A food named in a prompt can come back as an ingredient nobody said: Whisper
// repeats its hint over pauses, and a small chat model copies its examples.
Deno.test("no prompt names a food or gives an example quantity", () => {
  const foods = {
    it: ["farina", "uova", "uovo", "zucchero", "sale", "mele", "torta"],
    en: ["flour", "egg", "eggs", "sugar", "salt", "apple", "pie"],
    es: ["harina", "huevo", "huevos", "azúcar", "sal", "patatas", "tortilla"],
    fr: ["farine", "œuf", "œufs", "sucre", "sel", "pommes", "tarte"],
  } as const;
  const check = (text: string, words: readonly string[], where: string) => {
    for (const word of words) {
      const whole = new RegExp(`(?<!\\p{L})${word}(?!\\p{L})`, "iu");
      assertEquals(whole.test(text), false, `${where} names "${word}"`);
    }
    assertEquals(/\d+\s?(g|kg|ml|l)(?!\p{L})/u.test(text), false, `${where} gives a quantity`);
  };
  for (const lang of VOICE_LANGUAGES) {
    check(whisperPrompt(lang), foods[lang], `${lang} Whisper hint`);
    check(systemPrompt(lang), foods[lang], `${lang} instructions`);
  }
  check(whisperPrompt(null), [...foods.it, ...foods.en], "bilingual Whisper hint");
  check(systemPrompt(null), foods.en, "instructions without a language");
});

Deno.test("instructions ask for the spoken title and every step", () => {
  const phrases = {
    it: ["come l'ha detto chi parla", "TUTTI i passaggi"],
    en: ["as the speaker said it", "EVERY step"],
    es: ["como lo ha dicho quien habla", "TODOS los pasos"],
    fr: ["comme la personne l'a dit", "TOUTES les étapes"],
  } as const;
  for (const lang of VOICE_LANGUAGES) {
    for (const phrase of phrases[lang]) assertStringIncludes(systemPrompt(lang), phrase);
  }
});
