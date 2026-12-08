import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'recipe_list.dart';
import 'session.dart';
import 'theme.dart';
import 'voice/voice_recipe_sheet.dart';
import 'widgets/dialogs.dart';
import 'widgets/paper.dart';
import 'widgets/recipe_icon.dart';
import 'widgets/utensil_icon.dart';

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

/// Create a recipe (recipeId == null) or edit one of mine (including a fresh
/// fork). Laid out like the recipe page it becomes, and written straight on
/// the page's lines: drawing, title and ingredients on the left page; the
/// method, a few words and saving on the right.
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

  final _kindField = GlobalKey<FormFieldState<String>>();
  final _utensils = <String>{};

  String? _kind; // nothing preselected for a new recipe
  String? _icon; // null = the kind's default drawing
  int _servings = 4;
  bool _wasPublished = false;
  bool _isFork = false;

  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (widget.recipeId == null) {
      setState(() => _loading = false);
      return;
    }

    try {
      final r = await _repo.recipe(widget.recipeId!);
      final c = r.card;
      _title.text = c.title;
      _description.text = c.description ?? '';
      _forkNote.text = c.forkNote ?? '';
      _kind = c.kind;
      _icon = c.icon;
      _servings = c.servings;
      _wasPublished = c.isPublished;
      _isFork = c.parentRecipeId != null;
      _utensils.addAll(c.utensils);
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

  /// Records the recipe by voice, then fills the page with what was heard.
  /// Nothing is saved: the person checks it and saves as usual.
  Future<void> _recordByVoice() async {
    final l = AppLocalizations.of(context);
    final draft = await showVoiceRecipeSheet(context);
    if (draft == null || !mounted) return;
    setState(() {
      if (draft.title.isNotEmpty) _title.text = draft.title;
      if (draft.description.isNotEmpty) _description.text = draft.description;
      if (draft.ingredients.isNotEmpty) _ingredients.text = draft.ingredients.join('\n');
      if (draft.steps.isNotEmpty) _method.text = draft.steps.join('\n\n');
      _kind = draft.kind;
      _servings = draft.servings;
      _utensils
        ..clear()
        ..addAll(draft.utensils.where(Utensil.all.contains));
    });
    _kindField.currentState?.didChange(draft.kind);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.editorVoiceFilled)));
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
        icon: _icon,
        publish: publish,
        forkNote: _isFork ? optional(_forkNote) : null,
        ingredients: splitIngredientLines(_ingredients.text).map(Ingredient.new).toList(),
        steps: splitSteps(_method.text).map(RecipeStep.new).toList(),
        utensils: [
          for (final u in Utensil.all)
            if (_utensils.contains(u)) u
        ],
      );
      notifyRecipesChanged();
      if (!mounted) return;
      // A new recipe (or a fresh fork) opens in place of the editor.
      if (widget.recipeId == null || widget.openAfterSave || !context.canPop()) {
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
    final n = context.notebook;
    final wide = NotebookLayout.isWide(context);

    if (_loading) {
      return const NotebookPages(
        left: PageScroll(children: [LoadingLine()]),
        right: PageScroll(children: []),
      );
    }

    final heading = PageTitle(widget.recipeId == null ? l.newRecipe : l.editRecipe);
    final fallback = RecipeIcons.fallback(_kind ?? RecipeKind.savoury);

    final top = <Widget>[
      // The drawing, big; faint while it is the automatic one.
      SizedBox(
        height: Rules.lines(3),
        child: Align(
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: const EdgeInsets.only(bottom: Rules.pitch - Rules.rule),
            child: RecipeIcon(
              _icon ?? fallback,
              size: 72,
              color: _icon == null ? n.ink.withValues(alpha: 0.35) : n.ink,
            ),
          ),
        ),
      ),
      RuledField(
        controller: _title,
        hint: l.titleHint,
        style: n.title(wide ? 24 : 21),
        maxLines: null,
        validator: (v) => (v == null || v.trim().isEmpty) ? l.required : null,
      ),
      const Gap(),
      SectionHeading(l.recipeIconHeading),
      PencilNote(l.recipeIconHelper),
      RecipeIconPicker(
        selected: _icon,
        fallback: fallback,
        onChanged: (key) => setState(() => _icon = key),
      ),
      const Gap(),
      _kindPicker(l),
      const Gap(),
      _servingsRow(l),
    ];

    final ingredients = <Widget>[
      const Gap(),
      SectionHeading(l.ingredients),
      RuledField(
        controller: _ingredients,
        minLines: 5,
        maxLines: null,
        hint: l.ingredientsHint,
        note: l.ingredientsHelper,
        validator: _validateIngredients,
      ),
      const Gap(),
      SectionHeading(l.utensils),
      PencilNote(l.utensilsHelper),
      _utensilChoices(l),
    ];

    final method = <Widget>[
      SectionHeading(l.steps),
      RuledField(
        controller: _method,
        minLines: 8,
        maxLines: null,
        hint: l.methodHint,
        note: l.methodHelper,
      ),
      const Gap(),
      SectionHeading(l.aboutRecipe),
      RuledField(controller: _description, minLines: 2, maxLines: null, hint: l.descriptionHint),
      if (_isFork) ...[
        const Gap(),
        SectionHeading(l.whatChanged),
        RuledField(controller: _forkNote, minLines: 2, maxLines: null, hint: l.whatChangedHint),
      ],
      const Gap(),
      PencilNote(l.draftHint),
      const Gap(),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          FilledButton(
            onPressed: _saving ? null : () => _save(publish: true),
            child: Text(_wasPublished ? l.save : l.publish),
          ),
          OutlinedButton(
            onPressed: _saving ? null : () => _save(publish: false),
            child: Text(l.saveDraft),
          ),
        ],
      ),
    ];

    final voice = widget.recipeId == null ? _voiceAction(l) : null;

    return Form(
      key: _form,
      child: NotebookPages(
        left: PageScroll(children: [heading, ...top, ...ingredients]),
        right: PageScroll(children: [if (voice != null) ...[voice, const Gap(2)] else const Gap(3), ...method]),
        phone: PageScroll(children: [
          heading,
          if (voice != null) ...[voice, const Gap()],
          ...top,
          ...ingredients,
          const Gap(),
          ...method,
        ]),
      ),
    );
  }

  /// "Record by voice", with a plain note on what happens to the recording.
  Widget _voiceAction(AppLocalizations l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PencilNote(l.editorVoiceNote),
        const Gap(),
        OnRules(
          child: OutlinedButton.icon(
            onPressed: _saving ? null : _recordByVoice,
            icon: const Icon(Icons.mic_none, size: 20),
            label: Text(l.editorVoiceButton),
          ),
        ),
      ],
    );
  }

  /// The utensils as words with their drawings; the chosen ones highlighted.
  Widget _utensilChoices(AppLocalizations l) {
    final n = context.notebook;
    return Transform.translate(
      offset: const Offset(-8, 0),
      child: Wrap(
        spacing: 2,
        runSpacing: 12,
        children: [
          for (final u in Utensil.all)
            Semantics(
              toggled: _utensils.contains(u),
              child: TextButton(
                onPressed: () => setState(() => _utensils.contains(u) ? _utensils.remove(u) : _utensils.add(u)),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: _utensils.contains(u) ? n.ink : n.pencil,
                ),
                child: Highlighted(
                  on: _utensils.contains(u),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      UtensilIcon(u, size: 20, color: _utensils.contains(u) ? n.ink : n.pencil),
                      const SizedBox(width: 6),
                      Text(
                        utensilLabel(l, u),
                        style: (_utensils.contains(u) ? n.bodyStrong : n.body.copyWith(color: n.pencil))
                            .copyWith(height: 1.3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _servingsRow(AppLocalizations l) {
    return Row(children: [
      Flexible(child: Text(l.forPeople(_servings), style: context.notebook.body.copyWith(height: 1.3))),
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

  /// Savoury or sweet: required, with nothing chosen for a new recipe.
  Widget _kindPicker(AppLocalizations l) {
    final n = context.notebook;
    return FormField<String>(
      key: _kindField,
      initialValue: _kind,
      validator: (v) => v == null ? l.kindRequired : null,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OnRules(
            child: WordChoice<String>(
              options: [(RecipeKind.savoury, l.kindSavoury), (RecipeKind.sweet, l.kindSweet)],
              selected: field.value,
              onSelected: (v) {
                setState(() => _kind = v);
                field.didChange(v);
              },
            ),
          ),
          if (field.hasError) Lines(field.errorText!, style: n.small.copyWith(color: n.error)),
        ],
      ),
    );
  }
}
