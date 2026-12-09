# "New recipe" asks how first: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** "+ New recipe" opens a page listing six ways to add a recipe. Each one goes straight to its action and ends in the editor, filled in.

**Architecture:** `/new` shows a new `NewRecipeScreen`, or the editor when `?from=` is set ("Make it my way"). A nested `/new/write` route shows the editor and takes an optional imported draft as route `extra`, so back returns to the chooser. When a recipe started from the chooser is saved, the editor pops with the new id, and the chooser replaces itself with the recipe page. The link sheet gains a starting mode (link, text, screenshots or PDF), so all import logic stays in one sheet.

**Tech Stack:** Flutter, go_router, `image_picker` / `file_picker` (already used), ARB l10n (EN, IT, FR, ES).

**Spec:** `docs/superpowers/specs/2026-12-09-new-recipe-chooser-design.md`

## Global Constraints

- Branch `feature/new-recipe-chooser`, from `develop`. The editor on `develop` already drops the "New recipe" title for new recipes.
- No change to `supabase/functions/**`, server limits or prompts.
- Every new string in `app_{en,it,fr,es}.arb`, using the informal "you" (tu) as the existing copy does. Run `flutter gen-l10n` after editing ARBs.
- Nothing is saved before Save, and imports still fill the editor through `_fillFromDraft`.
- Pasted text and screenshots send `url` when a link is given. A PDF never sends `url`.
- Edit (`/recipe/:id/edit`) and "Make it my way" (`/new?from=<id>`) never show the chooser.
- Bottom sheets stay as they are: `useRootNavigator: true`, max width 560.
- Run commands from `app/`: `flutter analyze` and `flutter test` must pass at the end of every task.

## Review Focus

- **Double tap on a chooser row** while a picker or sheet is opening: only one opens. Test in Task 3: `a second tap while busy opens nothing`.
- **Saving a recipe started from the chooser:** the recipe page replaces both the chooser and the editor, so back from the recipe goes to the page before "+ New recipe", not to the chooser. Test in Task 3: `saving opens the recipe; back skips the chooser`.
- **A PDF over 10 MB, or a picker that throws:** this now happens on the chooser, before any sheet. It must say so (a snackbar with the same words) and send nothing. Test in Task 3, for both `PdfTooLarge` and too many bytes.
- **Tapping "+ New recipe" while already in `/new/write`** must not stack another chooser. Test in Task 2: `tab press under /new does nothing`.
- **A PDF that can't be read** must offer "Add screenshots" in its sheet, and those screenshots are sent without a `url`. Test in Task 1.

Known limit, not fixed: after a browser reload on `/new/write`, saving returns to the chooser instead of opening the recipe. The chooser that was waiting for the id no longer exists. The recipe is saved.

---

### Task 1: The link sheet opens in a mode

**Files:**
- Modify: `app/lib/ui/link/link_recipe_sheet.dart`, `app/lib/l10n/app_{en,it,fr,es}.arb`
- Test: `app/test/link_recipe_sheet_test.dart`

**Interfaces:**
- Produces:
  - `enum LinkMode { link, text, screenshots, pdf }`
  - `Future<RecipeDraft?> showLinkRecipeSheet(BuildContext context, {LinkMode mode = LinkMode.link, List<PickedImage> images = const [], PickedImage? pdf})`. It asserts that `screenshots` comes with non-empty `images` and `pdf` comes with a `pdf`.
  - `LinkRecipeSheet({super.key, this.mode = LinkMode.link, this.images = const [], this.pdf})`
  - l10n: `linkSourceOptional`, `linkScreenshotsChosen(int count)`, `linkReadScreenshots`

Behaviour per mode:

