import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/router.dart';
import 'package:cookbook/ui/notebook_shell.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';

/// The app on fake data, at [size], starting at [location].
Future<GoRouter> pumpNotebook(WidgetTester tester, {Size size = const Size(1440, 900), String location = '/'}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = buildRouter(signedIn: () => true, refresh: ValueNotifier(0), initialLocation: location);
  await tester.pumpWidget(ListenableBuilder(
    listenable: themeMode,
    builder: (context, _) => MaterialApp.router(
      theme: buildNotebookTheme(Brightness.light),
      darkTheme: buildNotebookTheme(Brightness.dark),
      themeMode: themeMode.value,
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ),
  ));
  await tester.pumpAndSettle();
  return router;
}

/// A tab of the notebook, by its label.
Finder tab(String label) => find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.button == true && w.properties.label == label,
    );

bool isSelected(WidgetTester tester, Finder f) => tester.widget<Semantics>(f).properties.selected == true;

void main() {
  setUp(() {
    Repository.instance = FakeRepository();
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
  });

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: opens on the cover; the tabs open their pages, and the open one is marked', (tester) async {
      final router = await pumpNotebook(tester, size: size);
      expect(tester.takeException(), isNull);

      // The shut notebook: its label, the hint, no tab open.
      expect(find.text('Cookbook'), findsOneWidget);
      expect(find.text('Pick a bookmark to open the notebook.'), findsOneWidget);
      const labels = ['Search', 'Friends', 'Recipes', 'Favorites', '+ New recipe', 'Stefano', 'What is this?'];
      for (final label in labels) {
        expect(tab(label), findsOneWidget, reason: label);
        expect(isSelected(tester, tab(label)), isFalse, reason: label);
      }
      // Top to bottom, in this order.
      final ys = [for (final label in labels) tester.getCenter(tab(label)).dy];
      expect(ys, orderedEquals([...ys]..sort()));

      await tester.tap(tab('Recipes'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/recipes');
      expect(isSelected(tester, tab('Recipes')), isTrue);
      expect(find.text('Pick a bookmark to open the notebook.'), findsNothing);

      await tester.tap(tab('Search'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/search');
      expect(isSelected(tester, tab('Search')), isTrue);
      expect(isSelected(tester, tab('Recipes')), isFalse);

      await tester.tap(tab('Friends'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/friends');

      // The back cover: the note and the feedback, on a sheet pasted on it.
      await tester.tap(tab('What is this?'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/about');
      expect(isSelected(tester, tab('What is this?')), isTrue);
      expect(find.text('Tell us what you think'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(tab('Stefano'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/me');
      expect(isSelected(tester, tab('Stefano')), isTrue);

      // Every tab is big enough to tap.
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

      // The logo in the margin shuts the notebook again.
      await tester.tap(find.bySemanticsLabel('Close the notebook'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/');
      expect(find.text('Pick a bookmark to open the notebook.'), findsOneWidget);
    });
  }

  testWidgets('a link to a recipe opens the notebook straight away', (tester) async {
    await pumpNotebook(tester, location: '/recipe/r1');
    expect(find.text('Pick a bookmark to open the notebook.'), findsNothing);
    expect(find.text('Tiramisù della zia Carla'), findsOneWidget);
  });

  testWidgets('wide: a two-page spread; phone: one page', (tester) async {
    await pumpNotebook(tester, location: '/recipes');
    expect(find.text('Savoury'), findsOneWidget);
    expect(find.text('Sweet'), findsOneWidget);

    await pumpNotebook(tester, size: const Size(390, 844), location: '/recipes');
    // One list, with the switch.
    expect(find.text('All'), findsOneWidget);
  });

  testWidgets('the sun/moon switch turns the pages dark and is remembered', (tester) async {
    await pumpNotebook(tester);
    expect(Theme.of(tester.element(find.byType(NotebookShell))).brightness, Brightness.light);

    await tester.tap(tab('Dark pages'));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.byType(NotebookShell))).brightness, Brightness.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(ThemeModeController.prefsKey), 'dark');
    expect(tab('Light pages'), findsOneWidget);

    // Next time the app starts, the choice is read back.
    final next = ThemeModeController();
    await next.load();
    expect(next.value, ThemeMode.dark);

    await tester.tap(tab('Light pages'));
    await tester.pumpAndSettle();
    expect(prefs.getString(ThemeModeController.prefsKey), 'light');
  });

  testWidgets('without a remembered choice, the notebook follows the device', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = ThemeModeController()..value = ThemeMode.dark;
    await controller.load();
    expect(controller.value, ThemeMode.system);
  });
}
