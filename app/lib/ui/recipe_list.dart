import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/paper.dart';
import 'widgets/recipe_icon.dart';

/// One recipe in a list, written across two lines of the page: the title in
/// handwriting with its drawing level beside it, the author in pencil under
/// it. Without an author it says sweet or savoury instead, unless [showKind]
/// is off (the list already sits under a "Savoury" or "Sweet" heading): then
/// the title alone goes on the second line, still beside the drawing.
class RecipeRow extends StatelessWidget {
  const RecipeRow({
    super.key,
    required this.recipe,
    this.showAuthor = true,
    this.showKind = true,
    this.onReturn,
  });

  final RecipeCard recipe;
  final bool showAuthor;
  final bool showKind;

  /// Called after coming back from the recipe's page (to refresh lists).
  final VoidCallback? onReturn;

  static const double _drawing = 32;

  /// The middle of a title's capitals, from the top of its line: a little
  /// above where the handwriting stands.
  static const double _titleMiddle = Rules.baseline - 8;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final kind = recipe.kind == RecipeKind.sweet ? l.kindSweet : l.kindSavoury;
    final meta = showAuthor ? recipe.authorDisplayName : (showKind ? kind : null);

    // Larger text (the person's setting) may take two lines for a long title.
    final bigText = MediaQuery.textScalerOf(context).scale(10) > 10.5;
    final title =
        Text(recipe.title, maxLines: bigText ? 2 : 1, overflow: TextOverflow.ellipsis, style: n.listTitle);

    // Each on its own line, standing on a rule; with larger text, on as many
    // whole lines as it needs.
    Widget line(Widget child) => OnRules(child: child);