| Mode | Title | Shows | Sends |
|---|---|---|---|
| link | `linkTitle` | intro, link field, "Read it". After `cant_read` / `not_a_recipe`, a row with "Paste the text" (opens the text box) and "Add screenshots" (picks, then sends at once). **No PDF button.** | `url` / `url + text` / `url + images` (as today) |
| text | `linkPasteText` | text box (autofocus, `linkTextHint`), then `linkSourceOptional` + link field, then "Read the text" | `text`, plus `url` if one is given |
| screenshots | `linkAddScreenshots` | `linkScreenshotsChosen(n)`, then `linkSourceOptional` + link field, then "Read them" | `images`, plus `url` if one is given |
| pdf | `linkAddPdf` | sends as soon as the sheet opens, so you see "Reading the recipe…". After `pdfCantRead` / `noText`, an "Add screenshots" button that picks and sends the images **without** `url` | `pdf` only |

The `linkCredit` note shows in every mode except `pdf`. The `voiceReview` note and Cancel show in every mode. Error messages and `_problemFor` stay as they are.

- [ ] **Step 1: Rewrite the tests.** Make `_open(tester, {LinkMode mode = LinkMode.link, List<PickedImage> images = const [], PickedImage? pdf})` pass those through to `showLinkRecipeSheet`. Keep the existing link-mode tests: reads a link, `cant_read` keeps the link and sends `url + text`, bad link, Read it needs a link, screenshots after `cant_read` sent with `url`. Change or add these:
  - `link mode: no PDF button, and the other ways only after a page can't be read`. Before any error, `find.text('Upload a PDF')`, `'Paste the text'` and `'Add screenshots'` each find nothing. After `cant_read`, the last two each find one.
  - `text mode: the text box is focused; the link is optional and credited`. Enter text only → `sent.single.url` is null. Then open again, enter text and `https://www.instagram.com/p/abc/` → `sent.single.url == 'https://www.instagram.com/p/abc/'`, and `sent.single.text` equals the text.
  - `screenshots mode: says how many, sends them with the optional link`. With the 2 images from `setUp`, expect `find.text('2 screenshots')`. Tap "Read them" → `sent.single.images.length == 2` and `url` is null. Then the same again with a link → `url` is set.
  - `pdf mode: reads at once, without a link, no credit note`. Right after `_open(mode: LinkMode.pdf, pdf: …)`, before any tap, `sent.single.pdf?.name == 'torta.pdf'` and `sent.single.url` is null. Also `find.textContaining('We keep the ingredients')` finds nothing.
  - `pdf mode: no text offers screenshots, sent without a link`. Answers are `_error('no_text')` then `_answer(source: null)`. The message shows. Tap "Add screenshots" → `sent.last.images.length == 2`, `sent.last.url` is null, and the sheet returns a draft.
  - Keep the existing PDF error-message tests (`too_large` → too long, `cant_read` → "Couldn't open this PDF…"), opened in `pdf` mode. **Move** the "over 10 MB" and "no PDF chosen" tests to Task 3, because the picker now runs on the chooser.
- [ ] **Step 2: Run the tests and confirm they fail.** Run `flutter test test/link_recipe_sheet_test.dart`. Expect FAIL: `LinkMode` isn't defined.
- [ ] **Step 3: Add the strings** to all four ARBs (exact copy below), then run `flutter gen-l10n`.

  | key | en | it | fr | es |
  |---|---|---|---|---|
  | `linkSourceOptional` | Where did you find it? (optional) | Dove l'hai trovata? (facoltativo) | Où l'as-tu trouvée ? (facultatif) | ¿Dónde la encontraste? (opcional) |
  | `linkScreenshotsChosen` | `{count, plural, =1{1 screenshot} other{{count} screenshots}}` | `{count, plural, =1{1 screenshot} other{{count} screenshot}}` | `{count, plural, =1{1 capture d'écran} other{{count} captures d'écran}}` | `{count, plural, =1{1 captura de pantalla} other{{count} capturas de pantalla}}` |
  | `linkReadScreenshots` | Read them | Leggili | Les lire | Leerlas |

  In `app_en.arb`, give `@linkScreenshotsChosen` the `count` placeholder with type `int`, like `@forPeople`.
