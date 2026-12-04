import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../config.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'format.dart';
import 'widgets/dialogs.dart';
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
      final (recipe, comments) =
          await (_repo.recipe(widget.recipeId), _repo.comments(widget.recipeId)).wait;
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

  Future<void> _addToCollection() async {
    final l = AppLocalizations.of(context);
    final collections = await _repo.collections();
    if (!mounted) return;
    final choice = await showModalBottomSheet<Object>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(l.addToCollection, style: Theme.of(context).textTheme.titleMedium)),
            for (final c in collections)
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(c.name),
                onTap: () => Navigator.pop(context, c),
              ),
            ListTile(
              leading: const Icon(Icons.add),
              title: Text(l.newCollection),
              onTap: () => Navigator.pop(context, 'new'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;

    Collection? target = choice is Collection ? choice : null;
    if (choice == 'new') {
      final name = await askForText(context, l.newCollection);
      if (name == null || name.isEmpty) return;
      target = await _repo.createCollection(name);
    }
    if (target == null) return;
    await _repo.addToCollection(target.id, widget.recipeId);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.addedToCollection(target.name))));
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
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (card.isPublished || _isMine)
            IconButton(
              tooltip: l.favorite,
              icon: Icon(recipe.isFavorite ? Icons.favorite : Icons.favorite_border),
              onPressed: () => _run(() => _repo.setFavorite(card.id, !recipe.isFavorite)),
            ),
          IconButton(
            tooltip: l.addToCollection,
            icon: const Icon(Icons.bookmark_add_outlined),
            onPressed: _addToCollection,
          ),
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
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 48),
              children: [
                if (card.coverPhotoPath != null)
                  AspectRatio(aspectRatio: 16 / 10, child: StorageImage(card.coverPhotoPath)),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!card.isPublished)
                        Card(
                          color: theme.colorScheme.secondaryContainer,
                          child: ListTile(
                            leading: const Icon(Icons.lock_outline),
                            title: Text(l.draftBanner),
                          ),
                        ),
                      Text(card.title, style: theme.textTheme.headlineSmall),
                      const SizedBox(height: 8),
                      _AuthorRow(card: card),
                      if (recipe.parent != null) ...[
                        const SizedBox(height: 8),
                        InkWell(
                          onTap: () => context.push('/recipe/${recipe.parent!.id}'),
                          child: Row(children: [
                            const Icon(Icons.call_split, size: 16),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                l.basedOn(recipe.parent!.title, recipe.parent!.authorDisplayName),
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(decoration: TextDecoration.underline),
                              ),
                            ),
                          ]),
                        ),
                      ],
                      if (card.forkNote?.isNotEmpty == true) ...[
                        const SizedBox(height: 8),
                        Text(l.whatChanged, style: theme.textTheme.labelLarge),
                        Text(card.forkNote!),
                      ],
                      if (card.description?.isNotEmpty == true) ...[
                        const SizedBox(height: 16),
                        Text(card.description!, style: theme.textTheme.bodyLarge),
                      ],
                      const SizedBox(height: 16),
                      _InfoChips(card: card),
                      const SizedBox(height: 24),
                      _IngredientsSection(
                        recipe: recipe,
                        servings: _servings ?? card.servings,
                        onServings: (s) => setState(() => _servings = s),
                      ),
                      const SizedBox(height: 24),
                      _StepsSection(steps: recipe.steps),
                      const SizedBox(height: 24),
                      if (card.isPublished)
                        Row(children: [
                          FilledButton.tonalIcon(
                            onPressed: () => _run(() => _repo.setCooked(card.id, !recipe.cookedByMe)),
                            icon: Icon(recipe.cookedByMe ? Icons.check : Icons.soup_kitchen_outlined),
                            label: Text(recipe.cookedByMe ? l.cookedItDone : l.cookedIt),
                          ),
                          const SizedBox(width: 12),
                          Text(l.cookedCount(card.cookedCount)),
                        ]),
                      if (recipe.forks.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        Text(l.variations(recipe.forks.length), style: theme.textTheme.titleMedium),
                        for (final f in recipe.forks)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.call_split),
                            title: Text(f.title),
                            subtitle: Text(
                              [f.authorDisplayName, if (f.forkNote?.isNotEmpty == true) f.forkNote!]
                                  .join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => context.push('/recipe/${f.id}'),
                          ),
                      ],
                      if (card.isPublished) ...[
                        const SizedBox(height: 24),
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
              ],
            ),
          ),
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
    return InkWell(
      onTap: () => context.push('/user/${card.authorId}'),
      child: Row(children: [
        Avatar(path: card.authorAvatarPath, name: card.authorDisplayName, radius: 14),
        const SizedBox(width: 8),
        Text(card.authorDisplayName),
      ]),
    );
  }
}

