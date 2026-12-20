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
import 'widgets/recipe_icon.dart';
import 'widgets/dialogs.dart';
import 'widgets/hidden_note.dart';
import 'widgets/hug_icon.dart';
import 'widgets/paper.dart';
import 'widgets/report_dialog.dart';
import 'widgets/tag_words.dart';

/// Someone's page: their drawing, name and a few words on the left page,
/// their recipes on the right. Your own (opened from My recipes, which
/// already lists your recipes) has your settings on the right instead: the
/// app's language, your password, signing out. Changes to your page are
/// written on both pages, not in a dialog.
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
        // My recipes are on the My recipes tab: not listed again here.
        _isMe ? Future.value(const <RecipeCard>[]) : repo.recipesBy(widget.userId),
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

    if (_editing) {
      return _ProfileEditor(
        profile: profile,
        onDone: (saved) {
          setState(() => _editing = false);
          if (saved) {
            reloadMyProfile();
            _load();
          }
        },
      );
    }

    final left = _about(profile);
    if (_isMe) {
      final settings = _settings(profile);
      return NotebookPages(
        left: PageScroll(onRefresh: _load, children: left),
        right: PageScroll(children: [const Gap(3), ...settings]),
        phone: PageScroll(onRefresh: _load, children: [...left, const Gap(2), ...settings]),
      );
    }

    final all = _recipes ?? const <RecipeCard>[];
    final recipes = [
      SectionHeading(l.searchRecipes),
      if (all.length >= kFilterFrom)
        ListFilter(key: const ValueKey('list-filter'), controller: _filter, onChanged: (_) => setState(() {})),
      ...recipeLines(
        context,
        filterRecipes(all, _filter.text),
        emptyText: all.isNotEmpty ? l.noFilterResults : l.noRecipes,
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
      if (_isMe && profile.hiddenReason != null) HiddenNote(reason: profile.hiddenReason!, what: HiddenWhat.profile),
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
        // Quiet and last: rarely needed, never in the way.
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => reportWithDialog(context, ReportKind.profile, profile.id, title: l.reportProfile),
            style: TextButton.styleFrom(foregroundColor: n.pencil, textStyle: n.small),
            child: Text(l.reportProfile),
          ),
        ),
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
      ],
    ];
  }

  /// My settings: the app's language, my password, signing out.
  List<Widget> _settings(Profile profile) {
    final l = AppLocalizations.of(context);
    return [
      SectionHeading(l.language),
      WordChoice<String>(
        options: [
          for (final loc in AppLocalizations.supportedLocales) (loc.languageCode, languageName(loc.languageCode))
        ],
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
    ];
  }
}

/// Your drawing and ink, name, a few words about you and how you like to
/// cook, written on the page. On a spread, the words and Save on the left
/// page, the drawings and inks on the right; the preview on the left follows
/// every pick. On a phone, Change drawing brings the drawings up in a sheet.
class _ProfileEditor extends StatefulWidget {
  const _ProfileEditor({required this.profile, required this.onDone});

  final Profile profile;

