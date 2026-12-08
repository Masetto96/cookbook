# Four Languages, Language-Aware Voice Recipes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** App UI in Italian, English, Spanish and French; voice recipes that record up to 3:00 in a language the user picks, transcribed and written in that language by Mistral Small 3.2.

**Architecture:** The voice Edge Function gains a `language` form field (`it|en|es|fr`), passed to Whisper and used to build a per-language system prompt (pure helpers in a new `prompts.ts`). The Flutter recording sheet gets a language picker defaulting to the app's language and sends the field. Spanish/French ARB files are added; a migration extends the word filter.

**Tech Stack:** Flutter (gen-l10n, ARB), Deno Edge Function (OpenAI-compatible API on DeepInfra/Groq), Postgres migrations.

**Spec:** `docs/superpowers/specs/2026-12-07-four-languages-voice-design.md`

## Global Constraints

- Branch: `voice-languages`. Commit after each task; end commit messages with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Voice languages, in this order everywhere: `it`, `en`, `es`, `fr`. Shown by their own names: Italiano · English · Español · Français.
- Recording limit 3:00 (`Duration(minutes: 3)`). Upload limit stays `MAX_AUDIO_BYTES = 10 * 1024 * 1024`.
- Missing or unknown `language` → today's behaviour (Whisper auto-detects; model writes in the speaker's language). Old app versions must keep working.
- No translation: the model writes in the chosen language, never translates; words said in another language (dish names, regional terms) stay as said.
- DeepInfra chat model: `mistralai/Mistral-Small-3.2-24B-Instruct-2506` (verify in Task 2). Groq stays `openai/gpt-oss-120b`. Whisper models unchanged.
- Privacy unchanged: nothing from the request (audio, transcript, language) goes into logs beyond error codes.
- Spanish and French copy uses the informal register (tú / tu), matching the Italian "Racconta la ricetta…".

## Review Focus

1. **Picked the wrong language, recording already made** → the user should be able to change the language on the failure screen and press "Try again" without re-recording; the resend uses the new choice. (Task 5 makes the picker editable in the failed phase; Task 6 Step 3 checks the resend by hand, since the sheet's upload can't be driven in widget tests.)
2. **App language is one the voice feature doesn't know** (a future locale, or `de`/`el` stored in a profile) → picker starts on Italian, never crashes. (Task 5, `voiceLanguageFor` test.)
3. **Cooking words that look like swear words in another language** ("con" is French slang but Spanish "with"; "cono" Italian "cone"; "concha" Spanish "shell"; "bite" English; "negro" Spanish "black" as in chocolate negro; "bâtard" a French bread) → never blocked. (Task 3, negative SQL tests.)
4. **Dish names in another language** ("tiramisù" in a French recipe) → kept as said, not translated. (Task 1, prompt assertion.)
5. **3:00 of web WAV** (16 kHz mono 16-bit ≈ 5.76 MB) → accepted by the 10 MB limit. (Task 1, size test.)

---

### Task 1: Per-language prompts for the voice function

**Files:**
- Create: `supabase/functions/voice-recipe/prompts.ts`
- Create: `supabase/functions/voice-recipe/prompts_test.ts`
- Modify: `supabase/functions/voice-recipe/schema.ts` (draftSchema `ingredients` description: drop the Italian-only example, e.g. `'One ingredient per item: quantity, unit, ingredient.'`)