- [ ] **Step 4: Implement the modes** in `link_recipe_sheet.dart`. Add `mode`, `images` and `pdf` to the sheet. Start `pdf` mode in `initState` with a post-frame `_send(LinkRequest(pdf: widget.pdf))`. Remove `_uploadPdf` and its button. In link mode, show the paste and screenshot row only after `_fail` with `cantRead` or `notARecipe`. Rename `_showText` to `_showOtherWays`. In pdf mode, `_addScreenshots` sends `url: null`.
- [ ] **Step 5: Run the tests and confirm they pass.** Run `flutter test test/link_recipe_sheet_test.dart`, then `flutter analyze`. Expect PASS. `recipe_screens_test` "a PDF fills the page…" now fails because it taps the old PDF button. Task 3 replaces it, so mark it `skip: 'replaced in Task 3'` for now.
- [ ] **Step 6: Commit.**
  ```bash
  git add app/lib/ui/link app/lib/l10n app/test/link_recipe_sheet_test.dart app/test/recipe_screens_test.dart
  git commit -m "Link sheet opens on a link, text, screenshots or a PDF"
  ```

### Task 2: The editor takes an imported draft at `/new/write`

**Files:**
- Modify: `app/lib/ui/recipe_editor_screen.dart`, `app/lib/router.dart`, `app/lib/ui/notebook_shell.dart` (`tabFor`, and the New recipe tab handler around line 139)
- Test: `app/test/notebook_test.dart`, `app/test/recipe_screens_test.dart`, `app/test/shell_test.dart`

**Interfaces:**
- Produces:
  - In `recipe_editor_screen.dart`: `class ImportedDraft { const ImportedDraft(this.draft, {this.byVoice = false}); final RecipeDraft draft; final bool byVoice; }`
  - `RecipeEditorScreen({super.key, this.recipeId, this.forkOf, this.imported, this.popWithId = false})`. `popWithId`: on saving a new recipe, `context.pop<String>(id)` instead of `pushReplacement`.
  - Route `GoRoute(path: '/new', …, routes: [GoRoute(path: 'write', pageBuilder: (_, s) => _page(s, RecipeEditorScreen(imported: s.extra as ImportedDraft?, popWithId: true)))])`
  - `NotebookShell.tabFor('/new/write', _) == NotebookTab.newRecipe`

- [ ] **Step 1: Write the failing tests.**
  - `notebook_test`: add `expect(NotebookShell.tabFor('/new/write', 'me'), NotebookTab.newRecipe);`.
  - `recipe_screens_test`, new group `'/new/write'`:
    - `an imported draft fills the page with its message`. `router = await pumpNotebook(tester, location: '/mine')`, then `router.push('/new/write', extra: ImportedDraft(<draft with sourceUrl url>))` and `pumpAndSettle`. The fields contain `'Pasta e ceci'`. `'Filled in from the link. Check everything, then save.'` shows. Save → `repo.saved.single.sourceUrl == url`.
    - `a recording fills the page with the voice message`. Use `ImportedDraft(draft, byVoice: true)`, then expect `'Written down from your recording. Check everything, then save.'`.
    - `saving pops with the new id`. Use `final id = router.push<String>('/new/write')` (no extra) → a blank editor. Fill the title, kind and one ingredient, then Save → `await id` is `'new1'`, the id `FakeRepository.saveRecipe` gives the first new recipe.
  - `shell_test`: `tab press under /new does nothing`. Start at `/new/write`, tap `tab('+ New recipe')`, `pumpAndSettle` → the path is still `/new/write`, and there's one `RecipeEditorScreen`.
