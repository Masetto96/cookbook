import 'dart:async';
import 'dart:math' as math;

import 'package:cookbook/data/models.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/router.dart';
import 'package:cookbook/ui/home_screen.dart';
import 'package:cookbook/ui/new_recipe_screen.dart';
import 'package:cookbook/ui/notebook_shell.dart';
import 'package:cookbook/ui/recipe_editor_screen.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/cook_avatar.dart';
import 'package:cookbook/ui/widgets/skeleton.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';

/// The app on fake data, at [size], starting at [location], in [locale];
/// signed in unless [signedIn] says otherwise.
Future<GoRouter> pumpNotebook(
  WidgetTester tester, {
  Size size = const Size(1440, 900),
  String location = '/',
  Locale locale = const Locale('en'),
  bool Function()? signedIn,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = buildRouter(signedIn: signedIn ?? () => true, refresh: ValueNotifier(0), initialLocation: location);
  await tester.pumpWidget(ListenableBuilder(
    listenable: themeMode,
    builder: (context, _) => MaterialApp.router(
      theme: buildNotebookTheme(Brightness.light),
      darkTheme: buildNotebookTheme(Brightness.dark),
      themeMode: themeMode.value,
      locale: locale,
      // The app's delegates (app.dart): material_ui's own Material
      // localizations cover every language; the generated list's don't.
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ),
  ));
  await tester.pumpAndSettle();
  return router;
}

/// The front cover's label: the logo, which screen readers call by the app's name.
final cover = find.bySemanticsLabel('Cookbook');

/// A tab of the notebook, by its label.
Finder tab(String label) => find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.button == true && w.properties.label == label,
    );

bool isSelected(WidgetTester tester, Finder f) => tester.widget<Semantics>(f).properties.selected == true;

