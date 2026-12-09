import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/recipe_draft.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'recipe_list.dart';
import 'session.dart';
import 'theme.dart';
import 'link/link_recipe_sheet.dart';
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
List<String> splitSteps(String text) =>
    text.replaceAll('\r\n', '\n').split(RegExp(r'\n[ \t]*\n')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

/// Records a recipe by voice and returns it as a draft. Replaced in tests.
Future<RecipeDraft?> Function(BuildContext context) recordVoiceRecipe = showVoiceRecipeSheet;

/// A recipe read from a link, text, screenshots, a PDF or a recording, to
/// start a new recipe from. Nothing is saved until the person saves.
class ImportedDraft {
  const ImportedDraft(this.draft, {this.byVoice = false});

  final RecipeDraft draft;

  /// Recorded by voice, not read from somewhere: says so when it fills the page.
  final bool byVoice;
}

/// Create a recipe (recipeId == null), possibly my version of another one
/// ([forkOf]), or edit one of mine. Laid out like the recipe page it becomes,
/// and written straight on the page's lines: drawing, title and ingredients
/// on the left page; the method, a few words about it and saving on the right.
class RecipeEditorScreen extends StatefulWidget {
  const RecipeEditorScreen({super.key, this.recipeId, this.forkOf, this.imported, this.popWithId = false});

  final String? recipeId;

  /// "Make it my way": the recipe to start from. Its content fills the page;
  /// nothing is saved until I save, and then as a new recipe linked to it.
  final String? forkOf;

  /// A new recipe that starts filled in with what was read or recorded.
  final ImportedDraft? imported;

  /// Opened from the New recipe page: saving goes back to it with the new
  /// recipe's id, and that page opens the recipe in its own place.
  final bool popWithId;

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
  bool _isFork = false;

  /// "A few words about it" is open: it has words, or was opened to write
  /// some. Closed, it is one quiet pencil line after the method.
  bool _aboutOpen = false;
  bool _aboutJustOpened = false;

  /// Where an imported recipe came from; on variations the original's,
  /// kept by the database whatever we send.
  String? _sourceUrl;

  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final sourceId = widget.recipeId ?? widget.forkOf;
    if (sourceId == null) {
      setState(() => _loading = false);
      final imported = widget.imported;
      if (imported != null) {
        // After the first frame: the kind field must exist to be filled.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final l = AppLocalizations.of(context);
          _fillFromDraft(
            imported.draft,
            imported.byVoice
                ? l.editorVoiceFilled
                : imported.draft.sourceUrl != null
                    ? l.editorLinkFilled
                    : l.editorImportFilled,
          );
        });
      }
      return;
    }

    try {
      final r = await _repo.recipe(sourceId);
      final c = r.card;
      _title.text = c.title;
      _description.text = c.description ?? '';
      _aboutOpen = _description.text.trim().isNotEmpty;
      // My version starts with nothing changed yet.
      _forkNote.text = widget.recipeId == null ? '' : c.forkNote ?? '';
      _kind = c.kind;
      _icon = c.icon;
      _servings = c.servings;
      _isFork = widget.forkOf != null || c.parentRecipeId != null;
      _sourceUrl = c.sourceUrl;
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
    final draft = await recordVoiceRecipe(context);
    if (draft == null || !mounted) return;
    _fillFromDraft(draft, AppLocalizations.of(context).editorVoiceFilled);
  }

  /// Reads a recipe from a link, text, screenshots or a PDF, then fills the
  /// page and credits the source, if any. Nothing is saved until the person
  /// saves.
  Future<void> _importFromLink() async {
    final draft = await showLinkRecipeSheet(context);
    if (draft == null || !mounted) return;
    final l = AppLocalizations.of(context);
    _fillFromDraft(draft, draft.sourceUrl != null ? l.editorLinkFilled : l.editorImportFilled);
  }

  /// Replaces the page with [draft], including its source: a recording
  /// after an import has none.
  void _fillFromDraft(RecipeDraft draft, String filledMessage) {
    setState(() {
      _sourceUrl = draft.sourceUrl;
      if (draft.title.isNotEmpty) _title.text = draft.title;
      if (draft.description.isNotEmpty) {
        _description.text = draft.description;
        _aboutOpen = true;
      }
      if (draft.ingredients.isNotEmpty) _ingredients.text = draft.ingredients.join('\n');
      if (draft.steps.isNotEmpty) _method.text = draft.steps.join('\n\n');
      _kind = draft.kind;
      _servings = draft.servings;
      _utensils
        ..clear()
        ..addAll(draft.utensils.where(Utensil.all.contains));
    });
    _kindField.currentState?.didChange(draft.kind);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(filledMessage)));
  }

  Future<void> _save() async {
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
        parentRecipeId: widget.recipeId == null ? widget.forkOf : null,
        forkNote: _isFork ? optional(_forkNote) : null,
        ingredients: splitIngredientLines(_ingredients.text).map(Ingredient.new).toList(),
        steps: splitSteps(_method.text).map(RecipeStep.new).toList(),
        utensils: [
          for (final u in Utensil.all)
            if (_utensils.contains(u)) u
        ],
        sourceUrl: _sourceUrl,
      );
      notifyRecipesChanged();
      if (!mounted) return;
      // A new recipe (or my version of one) opens in place of the editor.
      if (widget.popWithId && widget.recipeId == null && context.canPop()) {
        context.pop<String>(id);
      } else if (widget.recipeId == null || !context.canPop()) {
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

    // A new recipe starts straight at its drawing and name: the tab already
    // says New recipe.
    final heading = widget.recipeId == null ? null : PageTitle(l.editRecipe);
    final fallback = RecipeIcons.fallback(_kind ?? RecipeKind.savoury);

    final top = <Widget>[
      // The drawing, big; faint while it is the automatic one. Tapping it
      // opens the others to pick from.
      SizedBox(
        height: Rules.lines(3),
        child: Align(
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: const EdgeInsets.only(bottom: Rules.pitch - Rules.rule),
            child: Transform.translate(
              offset: const Offset(-2, 2),
              child: RecipeIconMenu(
                selected: _icon,
                fallback: fallback,
                onChanged: (key) => setState(() => _icon = key),
              ),
            ),
          ),
        ),
      ),
      RuledField(
        controller: _title,
        hint: l.titleHint,
        style: n.title(wide ? 34 : 30),
        maxLines: null,
        validator: (v) => (v == null || v.trim().isEmpty) ? l.required : null,
      ),
      if (_sourceLine(l) case final source?) source,
      const Gap(),
      _kindAndServings(l),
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
      ..._about(l),
      if (_isFork) ...[
        const Gap(),
        SectionHeading(l.whatChanged),
        RuledField(controller: _forkNote, minLines: 2, maxLines: null, hint: l.whatChangedHint),
      ],
      const Gap(),
      OnRules(
        child: FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(l.save),
        ),
      ),
    ];

    // Only for a blank page: a recording or an import would replace what is
    // already there.
    final voice = widget.recipeId == null && widget.forkOf == null ? _startActions(l) : null;

    return Form(
      key: _form,
      child: NotebookPages(
        left: PageScroll(children: [if (heading != null) heading, ...top, ...ingredients]),
        right: PageScroll(children: [
          if (voice != null) ...[voice, const Gap(2)] else const Gap(3),
          ...method
        ]),
        phone: PageScroll(children: [
          if (heading != null) heading,
          if (voice != null) ...[voice, const Gap()],
          ...top,
          ...ingredients,
          const Gap(),
          ...method,
        ]),
      ),
    );
  }

  /// "Record by voice" and "From a link" side by side, under one plain
  /// note. Each button sits on the rules by itself, so on a narrow page the
  /// second one drops to the next line and still stands on a rule.
  Widget _startActions(AppLocalizations l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PencilNote(l.editorStartNote),
        const Gap(),
        Wrap(
          spacing: 12,
          children: [
            OnRules(
              child: OutlinedButton.icon(
                onPressed: _saving ? null : _recordByVoice,
                icon: const Icon(Icons.mic_none, size: 20),
                label: Text(l.editorVoiceButton),
              ),
            ),
            OnRules(
              child: OutlinedButton.icon(
                onPressed: _saving ? null : _importFromLink,
                icon: const Icon(Icons.link, size: 20),
                label: Text(l.editorLinkButton),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// A few words about the recipe: open with its field when there are
  /// words, otherwise one pencil line that opens it, so it does not compete
  /// with the ingredients and the method.
  List<Widget> _about(AppLocalizations l) {
    if (_aboutOpen) {
      final autofocus = _aboutJustOpened;
      _aboutJustOpened = false;
      return [
        SectionHeading(l.aboutRecipe),
        RuledField(
          controller: _description,
          minLines: 2,
          maxLines: null,
          hint: l.descriptionHint,
          autofocus: autofocus,
        ),
      ];
    }
    final n = context.notebook;
    return [
      OnRules(
        child: Align(
          alignment: Alignment.centerLeft,
          child: PaperTap(
            onTap: () => setState(() => _aboutOpen = _aboutJustOpened = true),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add, size: 16, color: n.pencil),
                  const SizedBox(width: 6),
                  // Wraps rather than overflows: long translations, large text.
                  Flexible(child: Text(l.aboutRecipe, style: n.small.copyWith(color: n.pencil, fontSize: 15))),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }

  /// "Source: giallozafferano.it", removable unless this is a variation
  /// (the database keeps the original's credit on those). Null without one.
  Widget? _sourceLine(AppLocalizations l) {
    if (_sourceUrl == null) return null;
    final n = context.notebook;
    final host = Uri.tryParse(_sourceUrl!)?.host.replaceFirst(RegExp(r'^www\.'), '') ?? _sourceUrl!;
    return OnRules(
      child: Row(
        children: [
          Icon(Icons.link, size: 16, color: n.pencil),
          const SizedBox(width: 6),
          Flexible(
              child: Text(l.editorSource(host),
                  style: n.small.copyWith(color: n.pencil), overflow: TextOverflow.ellipsis)),
          if (!_isFork)
            IconButton(
              tooltip: l.editorSourceRemove,
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              onPressed: () => setState(() => _sourceUrl = null),
              icon: Icon(Icons.close, color: n.pencil),
            ),
        ],
      ),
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
    return Row(mainAxisSize: MainAxisSize.min, children: [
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

  /// Savoury or sweet (required, with nothing chosen for a new recipe) and
  /// the servings on one line. Each sits on the rules by itself, so on a
  /// narrow page the servings drop to the next line and still stand on a rule.
  Widget _kindAndServings(AppLocalizations l) {
    final n = context.notebook;
    return FormField<String>(
      key: _kindField,
      initialValue: _kind,
      validator: (v) => v == null ? l.kindRequired : null,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 32,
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
              OnRules(child: _servingsRow(l)),
            ],
          ),
          if (field.hasError) Lines(field.errorText!, style: n.small.copyWith(color: n.error)),
        ],
      ),
    );
  }
}