    return PaperTap(
      onTap: () async {
        await context.push('/recipe/${recipe.id}');
        onReturn?.call();
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Rules.pitch * 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The drawing's middle level with the middle of the title's
            // capitals, on whichever line the title is. It is taller than a
            // line, so it reaches a little over the rules around it (above the
            // row, for a title on the first line).
            Transform.translate(
              offset: Offset(0, (meta == null ? Rules.pitch : 0) + _titleMiddle - _drawing / 2),
              child: Padding(
                padding: const EdgeInsets.only(left: 2),
                child: RecipeIcon(recipe.iconKey, colorKey: recipe.iconColor, size: _drawing),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                // A title alone goes on the second line, beside the drawing.
                children: [
                  line(meta == null ? const Text('') : title),
                  line(meta == null
                      ? title
                      : Text(meta, maxLines: bigText ? 2 : 1, overflow: TextOverflow.ellipsis, style: n.small)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A quiet line on the page (an empty list, a hint).
class PencilNote extends StatelessWidget {
  const PencilNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Lines(text, style: context.notebook.small.copyWith(fontSize: 15));
}

/// "Still loading": a small pen circle on the line.
class LoadingLine extends StatelessWidget {
  const LoadingLine({super.key});

  @override
  Widget build(BuildContext context) => OnRules(
        centre: true,
        child: Align(
          alignment: Alignment.centerLeft,
          child: SizedBox.square(
            dimension: 18,
            // Said by screen readers (and safe where there are no translations).
            child: CircularProgressIndicator(
              semanticsLabel: Localizations.of<AppLocalizations>(context, AppLocalizations)?.loading,
            ),
          ),
        ),
      );
}

/// The rows of a list of recipes, with its empty, loading and error lines.
List<Widget> recipeLines(
  BuildContext context,
  List<RecipeCard> recipes, {
  required String emptyText,
  bool loading = false,
  Object? error,
  bool showAuthor = true,
  bool showKind = true,
  VoidCallback? onReturn,
}) {
  if (recipes.isEmpty) {
    if (loading) return const [LoadingLine()];
    if (error != null) return [PencilNote(AppLocalizations.of(context).genericError)];
    return [PencilNote(emptyText)];
  }
  // A blank line between two recipes, so each reads as one entry. A title
  // alone already has the blank line above it in its own row.
  final spaced = showAuthor || showKind;
  return [
    for (final (i, r) in recipes.indexed) ...[
      if (i > 0 && spaced) Gap(1, ValueKey('gap-${r.id}')),
      RecipeRow(key: ValueKey(r.id), recipe: r, showAuthor: showAuthor, showKind: showKind, onReturn: onReturn),
    ],
    if (loading) const LoadingLine(),
  ];
}

/// Recipes from the database, a page of 20 at a time: the latest, a
/// search, or ([following]) the latest of the people I follow; of one kind
/// or both, and (not for [following]) only those with one [tag].
class RecipePager extends ChangeNotifier {
  RecipePager({this.kind, this.query, this.tag, this.following = false, this.sort});

  String? kind;
  String? query;

  /// A key from [RecipeTag.all], or null for every recipe.
  String? tag;
  final bool following;

  /// A [RecipeSort] for [following], or null for friends only, newest first.
  String? sort;

  List<RecipeCard> items = const [];
  bool loading = false;
  bool hasMore = true;
  bool started = false;
  Object? error;

  int _page = 0;
  int _generation = 0;
  bool _disposed = false;

  /// Starts again from the first page (with a new [kind], [query], [tag] or [sort]).
  Future<void> reset() {
    _generation++;
    items = const [];
    _page = 0;
    hasMore = true;
    loading = false;
    error = null;
    return loadMore();
  }

  /// Loads the next page, unless one is loading or there are no more.
  Future<void> loadMore() async {
    if (loading || !hasMore) return;
    started = true;
    final generation = _generation;
    loading = true;
    _notify();
    try {
      final repo = Repository.instance;
      final batch = following
          ? await repo.followingRecipes(kind: kind, page: _page, sort: sort)
          : await repo.recipes(query: query, kind: kind, tag: tag, page: _page);
      if (generation != _generation) return;
      items = [...items, ...batch];
      _page++;
      hasMore = batch.length == 20;
    } catch (e) {
      if (generation == _generation) error = e;
    } finally {
      if (generation == _generation) {
        loading = false;
        _notify();
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// A list shows the "Find by name" line from this many recipes on.
const kFilterFrom = 13;

const _plain = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
  'ç': 'c', 'ñ': 'n', 'œ': 'oe', 'æ': 'ae',
  // Phones type ’ where a title may have ' (all'amatriciana), and the other way round.
  '’': "'", '‘': "'", 'ʼ': "'",
};

/// [s] in lower case without accents, ligatures or curly apostrophes, so
/// "Tiramisù" and "tiramisu" meet.
@visibleForTesting
String foldForFilter(String s) =>
    s.toLowerCase().split('').map((ch) => _plain[ch] ?? ch).join();

/// Anything between words: spaces and punctuation, but not letters (with
/// their accents), digits, symbols such as 🎄, or the apostrophe inside a
/// word (all'amatriciana).
final _between = RegExp(r"[^\p{L}\p{M}\p{N}\p{So}']+", unicode: true);

/// Single quotes around a word ('pasta'), not the apostrophe inside one.
final _quotes = RegExp(r"^'+|'+$");

/// The words of [query], folded: what every match must contain.
List<String> _filterWords(String query) => [
      for (final w in foldForFilter(query).split(_between))
        if (w.replaceAll(_quotes, '') case final word when word.isNotEmpty) word,
    ];

bool _hasAll(RecipeCard recipe, List<String> words) {
  final text = foldForFilter('${recipe.title} ${recipe.description ?? ''}');
  return words.every(text.contains);
}

/// Whether every word of [query] is in the recipe's title or description,
/// ignoring case and accents. A blank query matches every recipe. Screens
/// filter a whole list with [filterRecipes].
@visibleForTesting
bool matchesFilter(RecipeCard recipe, String query) => _hasAll(recipe, _filterWords(query));

/// The [recipes] that match [query], in their order. The query is read once.
List<RecipeCard> filterRecipes(Iterable<RecipeCard> recipes, String query) {
  final words = _filterWords(query);
  return [for (final r in recipes) if (_hasAll(r, words)) r];
}

/// The [people] whose name or username holds every word of [query],
/// ignoring case and accents, in their order. A blank query keeps everyone.
List<PersonResult> filterPeople(Iterable<PersonResult> people, String query) {
  final words = _filterWords(query);
  return [
    for (final p in people)
      if (words.every(foldForFilter('${p.displayName} ${p.username}').contains)) p,
  ];
}

/// The "Find by name" line over a long list: narrows it as you type. One
/// line of writing; the place to tap it is two lines tall (the empty line
/// under the field too), for a finger and for screen readers alike.
class ListFilter extends StatefulWidget {
  const ListFilter({super.key, required this.controller, this.onChanged, this.hint});

  final TextEditingController controller;

  /// Or listen to [controller].
  final ValueChanged<String>? onChanged;

  /// What the empty line says; "Find by name" when not given.
  final String? hint;

  @override
  State<ListFilter> createState() => _ListFilterState();
}

class _ListFilterState extends State<ListFilter> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => focusOrShowKeyboard(_focus),
      // Screen readers tap the field itself, merged into the taller box.
      excludeFromSemantics: true,
      child: MergeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Rules.pitch * 2),
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: RuledField(
              controller: widget.controller,
              hint: widget.hint ?? AppLocalizations.of(context).filterHint,
              focusNode: _focus,
              onChanged: widget.onChanged,
              textInputAction: TextInputAction.search,
              textCapitalization: TextCapitalization.none,
              prefix: Icon(Icons.search, size: 20, color: context.notebook.pencil),
            ),
          ),
        ),
      ),
    );
  }
}
