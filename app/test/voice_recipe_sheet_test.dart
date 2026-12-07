import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/voice/voice_recipe_sheet.dart';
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

/// Whether the language word [label] is the chosen one.
bool _selected(WidgetTester tester, String label) => tester
    .widget<Semantics>(find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.inMutuallyExclusiveGroup == true),
    ))
    .properties
    .selected!;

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

  test('voiceLanguageFor falls back to Italian', () {
    expect(voiceLanguageFor(const Locale('fr')), 'fr');
    expect(voiceLanguageFor(const Locale('en', 'GB')), 'en');
    expect(voiceLanguageFor(const Locale('de')), 'it');
    expect(maxVoiceRecording, const Duration(minutes: 3));
  });

  testWidgets('the picker starts on the app language and can be changed', (tester) async {
    await tester.pumpWidget(_sheetApp(const Locale('fr')));
    await tester.pumpAndSettle();

    expect(find.text('Langue de la recette'), findsOneWidget);
    for (final name in ['Italiano', 'English', 'Español', 'Français']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(_selected(tester, 'Français'), isTrue);

    await tester.tap(find.text('Español'));
    await tester.pump();
    expect(_selected(tester, 'Español'), isTrue);
    expect(_selected(tester, 'Français'), isFalse);
  });

  testWidgets('the picker follows the app language (Italian)', (tester) async {
    await tester.pumpWidget(_sheetApp(const Locale('it')));
    await tester.pumpAndSettle();
    expect(find.text('Lingua della ricetta'), findsOneWidget);
    expect(_selected(tester, 'Italiano'), isTrue);
  });

  test('a failure a wrong language can cause can be resent once the language changes', () {
    for (final p in [VoiceProblem.noSpeech, VoiceProblem.notARecipe]) {
      expect(p.canResend(languageChanged: false), isFalse, reason: '$p, same language: record again');
      expect(p.canResend(languageChanged: true), isTrue, reason: '$p, new language: resend the same audio');
    }
    for (final p in [VoiceProblem.service, VoiceProblem.network, VoiceProblem.unknown]) {
      expect(p.canResend(languageChanged: false), isTrue, reason: '$p');
    }
    for (final p in [VoiceProblem.micBlocked, VoiceProblem.tooLong, VoiceProblem.noAudio, VoiceProblem.signedOut]) {
      expect(p.canResend(languageChanged: true), isFalse, reason: '$p');
    }
  });
}
