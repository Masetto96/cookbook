import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/dialogs.dart';
import 'package:cookbook/ui/widgets/report_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  late FakeRepository repo;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repo = FakeRepository();
    Repository.instance = repo;
    myProfile.value = null;
  });

  group('the report dialog', () {
    ({String reason, String? note})? answer;
    var done = false;

    Future<void> open(WidgetTester tester) async {
      answer = null;
      done = false;
      await tester.pumpWidget(MaterialApp(
        theme: buildNotebookTheme(Brightness.light),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              answer = await showReportDialog(context);
              done = true;
            },
            child: const Text('open'),
          ),
        ),
      ));
      await _tap(tester, find.text('open'));
    }

    testWidgets('offers four reasons and returns the choice', (tester) async {
      await open(tester);
      for (final r in ['Offensive', 'Spam', 'Illegal', 'Something else']) {
        expect(find.widgetWithText(TextButton, r), findsOneWidget);
      }
      await _tap(tester, find.widgetWithText(TextButton, 'Spam'));
      await tester.enterText(find.byType(TextField), '  link farm  ');
      await _tap(tester, find.widgetWithText(FilledButton, 'Send'));
      expect(done, isTrue);
      expect(answer, (reason: 'spam', note: 'link farm'));
    });

    testWidgets('needs a reason', (tester) async {
      await open(tester);
      FilledButton send() => tester.widget(find.widgetWithText(FilledButton, 'Send'));
      expect(send().onPressed, isNull);
      await _tap(tester, find.widgetWithText(TextButton, 'Something else'));
      expect(send().onPressed, isNotNull);
      await _tap(tester, find.widgetWithText(FilledButton, 'Send'));
      expect(answer, (reason: 'other', note: null));
    });
  });

  testWidgets('a comment by someone else has a report button; my own does not', (tester) async {
    await pumpNotebook(tester, location: '/recipe/r1');
    await _tap(tester, find.text('2 comments'));
    // r1 has one comment by Nonna Lia (u3) and one by me (u1).
    expect(find.byTooltip('Report this comment'), findsOneWidget);
    await _tap(tester, find.byTooltip('Report this comment'));
    expect(find.text('Report this comment'), findsOneWidget); // the dialog's title
    await _tap(tester, find.widgetWithText(TextButton, 'Offensive'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Send'));
    expect(repo.reports, [(kind: ReportKind.comment, targetId: 'c1', reason: 'offensive', note: null)]);
    expect(find.text("Thanks, we'll take a look."), findsOneWidget);
  });

  testWidgets('the profile of someone else has a report link; my own page does not', (tester) async {
    await pumpNotebook(tester, location: '/user/u3');
    expect(find.widgetWithText(TextButton, 'Report this profile'), findsOneWidget);
    await _tap(tester, find.widgetWithText(TextButton, 'Report this profile'));
    await _tap(tester, find.widgetWithText(TextButton, 'Spam'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Send'));
    expect(repo.reports, [(kind: ReportKind.profile, targetId: 'u3', reason: 'spam', note: null)]);

    await pumpNotebook(tester, location: '/user/u1');
    expect(find.widgetWithText(TextButton, 'Report this profile'), findsNothing);
  });

  testWidgets('daily limit messages', (tester) async {
    late AppLocalizations l;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (c) {
        l = AppLocalizations.of(c);
        return const SizedBox();
      }),
    ));
    String msg(String what) => errorMessage(l, PostgrestException(message: 'daily_limit', details: what));
    expect(msg('recipes'), l.dailyLimitRecipes);
    expect(msg('comments'), l.dailyLimitComments);
    expect(msg('reports'), l.dailyLimitReports);
    expect(msg('feedback'), "That's a lot of messages for one day. Try again tomorrow.");
    expect(l.dailyLimitRecipes, "That's a lot of recipes for one day. Try again tomorrow.");
    expect(errorMessage(l, PostgrestException(message: 'other')), l.genericError);
  });
}
