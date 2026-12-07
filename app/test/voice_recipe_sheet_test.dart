import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/voice/voice_recipe_sheet.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
}
