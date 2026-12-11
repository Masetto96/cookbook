import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/paper.dart';
import 'widgets/recipe_icon.dart';

/// One recipe in a list, written across two lines of the page: its drawing
/// standing on the rule, the title in handwriting, the author in pencil.
class RecipeRow extends StatelessWidget {
  const RecipeRow({super.key, required this.recipe, this.showAuthor = true, this.onReturn});

  final RecipeCard recipe;
  final bool showAuthor;

  /// Called after coming back from the recipe's page (to refresh lists).
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final kind = recipe.kind == RecipeKind.sweet ? l.kindSweet : l.kindSavoury;
    final meta = showAuthor ? recipe.authorDisplayName : kind;

    Widget line(Widget child) => SizedBox(
          height: Rules.pitch,
          child: Baseline(baseline: Rules.baseline, baselineType: TextBaseline.alphabetic, child: child),
        );

    return PaperTap(
      onTap: () async {
        await context.push('/recipe/${recipe.id}');
        onReturn?.call();
      },
      child: SizedBox(
        height: Rules.lines(2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The drawing spans both lines, standing on the second rule.
            Padding(
              padding: const EdgeInsets.only(top: Rules.pitch + Rules.rule - 32, left: 2),
              child: RecipeIcon(recipe.iconKey, size: 32),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  line(Text(recipe.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: n.listTitle)),
                  line(Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: n.small,
                  )),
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
  Widget build(BuildContext context) => const OnRules(
        centre: true,
        child: Align(
          alignment: Alignment.centerLeft,
          child: SizedBox.square(dimension: 18, child: CircularProgressIndicator()),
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
  VoidCallback? onReturn,
}) {
  if (recipes.isEmpty) {
    if (loading) return const [LoadingLine()];
    if (error != null) return [PencilNote(AppLocalizations.of(context).genericError)];
    return [PencilNote(emptyText)];
  }
  // A blank line between two recipes, so each reads as one entry.
  return [
    for (final (i, r) in recipes.indexed) ...[
      if (i > 0) Gap(1, ValueKey('gap-${r.id}')),
      RecipeRow(key: ValueKey(r.id), recipe: r, showAuthor: showAuthor, onReturn: onReturn),
    ],
    if (loading) const LoadingLine(),
  ];
}

/// Recipes from the database, a page of 20 at a time: the latest, a
/// search, or ([following]) the latest of the people I follow; of one kind
/// or both, and (not for [following]) only those with one [tag].
class RecipePager extends ChangeNotifier {
  RecipePager({this.kind, this.query, this.tag, this.following = false});

  String? kind;
  String? query;

  /// A key from [RecipeTag.all], or null for every recipe.
  String? tag;
  final bool following;

  List<RecipeCard> items = const [];
  bool loading = false;
  bool hasMore = true;
  bool started = false;
  Object? error;

  int _page = 0;
  int _generation = 0;
  bool _disposed = false;

  /// Starts again from the first page (with a new [kind], [query] or [tag]).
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
          ? await repo.followingRecipes(kind: kind, page: _page)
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