- [ ] **Step 2: Run the tests and confirm they fail.** Run `flutter test test/notebook_test.dart test/recipe_screens_test.dart test/shell_test.dart`. Expect FAIL: `ImportedDraft` isn't defined, and there's no route `/new/write`.
- [ ] **Step 3: Implement.**
  - In `_init`, for a new recipe with `widget.imported`: clear loading, then in a post-frame callback call `_fillFromDraft(imported.draft, message)`. The message is `editorVoiceFilled` if `byVoice`, else `editorLinkFilled` if `draft.sourceUrl != null`, else `editorImportFilled`.
  - In `_save`, `if (widget.popWithId) context.pop<String>(id)` comes before the existing branch.
  - In `tabFor`, treat `/new` and `/new/write` alike.
  - The tab handler pushes `/new` only when the path doesn't start with `/new`.
  - Leave the editor's voice and link buttons in place for now. Task 3 removes them.
- [ ] **Step 4: Run the tests and confirm they pass.** Run `flutter analyze` and `flutter test`. Expect PASS.
- [ ] **Step 5: Commit.** Message: `"Editor at /new/write starts from an imported draft"`.

### Task 3: The chooser page

**Files:**
- Create: `app/lib/ui/new_recipe_screen.dart`
- Modify: `app/lib/router.dart` (the `/new` builder), `app/lib/ui/recipe_editor_screen.dart` (remove `_startActions`, `_recordByVoice`, `_importFromLink`, and move `recordVoiceRecipe` out), `app/lib/l10n/app_{en,it,fr,es}.arb`, `README.md` (if it describes "From a link" in the editor)
- Test: create `app/test/new_recipe_screen_test.dart`. Modify `app/test/recipe_screens_test.dart`, `app/test/shell_test.dart` (line ~152) and `app/test/l10n_test.dart` (line ~43).

**Interfaces:**
- Consumes: `showLinkRecipeSheet` and `LinkMode` (Task 1); `pickScreenshots`, `pickPdf`, `PdfTooLarge` and `maxPdfBytes` (existing); `ImportedDraft` and `/new/write` (Task 2).
- Produces:
  - `class NewRecipeScreen extends StatefulWidget { const NewRecipeScreen({super.key}); }`
  - `Future<RecipeDraft?> Function(BuildContext) recordVoiceRecipe = showVoiceRecipeSheet;`, moved here from the editor.
  - The `/new` builder: `from` set → `RecipeEditorScreen(forkOf: from)`, else `NewRecipeScreen()`.

Rows, in order:

| Name (existing key) | Hint (new key) | Icon | Tap |
|---|---|---|---|
| From a link (`editorLinkButton`) | `wayLinkHint` | `Icons.link` | `showLinkRecipeSheet(context)` |
| Add screenshots (`linkAddScreenshots`) | `wayScreenshotsHint` | `Icons.add_photo_alternate_outlined` | `pickScreenshots()`. If it returns nothing, do nothing. Otherwise `showLinkRecipeSheet(mode: screenshots, images:)`. |
| Paste the text (`linkPasteText`) | `wayTextHint` | `Icons.notes` | `showLinkRecipeSheet(mode: text)` |
| Upload a PDF (`linkAddPdf`) | `wayPdfHint` | `Icons.picture_as_pdf_outlined` | `pickPdf()`. If it returns null, do nothing. `PdfTooLarge`, or more than `maxPdfBytes` bytes, shows a snackbar with `linkErrPdfTooBig`. Otherwise `showLinkRecipeSheet(mode: pdf, pdf:)`. |
| Record by voice (`editorVoiceButton`) | `wayVoiceHint` | `Icons.mic_none` | `recordVoiceRecipe(context)`, then `ImportedDraft(d, byVoice: true)` |
| Write it myself (`wayWrite`), one `Gap()` above it | `wayWriteHint` | `Icons.edit_outlined` | push `/new/write` with no extra |

When there's a draft: `final id = await context.push<String>('/new/write', extra: ImportedDraft(draft))`. If `id != null && mounted`, call `context.pushReplacement('/recipe/$id')`. "Write it myself" does the same push without `extra`. Any picker exception shows a snackbar with `linkErrUnknown`. A `_busy` flag ignores taps from the moment a row is tapped until its picker, sheet or push returns.

