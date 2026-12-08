import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repository.dart';

/// The signed-in person's profile, for the My recipes tab. Null until loaded.
final myProfile = ValueNotifier<Profile?>(null);

Future<void> reloadMyProfile() async {
  try {
    myProfile.value = await Repository.instance.profile(Repository.instance.myId);
  } catch (e) {
    debugPrint('Could not load my profile: $e');
  }
}

/// What the My recipes tab and page are called: my name, or [fallback]
/// ("My recipes") until my profile loads or if I have no name.
String myRecipesTitle(Profile? me, String fallback) {
  final name = me?.displayName.trim() ?? '';
  return name.isEmpty ? fallback : name;
}

/// Bumped whenever a recipe is saved or deleted, so lists can reload.
final recipesChanged = ValueNotifier<int>(0);

void notifyRecipesChanged() => recipesChanged.value++;

/// Bumped whenever I follow or stop following someone, so Friends' recipes
/// and the list of people can reload.
final followsChanged = ValueNotifier<int>(0);

/// Follows or stops following [userId], then tells the lists.
Future<void> setFollowing(String userId, bool follow) async {
  await Repository.instance.setFollowing(userId, follow);
  followsChanged.value++;
}