**Interfaces:**
- Produces (in `prompts.ts`):
  - `export const VOICE_LANGUAGES = ["it", "en", "es", "fr"] as const;`
  - `export type VoiceLanguage = (typeof VOICE_LANGUAGES)[number];`
  - `export function parseLanguage(value: unknown): VoiceLanguage | null` — trims and lower-cases strings; anything else, or a code not in the list, is `null`.
  - `export function whisperPrompt(lang: VoiceLanguage | null): string` — a short vocabulary hint in that language (recipe dictation, a couple of ingredient lines with quantities). `null` → the current bilingual Italian/English hint (move `WHISPER_PROMPT` here unchanged).
  - `export function systemPrompt(lang: VoiceLanguage | null): string` — the current `SYSTEM_PROMPT` rules (move from `index.ts`), with the language-specific parts filled from a per-language table:

    | | name | "to taste" | utensil words (oven…scale, same keys as today) |
    |---|---|---|---|
    | it | Italian | `q.b.` | forno, fornelli, pentola, padella, teglia/stampo, planetaria/sbattitore elettrico, frullatore, frusta, mattarello, bilancia |
    | en | English | `to taste` | oven, hob/stove, pot, pan, baking tin/cake tin, stand mixer/electric mixer, blender, whisk, rolling pin, scale |
    | es | Spanish | `al gusto` | horno, fogones, olla, sartén, molde/bandeja, batidora amasadora/batidora eléctrica, licuadora, varillas, rodillo, báscula |
    | fr | French | `au goût` | four, plaques, casserole, poêle, moule/plaque, robot pâtissier/batteur électrique, mixeur, fouet, rouleau à pâtisserie, balance |

    Each language also gets 4 ingredient examples and a title example written natively (implementer writes them; Italian keeps today's). With a language: "Write in <name>. Do not translate. Keep words the speaker said in another language (dish names, regional terms) as they said them." With `null`: "Write in the speaker's language. Do not translate." — and no "usually Italian" anywhere.

- [ ] **Step 1: Write the failing tests** in `prompts_test.ts`:

```ts
Deno.test("parseLanguage accepts the four codes only", () => {
  assertEquals(parseLanguage("fr"), "fr");
  assertEquals(parseLanguage(" ES "), "es");
  for (const bad of ["de", "el", "", "french", null, undefined, 3, new Blob()]) {
    assertEquals(parseLanguage(bad), null);
  }
});

Deno.test("systemPrompt names the language and its 'to taste' form", () => {
  const cases = { it: ["Italian", "q.b."], en: ["English", "to taste"], es: ["Spanish", "al gusto"], fr: ["French", "au goût"] } as const;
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
```

- [ ] **Step 2: Run them to see them fail**

Run: `deno test supabase/functions/voice-recipe/`
Expected: FAIL — `prompts.ts` does not exist.

- [ ] **Step 3: Implement `prompts.ts`** with the interfaces above; remove `WHISPER_PROMPT` and `SYSTEM_PROMPT` from `index.ts` and import from `prompts.ts` (calls pass `null` for now so behaviour is unchanged until Task 2). Update the schema description.

- [ ] **Step 4: Run the tests**

Run: `deno test supabase/functions/voice-recipe/ && deno check supabase/functions/voice-recipe/index.ts`
Expected: all PASS, no type errors.

- [ ] **Step 5: Commit** — `git commit -m "voice-recipe: per-language prompts"`

---

### Task 2: Wire the language into the function; switch to Mistral Small

**Files:**
- Modify: `supabase/functions/voice-recipe/index.ts` (`readAudio`, `transcribe`, `structure`, handler, header comment)
- Modify: `supabase/functions/voice-recipe/schema.ts:160-168` (`pickProvider` DeepInfra `chatModel` and its price comment)
- Modify: `supabase/functions/voice-recipe/schema_test.ts:102` (expected DeepInfra `chatModel`)

**Interfaces:**
- Consumes: `parseLanguage`, `whisperPrompt`, `systemPrompt`, `VoiceLanguage` from Task 1.
- Produces: the function accepts an optional multipart field `language` (`it|en|es|fr`) next to `audio`.

- [ ] **Step 1: Verify the model id.** Look up Mistral Small on DeepInfra (`https://deepinfra.com/mistralai/Mistral-Small-3.2-24B-Instruct-2506`, or the model list). Use the id DeepInfra lists for the newest Mistral Small 3.x instruct model; note its price per 1M tokens and whether it lists structured output / JSON schema. If the id differs from the Global Constraints value, use the listed one and say so in the commit message.

- [ ] **Step 2: Update the provider test** in `schema_test.ts` to expect the verified id for `deepinfra`; Groq expectation unchanged. Run `deno test supabase/functions/voice-recipe/` — expected FAIL on that assertion.

- [ ] **Step 3: Implement.**
  - `pickProvider`: DeepInfra `chatModel` = verified id; update the comment (model, price, "handles it/en/es/fr").
  - `readAudio(req)` returns `{ file, name, language: VoiceLanguage | null }`, reading `parseLanguage(form.get("language"))`.
  - `transcribe(file, name, p, language)`: appends `language` to the Whisper form only when non-null; `prompt` = `whisperPrompt(language)`.
  - `structure(transcript, p, language)`: system message from `systemPrompt(language)` (both the strict and the json_object variant).
  - `PROVIDER_TIMEOUT_MS` stays 60 000 (per call; 3:00 of audio transcribes in a few seconds).
  - Header comment mentions the `language` field.

- [ ] **Step 4: Run the tests and type check**

Run: `deno test supabase/functions/voice-recipe/ && deno check supabase/functions/voice-recipe/index.ts`
Expected: all PASS.

- [ ] **Step 5: Live check, only if a DeepInfra key is available locally** (ask Stefano; never commit or print it). With `supabase functions serve voice-recipe --env-file <file>` and a signed-in token, POST a short recording per language with `language` set; check the draft comes back in that language with the right "to taste" form. If no key is available, say so in the hand-off — do not skip silently.

- [ ] **Step 6: Commit** — `git commit -m "voice-recipe: use the chosen language; Mistral Small 3.2 on DeepInfra"`

---

### Task 3: Spanish and French in the word filter

**Files:**
- Create: `supabase/migrations/20261207000005_word_filter_es_fr.sql`
- Modify: `supabase/tests/rls_test.sql` (next to the existing `find_banned_word` checks, ~line 398)

**Interfaces:**
- Consumes: `private.banned_words (word text primary key check (word ~ '^[a-z]+$'))` and `public.find_banned_word(text) returns text` from `20261207000004_notebook.sql`. Words are stored unaccented (the filter strips accents before matching).

- [ ] **Step 1: Write the failing tests** in `rls_test.sql`:

```sql
select t.ok(public.find_banned_word('qué mierda') = 'mierda', 'Spanish: mierda');
select t.ok(public.find_banned_word('Gilipollas!') = 'gilipollas', 'Spanish: gilipollas');
select t.ok(public.find_banned_word('cabrón') = 'cabron', 'Spanish, accent removed: cabrón');
select t.ok(public.find_banned_word('putain de recette') = 'putain', 'French: putain');
select t.ok(public.find_banned_word('enculé') = 'encule', 'French, accent removed: enculé');
-- Cooking words that must never match (any of the four languages).
select t.ok(public.find_banned_word(
  'pollo con cono gelato, concha, bite-sized, coger la sartén, chatte, hostia, bordel, polla, cul de poule, chocolate negro, pain bâtard'
) is null, 'cooking words are not banned');
```

- [ ] **Step 2: Run to see them fail**

Run: `./supabase/tests/run_local_tests.sh`
Expected: FAIL at "Spanish: mierda".

- [ ] **Step 3: Write the migration**: `insert into private.banned_words (word) values … on conflict do nothing;` with two commented groups, all lowercase a–z, unaccented:
  - Spanish: mierda, mierdas, joder, jodido, jodida, jodidos, jodidas, gilipollas, cabron, cabrona, cabrones, cojones, puta, putas, puto, putos, putada, hijoputa, maricon, maricones, pendejo, pendeja, pendejos, chingar, chingada, chingado, verga, follar, zorra, zorras, culero, culeros, mamon, sudaca, sudacas, panchito, panchitos.
  - French: putain, pute, putes, salope, salopes, salaud, salauds, connard, connards, connasse, connasses, encule, encules, enculer, niquer, nique, foutre, merdique, couille, couilles, pede, pedes, tapette, tapettes, bougnoule, bougnoules, youpin, youpins, bicot, bicots.
  - Never add: `con`, `cono`, `concha`, `coger`, `polla`, `hostia`, `chatte`, `bite`, `cul`, `bordel`, `negro`, `batard`, `merde` (already present from Italian). Each collides with a cooking or everyday word in one of the four languages.

- [ ] **Step 4: Run the tests**

Run: `./supabase/tests/run_local_tests.sh`
Expected: completes without `FAIL`.

- [ ] **Step 5: Commit** — `git commit -m "Word filter: Spanish and French"`

---

### Task 4: Spanish and French app text; 3-minute copy

**Files:**
- Create: `app/lib/l10n/app_es.arb`, `app/lib/l10n/app_fr.arb`
- Modify: `app/lib/l10n/app_en.arb`, `app/lib/l10n/app_it.arb` (`voiceLimit`, `voiceErrTooLong`: 2 → 3; add `voiceLanguage`)
- Regenerated: `app/lib/l10n/app_localizations*.dart` (committed, as today)
- Create: `app/test/l10n_test.dart`

**Interfaces:**
- Produces: `AppLocalizations.supportedLocales` = en, es, fr, it; new key `voiceLanguage`:
  - en "Language of the recipe" · it "Lingua della ricetta" · es "Idioma de la receta" · fr "Langue de la recette"
- Exact 3-minute copy: en "Up to 3 minutes. Recording stops by itself at 3:00." / "The recording is too long. Please keep it under 3 minutes."; it "Fino a 3 minuti. La registrazione si ferma da sola a 3:00." / "La registrazione è troppo lunga. Resta sotto i 3 minuti."

- [ ] **Step 1: Write the failing test** `app/test/l10n_test.dart`:

```dart
test('the four languages have exactly the same keys and placeholders', () {
  Map<String, dynamic> read(String code) =>
      jsonDecode(File('lib/l10n/app_$code.arb').readAsStringSync()) as Map<String, dynamic>;
  final en = read('en');
  final keys = en.keys.where((k) => !k.startsWith('@')).toSet();
  for (final code in ['it', 'es', 'fr']) {
    final arb = read(code);
    expect(arb.keys.where((k) => !k.startsWith('@')).toSet(), keys, reason: code);
    for (final k in keys) {
      final placeholders = RegExp(r'\{(\w+)').allMatches(en[k] as String).map((m) => m[1]).toSet();
      for (final p in placeholders) {
        expect(arb[k] as String, contains('{$p'), reason: '$code.$k keeps {$p}');
      }
    }
  }
});

test('supported locales are the four', () {
  expect(AppLocalizations.supportedLocales.map((l) => l.languageCode).toSet(), {'it', 'en', 'es', 'fr'});
});

test('no "2 minutes" left in the voice copy', () {
  for (final code in ['it', 'en', 'es', 'fr']) {
    final l = lookupAppLocalizations(Locale(code));
    expect(l.voiceLimit, contains('3'), reason: code);
    expect(l.voiceErrTooLong, contains('3'), reason: code);
  }
});
```

- [ ] **Step 2: Run to see it fail**

Run: `cd app && flutter test test/l10n_test.dart`
Expected: FAIL — `app_es.arb` missing.

- [ ] **Step 3: Write the ARB files.** Translate every key of `app_en.arb` (plurals and `select`s keep their ICU structure and placeholder names; `@` metadata only in the English template). Spanish: Spain/neutral, tú. French: France, tu. Keep the notebook's warm, plain tone. Add `voiceLanguage` and the 3-minute copy to all four. Then run `cd app && flutter gen-l10n` (must print no "untranslated" warnings).

- [ ] **Step 4: Run the full app test suite**

Run: `cd app && flutter test`
Expected: all PASS (includes `recipe_screens_test.dart`'s per-locale recipe icon names, now over four locales).

- [ ] **Step 5: Commit** — `git commit -m "App in Spanish and French; voice limit copy says 3 minutes"`

---

### Task 5: Language picker and 3:00 in the recording sheet

**Files:**
- Create: `app/lib/ui/language_names.dart`
- Modify: `app/lib/ui/profile_screen.dart:206-215` (use the shared map, delete `_languageName`)
- Modify: `app/lib/ui/voice/voice_recipe_sheet.dart`
- Modify: `app/test/voice_recipe_sheet_test.dart`

**Interfaces:**
- Consumes: `voiceLanguage` string (Task 4); `WordChoice<T>({options: List<(T, String)>, selected, onSelected})` from `app/lib/ui/widgets/paper.dart`.
- Produces:
  - `language_names.dart`: `const languageNames = <String, String>{'it': 'Italiano', 'en': 'English', 'es': 'Español', 'de': 'Deutsch', 'fr': 'Français', 'el': 'Ελληνικά'};` and `String languageName(String code) => languageNames[code] ?? code;`
  - `voice_recipe_sheet.dart`: `const voiceLanguages = ['it', 'en', 'es', 'fr'];` and `String voiceLanguageFor(Locale locale)` — the locale's language code if in `voiceLanguages`, else `'it'`.
  - `maxVoiceRecording = Duration(minutes: 3)`; the upload body becomes `{'duration_ms': …, 'language': _language}`.

- [ ] **Step 1: Write the failing tests** in `voice_recipe_sheet_test.dart` (reuse the existing `MaterialApp` setup, parameterised by locale):

```dart
test('voiceLanguageFor falls back to Italian', () {
  expect(voiceLanguageFor(const Locale('fr')), 'fr');
  expect(voiceLanguageFor(const Locale('en', 'GB')), 'en');
  expect(voiceLanguageFor(const Locale('de')), 'it');
  expect(maxVoiceRecording, const Duration(minutes: 3));
});

testWidgets('the picker starts on the app language and can be changed', (tester) async {
  await tester.pumpWidget(sheetApp(const Locale('fr')));
  await tester.pumpAndSettle();
  expect(find.text('Langue de la recette'), findsOneWidget);
  for (final name in ['Italiano', 'English', 'Español', 'Français']) {
    expect(find.text(name), findsOneWidget);
  }
  expect(selected(tester, 'Français'), isTrue);
  await tester.tap(find.text('Español'));
  await tester.pump();
  expect(selected(tester, 'Español'), isTrue);
  expect(selected(tester, 'Français'), isFalse);
});
```

  `selected(tester, label)` reads the `Semantics.properties.selected` of the ancestor `Semantics` of that text, as `recipe_screens_test.dart` does for `_choice`. Recording, sending and the failed-phase resend can't be driven without a fake recorder/client; check them in Task 6 instead.

- [ ] **Step 2: Run to see them fail**

Run: `cd app && flutter test test/voice_recipe_sheet_test.dart`
Expected: FAIL — `voiceLanguageFor` undefined.

- [ ] **Step 3: Implement.**
  - `String? _language` in the state, set once in `didChangeDependencies` from `voiceLanguageFor(Localizations.localeOf(context))` when null (so it doesn't reset on rebuilds).
  - Ready and failed phases: `SectionHeading`-style label `l.voiceLanguage` + `WordChoice<String>` over `voiceLanguages` with `languageName`, above the intro/record button. Changing it in the failed phase means "Try again" resends the same audio with the new language.
  - Recording and sending phases: the label plus the chosen name as plain text (not changeable).
  - `_send` body adds `'language': _language!`.
  - Update the web comment ("2 minutes at 16 kHz mono is about 4 MB" → "3 minutes … about 6 MB").
  - Profile screen uses `languageName`.

- [ ] **Step 4: Run the app tests**

Run: `cd app && flutter test && flutter analyze`
Expected: all PASS, no analyzer issues.

- [ ] **Step 5: Commit** — `git commit -m "Recording sheet: choose the recipe's language; up to 3 minutes"`

---

### Task 6: End-to-end check

**Files:** none (fixes found here go into the task that owns the code, re-run its tests, commit).

- [ ] **Step 1: All suites**

Run: `deno test supabase/functions/voice-recipe/ && ./supabase/tests/run_local_tests.sh && (cd app && flutter test && flutter analyze)`
Expected: all PASS.

- [ ] **Step 2: Run the app** (use the `run` skill) in Spanish and in French: walk the profile, the notebook, the recipe editor and the recording sheet. Check that nothing overflows with the longer French/Spanish strings, and that the title font (Playwrite IT Moderna) draws ñ, ç, é, è, à, ¿, ¡. If a glyph falls back or is missing, report it — don't change fonts in this plan.

- [ ] **Step 3: Voice, if the function and a key are available** (from Task 2 Step 5): record in French with French selected → French draft; fail one on purpose (e.g. pick English, speak Italian), switch to Italiano on the failure screen, "Try again" → Italian draft without re-recording; let a recording run to 3:00 → it stops by itself and uploads.

- [ ] **Step 4: Hand off** with: which checks ran, which couldn't (and why), the verified model id and price, and a note that the Spanish and French copy should be read by a native speaker.
