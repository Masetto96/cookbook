import 'package:cookbook/data/models.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

/// A repository where what is mine has been hidden by the moderator.
class _HiddenRepo extends FakeRepository {
  _HiddenRepo(this.reason);

  final String? reason;

  @override
  Future<RecipeDetail> recipe(String id) async {
    final d = await super.recipe(id);
    return RecipeDetail(
      card: d.card.withHiddenReason(reason),
      ingredients: d.ingredients,
      steps: d.steps,
      parent: d.parent,
      forks: d.forks,
      isFavorite: d.isFavorite,
    );
  }

  @override
  Future<List<Comment>> comments(String recipeId) async => [
        for (final c in await super.comments(recipeId))
          if (c.authorId == myId) c.withHiddenReason(reason) else c,
      ];

  @override
  Future<Profile> profile(String id) async {
    final p = await super.profile(id);
    if (id != myId) return p;
    return Profile(id: p.id, username: p.username, displayName: 'Cook', hiddenReason: reason);
  }
}

AppLocalizations get _l => lookupAppLocalizations(const Locale('en'));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    myProfile.value = null;
  });

  Future<void> open(WidgetTester tester, String? reason, String location) async {
    Repository.instance = _HiddenRepo(reason);
    await pumpNotebook(tester, location: location);
  }

  testWidgets('my hidden recipe shows the note with the reason', (tester) async {
    await open(tester, 'spam', '/recipe/r5');
    expect(find.text(_l.hiddenBy(_l.reportReasonSpam)), findsOneWidget);
    expect(find.text(_l.hiddenAppeal), findsOneWidget);
  });

  testWidgets('my hidden comment shows the note under it', (tester) async {
    await open(tester, 'offensive', '/recipe/r1');
    await tester.tap(find.text('2 comments'));
    await tester.pumpAndSettle();
    // r1 is not mine, so the only note is under my comment.
    expect(find.text(_l.hiddenBy(_l.reportReasonOffensive)), findsOneWidget);
    expect(find.text(_l.hiddenAppeal), findsOneWidget);
  });

  testWidgets('my hidden profile asks me to change name or bio', (tester) async {
    await open(tester, 'illegal', '/user/u1');
    expect(find.text(_l.hiddenProfile), findsOneWidget);
    expect(find.text(_l.hiddenBy(_l.reportReasonIllegal)), findsOneWidget);
  });

  testWidgets('unknown reason falls back to other', (tester) async {
    await open(tester, 'something-new', '/recipe/r5');
    expect(find.text(_l.hiddenBy(_l.reportReasonOther)), findsOneWidget);
  });

  testWidgets('nothing hidden: no note', (tester) async {
    await open(tester, null, '/recipe/r5');
    expect(find.textContaining('Hidden by the moderator'), findsNothing);
  });
}
