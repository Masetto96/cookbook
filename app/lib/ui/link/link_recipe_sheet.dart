import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/recipe_draft.dart';
import '../../l10n/app_localizations.dart';

/// A file chosen on the device (a screenshot or a PDF), sent as is and never
/// stored.
class PickedImage {
  const PickedImage(this.bytes, this.name, this.mimeType);

  final Uint8List bytes;
  final String name;
  final String mimeType;
}

/// What goes to the `link-recipe` function: a link, or pasted text or
/// screenshots (with the link, if any, as the source to credit), or a PDF
/// someone typed (never with a link: a family document has no source).
class LinkRequest {
  const LinkRequest({this.url, this.text, this.images = const [], this.pdf});

  final String? url;
  final String? text;
  final List<PickedImage> images;
  final PickedImage? pdf;
}

/// Sends a request and returns the draft JSON; throws [FunctionException]
/// with `{error: code}` details, like the voice function.
typedef LinkRecipeClient = Future<Map<String, dynamic>> Function(LinkRequest request);

/// Lets the user pick up to 3 screenshots; empty when they cancel.
typedef PickScreenshots = Future<List<PickedImage>> Function();

/// Lets the user pick one PDF; null when they cancel.
typedef PickPdf = Future<PickedImage?> Function();

/// Replaced in tests.
LinkRecipeClient linkRecipeClient = _invokeFunction;
PickScreenshots pickScreenshots = _pickFromGallery;
PickPdf pickPdf = _pickPdfFile;

const maxScreenshots = 3;

/// The server's limit (`MAX_PDF_BYTES` in link-recipe/input.ts).
const maxPdfBytes = 10 * 1024 * 1024;

/// Thrown by [pickPdf] when the chosen PDF is over [maxPdfBytes], so it is
/// never read into memory.
class PdfTooLarge implements Exception {
  const PdfTooLarge();
}

Future<Map<String, dynamic>> _invokeFunction(LinkRequest r) async {
  final functions = Supabase.instance.client.functions;
  final pdf = r.pdf;
  final response = pdf != null
      ? await functions.invoke('link-recipe', files: [
          http.MultipartFile.fromBytes('pdf', pdf.bytes,
              filename: pdf.name, contentType: http.MediaType.parse(pdf.mimeType)),
        ])
      : r.images.isEmpty
      ? await functions.invoke('link-recipe', body: {
          if (r.url != null) 'url': r.url,
          if (r.text != null) 'text': r.text,
        })
      : await functions.invoke(
          'link-recipe',
          body: {if (r.url != null) 'url': r.url!},
          files: [
            for (final img in r.images)
              http.MultipartFile.fromBytes('image', img.bytes,
                  filename: img.name, contentType: http.MediaType.parse(img.mimeType)),
          ],
        );
  final data = response.data;
  if (data is! Map) throw const FunctionException(status: 502, details: {'error': 'provider_error'});
  return Map<String, dynamic>.from(data);
}

String _mimeFor(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  return 'image/jpeg';
}

Future<List<PickedImage>> _pickFromGallery() async {
  // Big enough to read a caption; small enough that 3 stay well under the
  // server's 3 MB for all screenshots together.
  final files = await ImagePicker()
      .pickMultiImage(limit: maxScreenshots, maxWidth: 1440, maxHeight: 3200, imageQuality: 75);
  return [
    for (final f in files.take(maxScreenshots))
      PickedImage(await f.readAsBytes(), f.name, f.mimeType ?? _mimeFor(f.name)),
  ];
}

Future<PickedImage?> _pickPdfFile() async {
  final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf']);
  if (file == null) return null;
  // Native pickers usually report the size; else ask, still without reading.
  final size = file.lengthSync() ?? await file.length();
  if (size != null && size > maxPdfBytes) throw const PdfTooLarge();
  return PickedImage(await file.readAsBytes(), file.name, 'application/pdf');
}

/// How the sheet starts: on a link to read, a box to paste text into,
/// screenshots already chosen, or a PDF already chosen (read at once).
enum LinkMode { link, text, screenshots, pdf }

/// Reads a recipe from a link, pasted text, screenshots or a PDF and returns it as
/// a draft for the editor, or null when the user cancels. Nothing is saved.
/// [images] come with [LinkMode.screenshots], [pdf] with [LinkMode.pdf].
Future<RecipeDraft?> showLinkRecipeSheet(
  BuildContext context, {
  LinkMode mode = LinkMode.link,
  List<PickedImage> images = const [],
  PickedImage? pdf,
}) {
  assert(mode != LinkMode.screenshots || images.isNotEmpty, 'screenshots mode needs images');
  assert(mode != LinkMode.pdf || pdf != null, 'pdf mode needs a pdf');
  return showModalBottomSheet<RecipeDraft>(
    context: context,
    // Above the notebook: the shell paints its spine over its own pages.
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => LinkRecipeSheet(mode: mode, images: images, pdf: pdf),
  );
}

