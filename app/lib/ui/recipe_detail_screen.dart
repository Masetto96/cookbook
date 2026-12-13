import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';
import '../data/recipe_language.dart';
import '../data/recipe_translation.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'format.dart';
import 'recipe_as_text.dart';
import 'recipe_list.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets/cook_avatar.dart';
import 'widgets/dialogs.dart';
import 'widgets/paper.dart';
import 'tag_names.dart';
import 'widgets/recipe_icon.dart';
import 'widgets/tag_words.dart';
import 'widgets/utensil_icon.dart';

/// Opens a recipe's source in the browser. Replaced in tests.
Future<void> Function(Uri uri) openExternalLink =
    (uri) async => await launchUrl(uri, mode: LaunchMode.externalApplication);

/// A recipe as a notebook spread: on the left page its drawing, title, who
/// wrote it and when, the servings and the ingredients with the utensils; on the right
/// the method, then what people do with it. On phones, one page, in that order.
class RecipeDetailScreen extends StatefulWidget {
  const RecipeDetailScreen({super.key, required this.recipeId});

  final String recipeId;

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  final _repo = Repository.instance;
  RecipeDetail? _recipe;
  List<Comment> _comments = [];
  Object? _error;
  int? _servings;

  /// The recipe's language, as its words tell it; null when they don't say.
  String? _language;

  /// The app's language: the one a translation is into.
  String? _appLanguage;

  /// The recipe in the app's language, when the reader asked for it.
  RecipeTranslation? _translation;
  bool _translating = false;
  _TranslationNote? _translationNote;

  /// The recipe turned out to be in the app's language already: no button
  /// for the rest of this visit.
  bool _sameLanguage = false;

  /// Counts translations asked for; an answer to an older one is dropped.
  int _translationRun = 0;

  /// The recipe as the reader sees it: translated, or as its cook wrote it.
  RecipeDetail? get _shown {
    final recipe = _recipe, translation = _translation;
    return recipe == null || translation == null ? recipe : applyTranslation(recipe, translation);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Localizations.localeOf(context).languageCode;
    if (language == _appLanguage) return;
    final changed = _appLanguage != null;
    _appLanguage = language;
    // A translation into the old language is no use any more.
    if (changed) {
      _dropTranslation();
      _translateIfRemembered();
    }
  }

  @override
  void didUpdateWidget(RecipeDetailScreen old) {
    super.didUpdateWidget(old);
    if (old.recipeId != widget.recipeId) _load();
  }

