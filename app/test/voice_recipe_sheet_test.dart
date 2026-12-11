import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/voice/voice_recipe_sheet.dart';
import 'package:cookbook/ui/widgets/paper.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// The app's delegates (app.dart): material_ui's own Material localizations
// cover every language; the generated list's flutter_localizations ones don't
// match material_ui's MaterialApp.
Widget _sheetApp(Locale locale) => MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: VoiceRecipeSheet()),
    );

void main() {
  setUp(() {
    // No real recorder in tests: answer the plugin's create/dispose calls.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('com.llfbandit.record/messages'), (_) async => null);
  });

  testWidgets('shows the privacy and review notes before recording', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: VoiceRecipeSheet()),
    ));
    await tester.pumpAndSettle();

    expect(find.text("Your voice is not saved: it's turned into text and then discarded."), findsOneWidget);
    expect(find.text("You'll be able to check and change everything before saving."), findsOneWidget);
    expect(find.text('Start recording'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('a screen reader can press the record button, and hears its name once', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: VoiceRecipeSheet()),
    ));
    await tester.pumpAndSettle();
    final record = find.bySemanticsLabel('Start recording');
    expect(record, findsOneWidget);
    expect(tester.getSemantics(record), containsSemantics(isButton: true, hasTapAction: true));
    handle.dispose();
  });

  test('voiceLanguageFor falls back to Italian', () {
    expect(voiceLanguageFor(const Locale('fr')), 'fr');
    expect(voiceLanguageFor(const Locale('en', 'GB')), 'en');
    expect(voiceLanguageFor(const Locale('de')), 'it');
    expect(maxVoiceRecording, const Duration(minutes: 3));
  });

  for (final (locale, note) in [
    (const Locale('fr'), 'Parle en français'),
    (const Locale('es'), 'Habla en español'),
    (const Locale('it'), 'Parla in italiano'),
    (const Locale('en'), 'Speak in English'),
  ]) {
    testWidgets('${locale.languageCode}: the recipe language is the app language, said plainly', (tester) async {
      await tester.pumpWidget(_sheetApp(locale));
      await tester.pumpAndSettle();
      expect(find.textContaining(note), findsOneWidget);
      // No separate language choice in the sheet any more.
      expect(find.byType(WordChoice<String>), findsNothing);
    });
  }
}
