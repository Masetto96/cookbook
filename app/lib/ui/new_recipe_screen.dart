import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/import_store.dart';
import '../data/recipe_draft.dart';
import '../l10n/app_localizations.dart';
import 'link/link_recipe_sheet.dart';
import 'recipe_list.dart';
import 'theme.dart';
import 'voice/voice_recipe_sheet.dart';
import 'widgets/paper.dart';

/// Records a recipe by voice and returns it as a draft. Replaced in tests.
Future<RecipeDraft?> Function(BuildContext context) recordVoiceRecipe = showVoiceRecipeSheet;

/// "+ New recipe": asks how to add it. It's a notebook, so writing by hand
/// comes first, set apart, then by voice and the ways in from elsewhere
/// (a link, screenshots, text, a PDF). Each goes straight to what it does
/// and ends in the editor, filled in and not saved; "Write it myself" opens
/// the editor blank.
class NewRecipeScreen extends StatefulWidget {
  const NewRecipeScreen({super.key});

  @override
  State<NewRecipeScreen> createState() => _NewRecipeScreenState();
}

class _NewRecipeScreenState extends State<NewRecipeScreen> {
  /// A way is under way (a picker, a sheet, the editor): other taps wait.
  bool _busy = false;

  Future<void> _run(Future<void> Function() way) async {
    if (_busy) return;
    _busy = true;
    try {
      await way();
    } finally {
      _busy = false;
    }
  }

  /// Opens the editor, filled with [imported] if any. Once saved, the new
  /// recipe takes this page's place, so back goes where it was before.
  /// An import is also kept in the browser tab, named in the address, so a
  /// reload on the web can fill the editor again.
  Future<void> _write([ImportedDraft? imported]) async {
    var location = '/new/write';
    if (imported != null) {
      final importId = newImportId();
      keepImport(importId, imported);
      location = '$location?import=$importId';
    }
    final id = await context.push<String>(location, extra: imported);
    if (id != null && mounted) context.pushReplacement('/recipe/$id');
  }

  Future<void> _fromSheet(Future<RecipeDraft?> sheet) async {
    final draft = await sheet;
    if (draft != null && mounted) await _write(ImportedDraft(draft));
  }

  void _say(String Function(AppLocalizations l) message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message(AppLocalizations.of(context)))));
  }

  Future<void> _link() => _fromSheet(showLinkRecipeSheet(context));

  Future<void> _text() => _fromSheet(showLinkRecipeSheet(context, mode: LinkMode.text));

  Future<void> _screenshots() async {
    final List<PickedImage> images;
    try {
      images = await pickScreenshots();
    } catch (e) {
      debugPrint('new recipe: could not pick screenshots (${e.runtimeType})');
      return _say((l) => l.linkErrUnknown);
    }
    if (images.isEmpty || !mounted) return;
    await _fromSheet(showLinkRecipeSheet(context, mode: LinkMode.screenshots, images: images));
  }

  Future<void> _pdf() async {
    final PickedImage? pdf;
    try {
      pdf = await pickPdf();
    } on PdfTooLarge {
      return _say((l) => l.linkErrPdfTooBig);
    } catch (e) {
      debugPrint('new recipe: could not pick a PDF (${e.runtimeType})');
      return _say((l) => l.linkErrUnknown);
    }
    if (pdf == null || !mounted) return;
    if (pdf.bytes.length > maxPdfBytes) return _say((l) => l.linkErrPdfTooBig);
    await _fromSheet(showLinkRecipeSheet(context, mode: LinkMode.pdf, pdf: pdf));
  }

  Future<void> _voice() async {
    final draft = await recordVoiceRecipe(context);
    if (draft != null && mounted) await _write(ImportedDraft(draft, byVoice: true));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);

    final ways = <Widget>[
      PageTitle(l.newRecipe),
      PencilNote(l.newRecipeHow),
      const Gap(),
      _Way(icon: Icons.edit_outlined, name: l.wayWrite, hint: l.wayWriteHint, onTap: () => _run(_write)),
      const Gap(),
      _Way(icon: Icons.mic_none, name: l.editorVoiceButton, hint: l.wayVoiceHint, onTap: () => _run(_voice)),
      _Way(icon: Icons.link, name: l.editorLinkButton, hint: l.wayLinkHint, onTap: () => _run(_link)),
      _Way(
        icon: Icons.add_photo_alternate_outlined,
        name: l.linkAddScreenshots,
        hint: l.wayScreenshotsHint,
        onTap: () => _run(_screenshots),
      ),
      _Way(icon: Icons.notes, name: l.linkPasteText, hint: l.wayTextHint, onTap: () => _run(_text)),
      _Way(icon: Icons.picture_as_pdf_outlined, name: l.linkAddPdf, hint: l.wayPdfHint, onTap: () => _run(_pdf)),
    ];

    return NotebookPages(
      left: PageScroll(children: ways),
      right: PageScroll(children: [
        const Gap(2),
        PencilNote(l.newRecipeNoteCheck),
        const Gap(),
        PencilNote(l.newRecipeNoteWeb),
        const Gap(),
        PencilNote(l.newRecipeNotePrivacy),
      ]),
      phone: PageScroll(children: ways),
    );
  }
}

/// One way to add a recipe: an icon in a circle, its name on one rule and
/// a pencil hint under it.
class _Way extends StatelessWidget {
  const _Way({required this.icon, required this.name, required this.hint, required this.onTap});

  final IconData icon;
  final String name;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    return Semantics(
      button: true,
      label: name,
      hint: hint,
      // The InkWell's own tap is excluded with its semantics: give it back.
      onTap: onTap,
      excludeSemantics: true,
      // PaperTap: an ink outline when reached with the keyboard.
      child: PaperTap(
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              margin: const EdgeInsets.only(top: 3, right: 12),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: n.paper,
                border: Border.all(color: n.ink, width: 1.5),
              ),
              child: Icon(icon, size: 18, color: n.ink),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Lines(name, style: n.bodyStrong),
                  Lines(hint, style: n.small),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