  Future<void> _load() async {
    try {
      final (recipe, comments) = await (_repo.recipe(widget.recipeId), _repo.comments(widget.recipeId)).wait;
      if (!mounted) return;
      final old = _recipe;
      final newTexts = old == null || _texts(old) != _texts(recipe);
      setState(() {
        _recipe = recipe;
        _comments = comments;
        _servings ??= recipe.card.servings;
        _error = null;
        if (newTexts) {
          _language = detectRecipeLanguage(recipeTextForDetection(recipe));
          _dropTranslation();
        }
      });
      if (newTexts) _translateIfRemembered();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// What a translation is made of, to tell when it has to be made again.
  static String _texts(RecipeDetail r) => [r.card.id, recipeTextForDetection(r), r.card.forkNote ?? ''].join('\n');

  /// Whether the page offers a translation: there is something to translate,
  /// and it may not be in the app's language.
  bool get _offersTranslation {
    final recipe = _recipe;
    if (recipe == null || _sameLanguage) return false;
    final hasText =
        recipe.card.description?.isNotEmpty == true || recipe.ingredients.isNotEmpty || recipe.steps.isNotEmpty;
    return hasText && _language != _appLanguage;
  }

  /// Back to the recipe as written, any answer still on its way dropped.
  /// Call inside setState, or before the page is built.
  void _dropTranslation() {
    _translationRun++;
    _translation = null;
    _translating = false;
    _translationNote = null;
    _sameLanguage = false;
  }

  /// A recipe read translated last time opens translated, without a tap.
  Future<void> _translateIfRemembered() async {
    if (!_offersTranslation) return;
    final run = _translationRun;
    final remembered = await isRememberedTranslated(widget.recipeId);
    if (remembered && mounted && run == _translationRun && _offersTranslation && !_translating) {
      _translate(asked: false);
    }
  }

  /// [asked]: the reader tapped the button. Opened translated without a tap,
  /// a failure says nothing: the page is as written, the button there.
  Future<void> _translate({bool asked = true}) async {
    if (_translating) return;
    final id = widget.recipeId;
    final run = ++_translationRun;
    setState(() {
      _translating = true;
      _translationNote = null;
    });
    TranslationResult? result;
    try {
      result = await translateRecipe(id, _appLanguage!, sourceHint: _language);
    } on TranslationUnavailable {
      result = null;
    }
    if (!mounted || run != _translationRun) return;
    setState(() {
      _translating = false;
      switch (result) {
        case Translated(:final translation):
          _translation = translation;
        case SameLanguage():
          _sameLanguage = true;
          _translationNote = _TranslationNote.sameLanguage;
        case null:
          if (asked) _translationNote = _TranslationNote.unavailable;
      }
    });
    if (result != null) await rememberTranslated(id, result is Translated);
  }

  void _showOriginal() {
    setState(() {
      _translationRun++;
      _translation = null;
    });
    rememberTranslated(widget.recipeId, false);
  }

  /// Runs [action], then reloads. False (and the error shown) if it failed.
  Future<bool> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) showError(context, e);
      return false;
    }
    await _load();
    return true;
  }

  bool get _isMine => _recipe?.card.authorId == _repo.myId;

  /// Flags this recipe for the people who run the cookbook.
  Future<void> _report() async {
    final l = AppLocalizations.of(context);
    final reason = await showDialog<String>(context: context, builder: (_) => const _ReportDialog());
    if (reason == null || !mounted) return;
    try {
      await _repo.reportRecipe(widget.recipeId, reason: reason.isEmpty ? null : reason);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.reportThanks)));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// The recipe as text on the clipboard, for the servings on the page,
  /// ready to paste into a message.
  Future<void> _copy() async {
    final recipe = _shown;
    if (recipe == null) return;
    final l = AppLocalizations.of(context);
    final text = recipeAsText(l, recipe, servings: _servings ?? recipe.card.servings);
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.recipeCopied)));
  }

  /// "Make it my way": a new recipe, starting from this one. Saving it opens
  /// my version in place of the editor; going back leaves nothing behind.
  /// Read translated, it starts from the translation; `translated=1` keeps
  /// that through the web's back, forward and reload, which drop `extra`.
  void _fork() => context.push(
        '/new?from=${widget.recipeId}${_translation != null ? '&translated=1' : ''}',
        extra: _translation,
      );

  Future<void> _edit() async {
    await context.push('/recipe/${widget.recipeId}/edit');
    _load();
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    if (!await confirm(context, l.deleteRecipeConfirm)) return;
    try {
      await _repo.deleteRecipe(widget.recipeId);
      notifyRecipesChanged();
      if (!mounted) return;
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/mine'); // it was mine
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final recipe = _recipe;

    if (recipe == null) {
      final line = _error != null ? PencilNote(l.recipeNotFound) : const LoadingLine();
      return NotebookPages(
        left: PageScroll(children: [line]),
        right: const PageScroll(children: []),
        phone: PageScroll(children: [line]),
      );
    }

    final wide = NotebookLayout.isWide(context);
    final card = recipe.card;
    final servings = _servings ?? card.servings;
    // The texts a translation changes; title, tags and the rest stay the cook's.
    final shown = _shown!;
    final description = shown.card.description, forkNote = shown.card.forkNote;

    final n = context.notebook;
    final left = <Widget>[
      _Header(recipe: recipe, compact: !wide),
      if (_offersTranslation || _translation != null || _translationNote != null)
        _TranslateLine(
          translating: _translating,
          from: _translation?.sourceLanguage,
          note: _translationNote,
          onTranslate: _offersTranslation ? _translate : null,
          onShowOriginal: _showOriginal,
        ),
      if (description?.isNotEmpty == true) Lines(description!, style: n.bodyItalic),
      if (card.tags.isNotEmpty) TagWords([for (final t in card.tags) recipeTagName(l, t)]),
      if (card.sourceUrl != null) _SourceLine(card: card),
      // My own recipe: no empty line before the actions, the row of drawings
      // is centred in the two lines it takes, which leaves air enough above
      // it. Anyone else's: the "Make it my way" pill is taller than a line
      // and its label stands on a rule, so it reaches up into the line above;
      // an empty line keeps it off the text there.
      if (!_isMine) const Gap(),
      _actions(recipe),
      _ServingsLine(
        kind: card.kind,
        servings: servings,
        totalMinutes: card.totalMinutes,
        onServings: (s) => setState(() => _servings = s),
      ),
      // No empty line: the − + buttons are taller than a line and leave
      // one blank line under the servings already.
      SectionHeading(l.ingredients),
      for (final ing in shown.ingredients) _IngredientLine(scaleIngredientLine(ing.line, card.servings, servings)),
      if (card.utensils.isNotEmpty) ...[
        const Gap(),
        SectionHeading(l.utensils),
        for (final u in card.utensils) _UtensilLine(u),
      ],
    ];

    final right = <Widget>[
      if (shown.steps.isNotEmpty) ...[
        SectionHeading(l.steps),
        for (final (i, s) in shown.steps.indexed) ...[
          if (i > 0) const Gap(),
          _StepLine(number: i + 1, text: s.body),
        ],
      ],
      if (forkNote?.isNotEmpty == true) ...[
        const Gap(),
        OnRules(
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '${l.whatChanged}: ', style: n.bodyStrong),
              TextSpan(text: forkNote!),
            ]),
            style: n.body,
            strutStyle: strutFor(context, n.body),
          ),
        ),
      ],
      // What others did with it: folded away, under the method.
      const Gap(2),
      if (recipe.forks.isNotEmpty)
        _Fold(
          key: const ValueKey('variations'),
          title: l.variations(recipe.forks.length),
          children: [for (final f in recipe.forks) RecipeRow(recipe: f, onReturn: _load)],
        ),
      _Fold(
        key: const ValueKey('comments'),
        title: l.comments(_comments.length),
        children: [
          _CommentsSection(
            comments: _comments,
            recipeAuthorId: card.authorId,
            onAdd: (text) => _run(() => _repo.addComment(card.id, text)),
            onDelete: (c) => _run(() => _repo.deleteComment(c.id)),
          ),
        ],
      ),
      // At the very end, once the recipe has been read: copy it, to send
      // to someone.
      const Gap(),
      OnRules(
        child: Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _copy,
            style: TextButton.styleFrom(foregroundColor: n.ink, padding: const EdgeInsets.only(right: 8)),
            icon: Icon(Icons.content_copy_outlined, size: 18, color: n.ink),
            label: Text(l.copyRecipe, style: n.small.copyWith(color: n.ink, height: 1.3)),
          ),
        ),
      ),
      // Quiet, last of all: rarely needed, never in the way.
      if (!_isMine)
        OnRules(
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _report,
              style: TextButton.styleFrom(foregroundColor: n.pencil, textStyle: n.small),
              child: Text(l.reportLink),
            ),
          ),
        ),
    ];

    return NotebookPages(
      left: PageScroll(onRefresh: _load, children: left),
      right: PageScroll(children: right),
      phone: PageScroll(onRefresh: _load, children: [...left, const Gap(), ...right]),
    );
  }

  /// What you do with a recipe: "Make it my way" written out, the one
  /// thing to do with a recipe you like; then small drawings, their names
  /// in tooltips.
  Widget _actions(RecipeDetail recipe) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final card = recipe.card;

    Widget action(String label, IconData icon, VoidCallback onPressed, {bool? on, Color? color}) => Semantics(
          toggled: on,
          child: IconButton(
            tooltip: label,
            onPressed: onPressed,
            icon: Icon(icon, size: 21, color: color ?? n.ink),
          ),
        );

    final drawings = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        action(
          l.favorite,
          recipe.isFavorite ? Icons.favorite : Icons.favorite_border,
          () => _run(() => _repo.setFavorite(card.id, !recipe.isFavorite)),
          on: recipe.isFavorite,
          color: recipe.isFavorite ? n.margin : null,
        ),
        if (_isMine) ...[
          action(l.edit, Icons.edit_outlined, _edit),
          action(l.delete, Icons.delete_outline, _delete, color: n.pencil),
        ],
      ],
    );

    return Padding(
      // A touch closer to the line above than to the servings below; the
      // row's height stays the same, so nothing under it moves.
      padding: const EdgeInsets.only(top: 0, bottom: 8),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        runSpacing: 4,
        children: [
          // My own recipe I edit; a version of it is for everyone else.
          if (!_isMine)
            TextButton.icon(
              onPressed: _fork,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.fromLTRB(12, 6, 18, 6),
                foregroundColor: n.ink,
                // A fine pen line, the same weight as the drawing inside:
                // on a phone's dense screen anything heavier reads as a
                // marker. The tap target stays 48 tall (padded in the theme).
                side: BorderSide(color: n.ink, width: 1),
                shape: const StadiumBorder(),
              ),
              // A pencil writing your own line on a dog-eared page.
              icon: SvgPicture.asset(
                'assets/make_it_mine.svg',
                width: 26,
                height: 26,
                colorFilter: ColorFilter.mode(n.ink, BlendMode.srcIn),
              ),
              label: Text(l.forkAction, style: n.bodyStrong.copyWith(height: 1.2)),
            ),
          drawings,
        ],
      ),
    );
  }
}

