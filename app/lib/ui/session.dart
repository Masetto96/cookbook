import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repository.dart';

/// The signed-in person's profile, for the My recipes tab. Null until loaded.
final myProfile = ValueNotifier<Profile?>(null);

/// True when my profile could not be loaded (offline, a server error). While
/// [myProfile] is null and this is false, my profile is still loading.
final myProfileFailed = ValueNotifier<bool>(false);

/// Whether my profile is still on its way: my tab and page show a skeleton.
bool get myProfileLoading => myProfile.value == null && !myProfileFailed.value;

/// How long my tab and page wait as a skeleton before they say "My recipes"
/// instead. My profile still shows if it arrives later.
const myProfilePatience = Duration(seconds: 10);

Future<void> reloadMyProfile() async {
  myProfileFailed.value = false;
  final slow = Timer(myProfilePatience, () => myProfileFailed.value = true);
  try {
    myProfile.value = await Repository.instance.profile(Repository.instance.myId);
    myProfileFailed.value = false;
  } catch (e) {
    debugPrint('Could not load my profile: $e');
    myProfileFailed.value = true;
  } finally {
    slow.cancel();
  }
}

/// What the My recipes tab and page are called: my name, or [fallback]
/// ("My recipes") if my profile could not load or I have no name.
String myRecipesTitle(Profile? me, String fallback) {
  final name = me?.displayName.trim() ?? '';
  return name.isEmpty ? fallback : name;
}

/// Bumped whenever a recipe is saved or deleted, so lists can reload.
final recipesChanged = ValueNotifier<int>(0);

void notifyRecipesChanged() => recipesChanged.value++;

/// Bumped whenever I follow or stop following someone, so Friends
/// and the list of people can reload.
final followsChanged = ValueNotifier<int>(0);

/// Follows or stops following [userId], then tells the lists.
Future<void> setFollowing(String userId, bool follow) async {
  await Repository.instance.setFollowing(userId, follow);
  followsChanged.value++;
}
