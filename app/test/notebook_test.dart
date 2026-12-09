import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations_en.dart';
import 'package:cookbook/l10n/app_localizations_it.dart';
import 'package:cookbook/ui/notebook_shell.dart';
import 'package:cookbook/ui/widgets/dialogs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('the word filter error names the refused word', () {
    const refused = PostgrestException(message: 'banned_word', code: 'P0001', details: 'parola');
    expect(bannedWordOf(refused), 'parola');
    expect(errorMessage(AppLocalizationsEn(), refused), "«parola» isn't allowed here. Please rephrase.");
    expect(errorMessage(AppLocalizationsIt(), refused), contains('«parola»'));

    // Without the word, a general message; other errors stay generic.
    const noWord = PostgrestException(message: 'banned_word', code: 'P0001');
    expect(errorMessage(AppLocalizationsEn(), noWord), AppLocalizationsEn().bannedWordGeneric);
    const other = PostgrestException(message: 'duplicate key', code: '23505');
    expect(bannedWordOf(other), isNull);
    expect(errorMessage(AppLocalizationsEn(), other), AppLocalizationsEn().genericError);
    expect(errorMessage(AppLocalizationsEn(), StateError('x')), AppLocalizationsEn().genericError);
  });

  test('each location opens its bookmark tab', () {
    expect(NotebookShell.tabFor('/mine', 'me'), NotebookTab.mine);
    expect(NotebookShell.tabFor('/friends', 'me'), NotebookTab.friends);
    // The list of people to follow is opened from Friends.
    expect(NotebookShell.tabFor('/people', 'me'), NotebookTab.friends);
    expect(NotebookShell.tabFor('/search', 'me'), NotebookTab.search);
    expect(NotebookShell.tabFor('/favorites', 'me'), NotebookTab.favorites);
    expect(NotebookShell.tabFor('/new', 'me'), NotebookTab.newRecipe);
    expect(NotebookShell.tabFor('/new/write', 'me'), NotebookTab.newRecipe);
    // My own page is opened from My recipes.
    expect(NotebookShell.tabFor('/me', 'me'), NotebookTab.mine);
    expect(NotebookShell.tabFor('/user/me', 'me'), NotebookTab.mine);
    expect(NotebookShell.tabFor('/about', 'me'), NotebookTab.about);
    // Inside the notebook (a recipe, someone else): the last tab stays open.
    expect(NotebookShell.tabFor('/recipe/r1', 'me'), isNull);
    expect(NotebookShell.tabFor('/user/someone', 'me'), isNull);
    // The shut notebook has no tab open.
    expect(NotebookShell.tabFor('/', 'me'), isNull);
  });

  test('the app opens on the front cover; What is this? is the back cover', () {
    expect(NotebookShell.faceFor('/'), NotebookFace.front);
    expect(NotebookShell.faceFor('/about'), NotebookFace.back);
    for (final path in ['/mine', '/friends', '/people', '/search', '/recipe/r1', '/user/u2', '/new']) {
      expect(NotebookShell.faceFor(path), NotebookFace.open, reason: path);
    }
  });

  test('the tabs, top to bottom', () {
    expect(NotebookTab.values.first, NotebookTab.search);
    expect(NotebookTab.values, [
      NotebookTab.search,
      NotebookTab.mine,
      NotebookTab.friends,
      NotebookTab.favorites,
      NotebookTab.newRecipe,
      NotebookTab.about,
    ]);
    expect(NotebookTab.values.last, NotebookTab.about);
  });
}
