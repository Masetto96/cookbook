import { assertEquals, assertStringIncludes } from "jsr:@std/assert@1";
import { parseLanguage, systemPrompt, VOICE_LANGUAGES, whisperPrompt } from "./prompts.ts";
import { MAX_AUDIO_BYTES, UTENSILS } from "./schema.ts";

Deno.test("parseLanguage accepts the four codes only", () => {
  assertEquals(parseLanguage("fr"), "fr");
  assertEquals(parseLanguage(" ES "), "es");
  for (const bad of ["de", "el", "", "french", null, undefined, 3, new Blob()]) {
    assertEquals(parseLanguage(bad), null);
  }
});

Deno.test("systemPrompt names the language and its 'to taste' form", () => {
  const cases = {
    it: ["Italian", "q.b."],
    en: ["English", "to taste"],
    es: ["Spanish", "al gusto"],
    fr: ["French", "au goût"],
  } as const;
  for (const lang of VOICE_LANGUAGES) {
    const p = systemPrompt(lang);
    assertStringIncludes(p, `Write in ${cases[lang][0]}`);
    assertStringIncludes(p, cases[lang][1]);
    assertStringIncludes(p, "Do not translate");
    assertStringIncludes(p, "dish names");
    for (const u of UTENSILS) assertStringIncludes(p, u);
  }
  assertEquals(systemPrompt("fr").includes("q.b."), false);
  assertStringIncludes(systemPrompt("fr"), "four");
  assertStringIncludes(systemPrompt("es"), "horno");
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
