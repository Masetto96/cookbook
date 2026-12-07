# Four languages, language-aware voice recipes

Short design (small change). Branch: `voice-languages`.

## Intent

Family and friends who speak Spanish and French use the cookbook alongside
Italian and English speakers. The app should be usable in all four
languages, and recording a recipe by voice should work properly in each:
you speak French, you get a French recipe. No translation.

## Goals

- App UI in Italian, English, Spanish and French.
- Voice recipes in all four languages: transcription, model instructions
  and examples are language-aware; a stronger model than Mistral Nemo.
- Recordings up to 3:00 (was 2:00).
- The recording sheet has its own language choice, independent of the app
  language; it starts on the app's language every time.

## Non-goals

- Translating recipes (reading a French friend's recipe in Italian). A
  separate project later; this work only makes the voice function ready for
  more languages.
- Storing a recipe's language (the column was dropped on purpose).
- German and Greek, although the database already accepts them.

## Anti-goals

- The model translating what was said, or writing in a language other than
  the one chosen.
- A language that works in the UI but whose vulgar words slip through the
  word filter.

## Approaches (model)

1. **Mistral Small 3.2 on DeepInfra (chosen by Stefano).** Much stronger
   than Nemo, very good in French, Spanish and Italian, fast, no thinking
   delay. Groq does not host it, so the Groq fallback keeps
   `openai/gpt-oss-120b`: the two providers run different models.
2. gpt-oss-120b on both providers: one model everywhere, but it thinks before
   answering (a few seconds slower).
3. Qwen3 235B: strongest writer, slower and about 10x the price (still under
   a cent per recording).

Cost is negligible in every case (fractions of a cent per recording); the
choice is about writing quality per language and reliable JSON.

## Design

**App UI**
- Add `app_es.arb` and `app_fr.arb` with every string; regenerate
  localizations. The profile picker lists them automatically (names already
  in `_languageName`). The database already allows `es` and `fr`.
- Strings that say "2 minutes" / "2:00" become 3 in all four languages.

**Recording sheet** (`app/lib/ui/voice/voice_recipe_sheet.dart`)
- `maxVoiceRecording = Duration(minutes: 3)`.
- Above the record button, in the ready phase: "Language of the recipe" with
  the four language names in their own language (Italiano · English ·
  Español · Français), same word-choice style as the profile page. Starts on
  the app's language (falls back to Italian if the app language is not
  one of the four). Not remembered between recordings. While recording or
  sending, the chosen language is shown but cannot change.
- The upload sends a `language` form field (`it|en|es|fr`) next to the audio.

```
Record a recipe
Tell the recipe as you would tell a friend…

Language of the recipe
[Italiano]  English  Español  Français

              ( 🎤 )
         Start recording
  Up to 3 minutes. Recording stops by itself at 3:00.
```

**Voice function** (`supabase/functions/voice-recipe/`)
- Reads `language`; accepts only `it|en|es|fr`. Missing or unknown → old
  behaviour (Whisper detects the language, model writes in the speaker's
  language), so older app versions keep working.
- Whisper gets `language=<code>` and a vocabulary hint in that language.
- The system prompt is built per language (a pure helper in `schema.ts`,
  unit-tested): "Write in <Language>", ingredient examples and the
  "to taste" form for that language (q.b. / to taste / al gusto / à
  volonté), and utensil synonyms in that language. The schema descriptions
  lose their Italian-only examples.
- DeepInfra chat model → Mistral Small 3.2 (expected id
  `mistralai/Mistral-Small-3.2-24B-Instruct-2506`; verify on DeepInfra, and
  that it accepts `json_schema`; the existing `json_object` fallback stays).
  Groq unchanged.
- Upload limit stays 10 MB: 3:00 of web WAV at 16 kHz mono is about 5.8 MB.
  Provider timeout reviewed for longer audio.

**Word filter**
- New migration adding Spanish and French vulgar and slur words to
  `private.banned_words`, same rules as the existing lists (lowercase a–z,
  accents are stripped by the filter).

## Calls I made (check these)

- If someone picks French but speaks Italian, we don't try to detect it: the
  forced language may produce a poor transcript, and the user sees the result
  in the editor before saving. The picker is visible enough to avoid this.
- The language choice resets to the app language each time (as asked) rather
  than remembering the last one.
- Spanish and French UI text is written by me; worth a read by a native
  speaker among the family and friends.

## Left to the builder

- Exact wording of the new strings and the per-language prompt examples.
- Checking that the title font (Playwrite IT Moderna) renders ñ, ç, é, à and
  the like; if not, flag it.
- Tests: prompt builder and `language` parsing (Deno); sheet shows the picker,
  defaults to the app language, sends the field (widget test); es/fr load.
- A real recording in each language against DeepInfra, if the key is
  available locally.
