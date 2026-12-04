import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../config.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'format.dart';
import 'widgets/dialogs.dart';
import 'widgets/storage_image.dart';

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

/// One editor row: either a section heading ("For the sauce") or an item.
class _Row {
  _Row.heading(String text)
      : isHeading = true,
        text = TextEditingController(text: text),
        quantity = TextEditingController(),
        note = TextEditingController();

  _Row.ingredient([Ingredient? i])
      : isHeading = false,
        text = TextEditingController(text: i?.name ?? ''),
        quantity = TextEditingController(text: quantityToInput(i?.quantity)),
        note = TextEditingController(text: i?.note ?? ''),
        unit = i?.unit;

  _Row.step([RecipeStep? s])
      : isHeading = false,
        text = TextEditingController(text: s?.body ?? ''),
        quantity = TextEditingController(),
        note = TextEditingController();

  final Key key = UniqueKey();
  final bool isHeading;
  final TextEditingController text; // heading text, ingredient name or step body
  final TextEditingController quantity;
  final TextEditingController note;
  String? unit;

  void dispose() {
    text.dispose();
    quantity.dispose();
    note.dispose();
  }
}

class _RecipeEditorScreenState extends State<RecipeEditorScreen> {
  final _repo = Repository.instance;
  final _form = GlobalKey<FormState>();

  final _title = TextEditingController();
  final _description = TextEditingController();
  final _forkNote = TextEditingController();
  final _tags = TextEditingController();
  final _prep = TextEditingController();
  final _cook = TextEditingController();

  String _language = 'it';
  int _servings = 4;
  String? _coverPath;
  bool _publish = false;
  bool _isFork = false;

