import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'format.dart';
import 'theme.dart';
import 'widgets/dialogs.dart';
import 'widgets/paper.dart';
import 'widgets/storage_image.dart';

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

  @override
  void initState() {
    super.initState();
    _load();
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
      setState(() {
        _recipe = recipe;
        _comments = comments;
        _servings ??= recipe.card.servings;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  bool get _isMine => _recipe?.card.authorId == _repo.myId;

  Future<void> _fork() async {
    try {
      final id = await _repo.forkRecipe(widget.recipeId);
      if (mounted) context.pushReplacement('/recipe/$id/edit?fork=1');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    if (!await confirm(context, l.deleteRecipeConfirm)) return;
    try {
      await _repo.deleteRecipe(widget.recipeId);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final recipe = _recipe;

    if (recipe == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: _error != null ? Text(l.recipeNotFound) : const CircularProgressIndicator(),
        ),
      );
    }

    final card = recipe.card;
    final text = Theme.of(context).textTheme;
    final canFavorite = card.isPublished || _isMine;

    return Scaffold(
      appBar: AppBar(
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              switch (v) {
                case 'edit':
                  await context.push('/recipe/${card.id}/edit');
                  _load();
                case 'fork':
                  _fork();
                case 'delete':
                  _delete();
              }
            },
            itemBuilder: (_) => [
              if (_isMine) PopupMenuItem(value: 'edit', child: Text(l.edit)),
              PopupMenuItem(value: 'fork', child: Text(l.forkAction)),
              if (_isMine) PopupMenuItem(value: 'delete', child: Text(l.delete)),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: pageInsets(context, top: 16, bottom: 56),
          children: [
            if (!card.isPublished) ...[
              Text(l.draftBanner, style: PaperType.literata(text.bodySmall, style: FontStyle.italic)),
              const SizedBox(height: 12),
            ],
            if (card.coverPhotoPath != null) ...[
              ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(2)),
                child: AspectRatio(aspectRatio: 4 / 3, child: StorageImage(card.coverPhotoPath)),
              ),
              const SizedBox(height: 20),
            ],
            IndexCard(
              heading: Text(card.title, style: PaperType.recipeTitle(compact: IndexCard.isCompact(context))),
              children: [
                _AuthorRow(card: card),
                if (recipe.parent != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        alignment: Alignment.centerLeft,
                      ),
                      onPressed: () => context.push('/recipe/${recipe.parent!.id}'),
                      icon: const Icon(Icons.call_split, size: 16),
                      label: Text(
                        l.basedOn(recipe.parent!.title, recipe.parent!.authorDisplayName),
                        style: text.bodySmall!.copyWith(
                          color: Paper.ink,
                          decoration: TextDecoration.underline,
                          decorationColor: Paper.ink,
                        ),
                      ),
                    ),
                  ),
                if (card.description?.isNotEmpty == true) ...[
                  const SizedBox(height: 12),
                  Text(card.description!, style: PaperType.literata(text.bodyLarge, style: FontStyle.italic)),
                ],
                if (card.forkNote?.isNotEmpty == true) ...[
                  const SizedBox(height: 12),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(
                        text: '${l.whatChanged}: ',
                        style: PaperType.literata(text.bodyLarge, weight: FontWeight.w600),
                      ),
                      TextSpan(text: card.forkNote!),
                    ]),
                    style: text.bodyLarge,
                  ),
                ],
                const SizedBox(height: 24),
                _IngredientsSection(
                  recipe: recipe,
                  servings: _servings ?? card.servings,
                  onServings: (s) => setState(() => _servings = s),
                ),
                if (recipe.steps.isNotEmpty) ...[
                  const SizedBox(height: 32),
                  _StepsSection(steps: recipe.steps),
                ],
              ],
            ),
            const SizedBox(height: 12),
            // Understated, below the card: what you do with a recipe.
            // (Shifted so the first label lines up with the card's edge.)
            Transform.translate(
              offset: const Offset(-10, 0),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                runSpacing: 0,
                children: [
                  if (canFavorite)
                    Semantics(
                      toggled: recipe.isFavorite,
                      child: TextButton.icon(
                        onPressed: () => _run(() => _repo.setFavorite(card.id, !recipe.isFavorite)),
                        icon: Icon(recipe.isFavorite ? Icons.favorite : Icons.favorite_border, size: 20),
                        label: Text(l.favorite),
                      ),
                    ),
                  if (card.isPublished) ...[
                    Semantics(
                      toggled: recipe.cookedByMe,
                      child: TextButton.icon(
                        onPressed: () => _run(() => _repo.setCooked(card.id, !recipe.cookedByMe)),
                        icon: Icon(
                          recipe.cookedByMe ? Icons.check_box : Icons.check_box_outline_blank,
                          size: 20,
                        ),
                        label: Text(recipe.cookedByMe ? l.cookedItDone : l.cookedIt),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(l.cookedCount(card.cookedCount), style: text.bodySmall),
                    ),
                  ],
                ],
              ),
            ),
            if (recipe.forks.isNotEmpty) ...[
              const SizedBox(height: 32),
              SectionHeading(l.variations(recipe.forks.length)),
              const SizedBox(height: 4),
              for (final (i, f) in recipe.forks.indexed) ...[
                if (i > 0) const Divider(),
                PaperTap(
                  onTap: () => context.push('/recipe/${f.id}'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(f.title, style: PaperType.recipeTitleInList),
                        Text(f.authorDisplayName, style: text.bodySmall),
                        if (f.forkNote?.isNotEmpty == true)
                          Text(
                            f.forkNote!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: PaperType.literata(text.bodyMedium, style: FontStyle.italic),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
            if (card.isPublished) ...[
              const SizedBox(height: 32),
              _CommentsSection(
                comments: _comments,
                recipeAuthorId: card.authorId,
                onAdd: (text) => _run(() => _repo.addComment(card.id, text)),
                onDelete: (c) => _run(() => _repo.deleteComment(c.id)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AuthorRow extends StatelessWidget {
  const _AuthorRow({required this.card});

  final RecipeCard card;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: PaperTap(
        onTap: () => context.push('/user/${card.authorId}'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: Text(
                card.authorDisplayName,
                style: PaperType.literata(
                  Theme.of(context).textTheme.bodyMedium,
                  style: FontStyle.italic,
                  color: Paper.pencil,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Category and the servings scaler, quietly, then the ingredients written
/// on the card's blue rules.
class _IngredientsSection extends StatelessWidget {
  const _IngredientsSection({required this.recipe, required this.servings, required this.onServings});

  final RecipeDetail recipe;
  final int servings;
  final ValueChanged<int> onServings;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final quiet = Theme.of(context).textTheme.bodySmall!;
    final ruled = PaperType.ruled;
    final kind = recipe.card.kind == RecipeKind.sweet ? l.kindSweet : l.kindSavoury;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(child: SectionHeading(l.ingredients)),
            Text(kind, style: PaperType.literata(quiet, style: FontStyle.italic)),
          ],
        ),
        Row(children: [
          Flexible(child: Text(l.forPeople(servings), style: quiet)),
          const SizedBox(width: 4),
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
        ]),
        RuledLines(
          style: ruled,
          bleed: IndexCard.insetOf(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final ing in recipe.ingredients)
                // A dash column, so a wrapped line reads as one ingredient.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 18,
                      child: ExcludeSemantics(
                        child: RuledText('–', style: ruled.copyWith(color: Paper.pencil)),
                      ),
                    ),
                    Expanded(
                      child: RuledText(
                        scaleIngredientLine(ing.line, recipe.card.servings, servings),
                        style: ruled,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The method: numbered, because the steps are a sequence.
class _StepsSection extends StatelessWidget {
  const _StepsSection({required this.steps});

  final List<RecipeStep> steps;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final step = PaperType.step;
    final number = PaperType.literata(step, weight: FontWeight.w600, color: Paper.ink);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(l.steps),
        const SizedBox(height: 8),
        for (final (i, s) in steps.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 34, child: Text('${i + 1}.', style: number)),
                Expanded(child: Text(s.body, style: step)),
              ],
            ),
          ),
      ],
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
  final Future<void> Function(String) onAdd;
  final Future<void> Function(Comment) onDelete;

  @override
  State<_CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends State<_CommentsSection> {
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    setState(() => _sending = true);
    await widget.onAdd(body);
    _text.clear();
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final myId = Repository.instance.myId;
    final canModerate = widget.recipeAuthorId == myId;

    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(l.comments(widget.comments.length)),
        const SizedBox(height: 4),
        for (final c in widget.comments) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.authorDisplayName,
                        style: PaperType.literata(text.bodyMedium, weight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(c.body, style: text.bodyLarge),
                    ],
                  ),
                ),
                if (c.authorId == myId || canModerate)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20, color: Paper.pencil),
                    tooltip: l.delete,
                    onPressed: () async {
                      if (await confirm(context, l.deleteCommentConfirm)) widget.onDelete(c);
                    },
                  ),
              ],
            ),
          ),
          const Divider(),
        ],
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _text,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: l.addComment),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: l.addComment,
              onPressed: _sending ? null : _send,
              style: IconButton.styleFrom(foregroundColor: Paper.ink),
              icon: const Icon(Icons.send_outlined),
            ),
          ],
        ),
      ],
    );
  }
}
