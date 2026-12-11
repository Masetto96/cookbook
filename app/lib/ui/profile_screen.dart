import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'language_names.dart';
import 'recipe_list.dart';
import 'session.dart';
import 'tag_names.dart';
import 'theme.dart';
import 'widgets/cook_avatar.dart';
import 'widgets/dialogs.dart';
import 'widgets/hug_icon.dart';
import 'widgets/paper.dart';
import 'widgets/tag_words.dart';

/// Someone's page: their drawing, name and a few words on the left page,
/// their recipes on the right. Your own (opened from My recipes) also lets
/// you change your page, the app's language, and sign out. Changes are written on the page itself, not in a dialog.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.userId});

  final String userId;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Profile? _profile;
  List<RecipeCard>? _recipes;
  Object? _error;

  /// Whether I follow them (not asked on my own page).
  bool _following = false;
  bool _editing = false;
  final _filter = TextEditingController();

  bool get _isMe => widget.userId == Repository.instance.myId;

  late Future<bool> _hasPassword = _askHasPassword();

  Future<bool> _askHasPassword() => Repository.instance.hasPassword().catchError((_) => false);

  @override
  void initState() {
    super.initState();
    recipesChanged.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(ProfileScreen old) {
    super.didUpdateWidget(old);
    if (old.userId != widget.userId) {
      _filter.clear();
      _load();
    }
  }

  @override
  void dispose() {
    recipesChanged.removeListener(_load);
    _filter.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final repo = Repository.instance;
      final (profile, recipes, following) = await (
        repo.profile(widget.userId),
        repo.recipesBy(widget.userId),
        _isMe ? Future.value(false) : repo.isFollowing(widget.userId),
      ).wait;
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _recipes = recipes;
        _following = following;
        _error = null;
      });
      // A short list has no filter line: nothing may stay hidden behind it.
      if (recipes.length < kFilterFrom) _filter.clear();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _setLanguage(String code) async {
    try {
      await Repository.instance.updateMyProfile(preferredLocale: code);
      appLocale.value = Locale(code);
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final profile = _profile;

    if (profile == null) {
      final line = _error != null ? PencilNote(l.genericError) : const LoadingLine();
      return NotebookPages(
        left: PageScroll(children: [line]),
        right: const PageScroll(children: []),
      );
    }

    final left = _editing
        ? [
            _ProfileEditor(
              profile: profile,
              onDone: (saved) {
                setState(() => _editing = false);
                if (saved) {
                  reloadMyProfile();
                  _load();
                }
              },
            ),
          ]
        : _about(profile);

    final all = _recipes ?? const <RecipeCard>[];
    final recipes = [
      SectionHeading(l.searchRecipes),
      if (all.length >= kFilterFrom)
        ListFilter(key: const ValueKey('list-filter'), controller: _filter, onChanged: (_) => setState(() {})),
      ...recipeLines(
        context,
        filterRecipes(all, _filter.text),
        emptyText: all.isNotEmpty ? l.noFilterResults : (_isMe ? l.noOwnRecipes : l.noRecipes),
        showAuthor: false,
        onReturn: _load,
      ),
    ];

    return NotebookPages(
      left: PageScroll(onRefresh: _load, children: left),
      right: PageScroll(children: [const Gap(3), ...recipes]),
      phone: PageScroll(onRefresh: _load, children: [...left, const Gap(2), ...recipes]),
    );
  }

  List<Widget> _about(Profile profile) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    return [
      SizedBox(
        height: Rules.lines(3),
        child: Align(
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: CookAvatar(avatarKey: profile.avatarKey, colorKey: profile.avatarColor, size: 76),
          ),
        ),
      ),
      PageTitle(profile.displayName, gap: false),
      Lines('@${profile.username}', style: n.small),
      if (profile.bio?.isNotEmpty == true) ...[const Gap(), Lines(profile.bio!)],
      if (profile.tasteTags.isNotEmpty) ...[
        const Gap(),
        TagWords([for (final t in profile.tasteTags) tasteTagName(l, t)]),
      ],
      if (!_isMe) ...[
        const Gap(),
        Align(
          alignment: Alignment.centerLeft,
          child: FollowButton(
            following: _following,
            name: profile.displayName,
            onChanged: (follow) async {
              try {
                await setFollowing(profile.id, follow);
                if (mounted) setState(() => _following = follow);
              } catch (e) {
                if (mounted) showError(context, e);
                rethrow;
              }
            },
          ),
        ),
        if (!_following) Lines(l.followHint(profile.displayName), style: n.small),
      ],
      if (_isMe) ...[
        const Gap(),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => setState(() => _editing = true),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(l.editProfile),
          ),
        ),
        const Gap(2),
        SectionHeading(l.language),
        WordChoice<String>(
          options: [for (final loc in AppLocalizations.supportedLocales) (loc.languageCode, languageName(loc.languageCode))],
          selected: profile.preferredLocale,
          onSelected: _setLanguage,
        ),
        const Gap(),
        Align(
          alignment: Alignment.centerLeft,
          child: Transform.translate(
            offset: const Offset(-10, 0),
            child: FutureBuilder<bool>(
              future: _hasPassword,
              builder: (context, snap) => TextButton.icon(
                onPressed: () async {
                  await context.push('/password');
                  if (mounted) setState(() => _hasPassword = _askHasPassword());
                },
                icon: const Icon(Icons.key_outlined, size: 18),
                label: Text(snap.data == true ? l.passwordChange : l.passwordSet),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Transform.translate(
            offset: const Offset(-10, 0),
            child: TextButton.icon(
              onPressed: () => Supabase.instance.client.auth.signOut(),
              icon: const Icon(Icons.logout, size: 18),
              label: Text(l.signOut),
            ),
          ),
        ),
      ],
    ];
  }
}