class _InfoChips extends StatelessWidget {
  const _InfoChips({required this.card});

  final RecipeCard card;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (card.prepMinutes != null && card.prepMinutes! > 0)
          Chip(
            avatar: const Icon(Icons.timer_outlined, size: 18),
            label: Text('${l.prep} ${formatMinutes(l, card.prepMinutes!)}'),
          ),
        if (card.cookMinutes != null && card.cookMinutes! > 0)
          Chip(
            avatar: const Icon(Icons.local_fire_department_outlined, size: 18),
            label: Text('${l.cook} ${formatMinutes(l, card.cookMinutes!)}'),
          ),
        Chip(
          avatar: const Icon(Icons.translate, size: 18),
          label: Text(AppConfig.recipeLanguages[card.language] ?? card.language),
        ),
        for (final t in card.tags) Chip(label: Text('#$t')),
      ],
    );
  }
}

class _IngredientsSection extends StatelessWidget {
  const _IngredientsSection({required this.recipe, required this.servings, required this.onServings});

  final RecipeDetail recipe;
  final int servings;
  final ValueChanged<int> onServings;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    String? lastSection;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(child: Text(l.ingredients, style: theme.textTheme.titleLarge)),
          IconButton(
            onPressed: servings > 1 ? () => onServings(servings - 1) : null,
            icon: const Icon(Icons.remove_circle_outline),
          ),
          Text(l.servingsCount(servings)),
          IconButton(
            onPressed: servings < 100 ? () => onServings(servings + 1) : null,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ]),
        for (final ing in recipe.ingredients) ...[
          if (ing.section != null && ing.section != lastSection)
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text((lastSection = ing.section)!, style: theme.textTheme.titleSmall),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 96,
                  child: Text(
                    _amount(l, ing),
                    style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  child: Text(
                    [ing.name, if (ing.note?.isNotEmpty == true) ing.note!].join(', '),
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _amount(AppLocalizations l, Ingredient ing) {
    final q = scaleQuantity(ing.quantity, recipe.card.servings, servings);
    if (q == null) return l.toTaste;
    return [formatQuantity(q, ing.unit), unitLabel(l, ing.unit)].where((s) => s.isNotEmpty).join(' ');
  }
}

class _StepsSection extends StatelessWidget {
  const _StepsSection({required this.steps});

  final List<RecipeStep> steps;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    String? lastSection;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.steps, style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        for (final (i, step) in steps.indexed) ...[
          if (step.section != null && step.section != lastSection)
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text((lastSection = step.section)!, style: theme.textTheme.titleSmall),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(radius: 14, child: Text('${i + 1}')),
                const SizedBox(width: 12),
                Expanded(child: Text(step.body, style: theme.textTheme.bodyLarge)),
              ],
            ),
          ),
        ],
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.comments(widget.comments.length), style: Theme.of(context).textTheme.titleMedium),
        for (final c in widget.comments)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(c.authorDisplayName),
            subtitle: Text(c.body),
            trailing: (c.authorId == myId || canModerate)
                ? IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: l.delete,
                    onPressed: () async {
                      if (await confirm(context, l.deleteCommentConfirm)) widget.onDelete(c);
                    },
                  )
                : null,
          ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _text,
              minLines: 1,
              maxLines: 4,
              decoration: InputDecoration(hintText: l.addComment, border: const OutlineInputBorder()),
            ),
          ),
          IconButton(onPressed: _sending ? null : _send, icon: const Icon(Icons.send)),
        ]),
      ],
    );
  }
}
