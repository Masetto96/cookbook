# Import a recipe from a PDF Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** "Upload a PDF" on the From-a-link sheet fills the editor with the recipe in the PDF, keeping the writer's words.

**Architecture:** `link-recipe` accepts a multipart `pdf` upload, extracts its text with `npm:unpdf`, and sends it to the chat model with a family-document prompt. The app picks the file with `file_picker` and sends it through the existing `LinkRequest` client.

**Tech Stack:** Deno edge function (Supabase), Flutter, `npm:unpdf@1`, `file_picker`.

**Spec:** `docs/superpowers/specs/2026-12-08-import-from-pdf-design.md`

## Global Constraints

- PDF at most 10 MB; extracted text at most 20 000 chars (`MAX_TEXT_CHARS`); fewer than 20 non-space chars → `no_text` (422).
- PDF imports never return a source: `source_url: ""`; a `url` form field is ignored.
- Nothing from the PDF is logged or stored; log error codes only.
- New strings in EN, IT, ES, FR.
- `voice-recipe` and the existing link/text/screenshot paths behave exactly as before.

## Review Focus

- A Word PDF with the recipe split over 2 pages: all pages' text must reach the model (test: two-page fixture).
- A PDF picked on web where the browser reports an empty or `application/octet-stream` type: accepted when the name ends `.pdf` and the bytes start `%PDF-`.
- A password-protected PDF: `cant_read`, not a 500.
- A scanned PDF (no text layer): `no_text` message suggesting screenshots, with the other ways in shown.
- User cancels the file picker: nothing sent, no error.

---

### Task 1: Server — read a PDF upload

**Files:**
- Create: `supabase/functions/link-recipe/pdf.ts`, `supabase/functions/link-recipe/pdf_test.ts`, `supabase/functions/link-recipe/fixtures/make_pdfs.ts`, fixtures `recipe.pdf`, `two_pages.pdf`, `no_text.pdf`
- Modify: `input.ts` (+ `input_test.ts`), `prompt.ts`, `index.ts`

**Interfaces:**
- Produces: `MAX_PDF_BYTES = 10 * 1024 * 1024`; `Input.kind` gains `"pdf"` with `pdf: Uint8Array | null`; `pdfText(bytes: Uint8Array): Promise<string>` (throws `Fail` `cant_read` / `no_text` / `too_large`); `FAMILY_PROMPT: string`; error code `no_text`.

- [ ] Write `pdf_test.ts`: `recipe.pdf` → text contains "Torta di mele"; `two_pages.pdf` → contains text from both pages; `no_text.pdf` → `no_text`; `"not a pdf"` bytes → `cant_read`; text over 20 000 chars → `too_large`.
- [ ] Add to `input_test.ts`: a multipart `pdf` file (`application/pdf`) → `kind "pdf"`, `url` null even if sent; a `.pdf` named file with type `application/octet-stream` and `%PDF-` bytes accepted; non-`%PDF-` bytes → `cant_read`; over `MAX_PDF_BYTES` → `too_large`; a form with both `pdf` and `image` → `cant_read`.
- [ ] Run `deno test -A supabase/functions/` → new tests FAIL.
- [ ] Implement `pdfText` (unpdf `getDocumentProxy` + `extractText({ mergePages: true })`, collapse runs of spaces, keep line breaks), `readInput` PDF branch (checked before images; content-length precheck against `MAX_PDF_BYTES + 64 KiB`), `FAMILY_PROMPT`, and `index.ts` (`pdf` → `pdfText` → `structureDraft(p, p.chatModel, FAMILY_PROMPT, …)`, source `null`, description kept only for `pdf`).
- [ ] Run `deno test -A supabase/functions/` and `deno check supabase/functions/link-recipe/index.ts` → PASS.
- [ ] Commit.

### Task 2: App — "Upload a PDF"

**Files:**
- Modify: `app/pubspec.yaml` (`file_picker`), `app/lib/ui/link/link_recipe_sheet.dart`, `app/lib/ui/recipe_editor_screen.dart`, `app/lib/l10n/app_{en,it,es,fr}.arb`, `app/test/link_recipe_sheet_test.dart`, `README.md`

**Interfaces:**
- Consumes: Task 1's multipart field `pdf`, error `no_text`.
- Produces: `LinkRequest.pdf` of type `PickedImage?` (the existing bytes/name/mime holder); `typedef PickPdf = Future<PickedImage?> Function(); PickPdf pickPdf`; l10n `linkAddPdf`, `linkErrNoText`, `editorImportFilled`.

- [ ] Tests: "Upload a PDF" shown; tapping it sends a `LinkRequest` with `pdf` set and `url` null even when the link field is filled, and pops the draft; `no_text` → "This PDF has no text in it…" and the paste-text box opens; cancelled picker (`null`) sends nothing.
- [ ] Run `flutter test test/link_recipe_sheet_test.dart` → FAIL.
- [ ] Implement: button with `Icons.picture_as_pdf_outlined`; `_invokeFunction` sends `files: [MultipartFile 'pdf']`; `_problemFor` maps `no_text`; `_fail` opens the other ways in for it; editor snackbar uses `editorLinkFilled` only when `draft.sourceUrl != null`, else `editorImportFilled`; strings in 4 languages; `flutter gen-l10n`.
- [ ] Run `flutter analyze` and `flutter test` → PASS.
- [ ] README: mention PDFs in the import line.
- [ ] Commit.