enum _Problem {
  badLink,
  cantRead,
  notARecipe,
  tooLarge,
  pdfTooLong,
  pdfCantRead,
  noText,
  signedOut,
  service,
  notSetUp,
  network,
  unknown,
}

class LinkRecipeSheet extends StatefulWidget {
  const LinkRecipeSheet({super.key, this.mode = LinkMode.link, this.images = const [], this.pdf});

  final LinkMode mode;

  /// The screenshots chosen before the sheet opened ([LinkMode.screenshots]).
  final List<PickedImage> images;

  /// The PDF chosen before the sheet opened ([LinkMode.pdf]).
  final PickedImage? pdf;

  @override
  State<LinkRecipeSheet> createState() => _LinkRecipeSheetState();
}

class _LinkRecipeSheetState extends State<LinkRecipeSheet> {
  final _link = TextEditingController();
  final _text = TextEditingController();

  /// Link mode: the page couldn't give us the recipe, so paste the text
  /// and add screenshots are offered; [_showText] once paste is chosen.
  bool _showOtherWays = false;
  bool _showText = false;
  bool _sending = false;
  _Problem? _problem;

  /// Ignores answers to requests the user has moved on from.
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    if (widget.mode == LinkMode.pdf) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _send(LinkRequest(pdf: widget.pdf));
      });
    }
  }

  @override
  void dispose() {
    _attempt++;
    _link.dispose();
    _text.dispose();
    super.dispose();
  }

  String? get _linkOrNull => _link.text.trim().isEmpty ? null : _link.text.trim();

  Future<void> _send(LinkRequest request) async {
    final attempt = ++_attempt;
    setState(() {
      _sending = true;
      _problem = null;
    });
    try {
      final data = await linkRecipeClient(request);
      if (!mounted || attempt != _attempt) return;
      Navigator.of(context).pop(RecipeDraft.fromJson(data));
    } on FunctionException catch (e) {
      if (!mounted || attempt != _attempt) return;
      final problem = _problemFor(e);
      _fail(request.pdf == null
          ? problem
          : switch (problem) {
              // Over 10 MB is caught before sending: here it's too many pages or words.
              _Problem.tooLarge => _Problem.pdfTooLong,
              _Problem.cantRead => _Problem.pdfCantRead,
              _ => problem,
            });
    } catch (e) {
      debugPrint('link: request failed (${e.runtimeType})');
      if (mounted && attempt == _attempt) _fail(_Problem.unknown);
    }
  }

  void _fail(_Problem problem) {
    setState(() {
      _sending = false;
      _problem = problem;
      // The page couldn't give us the recipe: offer the other ways in.
      if (const {_Problem.cantRead, _Problem.notARecipe}.contains(problem)) _showOtherWays = true;
    });
  }

  static _Problem _problemFor(FunctionException e) {
    final details = e.details;
    final code = details is Map ? details['error'] : null;
    return switch (code) {
      'bad_link' => _Problem.badLink,
      'cant_read' => _Problem.cantRead,
      'not_a_recipe' => _Problem.notARecipe,
      'too_large' => _Problem.tooLarge,
      'no_text' => _Problem.noText,
      'unauthorized' => _Problem.signedOut,
      'missing_key' => _Problem.notSetUp,
      'provider_error' => _Problem.service,
      _ => switch (e.status) {
          0 => _Problem.network,
          401 => _Problem.signedOut,
          404 => _Problem.notSetUp, // function not deployed
          413 => _Problem.tooLarge,
          _ => _Problem.service,
        },
    };
  }

  String _message(AppLocalizations l, _Problem p) => switch (p) {
        _Problem.badLink => l.linkErrBadLink,
        _Problem.cantRead => l.linkErrCantRead,
        _Problem.notARecipe => l.linkErrNotRecipe,
        _Problem.tooLarge => l.linkErrTooLarge,
        _Problem.pdfTooLong => l.linkErrPdfTooLarge,
        _Problem.pdfCantRead => l.linkErrPdfCantRead,
        _Problem.noText => l.linkErrNoText,
        _Problem.signedOut => l.linkErrSignedOut,
        _Problem.service => l.linkErrService,
        _Problem.notSetUp => l.linkErrNotSetUp,
        _Problem.network => l.voiceErrNetwork,
        _Problem.unknown => l.linkErrUnknown,
      };

  void _readLink() {
    final url = _linkOrNull;
    if (url == null) return;
    _send(LinkRequest(url: url));
  }

  void _readText() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _send(LinkRequest(url: _linkOrNull, text: text));
  }

  void _readScreenshots() => _send(LinkRequest(url: _linkOrNull, images: widget.images));

  /// Link mode, after a page couldn't be read: sent with the link as their
  /// source. PDF mode: sent alone, as the PDF had no source either.
  Future<void> _addScreenshots() async {
    final List<PickedImage> images;
    try {
      images = await pickScreenshots();
    } catch (e) {
      debugPrint('link: could not pick screenshots (${e.runtimeType})');
      if (mounted) _fail(_Problem.unknown);
      return;
    }
    if (images.isEmpty || !mounted) return;
    await _send(LinkRequest(url: widget.mode == LinkMode.pdf ? null : _linkOrNull, images: images));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    // Each field keeps a name for screen readers once filled in (the hint goes).
    final linkField = Semantics(
      label: widget.mode == LinkMode.link ? l.linkTitle : l.linkSourceOptional,
      child: TextField(
        controller: _link,
        // Link mode opens on it; elsewhere it's an optional extra.
        autofocus: widget.mode == LinkMode.link,
        keyboardType: TextInputType.url,
        autocorrect: false,
        textInputAction: widget.mode == LinkMode.link ? TextInputAction.go : TextInputAction.done,
        onSubmitted: widget.mode == LinkMode.link ? (_) => _readLink() : null,
        decoration: InputDecoration(hintText: l.linkHint, border: const OutlineInputBorder()),
      ),
    );
    // Pasted text and screenshots may say where they come from, to credit it.
    final optionalSource = <Widget>[
      const SizedBox(height: 12),
      Text(l.linkSourceOptional, style: theme.textTheme.bodyMedium),
      const SizedBox(height: 4),
      linkField,
    ];
    final textBox = Semantics(
      label: l.linkPasteText,
      child: TextField(
        controller: _text,
        autofocus: widget.mode == LinkMode.text,
        minLines: 4,
        maxLines: 10,
        decoration: InputDecoration(hintText: l.linkTextHint, border: const OutlineInputBorder()),
      ),
    );
    Widget action(String label, VoidCallback onPressed) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Align(alignment: Alignment.centerRight, child: FilledButton(onPressed: onPressed, child: Text(label))),
        );
    final addScreenshots = TextButton.icon(
      onPressed: _addScreenshots,
      icon: const Icon(Icons.add_photo_alternate_outlined, size: 20),
      label: Text(l.linkAddScreenshots),
    );

    final form = <Widget>[
      ...switch (widget.mode) {
        LinkMode.link => [
            Text(l.linkIntro, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
            linkField,
            action(l.linkRead, _readLink),
            if (_showOtherWays) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: () => setState(() => _showText = true),
                    icon: const Icon(Icons.notes, size: 20),
                    label: Text(l.linkPasteText),
                  ),
                  addScreenshots,
                ],
              ),
            ],
            if (_showText) ...[
              const SizedBox(height: 8),
              textBox,
              action(l.linkReadText, _readText),
            ],
          ],
        LinkMode.text => [
            textBox,
            ...optionalSource,
            action(l.linkReadText, _readText),
          ],
        LinkMode.screenshots => [
            Text(l.linkScreenshotsChosen(widget.images.length), style: theme.textTheme.bodyLarge),
            ...optionalSource,
            action(l.linkReadScreenshots, _readScreenshots),
          ],
        LinkMode.pdf => [
            if (const {_Problem.pdfCantRead, _Problem.noText}.contains(_problem))
              Align(alignment: Alignment.centerLeft, child: addScreenshots),
            // A passing failure: the same PDF again, without picking it again.
            if (const {_Problem.network, _Problem.service, _Problem.unknown}.contains(_problem))
              action(l.voiceRetry, () => _send(LinkRequest(pdf: widget.pdf))),
          ],
      },
    ];

    final title = switch (widget.mode) {
      LinkMode.link => l.linkTitle,
      LinkMode.text => l.linkPasteText,
      LinkMode.screenshots => l.linkAddScreenshots,
      LinkMode.pdf => l.linkAddPdf,
    };

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: theme.textTheme.titleLarge)),
          const SizedBox(height: 12),
          if (_sending) ...[
            const SizedBox(height: 8),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Text(l.linkWorking, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            ),
          ] else ...[
            if (_problem != null) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error_outline, color: scheme.error),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(_message(l, _problem!), style: theme.textTheme.bodyLarge),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            ...form,
          ],
          const SizedBox(height: 24),
          // A family document keeps its words and has no source to credit.
          if (widget.mode != LinkMode.pdf) ...[
            _Note(icon: Icons.link, text: l.linkCredit),
            const SizedBox(height: 8),
          ],
          _Note(icon: Icons.edit_note, text: l.voiceReview),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                _attempt++; // an answer still on its way is ignored
                Navigator.of(context).pop();
              },
              child: Text(l.cancel),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small icon + sentence, for the credit and review notes.
class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
      ],
    );
  }
}