/// Your drawing and ink, name, a few words about you and how you like to
/// cook, written on the page.
class _ProfileEditor extends StatefulWidget {
  const _ProfileEditor({required this.profile, required this.onDone});

  final Profile profile;

  /// Called with true when saved, false when cancelled.
  final ValueChanged<bool> onDone;

  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<_ProfileEditor> {
  late final _name = TextEditingController(text: widget.profile.displayName);
  late final _bio = TextEditingController(text: widget.profile.bio ?? '');
  late String _avatarKey = widget.profile.avatarKey;
  late String _avatarColor = widget.profile.avatarColor;
  late final _tastes = {...widget.profile.tasteTags};
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = l.required);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await Repository.instance.updateMyProfile(
        displayName: name,
        bio: _bio.text.trim(),
        avatarKey: _avatarKey,
        avatarColor: _avatarColor,
        tasteTags: [
          for (final t in TasteTag.all)
            if (_tastes.contains(t)) t
        ],
      );
      widget.onDone(true);
    } catch (e) {
      debugPrint('Saving the profile failed: $e');
      if (mounted) setState(() => _error = errorMessage(l, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageTitle(l.editProfile),
        OnRules(
          child: AvatarPicker(
            initialKey: _avatarKey,
            initialColor: _avatarColor,
            onChanged: (key, color) {
              _avatarKey = key;
              _avatarColor = color;
            },
            drawingLabel: l.avatarDrawing,
            colorLabel: l.avatarInk,
            previewLabel: l.avatarPreview,
            drawingNames: {
              'spoon': l.avatarSpoon,
              'whisk': l.avatarWhisk,
              'moka': l.avatarMoka,
              'lemon': l.avatarLemon,
              'garlic': l.avatarGarlic,
            },
            colorNames: {
              'ink': l.inkInk,
              'tomato': l.inkTomato,
              'basil': l.inkBasil,
              'saffron': l.inkSaffron,
              'plum': l.inkPlum,
              'olive': l.inkOlive,
            },
          ),
        ),
        const Gap(),
        RuledField(
          controller: _name,
          label: l.displayName,
          textCapitalization: TextCapitalization.words,
        ),
        const Gap(),
        RuledField(controller: _bio, label: l.bio, hint: l.bioHint, minLines: 2, maxLines: null),
        const Gap(),
        SectionHeading(l.tastes),
        PencilNote(l.tastesHelper),
        WordToggles(
          options: [for (final t in TasteTag.all) (t, tasteTagName(l, t))],
          selected: _tastes,
          onToggle: (t) => setState(() => _tastes.contains(t) ? _tastes.remove(t) : _tastes.add(t)),
        ),
        if (_error != null) Lines(_error!, style: n.body.copyWith(color: n.error)),
        const Gap(),
        OnRules(
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton(onPressed: _saving ? null : _save, child: Text(l.save)),
              OutlinedButton(onPressed: _saving ? null : () => widget.onDone(false), child: Text(l.cancel)),
            ],
          ),
        ),
      ],
    );
  }
}