  /// Called with true when saved, false when cancelled.
  final ValueChanged<bool> onDone;

  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<_ProfileEditor> {
  /// The drawings on the right page: bigger than in the sheet, there is room.
  static const _bigChoice = 72.0;

  late final _name = TextEditingController(text: widget.profile.displayName);
  late final _bio = TextEditingController(text: widget.profile.bio ?? '');
  late String _avatarKey = widget.profile.avatarKey;
  late String _avatarColor = widget.profile.avatarColor;
  late final _tastes = {...widget.profile.tasteTags};
  bool _saving = false;
  String? _error;

  /// Whether the phone's sheet of drawings is up.
  bool _sheetOpen = false;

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

  /// Asks once, in plain words; then the account and all of mine go, and the
  /// app signs out (the router takes it to the login page).
  Future<void> _deleteAccount() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!await confirm(context, l.deleteAccountConfirm, confirmLabel: l.deleteAccount)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await Repository.instance.deleteMyAccount();
      messenger.showSnackBar(SnackBar(content: Text(l.deleteAccountDone)));
    } catch (e) {
      debugPrint('Deleting the account failed: $e');
      if (mounted) setState(() => _error = errorMessage(l, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Map<String, String> _inkNames(AppLocalizations l) => {for (final key in avatarColors.keys) key: inkLabel(l, key)};

  /// The drawings and inks, starting from what is picked so far.
  Widget _picker(AppLocalizations l, {required bool preview, double choiceSize = 52}) => AvatarPicker(
        initialKey: _avatarKey,
        initialColor: _avatarColor,
        onChanged: (key, color) => setState(() {
          _avatarKey = key;
          _avatarColor = color;
        }),
        drawingLabel: l.avatarDrawing,
        colorLabel: l.avatarInk,
        previewLabel: l.avatarPreview,
        drawingNames: {for (final k in avatarKeys) k: avatarLabel(l, k)},
        colorNames: _inkNames(l),
        showPreview: preview,
        choiceSize: choiceSize,
      );

  /// The drawing as picked so far, read out as it changes. A key this app
  /// doesn't know is drawn as the fallback, and read out as that too (but
  /// kept as it is, so Save doesn't overwrite it).
  Widget _preview(AppLocalizations l) => Semantics(
        liveRegion: true,
        label: '${l.avatarPreview}: ${avatarLabel(l, knownAvatarKey(_avatarKey))}, '
            '${_inkNames(l)[knownAvatarColor(_avatarColor)]}',
        child: CookAvatar(avatarKey: _avatarKey, colorKey: _avatarColor, size: 96),
      );

  /// On a phone: the drawings and inks in a sheet from the bottom. Each pick
  /// shows on the page at once; Cancel on the page still undoes it.
  Future<void> _pickDrawing() async {
    final l = AppLocalizations.of(context);
    _sheetOpen = true;
    await showModalBottomSheet<void>(
      context: context,
      // Above the notebook: the shell paints its spine over its own pages.
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheet) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _picker(l, preview: true),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(onPressed: () => Navigator.pop(sheet), child: Text(l.avatarDone)),
            ),
          ],
        ),
      ),
    );
    _sheetOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final wide = NotebookLayout.isWide(context);

    // Turned into a spread with the sheet up: the right page has the drawings
    // now. Two pickers at once would each keep their own pick and undo the
    // other's, so the sheet goes.
    if (wide && _sheetOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_sheetOpen) return;
        _sheetOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      });
    }

    final words = [
      PageTitle(l.editProfile),
      SizedBox(
        height: Rules.lines(4),
        child: Row(
          children: [
            if (wide)
              _preview(l)
            else ...[
              GestureDetector(excludeFromSemantics: true, onTap: _pickDrawing, child: _preview(l)),
              const SizedBox(width: 16),
              Flexible(
                child: OutlinedButton(onPressed: _pickDrawing, child: Text(l.avatarChange)),
              ),
            ],
          ],
        ),
      ),
      RuledField(
        controller: _name,
        label: l.displayName,
        textCapitalization: TextCapitalization.words,
      ),
      const Gap(),
      RuledField(controller: _bio, label: l.bio, hint: l.bioHint, minLines: 2, maxLines: null),
      const Gap(),
      SectionHeading(l.tastes),
      WordToggles(
        options: [for (final t in TasteTag.all) (t, tasteTagName(l, t))],
        selected: _tastes,
        onToggle: (t) => setState(() => _tastes.contains(t) ? _tastes.remove(t) : _tastes.add(t)),
      ),
      const Gap(),
      // Quiet and last: rarely needed, never in the way.
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: _saving ? null : _deleteAccount,
          style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
          child: Text(l.deleteAccount),
        ),
      ),
    ];

    final buttons = Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        FilledButton(onPressed: _saving ? null : _save, child: Text(l.save)),
        OutlinedButton(onPressed: _saving ? null : () => widget.onDone(false), child: Text(l.cancel)),
      ],
    );

    // The page is longer than the screen, on a phone and on a spread's left
    // page: Save and Cancel (and what went wrong) stay pinned at its foot.
    final page = Column(
      children: [
        Expanded(child: PageScroll(children: words)),
        _SaveBar(error: _error, buttons: buttons),
      ],
    );

    return NotebookPages(
      left: page,
      right: PageScroll(children: [
        const Gap(3),
        OnRules(child: _picker(l, preview: false, choiceSize: _bigChoice)),
      ]),
      phone: page,
    );
  }
}

/// Save and Cancel, pinned at the foot of the page over the
/// writing that scrolls under it, with what went wrong above them.
class _SaveBar extends StatelessWidget {
  const _SaveBar({required this.error, required this.buttons});

  final String? error;
  final Widget buttons;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    final layout = NotebookLayout.maybeOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: n.paper,
        border: Border(top: BorderSide(color: n.rule)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(layout?.textLeft ?? 54, 10, layout?.textRight ?? 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Plain text: there are no rules here for ErrorLines to sit on.
            if (error != null) ...[
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(error!, style: n.body.copyWith(color: n.error)),
              ),
              const SizedBox(height: 8),
            ],
            buttons,
          ],
        ),
      ),
    );
  }
}