Layout: `NotebookPages`. `phone` gets `PageTitle(l.newRecipe)`, `PencilNote(l.newRecipeHow)` and the rows. `left` gets the same. `right` gets `Gap(2)`, then the three notes `newRecipeNoteCheck`, `newRecipeNoteWeb` and `newRecipeNotePrivacy` as `PencilNote`s, with a `Gap()` between each. Each row is a `Semantics(button: true, label: name)` with an `InkWell` around it: the icon sits in a 34 px circle with a 1.5 px ink border (dashed for "Write it myself", or a lighter border if dashing is awkward), then the name in bold on one rule and the hint in `n.small` pencil on the next. The hint may wrap; every line stays `OnRules`.

- [ ] **Step 1: Write the failing tests** in `new_recipe_screen_test.dart`, using `pumpNotebook(location: '/new')` at both sizes, wide `(1440, 900)` and phone `(390, 844)`:
  - `$size: the six ways, in order, Write it myself apart`. The six names show, top to bottom in the table's order. The gap above "Write it myself" is larger than the others. `tester.takeException()` is null. On wide only, `'Nothing is saved until you press Save.'` is on the right page (`dx` greater than the first row's `dx + 200`).
  - `From a link → sheet → filled editor`. Tap the row, enter the url, tap "Read it" → `RecipeEditorScreen` shows with `'Source: giallozafferano.it'`, and the path is `/new/write`.
  - `Paste the text → sheet in text mode`. Tap → a `LinkRecipeSheet` with `mode == LinkMode.text`.
  - `Add screenshots: cancelled picker stays here`. `pickScreenshots = () async => []` → no `LinkRecipeSheet`, and the path is still `/new`.
  - `Upload a PDF → reads it → filled editor without a source`. The PDF answer has an empty `source_url`, then `'Filled in. Check everything, then save.'` shows. This replaces the test skipped in Task 1, which you now delete.
  - `Upload a PDF: no PDF chosen sends nothing`. `pickPdf` returns null.
  - `Upload a PDF over 10 MB is refused ($how)`. Same two pickers as before: `PdfTooLarge`, and `maxPdfBytes + 1` bytes → no request, and the snackbar shows `'This PDF file is over 10 MB. Save it again without photos, or with smaller ones.'`.
  - `Record by voice → filled editor with the voice message`.
  - `Write it myself → blank editor; back returns here`. `router.pop()` → `NewRecipeScreen` and path `/new`.
  - `saving opens the recipe; back skips the chooser`. Start at `/mine`, tap "+ New recipe", then "Write it myself". Fill and save → the path is `/recipe/new1`. `router.canPop()` is true, and `router.pop()` → path `/mine`.
  - `a second tap while busy opens nothing`. Make `recordVoiceRecipe` return a `Completer().future`, tap "Record by voice" twice → `recordVoiceRecipe` was called once.
  - `"Make it my way" skips the chooser`. Use `/new?from=r2` → `RecipeEditorScreen`, and no `NewRecipeScreen`.

  Update the old tests:
  - `shell_test` ~152: expect `NewRecipeScreen`.
  - `recipe_screens_test`: tests that start at `/new` and expect the editor go through "Write it myself" first, or start at `/new/write`.
  - Delete the assertions on "Record by voice", "From a link" and the "two ways to start side by side" part of the layout test, and rename that test.
  - Delete `a recipe recorded by voice after an import has no source`: you can no longer import twice in one editor.
  - `importLink` starts at `/new` and taps the row.
  - The editing and fork tests keep their `find.text('From a link'), findsNothing` checks.
  - `l10n_test` ~43: check `[fr.newRecipeNotePrivacy, fr.voicePrivacy]`, `isNot(contains('enregistr'))` and `contains('conserv')`.
