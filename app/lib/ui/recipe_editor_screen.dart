import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/dialogs.dart';
import 'widgets/paper.dart';
import 'widgets/storage_image.dart';

/// Must match the CHECK constraint on recipe_ingredients.line.
const _maxIngredientLine = 200;

/// One ingredient per line; blank lines are ignored.
List<String> splitIngredientLines(String text) =>
    text.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();

/// Steps are paragraphs separated by one or more blank lines.
List<String> splitSteps(String text) => text
    .replaceAll('\r\n', '\n')
    .split(RegExp(r'\n[ \t]*\n'))
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty)
    .toList();

/// Create a recipe (recipeId == null) or edit one of mine (including a fresh fork).
class RecipeEditorScreen extends StatefulWidget {
  const RecipeEditorScreen({super.key, this.recipeId, this.openAfterSave = false});

  final String? recipeId;

  /// After saving, replace this screen with the recipe page instead of popping
  /// (used right after forking, when there is no recipe page underneath).
  final bool openAfterSave;

  @override
  State<RecipeEditorScreen> createState() => _RecipeEditorScreenState();
}

class _RecipeEditorScreenState extends State<RecipeEditorScreen> {
  final _repo = Repository.instance;
  final _form = GlobalKey<FormState>();

  final _title = TextEditingController();
  final _ingredients = TextEditingController();
  final _method = TextEditingController();
  final _description = TextEditingController();
  final _forkNote = TextEditingController();

  String? _kind; // nothing preselected for a new recipe
  int _servings = 4;
  String? _coverPath;
  bool _wasPublished = false;
  bool _isFork = false;

  bool _loading = true;
  bool _saving = false;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (widget.recipeId == null) {
      _loading = false;
      return;
    }