enum _TranslationNote { sameLanguage, unavailable }

/// Under the title, for a recipe that may be in another language: a button
/// to read it in the app's language; "Translating…" while it works; once
/// translated, the language it came from and a way back to the original.
/// A note under it when there was nothing to translate, or it failed.
class _TranslateLine extends StatelessWidget {
  const _TranslateLine({
    required this.translating,
    required this.from,
    required this.note,
    required this.onTranslate,
    required this.onShowOriginal,
  });

  final bool translating;

  /// The language it was translated from; null when not translated.
  final String? from;
  final _TranslationNote? note;

  /// Null: no button (already translated, or already in the app's language).
  final VoidCallback? onTranslate;
  final VoidCallback onShowOriginal;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final quiet = n.small.copyWith(height: 1.3);
    final from = this.from;
    final Widget? line;
    if (translating) {
      // As tall as the button it replaces, so nothing under it moves.
      line = Semantics(
        liveRegion: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(alignment: Alignment.centerLeft, child: Text(l.translating, style: quiet)),
        ),
      );
    } else if (from != null) {
      // Said by screen readers when it appears: the button just tapped is gone.
      line = Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(container: true, liveRegion: true, child: Text('${l.translatedFrom(from)} · ', style: quiet)),
          TextButton(
            onPressed: onShowOriginal,
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
            child: Text(
              l.showOriginal,
              style: quiet.copyWith(color: n.ink, decoration: TextDecoration.underline, decorationColor: n.ink),
            ),
          ),
        ],
      );
    } else if (onTranslate != null) {
      line = Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: onTranslate,
          style: TextButton.styleFrom(
            foregroundColor: n.ink,
            padding: const EdgeInsets.only(right: 8),
            alignment: Alignment.centerLeft,
          ),
          icon: Icon(Icons.translate, size: 18, color: n.ink),
          label: Text(l.translateAction, style: quiet.copyWith(color: n.ink)),
        ),
      );
    } else {
      line = null;
    }
    final note = switch (this.note) {
      _TranslationNote.sameLanguage => l.translationSameLanguage,
      _TranslationNote.unavailable => l.translationUnavailable,
      null => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (line != null) OnRules(child: line),
        // Said by screen readers when it appears, after the tap.
        if (note != null) Semantics(liveRegion: true, child: PencilNote(note)),
      ],
    );
  }
}