- [ ] **Step 2: Run the tests and confirm they fail.** Run `flutter test test/new_recipe_screen_test.dart`. Expect FAIL: `NewRecipeScreen` isn't defined.
- [ ] **Step 3: Add the strings** and delete `editorStartNote` from all four ARBs. Then run `flutter gen-l10n`.

  | key | en | it | fr | es |
  |---|---|---|---|---|
  | `newRecipeHow` | How do you want to add it? | Come vuoi aggiungerla? | Comment veux-tu l'ajouter ? | ¿Cómo quieres añadirla? |
  | `wayLinkHint` | A blog, a recipe site, Instagram | Un blog, un sito di ricette, Instagram | Un blog, un site de recettes, Instagram | Un blog, una web de recetas, Instagram |
  | `wayScreenshotsHint` | Up to 3, e.g. a caption | Fino a 3, per esempio una didascalia | Jusqu'à 3, par exemple une légende | Hasta 3, por ejemplo un pie de foto |
  | `wayTextHint` | Copied from anywhere | Copiato da dove vuoi | Copié de n'importe où | Copiado de donde sea |
  | `wayPdfHint` | One someone typed up | Una ricetta scritta al computer | Une recette tapée à l'ordinateur | Una receta escrita a ordenador |
  | `wayVoiceHint` | Tell it out loud, up to 3 minutes | Raccontala a voce, fino a 3 minuti | Raconte-la à voix haute, jusqu'à 3 minutes | Cuéntala en voz alta, hasta 3 minutos |
  | `wayWrite` | Write it myself | La scrivo io | Je l'écris moi-même | La escribo yo |
  | `wayWriteHint` | Start with a blank page | Parti da una pagina bianca | Commence avec une page blanche | Empieza con una página en blanco |
  | `newRecipeNoteCheck` | Whichever you pick, the recipe lands on the page for you to check. Nothing is saved until you press Save. | Qualunque cosa scegli, la ricetta arriva sulla pagina perché tu la controlli. Non si salva niente finché non premi Salva. | Quel que soit ton choix, la recette arrive sur la page pour que tu la vérifies. Rien n'est enregistré avant que tu appuies sur Enregistrer. | Elijas lo que elijas, la receta aparece en la página para que la revises. No se guarda nada hasta que pulses Guardar. |
  | `newRecipeNoteWeb` | Recipes from the web keep their ingredients, get the method in our own words, and link back to where they came from. | Le ricette dal web tengono gli ingredienti, il procedimento è riscritto con parole nostre e c'è il link all'originale. | Les recettes du web gardent leurs ingrédients, la préparation est réécrite avec nos propres mots, avec un lien vers l'original. | Las recetas de la web conservan sus ingredientes, la preparación se escribe con nuestras propias palabras y se enlaza al original. |
  | `newRecipeNotePrivacy` | Your voice, screenshots and files are never kept: they're read, then thrown away. | La tua voce, gli screenshot e i file non vengono mai salvati: vengono letti e poi eliminati. | Ta voix, tes captures et tes fichiers ne sont jamais conservés : ils sont lus, puis effacés. | Tu voz, tus capturas y tus archivos nunca se guardan: se leen y luego se borran. |
- [ ] **Step 4: Implement** `NewRecipeScreen` and the `/new` builder. Remove the editor's start actions: the new-recipe right page always starts with `Gap(3)`, and the phone column has no start block. Move `recordVoiceRecipe`, and update test imports to `package:cookbook/ui/new_recipe_screen.dart`. If the README describes adding a recipe, it now says "+ New recipe asks how: link, screenshots, text, PDF, voice, or writing it yourself."
- [ ] **Step 5: Run the tests and confirm they pass.** Run `flutter analyze` and `flutter test`. Expect PASS with no skipped tests left.
- [ ] **Step 6: Check it by eye.** Run the app on Chrome and in the phone preview, both day and night. Check that the rows stand on the rules and that the hints don't cut off in French.
- [ ] **Step 7: Commit.** Message: `"New recipe asks how first: link, screenshots, text, PDF, voice or by hand"`.
