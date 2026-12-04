import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'widgets/dialogs.dart';
import 'recipe_list.dart';
import 'theme.dart';
import 'widgets/paper.dart';
import 'widgets/storage_image.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(appBar: AppBar(), body: ProfileView(userId: userId));
  }
}

/// Profile header + the person's recipes. On your own profile it also shows
/// drafts and lets you edit your name, bio, photo and app language.
class ProfileView extends StatefulWidget {
  const ProfileView({super.key, required this.userId});

  final String userId;

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  late Future<(Profile, List<RecipeCard>)> _data;

  bool get _isMe => widget.userId == Repository.instance.myId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    setState(() {
      _data = (
        Repository.instance.profile(widget.userId),
        Repository.instance.recipesBy(widget.userId),
      ).wait;
    });
  }

  Future<void> _edit(Profile p, {bool name = false, bool bio = false}) async {
    final l = AppLocalizations.of(context);
    final value = await askForText(
      context,
      name ? l.displayName : l.bio,
      initial: (name ? p.displayName : p.bio) ?? '',
    );
    if (value == null) return;
    if (name && value.isEmpty) return;
    await Repository.instance.updateMyProfile(
      displayName: name ? value : null,
      bio: bio ? value : null,
    );
    _load();
  }

  Future<void> _changeAvatar() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      imageQuality: 85,
    );
    if (file == null) return;
    final path = await Repository.instance.uploadPhoto(
      await file.readAsBytes(),
      folder: 'avatars',
      extension: file.name.split('.').last,
    );
    await Repository.instance.updateMyProfile(avatarPath: path);
    _load();
  }

  Future<void> _setLanguage(String code) async {
    await Repository.instance.updateMyProfile(preferredLocale: code);
    appLocale.value = Locale(code);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FutureBuilder(
      future: _data,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text(l.genericError));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final (profile, recipes) = snap.data!;
        final text = Theme.of(context).textTheme;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: pageInsets(context, top: 20, bottom: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: _isMe ? _changeAvatar : null,
                    child: Avatar(path: profile.avatarPath, name: profile.displayName, radius: 32),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InkWell(
                          onTap: _isMe ? () => _edit(profile, name: true) : null,
                          child: Text(profile.displayName, style: text.headlineSmall),
                        ),
                        Text('@${profile.username}', style: text.bodySmall),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: _isMe ? () => _edit(profile, bio: true) : null,
                          child: Text(
                            profile.bio?.isNotEmpty == true
                                ? profile.bio!
                                : (_isMe ? l.addBio : ''),
                            style: profile.bio?.isNotEmpty == true
                                ? text.bodyMedium
                                : PaperType.literata(
                                    text.bodyMedium,
                                    style: FontStyle.italic,
                                    color: Paper.pencil,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isMe)
                    PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'logout') {
                          await Supabase.instance.client.auth.signOut();
                        } else {
                          await _setLanguage(v);
                        }
                      },
                      itemBuilder: (_) => [
                        for (final loc in AppLocalizations.supportedLocales)
                          CheckedPopupMenuItem(
                            value: loc.languageCode,
                            checked: profile.preferredLocale == loc.languageCode,
                            child: Text(_languageName(loc.languageCode)),
                          ),
                        const PopupMenuDivider(),
                        PopupMenuItem(value: 'logout', child: Text(l.signOut)),
                      ],
                    ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: RecipeList(
                recipes: recipes,
                emptyText: _isMe ? l.noOwnRecipes : l.noRecipes,
                onReturn: _load,
                // On the "Me" tab the list scrolls under the "new recipe" button.
                bottomPadding: _isMe ? 96 : 32,
              ),
            ),
          ],
        );
      },
    );
  }

  static String _languageName(String code) => const {
        'it': 'Italiano',
        'en': 'English',
        'es': 'Español',
        'de': 'Deutsch',
        'fr': 'Français',
        'el': 'Ελληνικά',
      }[code] ??
      code;
}