    try {
      final r = await _repo.recipe(widget.recipeId!);
      final c = r.card;
      _title.text = c.title;
      _description.text = c.description ?? '';
      _forkNote.text = c.forkNote ?? '';
      _kind = c.kind;
      _servings = c.servings;
      _coverPath = c.coverPhotoPath;
      _wasPublished = c.isPublished;
      _isFork = c.parentRecipeId != null;
      _ingredients.text = r.ingredients.map((i) => i.line).join('\n');
      _method.text = r.steps.map((s) => s.body).join('\n\n');
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [_title, _ingredients, _method, _description, _forkNote]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickCover() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 82,
    );
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final path = await _repo.uploadPhoto(
        await file.readAsBytes(),
        folder: 'recipes',
        extension: file.name.split('.').last,
      );
      setState(() => _coverPath = path);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save({required bool publish}) async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);

    String? optional(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

    try {
      final id = await _repo.saveRecipe(
        id: widget.recipeId,
        title: _title.text.trim(),
        description: optional(_description),
        kind: _kind!,
        servings: _servings,
        coverPhotoPath: _coverPath,
        publish: publish,
        forkNote: _isFork ? optional(_forkNote) : null,
        ingredients: splitIngredientLines(_ingredients.text).map(Ingredient.new).toList(),
        steps: splitSteps(_method.text).map(RecipeStep.new).toList(),
      );
      if (!mounted) return;
      if (widget.openAfterSave) {
        context.pushReplacement('/recipe/$id');
      } else {
        context.pop(id);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _validateIngredients(String? v) {
    final l = AppLocalizations.of(context);
    final lines = splitIngredientLines(v ?? '');
    if (lines.isEmpty) return l.ingredientsRequired;
    if (lines.any((line) => line.length > _maxIngredientLine)) {
      return l.ingredientLineTooLong(_maxIngredientLine);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final busy = _saving || _uploading || _loading;

    return Scaffold(
      appBar: AppBar(
        // Line the title up with the page column (after the back button).
        titleSpacing: math.max(16, pageInsets(context).left - kToolbarHeight),
        title: Text(widget.recipeId == null ? l.newRecipe : l.editRecipe),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _form,
              child: ListView(
                padding: pageInsets(context, top: 16, bottom: 56),
                children: [
                  _coverPicker(l),
                  const SizedBox(height: 20),
                  // Writing on the card: the title goes above the red line,
                  // ingredients and method on the blue rules.
                  IndexCard(
                    headingGap: 0,
                    heading: _titleField(l),
                    children: [
                      _kindPicker(l),
                      _servingsRow(l),
                      const SizedBox(height: 20),
                      SectionHeading(l.ingredients),
                      const SizedBox(height: 6),
                      _ruledField(
                        controller: _ingredients,
                        minLines: 5,
                        hint: l.ingredientsHint,
                        helper: l.ingredientsHelper,
                        validator: _validateIngredients,
                      ),
                      const SizedBox(height: 28),
                      SectionHeading(l.steps),
                      const SizedBox(height: 6),
                      _ruledField(
                        controller: _method,
                        minLines: 6,
                        hint: l.methodHint,
                        helper: l.methodHelper,
                      ),
                      const SizedBox(height: 28),
                      TextFormField(
                        controller: _description,
                        minLines: 2,
                        maxLines: 6,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          labelText: l.aboutRecipe,
                          hintText: l.descriptionHint,
                        ),
                      ),
                      if (_isFork) ...[
                        const SizedBox(height: 20),
                        TextFormField(
                          controller: _forkNote,
                          maxLines: 3,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            labelText: l.whatChanged,
                            hintText: l.whatChangedHint,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 28),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: busy ? null : () => _save(publish: false),
                        child: Text(l.saveDraft),
                      ),
                      FilledButton(
                        onPressed: busy ? null : () => _save(publish: true),
                        child: Text(_wasPublished ? l.save : l.publish),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(l.draftHint, textAlign: TextAlign.end, style: text.bodySmall),
                ],
              ),
            ),
    );
  }

  /// The title, in handwriting, written straight onto the card's red line.
  Widget _titleField(AppLocalizations l) {
    final style = PaperType.recipeTitle(compact: IndexCard.isCompact(context));
    const none = UnderlineInputBorder(borderSide: BorderSide.none);
    return TextFormField(
      controller: _title,
      textCapitalization: TextCapitalization.sentences,
      style: style,
      decoration: InputDecoration(
        labelText: l.title,
        contentPadding: const EdgeInsets.only(top: 6, bottom: 4),
        border: none,
        enabledBorder: none,
        errorBorder: none,
        focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Paper.ink, width: 2)),
        focusedErrorBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Paper.error, width: 2)),
      ),
      validator: (v) => (v == null || v.trim().isEmpty) ? l.required : null,
    );
  }

  /// A multi-line field written on the card's blue rules.
  Widget _ruledField({
    required TextEditingController controller,
    required int minLines,
    required String hint,
    required String helper,
    FormFieldValidator<String>? validator,
  }) {
    final style = PaperType.ruled;
    // A Builder, so the rules can find the card they are written on.
    return Builder(
      builder: (context) => TextFormField(
        controller: controller,
        minLines: minLines,
        maxLines: null,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        style: style,
        strutStyle: Ruling.strut(style),
        decoration: RuledInputBorder.decoration(
          style: style,
          bleed: IndexCard.insetOf(context),
          hintText: hint,
          helperText: helper,
        ),
        validator: validator,
      ),
    );
  }

  Widget _servingsRow(AppLocalizations l) {
    return Row(children: [
      Text(l.forPeople(_servings), style: Theme.of(context).textTheme.bodyLarge),
      const SizedBox(width: 4),
      IconButton(
        tooltip: l.fewerPeople,
        onPressed: _servings > 1 ? () => setState(() => _servings--) : null,
        icon: const Icon(Icons.remove, size: 20),
      ),
      IconButton(
        tooltip: l.morePeople,
        onPressed: _servings < 100 ? () => setState(() => _servings++) : null,
        icon: const Icon(Icons.add, size: 20),
      ),
    ]);
  }

  /// Savoury or sweet: required, with nothing selected for a new recipe.
  Widget _kindPicker(AppLocalizations l) {
    final body = Theme.of(context).textTheme.bodyLarge;
    return FormField<String>(
      initialValue: _kind,
      validator: (v) => v == null ? l.kindRequired : null,
      builder: (field) {
        void choose(String? v) {
          if (v == null) return; // keep a choice once made
          setState(() => _kind = v);
          field.didChange(v);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RadioGroup<String>(
              groupValue: field.value,
              onChanged: choose,
              child: Transform.translate(
                // Line the radio circles up with the card's text edge.
                offset: const Offset(-14, 0),
                child: Wrap(
                  spacing: 16,
                  children: [
                    for (final (value, label) in [
                      (RecipeKind.savoury, l.kindSavoury),
                      (RecipeKind.sweet, l.kindSweet),
                    ])
                      MergeSemantics(
                        child: InkWell(
                          canRequestFocus: false, // the radio itself takes focus
                          borderRadius: const BorderRadius.all(Radius.circular(4)),
                          onTap: () => choose(value),
                          child: Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Radio<String>(value: value),
                              Text(label, style: body),
                            ]),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (field.hasError)
              Text(
                field.errorText!,
                style: Theme.of(context).textTheme.bodySmall!.copyWith(color: Paper.error),
              ),
          ],
        );
      },
    );
  }

  Widget _coverPicker(AppLocalizations l) {
    // An empty spot for a photo, or the photo itself.
    final empty = _coverPath == null && !_uploading;
    return SizedBox(
      height: empty ? 120 : null,
      child: AspectRatio(
        aspectRatio: empty ? 3 : 4 / 3,
        child: ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(2)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (empty)
                const DashedOutline(
                  child: Center(child: Icon(Icons.add_a_photo_outlined, size: 28, color: Paper.pencil)),
                )
              else
                StorageImage(_coverPath, placeholderIcon: Icons.add_a_photo_outlined),
              Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: _uploading ? null : _pickCover),
              ),
              if (_uploading) const Center(child: CircularProgressIndicator()),
              if (_coverPath != null && !_uploading)
                Positioned(
                  top: 8,
                  right: 8,
                  child: IconButton(
                    tooltip: l.removePhoto,
                    style: IconButton.styleFrom(
                      backgroundColor: Paper.card,
                      foregroundColor: Paper.graphite,
                    ),
                    onPressed: () => setState(() => _coverPath = null),
                    icon: const Icon(Icons.close),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