void main() {
  late FakeRepository repo;

  setUp(() {
    Repository.instance = repo = FakeRepository();
    myProfile.value = null;
    myProfileFailed.value = false;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
  });

  for (final (name, size) in [('wide', const Size(1440, 900))]) {
    testWidgets('$name: opens on the cover; the tabs open their pages, and the open one is marked', (tester) async {
      final router = await pumpNotebook(tester, size: size);
      expect(tester.takeException(), isNull);

      // The shut notebook: the label with the logo, no tab open.
      expect(cover, findsOneWidget);
      // My recipes goes by my name once my profile loads.
      const labels = ['Search', 'Stefano', 'Friends', 'Favorites', '+ New recipe', 'What is this?'];
      for (final label in labels) {
        expect(tab(label), findsOneWidget, reason: label);
        expect(isSelected(tester, tab(label)), isFalse, reason: label);
      }
      // Top to bottom, in this order.
      final ys = [for (final label in labels) tester.getCenter(tab(label)).dy];
      expect(ys, orderedEquals([...ys]..sort()));

      await tester.tap(tab('Friends'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/friends');
      expect(isSelected(tester, tab('Friends')), isTrue);
      expect(cover, findsNothing);

      await tester.tap(tab('Search'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/search');
      expect(isSelected(tester, tab('Search')), isTrue);
      expect(isSelected(tester, tab('Friends')), isFalse);

      // The back cover: the note and the feedback, on a sheet pasted on it.
      await tester.tap(tab('What is this?'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/about');
      expect(isSelected(tester, tab('What is this?')), isTrue);
      expect(find.text('Tell us what you think'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(tab('Stefano'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/mine');
      expect(isSelected(tester, tab('Stefano')), isTrue);

      // Every tab is big enough to tap.
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

      // The logo in the margin shuts the notebook again.
      await tester.tap(find.bySemanticsLabel('Close the notebook'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/');
      expect(cover, findsOneWidget);
    });
  }

  testWidgets('phone: the tabs run along the bottom, New recipe in the middle', (tester) async {
    final router = await pumpNotebook(tester, size: const Size(390, 844));
    expect(tester.takeException(), isNull);
    expect(cover, findsOneWidget);

    const labels = ['Search', 'Stefano', '+ New recipe', 'Friends', 'Favorites'];
    for (final label in labels) {
      expect(tab(label), findsOneWidget, reason: label);
      expect(isSelected(tester, tab(label)), isFalse, reason: label);
      expect(tester.getSize(tab(label)).height, greaterThanOrEqualTo(48), reason: label);
      // Written the right way up.
      expect(find.ancestor(of: tab(label), matching: find.byType(RotatedBox)), findsNothing, reason: label);
      expect(find.descendant(of: tab(label), matching: find.byType(RotatedBox)), findsNothing, reason: label);
    }
    // Left to right, in this order, along the bottom of the screen.
    final xs = [for (final label in labels) tester.getCenter(tab(label)).dx];
    expect(xs, orderedEquals([...xs]..sort()));
    expect(tester.getCenter(tab('+ New recipe')).dx, closeTo(195, 1));
    for (final label in labels) {
      expect(tester.getRect(tab(label)).bottom, greaterThan(844 - 70), reason: label);
    }
    // Not a tab on phones: it is in the margin, once the notebook is open.
    expect(tab('What is this?'), findsNothing);

    await tester.tap(tab('Friends'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/friends');
    expect(isSelected(tester, tab('Friends')), isTrue);
    expect(cover, findsNothing);

    await tester.tap(tab('Search'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/search');
    expect(isSelected(tester, tab('Search')), isTrue);
    expect(isSelected(tester, tab('Friends')), isFalse);

    await tester.tap(tab('Stefano'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/mine');
    expect(isSelected(tester, tab('Stefano')), isTrue);

    // New recipe opens, on top of the page, the ways to add one.
    await tester.tap(tab('+ New recipe'));
    await tester.pumpAndSettle();
    expect(find.byType(NewRecipeScreen), findsOneWidget);

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    await tester.tap(find.bySemanticsLabel('Close the notebook'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/');
    expect(cover, findsOneWidget);
  });

  testWidgets('on a new recipe the New recipe tab is open, and pressing it again does nothing', (tester) async {
    final router = await pumpNotebook(tester, location: '/mine');
    for (final path in ['/new', '/new/write']) {
      router.push(path);
      await tester.pumpAndSettle();
      expect(isSelected(tester, tab('+ New recipe')), isTrue, reason: path);
      expect(isSelected(tester, tab('Stefano')), isFalse, reason: path);
    }
    await tester.tap(tab('+ New recipe'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/new/write');
    expect(find.byType(RecipeEditorScreen), findsOneWidget, reason: 'nothing pushed on top');

    router.pop();
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/mine');
    expect(isSelected(tester, tab('Stefano')), isTrue, reason: 'back on my recipes');
  });

  testWidgets('phone: What is this? and day/night are in the margin', (tester) async {
    final router = await pumpNotebook(tester, size: const Size(390, 844), location: '/friends');
    router.push('/recipe/r1');
    await tester.pumpAndSettle();
    // Top to bottom, inside the margin, none on top of another.
    final order = ['Close the notebook', 'Back', 'What is this?', 'Dark pages'];
    final rects = [for (final l in order) tester.getRect(l == 'Back' ? find.byTooltip(l) : tab(l))];
    for (var i = 1; i < rects.length; i++) {
      expect(rects[i].top, greaterThanOrEqualTo(rects[i - 1].bottom), reason: order[i]);
    }
    for (final r in rects) {
      expect(r.right, lessThanOrEqualTo(8 + 48));
    }

    await tester.tap(tab('Dark pages'));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.byType(NotebookShell))).brightness, Brightness.dark);

    await tester.tap(tab('What is this?'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/about');
    expect(find.text('Tell us what you think'), findsOneWidget);
    for (final l in ['Search', 'Stefano', '+ New recipe', 'Friends', 'Favorites']) {
      expect(isSelected(tester, tab(l)), isFalse, reason: l);
    }
    await tester.tap(tab('Friends'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/friends');
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone: while typing, the tabs make way for the keyboard', (tester) async {
    await pumpNotebook(tester, size: const Size(390, 844), location: '/friends');
    expect(tab('Friends'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tab('Friends'), findsNothing);
    expect(tester.takeException(), isNull);
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(tab('Friends'), findsOneWidget);
  });

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: screen readers can press every tab and margin button', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpNotebook(tester, size: size, location: '/friends');
      const names = ['Search', 'Stefano', 'Friends', 'Favorites', '+ New recipe', 'What is this?', 'Dark pages', 'Close the notebook'];
      for (final l in names) {
        final data = tester.getSemantics(tab(l)).getSemanticsData();
        expect(data.hasAction(SemanticsAction.tap), isTrue, reason: l);
      }
      handle.dispose();
    });
  }

  testWidgets('phone: large text still fits on the tabs, and makes their writing bigger', (tester) async {
    double searchHeight() =>
        tester.getSize(find.descendant(of: tab('Search'), matching: find.text('Search'))).height;
    await pumpNotebook(tester, size: const Size(390, 844), location: '/friends');
    final normal = searchHeight();

    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpNotebook(tester, size: const Size(390, 844), location: '/friends');
    expect(tester.takeException(), isNull);
    expect(searchHeight(), greaterThan(normal * 1.4), reason: 'grows with the text size (up to 1.6 times)');
  });

  // The phone's tabs have small writing (13 px): it needs 4.5:1 on every
  // tab, closed or open, day and night. (The wide tabs' writing is large.)
  for (final (name, n) in [('day', Notebook.day()), ('night', Notebook.night())]) {
    test('$name: the writing on every phone tab has 4.5:1 contrast', () {
      double contrast(Color a, Color b) {
        final (x, y) = (a.computeLuminance(), b.computeLuminance());
        return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
      }

      // Search, mine, friends, favorites, new; What is this? is in the margin.
      for (var i = 0; i < 5; i++) {
        expect(contrast(n.onTabs[i], n.phoneTabs[i]), greaterThanOrEqualTo(4.5), reason: 'tab $i');
      }
      expect(contrast(n.ink, n.paper), greaterThanOrEqualTo(4.5), reason: 'the open tab');
    });
  }

  testWidgets('Find people: in words when there is room, its drawing alone when not', (tester) async {
    final handle = tester.ensureSemantics();
    final link = find.bySemanticsLabel('Find people');
    // (Wider than usual: the test font's letters are wide squares.)
    await pumpNotebook(tester, size: const Size(1920, 1000), location: '/friends');
    expect(find.text('Find people ›'), findsOneWidget);
    expect(link, findsOneWidget);

    await pumpNotebook(tester, size: const Size(320, 640), location: '/friends');
    expect(tester.takeException(), isNull);
    expect(find.text('Find people ›'), findsNothing);
    expect(link, findsOneWidget);
    expect(tester.getRect(link).right, lessThanOrEqualTo(320));
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.byType(PeopleScreen), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a small phone with a long name: nothing overflows', (tester) async {
    await pumpNotebook(tester, size: const Size(320, 640), location: '/friends');
    expect(tester.takeException(), isNull);
    myProfile.value = const Profile(
      id: 'u1',
      username: 'stefano',
      displayName: 'Maria Valentina Ferraresi',
      avatarKey: 'lemon',
      avatarColor: 'saffron',
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tab('Maria Valentina Ferraresi'), findsOneWidget);
    expect(tester.getRect(tab('Maria Valentina Ferraresi')).right, lessThanOrEqualTo(320));

    await tester.tap(find.bySemanticsLabel('Close the notebook'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('rings every 64 px, centred', () {
    final ys = ringCentres(800);
    expect(ys.length, 11);
    for (var i = 1; i < ys.length; i++) {
      expect(ys[i] - ys[i - 1], 64);
    }
    expect(ys.first, closeTo(800 - ys.last, 0.01));
  });

  test('rings are the cover colour by day, lighter indigo at night', () {
    expect(ringColour(Notebook.day()), Notebook.day().cover);
    expect(ringColour(Notebook.night()), const Color(0xFF7C80A3));
  });

  for (final size in [const Size(1440, 900), const Size(390, 844)]) {
    testWidgets('$size: the rings are drawn, no grey wire', (tester) async {
      await pumpNotebook(tester, size: size, location: '/friends');
      final rings = find.byKey(const ValueKey('rings'));
      final painter = tester.widget<CustomPaint>(rings).foregroundPainter!;
      final page = tester.getSize(rings);
      void draw(Canvas c) => painter.paint(c, page);
      // Each ring: its flat shade, then the ring itself. One ring per place, no twins.
      expect(draw, paints..path()..path(color: Notebook.day().cover));
      expect(draw, paintsExactlyCountTimes(#drawPath, 2 * ringCentres(page.height).length));
    });
  }

  testWidgets('a link to a recipe opens the notebook straight away', (tester) async {
    await pumpNotebook(tester, location: '/recipe/r1');
    expect(cover, findsNothing);
    expect(find.text('Tiramisù della zia Carla'), findsOneWidget);
  });

  testWidgets('wide: a two-page spread; phone: one page', (tester) async {
    await pumpNotebook(tester, location: '/friends');
    expect(find.text('Savoury'), findsOneWidget);
    expect(find.text('Sweet'), findsOneWidget);

    await pumpNotebook(tester, size: const Size(390, 844), location: '/friends');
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
    // Still "Dark pages", now on.
    expect(tester.widget<Semantics>(tab('Dark pages')).properties.toggled, isTrue);

    // Next time the app starts, the choice is read back.
    final next = ThemeModeController();
    await next.load();
    expect(next.value, ThemeMode.dark);

    await tester.tap(tab('Dark pages'));
    await tester.pumpAndSettle();
    expect(prefs.getString(ThemeModeController.prefsKey), 'light');
  });

  testWidgets('without a remembered choice, the notebook follows the device', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = ThemeModeController()..value = ThemeMode.dark;
    await controller.load();
    expect(controller.value, ThemeMode.system);
  });

  // While my profile loads, my tab is a faint skeleton; screen readers still hear "My recipes".
  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    Finder inMine(Finder f) => find.descendant(of: tab('My recipes'), matching: f);

    testWidgets('$name: while my profile loads, my tab is a skeleton that says My recipes', (tester) async {
      repo.holdMyProfile = Completer();
      await pumpNotebook(tester, size: size, location: '/friends');
      expect(tab('My recipes'), findsOneWidget);
      expect(find.text('My recipes'), findsNothing);
      expect(inMine(find.byType(SkeletonBar)), findsOneWidget);
      expect(inMine(find.byType(SkeletonDot)), findsOneWidget);

      repo.holdMyProfile!.complete();
      await tester.pumpAndSettle();
      expect(tab('Stefano'), findsOneWidget);
      expect(find.byType(SkeletonBar), findsNothing);
    });

    testWidgets('$name: when my profile cannot load, my tab says My recipes', (tester) async {
      repo.failMyProfile = true;
      await pumpNotebook(tester, size: size, location: '/friends');
      expect(inMine(find.text('My recipes')), findsOneWidget);
      expect(find.byType(SkeletonBar), findsNothing);
      if (name == 'phone') expect(inMine(find.byIcon(Icons.menu_book_outlined)), findsOneWidget);

      // A later reload that works clears the failure.
      repo.failMyProfile = false;
      await reloadMyProfile();
      await tester.pumpAndSettle();
      expect(tab('Stefano'), findsOneWidget);
      expect(myProfileFailed.value, isFalse);
    });

    testWidgets('$name: when my profile takes too long, my tab says My recipes until it comes', (tester) async {
      repo.holdMyProfile = Completer();
      await pumpNotebook(tester, size: size, location: '/friends');
      expect(inMine(find.byType(SkeletonBar)), findsOneWidget);

      await tester.pump(const Duration(seconds: 10));
      expect(inMine(find.text('My recipes')), findsOneWidget);
      expect(find.byType(SkeletonBar), findsNothing);

      // It still shows my name if it arrives late.
      repo.holdMyProfile!.complete();
      await tester.pumpAndSettle();
      expect(tab('Stefano'), findsOneWidget);
      expect(myProfileFailed.value, isFalse);
    });

    testWidgets('$name: my tab opens /mine while it is a skeleton', (tester) async {
      repo.holdMyProfile = Completer();
      final router = await pumpNotebook(tester, size: size, location: '/friends');
      await tester.tap(tab('My recipes'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/mine');
      expect(isSelected(tester, tab('My recipes')), isTrue);
      expect(inMine(find.byType(SkeletonBar)), findsOneWidget);
      repo.holdMyProfile!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('$name: a blank stored name reads My recipes, with my drawing', (tester) async {
      repo.myDisplayName = '   ';
      await pumpNotebook(tester, size: size, location: '/friends');
      expect(inMine(find.text('My recipes')), findsOneWidget);
      expect(inMine(find.byType(CookAvatar)), findsOneWidget);
      expect(find.byType(SkeletonBar), findsNothing);
    });
  }

  testWidgets('small phone, text at 2x, while my profile loads: nothing overflows', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    repo.holdMyProfile = Completer();
    await pumpNotebook(tester, size: const Size(320, 640), location: '/friends');
    expect(tester.takeException(), isNull);
    expect(find.descendant(of: tab('My recipes'), matching: find.byType(SkeletonBar)), findsOneWidget);
    expect(tester.getRect(tab('My recipes')).right, lessThanOrEqualTo(320));
    repo.holdMyProfile!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('my page title is a skeleton while my profile loads', (tester) async {
    repo.holdMyProfile = Completer();
    final handle = tester.ensureSemantics();
    await pumpNotebook(tester, location: '/mine');
    expect(find.text('My recipes'), findsNothing);
    expect(find.byType(SkeletonBar), findsNWidgets(2)); // my tab and my title
    expect(find.byType(SkeletonDot), findsNWidgets(2));
    // Screen readers hear a heading called "My recipes".
    expect(
      find.bySemanticsLabel('My recipes').evaluate().any((e) =>
          tester.getSemantics(find.byWidget(e.widget)).flagsCollection.isHeader),
      isTrue,
    );

    repo.holdMyProfile!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Stefano'), findsWidgets);
    expect(find.byType(SkeletonBar), findsNothing);
    handle.dispose();
  });
}
