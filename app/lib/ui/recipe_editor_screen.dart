import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/recipe_draft.dart';
import '../data/recipe_language.dart';
import '../data/recipe_translation.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'leaving/unsaved_work.dart';
import 'recipe_list.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets/dialogs.dart';
import 'widgets/paper.dart';
import 'tag_names.dart';
import 'widgets/recipe_icon.dart';
import 'widgets/tag_words.dart';
import 'widgets/utensil_icon.dart';

/// Must match the CHECK constraint on recipe_ingredients.line.
const _maxIngredientLine = 200;

/// One ingredient per line; blank lines are ignored.
List<String> splitIngredientLines(String text) =>
    text.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();

/// Steps are paragraphs separated by one or more blank lines.
List<String> splitSteps(String text) =>
    text.replaceAll('\r\n', '\n').split(RegExp(r'\n[ \t]*\n')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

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
  const RecipeEditorScreen({
    super.key,
    this.recipeId,
    this.forkOf,
    this.imported,
    this.translation,
    this.translated = false,
    this.popWithId = false,
  });

  final String? recipeId;

  /// "Make it my way": the recipe to start from. Its content fills the page;
  /// nothing is saved until I save, and then as a new recipe linked to it.
  final String? forkOf;

  /// With [forkOf]: the recipe as the cook was reading it, translated. Its
  /// description, ingredients and method replace the original's.
  final RecipeTranslation? translation;

  /// With [forkOf]: the cook was reading it translated. Without
  /// [translation] (the web dropped it on back, forward or reload), the
  /// editor asks for the translation again; failing that, the original.
  final bool translated;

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

  /// The time, preparation and cooking together; both empty = not given.
  final _hours = TextEditingController();
  final _minutes = TextEditingController();
  final _hoursFocus = FocusNode();
  final _minutesFocus = FocusNode();

  final _kindField = GlobalKey<FormFieldState<String>>();
  final _utensils = <String>{};
  final _tags = <String>{};

  String? _kind; // nothing preselected for a new recipe
  String? _icon; // null = the kind's default drawing
  String? _iconColor; // null = the notebook's ink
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

  /// The page as it opened (blank, or the recipe loaded), to tell whether
  /// leaving would lose anything. Null while it loads. A recipe filled in
  /// from an import counts as changed: leaving would lose the import.
  String? _opened;

  /// Saved: leaving loses nothing.
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    UnsavedWork.watch(this, () => _hasUnsavedWork);
    _init();
  }

  bool get _hasUnsavedWork => !_saved && _opened != null && _snapshot() != _opened;

  /// Everything the page would save, in one string.
  String _snapshot() => [
        _title.text,
        _ingredients.text,
        _method.text,
        _description.text,
        _forkNote.text,
        _kind,
        _icon,
        _iconColor,
        _servings,
        _totalMinutes,
        (_utensils.toList()..sort()).join(','),
        (_tags.toList()..sort()).join(','),
        _sourceUrl,
      ].join('\u0000');

  Future<void> _init() async {
    final sourceId = widget.recipeId ?? widget.forkOf;
    if (sourceId == null) {
      setState(() => _loading = false);
      _opened = _snapshot();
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
      _iconColor = c.iconColor;
      _servings = c.servings;
      _setTime(c.totalMinutes);
      _isFork = widget.forkOf != null || c.parentRecipeId != null;
      _sourceUrl = c.sourceUrl;
      _utensils.addAll(c.utensils);
      _tags.addAll(c.tags);
      _ingredients.text = r.ingredients.map((i) => i.line).join('\n');
      _method.text = r.steps.map((s) => s.body).join('\n\n');
      final forkOf = widget.forkOf;
      var t = forkOf == null ? null : widget.translation;
      if (forkOf != null && t == null && widget.translated && mounted) {
        t = await _translationOf(forkOf, r, Localizations.localeOf(context).languageCode);
      }
      if (t != null) {
        _description.text = t.description ?? '';
        _aboutOpen = _description.text.trim().isNotEmpty;
        _ingredients.text = t.ingredients.join('\n');
        _method.text = t.steps.join('\n\n');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
    _opened = _snapshot();
    if (mounted) setState(() => _loading = false);
  }

  /// [r] (recipe [id]) in [language]; null, quietly, when that fails or it
  /// is in [language] already.
  Future<RecipeTranslation?> _translationOf(String id, RecipeDetail r, String language) async {
    try {
      final result =
          await translateRecipe(id, language, sourceHint: detectRecipeLanguage(recipeTextForDetection(r)));
      return result is Translated ? result.translation : null;
    } on TranslationUnavailable {
      return null;
    }
  }

  @override
  void dispose() {
    UnsavedWork.unwatch(this);
    for (final c in [_title, _ingredients, _method, _description, _forkNote, _hours, _minutes]) {
      c.dispose();
    }
    _hoursFocus.dispose();
    _minutesFocus.dispose();
    super.dispose();
  }

  /// Shows [minutes] in the hours and minutes boxes (45 → "", "45").
  void _setTime(int? minutes) {
    final h = minutes == null ? 0 : minutes ~/ 60, m = minutes == null ? 0 : minutes % 60;
    _hours.text = h > 0 ? '$h' : '';
    _minutes.text = m > 0 ? '$m' : '';
  }

  /// The boxes in minutes, or null when they are empty (or both 0).
  int? get _totalMinutes {
    final total = (int.tryParse(_hours.text) ?? 0) * 60 + (int.tryParse(_minutes.text) ?? 0);
    return total == 0 ? null : total.clamp(1, maxTotalMinutes);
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
      if (draft.totalMinutes != null) _setTime(draft.totalMinutes);
      _utensils
        ..clear()
        ..addAll(draft.utensils.where(Utensil.all.contains));
    });
    _kindField.currentState?.didChange(draft.kind);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(filledMessage)));
  }

  /// Scrolls to the highest field that needs fixing: on a phone it is often
  /// above, out of sight, and only its own message says what is wrong.
  void _showFirstProblem(Set<FormFieldState<Object?>> invalid) {
    double top(FormFieldState<Object?> f) {
      final box = f.context.findRenderObject();
      return box is RenderBox && box.attached ? box.localToGlobal(Offset.zero).dy : double.infinity;
    }

    final first = invalid.reduce((a, b) => top(a) <= top(b) ? a : b);
    Scrollable.ensureVisible(
      first.context,
      alignment: 0.2,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  Future<void> _save() async {
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      _showFirstProblem(invalid);
      return;
    }
    setState(() => _saving = true);

    String? optional(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

    try {
      final id = await _repo.saveRecipe(
        id: widget.recipeId,
        title: _title.text.trim(),
        description: optional(_description),
        kind: _kind!,
        servings: _servings,
        totalMinutes: _totalMinutes,
        icon: _icon,
        iconColor: _iconColor,
        parentRecipeId: widget.recipeId == null ? widget.forkOf : null,
        forkNote: _isFork ? optional(_forkNote) : null,
        ingredients: splitIngredientLines(_ingredients.text).map(Ingredient.new).toList(),
        steps: splitSteps(_method.text).map(RecipeStep.new).toList(),
        utensils: [
          for (final u in Utensil.all)
            if (_utensils.contains(u)) u
        ],
        tags: [
          for (final t in RecipeTag.all)
            if (_tags.contains(t)) t
        ],
        sourceUrl: _sourceUrl,
      );
      notifyRecipesChanged();
      _saved = true;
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
                color: _iconColor,
                onColorChanged: (c) => setState(() => _iconColor = c),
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
      const Gap(),
      SectionHeading(l.tags),
      PencilNote(l.tagsHelper),
      WordToggles(
        options: [for (final t in RecipeTag.all) (t, recipeTagName(l, t))],
        selected: _tags,
        onToggle: (t) => setState(() => _tags.contains(t) ? _tags.remove(t) : _tags.add(t)),
      ),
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

    return Form(
      key: _form,
      child: NotebookPages(
        left: PageScroll(children: [if (heading != null) heading, ...top, ...ingredients]),
        right: PageScroll(children: [
          const Gap(3),
          ...method
        ]),
        phone: PageScroll(children: [
          if (heading != null) heading,
          ...top,
          ...ingredients,
          const Gap(),
          ...method,
        ]),
      ),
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
                      // A long name wraps (large text) rather than running off the page.
                      Flexible(
                        child: Text(
                          utensilLabel(l, u),
                          style: (_utensils.contains(u) ? n.bodyStrong : n.body.copyWith(color: n.pencil))
                              .copyWith(height: 1.3),
                        ),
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
      // Read out when − or + changes it.
      Flexible(
        child: Semantics(
          liveRegion: true,
          child: Text(l.forPeople(_servings), style: context.notebook.body.copyWith(height: 1.3)),
        ),
      ),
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

  /// "Time [1] h [30] min": two small blanks on the line, digits only. The
  /// hours stop at a week, the minutes at 59.
  Widget _timeRow(AppLocalizations l) {
    final n = context.notebook;
    final s = n.body.copyWith(height: 1.3);
    // Room for "168" (a week of hours) and the cursor, at any text size.
    final widest = TextPainter(
      text: TextSpan(text: '${maxTotalMinutes ~/ 60}', style: s),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final boxWidth = math.max(36.0, widest.width + 6);
    widest.dispose();
    // The blank is one line of writing; the place to tap it is 48 px tall,
    // for a finger and for screen readers alike.
    Widget box(TextEditingController c, FocusNode focus, String label, int max) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => focusOrShowKeyboard(focus),
          // Screen readers tap the field itself, merged into the 48 px box.
          excludeFromSemantics: true,
          child: MergeSemantics(
            child: SizedBox(
              width: boxWidth,
              height: 48,
              child: Center(
                child: Semantics(
                  label: label,
                  child: TextField(
                    focusNode: focus,
                    controller: c,
                    style: s,
                    strutStyle: strutFor(s),
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      TextInputFormatter.withFunction(
                          (old, now) => now.text.isEmpty || int.parse(now.text) <= max ? now : old),
                    ],
                    decoration: RuledInputBorder.decoration(style: s, notebook: n),
                  ),
                ),
              ),
            ),
          ),
        );
    // Each blank stays with its unit; with large text, they may go on the
    // next line rather than off the page.
    Widget unit(Widget blank, String name) => Row(mainAxisSize: MainAxisSize.min, children: [
          blank,
          const SizedBox(width: 4),
          Text(name, style: s),
        ]);
    return Wrap(
      spacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(l.time, style: s),
        unit(box(_hours, _hoursFocus, l.timeHours, maxTotalMinutes ~/ 60), l.hoursShort),
        unit(box(_minutes, _minutesFocus, l.timeMinutes, 59), l.minutesShort),
      ],
    );
  }

  /// Savoury or sweet (required, with nothing chosen for a new recipe), the
  /// servings and the time on one line. Each sits on the rules by itself, so
  /// on a narrow page they drop to the next line and still stand on a rule.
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
              OnRules(child: _timeRow(l)),
            ],
          ),
          if (field.hasError) ErrorLines(field.errorText!, style: n.small),
        ],
      ),
    );
  }
}
