import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../data/models.dart';
import '../l10n/app_localizations.dart';
import 'format.dart';
import 'widgets/storage_image.dart';

/// Responsive grid of recipe cards (1 column on phones, more on web/tablet).
class RecipeGrid extends StatelessWidget {
  const RecipeGrid({super.key, required this.recipes, this.emptyText, this.onReturn, this.controller});

  final List<RecipeCard> recipes;
  final ScrollController? controller;
  final String? emptyText;

  /// Called after coming back from a recipe page (to refresh lists).
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    if (recipes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(emptyText ?? AppLocalizations.of(context).noRecipes, textAlign: TextAlign.center),
        ),
      );
    }
    return LayoutBuilder(builder: (context, constraints) {
      final columns = (constraints.maxWidth / 360).floor().clamp(1, 4);
      return GridView.builder(
        controller: controller,
        padding: const EdgeInsets.all(12),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.1,
        ),
        itemCount: recipes.length,
        itemBuilder: (context, i) => RecipeTile(recipe: recipes[i], onReturn: onReturn),
      );
    });
  }
}

class RecipeTile extends StatelessWidget {
  const RecipeTile({super.key, required this.recipe, this.onReturn});

  final RecipeCard recipe;
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await context.push('/recipe/${recipe.id}');
          onReturn?.call();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  StorageImage(recipe.coverPhotoPath),
                  if (!recipe.isPublished)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Chip(label: Text(l.draft), visualDensity: VisualDensity.compact),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(recipe.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          recipe.authorDisplayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      if (recipe.totalMinutes > 0) ...[
                        const Icon(Icons.schedule, size: 14),
                        const SizedBox(width: 2),
                        Text(formatMinutes(l, recipe.totalMinutes), style: theme.textTheme.bodySmall),
                        const SizedBox(width: 8),
                      ],
                      if (recipe.cookedCount > 0) ...[
                        const Icon(Icons.soup_kitchen_outlined, size: 14),
                        const SizedBox(width: 2),
                        Text('${recipe.cookedCount}', style: theme.textTheme.bodySmall),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