  final List<_Row> _ingredients = [];
  final List<_Row> _steps = [];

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
      _ingredients.add(_Row.ingredient());
      _steps.add(_Row.step());
      _loading = false;
      return;
    }

    try {
      final r = await _repo.recipe(widget.recipeId!);
      final c = r.card;
      _title.text = c.title;
      _description.text = c.description ?? '';
      _forkNote.text = c.forkNote ?? '';
      _tags.text = c.tags.join(', ');
      _prep.text = c.prepMinutes?.toString() ?? '';
      _cook.text = c.cookMinutes?.toString() ?? '';
      _language = c.language;
      _servings = c.servings;
      _coverPath = c.coverPhotoPath;
      _publish = c.isPublished;
      _isFork = c.parentRecipeId != null;

      String? section;
      for (final i in r.ingredients) {
        if (i.section != null && i.section != section) _ingredients.add(_Row.heading(i.section!));
        section = i.section;
        _ingredients.add(_Row.ingredient(i));
      }
      section = null;
      for (final s in r.steps) {
        if (s.section != null && s.section != section) _steps.add(_Row.heading(s.section!));
        section = s.section;
        _steps.add(_Row.step(s));
      }
      if (_ingredients.isEmpty) _ingredients.add(_Row.ingredient());
      if (_steps.isEmpty) _steps.add(_Row.step());
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) setState(() => _loading = false);
  }

  bool _languageDefaulted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // New recipes default to the UI language.
    if (widget.recipeId == null && !_languageDefaulted) {
      _languageDefaulted = true;
      final code = Localizations.localeOf(context).languageCode;
      if (AppConfig.recipeLanguages.containsKey(code)) _language = code;
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _description, _forkNote, _tags, _prep, _cook]) {
      c.dispose();
    }
    for (final r in [..._ingredients, ..._steps]) {
      r.dispose();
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

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);

    final ingredients = <Ingredient>[];
    String? section;
    for (final r in _ingredients) {
      final text = r.text.text.trim();
      if (r.isHeading) {
        section = text.isEmpty ? null : text;
      } else if (text.isNotEmpty) {
        ingredients.add(Ingredient(
          section: section,
          quantity: parseQuantity(r.quantity.text),
          unit: r.unit,
          name: text,
          note: r.note.text.trim().isEmpty ? null : r.note.text.trim(),
        ));
      }
    }

    final steps = <RecipeStep>[];
    section = null;
    for (final r in _steps) {
      final text = r.text.text.trim();
      if (r.isHeading) {
        section = text.isEmpty ? null : text;
      } else if (text.isNotEmpty) {
        steps.add(RecipeStep(section: section, body: text));
      }
    }

    try {
      final id = await _repo.saveRecipe(
        id: widget.recipeId,
        title: _title.text.trim(),
        description: _description.text.trim().isEmpty ? null : _description.text.trim(),
        language: _language,
        servings: _servings,
        prepMinutes: int.tryParse(_prep.text.trim()),
        cookMinutes: int.tryParse(_cook.text.trim()),
        tags: _tags.text.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList(),
        coverPhotoPath: _coverPath,
        publish: _publish,
        forkNote: _isFork && _forkNote.text.trim().isNotEmpty ? _forkNote.text.trim() : null,
        ingredients: ingredients,
        steps: steps,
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

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.recipeId == null ? l.newRecipe : l.editRecipe),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: (_saving || _uploading || _loading) ? null : _save,
              child: Text(l.save),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _form,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _coverPicker(l),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _title,
                        decoration: InputDecoration(labelText: l.title, border: const OutlineInputBorder()),
                        validator: (v) => (v == null || v.trim().isEmpty) ? l.required : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _description,
                        minLines: 2,
                        maxLines: 6,
                        decoration: InputDecoration(
                          labelText: l.description,
                          hintText: l.descriptionHint,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      if (_isFork) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _forkNote,
                          maxLines: 3,
                          decoration: InputDecoration(
                            labelText: l.whatChanged,
                            hintText: l.whatChangedHint,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: 180,
                            child: DropdownButtonFormField<String>(
                              initialValue: _language,
                              decoration: InputDecoration(
                                  labelText: l.recipeLanguage, border: const OutlineInputBorder()),
                              items: [
                                for (final e in AppConfig.recipeLanguages.entries)
                                  DropdownMenuItem(value: e.key, child: Text(e.value)),
                              ],
                              onChanged: (v) => setState(() => _language = v ?? _language),
                            ),
                          ),
                          _numberField(_prep, l.prepMinutes),
                          _numberField(_cook, l.cookMinutes),
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                              onPressed: _servings > 1 ? () => setState(() => _servings--) : null,
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                            Text(l.servingsCount(_servings)),
                            IconButton(
                              onPressed: _servings < 100 ? () => setState(() => _servings++) : null,
                              icon: const Icon(Icons.add_circle_outline),
                            ),
                          ]),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _tags,
                        decoration: InputDecoration(
                          labelText: l.tags,
                          hintText: l.tagsHint,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(l.ingredients, style: theme.textTheme.titleLarge),
                      _reorderable(_ingredients, _ingredientRow),
                      _addButtons(
                        onItem: () => setState(() => _ingredients.add(_Row.ingredient())),
                        itemLabel: l.addIngredient,
                        onHeading: () => setState(() => _ingredients.add(_Row.heading(''))),
                      ),
                      const SizedBox(height: 24),
                      Text(l.steps, style: theme.textTheme.titleLarge),
                      _reorderable(_steps, _stepRow),
                      _addButtons(
                        onItem: () => setState(() => _steps.add(_Row.step())),
                        itemLabel: l.addStep,
                        onHeading: () => setState(() => _steps.add(_Row.heading(''))),
                      ),
                      const SizedBox(height: 24),
                      SwitchListTile(
                        value: _publish,
                        onChanged: (v) => setState(() => _publish = v),
                        title: Text(l.publish),
                        subtitle: Text(_publish ? l.publishOnHint : l.publishOffHint),
                      ),
                      const SizedBox(height: 48),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _coverPicker(AppLocalizations l) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            StorageImage(_coverPath, placeholderIcon: Icons.add_a_photo_outlined),
            Material(
              color: Colors.transparent,
              child: InkWell(onTap: _uploading ? null : _pickCover),
            ),
            if (_uploading) const Center(child: CircularProgressIndicator()),
            if (_coverPath != null && !_uploading)
              Positioned(
                top: 8,
                right: 8,
                child: IconButton.filledTonal(
                  tooltip: l.removePhoto,
                  onPressed: () => setState(() => _coverPath = null),
                  icon: const Icon(Icons.close),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _numberField(TextEditingController c, String label) {
    return SizedBox(
      width: 130,
      child: TextFormField(
        controller: c,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        validator: (v) =>
            (v == null || v.trim().isEmpty || int.tryParse(v.trim()) != null) ? null : AppLocalizations.of(context).invalidNumber,
      ),
    );
  }

  Widget _reorderable(List<_Row> rows, Widget Function(_Row row, List<_Row> rows) builder) {
    return ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorderItem: (from, to) => setState(() {
        rows.insert(to, rows.removeAt(from));
      }),
      children: [
        for (final (i, row) in rows.indexed)
          Row(
            key: row.key,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ReorderableDragStartListener(
                index: i,
                child: const Padding(
                  padding: EdgeInsets.only(top: 20, right: 4),
                  child: Icon(Icons.drag_indicator),
                ),
              ),
              Expanded(child: builder(row, rows)),
              IconButton(
                padding: const EdgeInsets.only(top: 12),
                onPressed: () {
                  setState(() => rows.remove(row));
                  // Dispose after the frame, once the fields are out of the tree.
                  WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
                },
                icon: const Icon(Icons.close),
              ),
            ],
          ),
      ],
    );
  }

  Widget _headingField(_Row row) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: TextFormField(
        controller: row.text,
        style: Theme.of(context).textTheme.titleSmall,
        decoration: InputDecoration(labelText: l.sectionHeading, hintText: l.sectionHeadingHint),
      ),
    );
  }

  Widget _ingredientRow(_Row row, List<_Row> _) {
    if (row.isHeading) return _headingField(row);
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          SizedBox(
            width: 80,
            child: TextFormField(
              controller: row.quantity,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l.quantity, hintText: l.toTaste, isDense: true),
              validator: (v) {
                try {
                  parseQuantity(v ?? '');
                  return null;
                } on FormatException {
                  return l.invalidNumber;
                }
              },
            ),
          ),
          SizedBox(
            width: 110,
            child: DropdownButtonFormField<String?>(
              initialValue: row.unit,
              isDense: true,
              decoration: InputDecoration(labelText: l.unit, isDense: true),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('—')),
                for (final u in AppConfig.units)
                  DropdownMenuItem<String?>(value: u, child: Text(unitLabel(l, u))),
              ],
              onChanged: (v) => setState(() => row.unit = v),
            ),
          ),
          SizedBox(
            width: 220,
            child: TextFormField(
              controller: row.text,
              decoration: InputDecoration(labelText: l.ingredientName, isDense: true),
            ),
          ),
          SizedBox(
            width: 180,
            child: TextFormField(
              controller: row.note,
              decoration: InputDecoration(labelText: l.ingredientNote, hintText: l.ingredientNoteHint, isDense: true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepRow(_Row row, List<_Row> rows) {
    if (row.isHeading) return _headingField(row);
    final number = rows.where((r) => !r.isHeading).toList().indexOf(row) + 1;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextFormField(
        controller: row.text,
        minLines: 2,
        maxLines: 8,
        decoration: InputDecoration(
          labelText: AppLocalizations.of(context).stepNumber(number),
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _addButtons({required VoidCallback onItem, required String itemLabel, required VoidCallback onHeading}) {
    final l = AppLocalizations.of(context);
    return Wrap(spacing: 8, children: [
      TextButton.icon(onPressed: onItem, icon: const Icon(Icons.add), label: Text(itemLabel)),
      TextButton.icon(onPressed: onHeading, icon: const Icon(Icons.title), label: Text(l.addSection)),
    ]);
  }
}
