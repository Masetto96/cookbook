import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/link/link_recipe_sheet.dart';
import 'package:cookbook/ui/recipe_list.dart' show LoadingLine;
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/voice/voice_recipe_sheet.dart';
import 'package:cookbook/ui/widgets/paper.dart' show RuledField;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

Widget _app(Widget child) => MaterialApp(
      theme: buildNotebookTheme(Brightness.light),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

/// What screen readers hear, small things: one stop per step, a field's name
/// once, sheet titles as headings, names that stay once a field is filled.
void main() {
  late SemanticsHandle handle;
  setUp(() {
    Repository.instance = FakeRepository();
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('com.llfbandit.record/messages'), (_) async => null);
  });

  testWidgets('a step is one stop: its number with its words', (tester) async {
    handle = tester.ensureSemantics();
    await pumpNotebook(tester, location: '/recipe/r1');
    final step = find.bySemanticsLabel(RegExp(r'^1\.\s*Beat the yolks'));
    await tester.ensureVisible(step);
    expect(step, findsOneWidget);
    handle.dispose();
  });

  testWidgets("a field's written name is read once, as the field's name", (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(RuledField(controller: TextEditingController(), label: 'Your name')));
    expect(find.bySemanticsLabel('Your name'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a field named only by its hint is read once, and keeps that name once filled', (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(RuledField(controller: TextEditingController(), hint: 'Add a comment')));
    String heard() => tester.getSemantics(find.byType(EditableText)).getSemanticsData().label;
    expect(heard(), 'Add a comment');
    await tester.enterText(find.byType(TextField), 'Buonissima!');
    await tester.pump();
    expect(heard(), 'Add a comment');
    handle.dispose();
  });

  testWidgets('the voice and link sheets start with a heading', (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(const VoiceRecipeSheet()));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.bySemanticsLabel('Record a recipe')), isSemantics(isHeader: true));

    await tester.pumpWidget(_app(const LinkRecipeSheet(mode: LinkMode.text)));
    await tester.pumpAndSettle();
    final heading = find.byWidgetPredicate((w) => w is Semantics && w.properties.header == true);
    expect(heading, findsOneWidget);
    handle.dispose();
  });

  testWidgets('a filled-in field on the link sheet keeps its name', (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(const LinkRecipeSheet(mode: LinkMode.text)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Pasta e ceci: 200 g ceci...');
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp('Paste the text')), findsWidgets);
    expect(find.bySemanticsLabel(RegExp(r'Where did you find it')), findsWidgets);
    handle.dispose();
  });

  testWidgets('loading says so', (tester) async {
    handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(const LoadingLine()));
    expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
    handle.dispose();
  });
}