/// A section folded away under its heading ("3 comments ›"): closed at
/// first, opened by tapping the heading.
class _Fold extends StatefulWidget {
  const _Fold({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  State<_Fold> createState() => _FoldState();
}

class _FoldState extends State<_Fold> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final still = MediaQuery.disableAnimationsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          child: PaperTap(
            onTap: () => setState(() => _open = !_open),
            child: OnRules(
              child: Padding(
                // 48 px tall, to tap with a finger.
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Flexible(child: Text(widget.title, style: n.heading, strutStyle: strutFor(context, n.heading))),
                    const SizedBox(width: 6),
                    AnimatedRotation(
                      turns: _open ? 0.25 : 0,
                      duration: still ? Duration.zero : const Duration(milliseconds: 160),
                      child: Icon(Icons.chevron_right, size: 22, color: n.pencil),
                    ),
                    const SizedBox(width: 6),
                    Text(_open ? l.showLess : l.showMore, style: n.small.copyWith(height: 1.3)),
                  ],
                ),
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: still ? Duration.zero : const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: _open
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final c in widget.children) OnRules(child: c)],
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// Who wrote it, the drawing, the title, what it is based on.
class _Header extends StatelessWidget {
  const _Header({required this.recipe, required this.compact});

  final RecipeDetail recipe;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final card = recipe.card;
    final title = n.recipeTitle(compact: compact);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Who wrote it, in the page's top left corner.
        OnRules(child: _AuthorRow(card: card)),
        // The drawing stands on the third rule.
        SizedBox(
          height: Rules.lines(compact ? 3 : 4),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: Rules.pitch - Rules.rule),
              child: RecipeIcon(
                card.iconKey,
                colorKey: card.iconColor,
                size: compact ? 76 : 96,
                semanticLabel: recipeIconLabel(l, card.iconKey),
              ),
            ),
          ),
        ),
        Semantics(
          header: true,
          child: OnRules(child: Text(card.title, style: title, strutStyle: strutFor(context, title))),
        ),
        if (recipe.parent != null)
          OnRules(
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 8), alignment: Alignment.centerLeft),
                onPressed: () => context.push('/recipe/${recipe.parent!.id}'),
                icon: const Icon(Icons.call_split, size: 16),
                label: Text(
                  l.basedOn(recipe.parent!.title, recipe.parent!.authorDisplayName),
                  style: n.small.copyWith(
                    color: n.ink,
                    height: 1.3,
                    decoration: TextDecoration.underline,
                    decorationColor: n.ink,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _AuthorRow extends StatelessWidget {
  const _AuthorRow({required this.card});

  final RecipeCard card;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    final style = n.small.copyWith(fontSize: 15, height: 1.3);
    final created = card.createdAt;
    final date = created == null
        ? null
        : DateFormat.yMMMMd(Localizations.localeOf(context).toLanguageTag()).format(created.toLocal());
    return Align(
      alignment: Alignment.centerLeft,
      child: PaperTap(
        onTap: () => context.push('/user/${card.authorId}'),
        child: Padding(
          // 48 px tall, to tap with a finger.
          padding: const EdgeInsets.symmetric(vertical: 10).copyWith(right: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CookAvatar(avatarKey: card.authorAvatarKey, colorKey: card.authorAvatarColor, size: 28),
              const SizedBox(width: 8),
              Flexible(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: card.authorDisplayName),
                    if (date != null) TextSpan(text: ' · $date', style: TextStyle(color: n.pencil)),
                  ]),
                  style: style,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Savoury · For 4 people  − +": the kind and the servings scaler. With a
/// time, "Savoury · 1 h 30 min" and "For 4 people  − +" side by side; on a
/// narrow page the servings drop to the next line, each on a rule, so neither
/// is cut in two and the buttons stay with the people they change.
class _ServingsLine extends StatelessWidget {
  const _ServingsLine({required this.kind, required this.servings, this.totalMinutes, required this.onServings});

  final String kind;
  final int servings;
  final int? totalMinutes;
  final ValueChanged<int> onServings;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final style = n.small.copyWith(fontSize: 15, height: 1.3);
    final kindName = kind == RecipeKind.sweet ? l.kindSweet : l.kindSavoury;
    Widget scaler(String text) => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Read out when − or + changes it.
            Flexible(child: Semantics(liveRegion: true, child: Text(text, style: style))),
            const SizedBox(width: 6),
            IconButton(
              tooltip: l.fewerPeople,
              onPressed: servings > 1 ? () => onServings(servings - 1) : null,
              icon: const Icon(Icons.remove, size: 18),
            ),
            IconButton(
              tooltip: l.morePeople,
              onPressed: servings < 100 ? () => onServings(servings + 1) : null,
              icon: const Icon(Icons.add, size: 18),
            ),
          ],
        );
    final minutes = totalMinutes;
    if (minutes == null) return scaler('$kindName · ${l.forPeople(servings)}');
    return Wrap(
      spacing: 24,
      children: [
        OnRules(child: Text('$kindName · ${formatDuration(l, minutes)}', style: style)),
        OnRules(child: scaler(l.forPeople(servings))),
      ],
    );
  }
}

/// One ingredient, after a dash, so a wrapped line reads as one ingredient.
class _IngredientLine extends StatelessWidget {
  const _IngredientLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 20, child: ExcludeSemantics(child: Lines('–', style: n.recipeText.copyWith(color: n.pencil)))),
        Expanded(child: Lines(text, style: n.recipeText)),
      ],
    );
  }
}

