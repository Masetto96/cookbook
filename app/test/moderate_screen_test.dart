import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

AppLocalizations get _l => lookupAppLocalizations(const Locale('en'));

void main() {
  late FakeRepository repo;

  setUp(() {
    Repository.instance = repo = FakeRepository();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> open(WidgetTester tester, String query) =>
      pumpNotebook(tester, location: '/moderate?$query', signedIn: () => false);

  testWidgets('opening the page only reads', (tester) async {
    await open(tester, 't=x&a=hide');
    expect(repo.moderationReads, ['x']);
    expect(repo.moderations, isEmpty);
    expect(find.text('Soup'), findsOneWidget);
  });

  testWidgets('hide needs a tap and sends the picked reason', (tester) async {
    repo.moderationAnswer = const ModerationReport(kind: 'recipe', excerpt: 'Soup', authorName: 'Ann', reason: 'offensive');
    await open(tester, 't=x&a=hide');
    await tester.tap(find.text(_l.moderateHide));
    await tester.pump();
    // A second tap while the first is on its way sends nothing more.
    await tester.tap(find.text(_l.moderateHide), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(repo.moderations, [(token: 'x', action: 'hide', reason: 'offensive')]);
    expect(find.text(_l.moderateDone), findsOneWidget);
  });

  testWidgets('the reason can be changed before hiding', (tester) async {
    await open(tester, 't=x&a=hide');
    await tester.tap(find.text(_l.reportReasonSpam));
    await tester.pump();
    await tester.tap(find.text(_l.moderateHide));
    await tester.pumpAndSettle();
    expect(repo.moderations.single.reason, 'spam');
  });

  testWidgets('without a reason in the report, hide defaults to other', (tester) async {
    await open(tester, 't=x&a=hide');
    await tester.tap(find.text(_l.moderateHide));
    await tester.pumpAndSettle();
    expect(repo.moderations.single.reason, 'other');
  });

  testWidgets('keep', (tester) async {
    await open(tester, 't=x&a=keep');
    await tester.tap(find.text(_l.moderateKeep));
    await tester.pumpAndSettle();
    expect(repo.moderations, [(token: 'x', action: 'keep', reason: null)]);
    expect(find.text(_l.moderateDone), findsOneWidget);
  });

  testWidgets('already hidden offers show again', (tester) async {
    repo.moderationAnswer = const ModerationReport(kind: 'recipe', excerpt: 'Soup', authorName: 'Ann', hidden: true);
    await open(tester, 't=x&a=hide');
    expect(find.text(_l.moderateHide), findsNothing);
    await tester.tap(find.text(_l.moderateUnhide));
    await tester.pumpAndSettle();
    expect(repo.moderations, [(token: 'x', action: 'unhide', reason: null)]);
  });

  testWidgets('bad token', (tester) async {
    repo.moderationError = const PostgrestException(message: 'bad_token');
    await open(tester, 't=x&a=hide');
    expect(find.text(_l.moderateBadLink), findsOneWidget);
    expect(find.text(_l.moderateHide), findsNothing);
    expect(find.text(_l.moderateKeep), findsNothing);
  });

  testWidgets('a junk or cut-off token is a bad link, not an empty page', (tester) async {
    // What Postgres answers when a token isn't even uuid-shaped.
    repo.moderationError = const PostgrestException(
        message: 'invalid input syntax for type uuid: "3f2a-junk"', code: '22P02');
    await open(tester, 't=3f2a-junk&a=hide');
    expect(find.text(_l.moderateBadLink), findsOneWidget);
    expect(find.text(_l.moderateHide), findsNothing);
  });

  test('isBadToken: bad_token and a malformed uuid, nothing else', () {
    expect(isBadToken(const PostgrestException(message: 'bad_token')), isTrue);
    expect(isBadToken(const PostgrestException(message: 'invalid input syntax for type uuid', code: '22P02')), isTrue);
    expect(isBadToken(const PostgrestException(message: 'boom', code: '500')), isFalse);
    expect(isBadToken(Exception('offline')), isFalse);
  });

  testWidgets('no token at all is a bad link too', (tester) async {
    await open(tester, 'a=hide');
    expect(find.text(_l.moderateBadLink), findsOneWidget);
    expect(repo.moderationReads, isEmpty);
  });
}
