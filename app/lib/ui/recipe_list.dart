import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../data/models.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/paper.dart';
import 'widgets/storage_image.dart';

/// Recipes as a calm list in the page column, entries separated by thin
/// rules: handwritten title, author in pencil, the photo (if any) on the right.
class RecipeList extends StatelessWidget {
  const RecipeList({
    super.key,
    required this.recipes,
    this.emptyText,
    this.onReturn,
    this.controller,
    this.headerSlivers = const [],
    this.bottomPadding = 32,
  });

  final List<RecipeCard> recipes;
  final ScrollController? controller;
  final String? emptyText;

  /// Scrolled together with the list, above it (e.g. search results for people).
  final List<Widget> headerSlivers;

  /// Room below the last entry (e.g. to clear a floating button).
  final double bottomPadding;

  /// Called after coming back from a recipe page (to refresh lists).
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    if (recipes.isEmpty && headerSlivers.isEmpty) {
      return Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: pageInsets(context, top: 40),
          child: Text(
            emptyText ?? AppLocalizations.of(context).noRecipes,
            style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: Paper.pencil),
          ),
        ),
      );
    }
    return CustomScrollView(
      controller: controller,
      slivers: [
        ...headerSlivers,
        SliverPadding(
          padding: pageInsets(context, top: 4, bottom: bottomPadding),
          sliver: SliverList.separated(
            itemCount: recipes.length,
            itemBuilder: (context, i) => RecipeTile(recipe: recipes[i], onReturn: onReturn),
            separatorBuilder: (_, __) => const Divider(),
          ),
        ),
      ],
    );
  }
}

class RecipeTile extends StatelessWidget {
  const RecipeTile({super.key, required this.recipe, this.onReturn});

  final RecipeCard recipe;
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final small = Theme.of(context).textTheme.bodySmall!;
    final wide = MediaQuery.sizeOf(context).width >= 520;

    return PaperTap(
      onTap: () async {
        await context.push('/recipe/${recipe.id}');
        onReturn?.call();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    recipe.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: PaperType.recipeTitleInList,
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 14,
                    children: [
                      Text(recipe.authorDisplayName, style: small),
                      if (!recipe.isPublished)
                        Text(l.draft, style: PaperType.literata(small, style: FontStyle.italic)),
                    ],
                  ),
                ],
              ),
            ),
            if (recipe.coverPhotoPath != null) ...[
              const SizedBox(width: 16),
              ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(2)),
                child: SizedBox(
                  width: wide ? 128 : 96,
                  height: wide ? 96 : 72,
                  child: StorageImage(recipe.coverPhotoPath),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