/// A utensil, its little drawing standing on the rule like the words.
class _UtensilLine extends StatelessWidget {
  const _UtensilLine(this.utensil);

  final String utensil;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 34,
          height: Rules.pitch,
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(padding: const EdgeInsets.only(top: 1), child: UtensilIcon(utensil, size: 22)),
          ),
        ),
        Expanded(child: Lines(utensilLabel(l, utensil))),
      ],
    );
  }
}

/// A step of the method: numbered, because the steps are a sequence.
class _StepLine extends StatelessWidget {
  const _StepLine({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    // One stop for screen readers: "2. Add the pasta."
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 32, child: Lines('$number.', style: n.recipeTextStrong)),
          Expanded(child: Lines(text, style: n.recipeText)),
        ],
      ),
    );
  }
}

class _CommentsSection extends StatefulWidget {
  const _CommentsSection({
    required this.comments,
    required this.recipeAuthorId,
    required this.onAdd,
    required this.onDelete,
  });

  final List<Comment> comments;
  final String recipeAuthorId;

  /// True when the comment was saved (the field is then cleared).
  final Future<bool> Function(String) onAdd;
  final Future<bool> Function(Comment) onDelete;

  @override
  State<_CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends State<_CommentsSection> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    setState(() => _sending = true);
    // Kept in the field if it wasn't saved (e.g. a word that isn't allowed).
    if (await widget.onAdd(body)) _text.clear();
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final myId = Repository.instance.myId;
    final canModerate = widget.recipeAuthorId == myId;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in widget.comments)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Who wrote it, opening their profile; the words below don't.
                    // On the rules, like the recipe's author line.
                    OnRules(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: PaperTap(
                          onTap: () => context.push('/user/${c.authorId}'),
                          // At least 48 px tall, to tap with a finger.
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsets.only(right: 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CookAvatar(avatarKey: c.authorAvatarKey, colorKey: c.authorAvatarColor, size: 26),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(c.authorDisplayName, style: n.bodyStrong.copyWith(fontSize: 15)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(padding: const EdgeInsets.only(left: 34), child: Lines(c.body)),
                  ],
                ),
              ),
              if (c.authorId == myId || canModerate)
                IconButton(
                  icon: Icon(Icons.delete_outline, size: 20, color: n.pencil),
                  tooltip: l.delete,
                  onPressed: () async {
                    if (await confirm(context, l.deleteCommentConfirm)) widget.onDelete(c);
                  },
                ),
            ],
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // One line of writing; the place to tap it is two lines tall, for
            // a finger and for screen readers alike.
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _focus.requestFocus,
                // Screen readers tap the field itself, merged into the taller box.
                excludeFromSemantics: true,
                child: MergeSemantics(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: Rules.pitch * 2),
                    child: Align(
                      alignment: AlignmentDirectional.bottomStart,
                      child: RuledField(
                          controller: _text, focusNode: _focus, hint: l.addComment, maxLines: null, minLines: 1),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: l.addComment,
              onPressed: _sending ? null : _send,
              icon: const Icon(Icons.send_outlined),
            ),
          ],
        ),
      ],
    );
  }
}

/// "Adapted from giallozafferano.it", opening the original.
class _SourceLine extends StatelessWidget {
  const _SourceLine({required this.card});

  final RecipeCard card;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    return OnRules(
      child: Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 8), alignment: Alignment.centerLeft),
          onPressed: () => openExternalLink(Uri.parse(card.sourceUrl!)),
          icon: Icon(Icons.link, size: 16, color: n.pencil),
          label: Text(
            l.adaptedFrom(card.sourceHost ?? card.sourceUrl!),
            overflow: TextOverflow.ellipsis,
            style: n.small.copyWith(
              color: n.pencil,
              height: 1.3,
              decoration: TextDecoration.underline,
              decorationColor: n.pencil,
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks what's wrong (optional). Pops the reason ('' for none), or null
/// when cancelled.
class _ReportDialog extends StatefulWidget {
  const _ReportDialog();

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.reportTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.reportIntro),
          const SizedBox(height: 12),
          TextField(
            controller: _reason,
            minLines: 2,
            maxLines: 5,
            maxLength: 500,
            decoration: InputDecoration(hintText: l.reportReasonHint),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.of(context).pop(_reason.text.trim()), child: Text(l.reportSend)),
      ],
    );
  }
}
