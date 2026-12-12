import 'dart:math' as math;
import 'dart:ui' show PictureRecorder;

import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/home_screen.dart' show PersonRow;
import 'package:cookbook/ui/recipe_list.dart' show RecipeRow;
import 'package:cookbook/ui/recipes_screen.dart' show RecipesScreen;
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/hug_icon.dart';
import 'package:cookbook/ui/widgets/paper.dart' show PageTitle, PaperTap, Rules;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

/// "Find people", on the title line ("Find people ›", or "›" by the drawing
/// where the line is short) or as a big button.
final _findPeople = find.byWidgetPredicate(
  (w) => w is Text && ((w.data?.contains('Find people') ?? false) || w.semanticsLabel == 'Find people'),
);

/// Where [text]'s words stand on the screen.
double _baseline(WidgetTester tester, Finder text) {
  final box = tester.renderObject<RenderBox>(text);
  return box.localToGlobal(Offset.zero).dy + box.getDryBaseline(box.constraints, TextBaseline.alphabetic)!;
}

Finder _button(String label) =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.button == true && w.properties.label == label);

/// The page on top: pushed pages don't change the router's location.
String _top(GoRouter router) => router.routerDelegate.currentConfiguration.last.matchedLocation;

bool _toggled(WidgetTester tester, Finder f) => tester.widget<Semantics>(f).properties.toggled == true;

Widget _app(Widget child, {bool still = false}) => MaterialApp(
      theme: buildNotebookTheme(Brightness.light),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(body: Center(child: child)),
      ),
    );

void main() {
  late FakeRepository repo;
  setUp(() {
    repo = FakeRepository(); // follows Giulia (u2) and Nonna Lia (u3)
    Repository.instance = repo;
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('phone: Friends lists only the recipes of the people I follow, under their names', (tester) async {
    final router = await pumpNotebook(tester, size: const Size(390, 844), location: '/friends');
    expect(tester.takeException(), isNull);
    expect(find.text('Branzino al forno'), findsOneWidget); // Giulia
    expect(find.text('Pasta e ceci della nonna'), findsOneWidget); // Nonna Lia
    expect(find.text('Pizza del venerdì'), findsNothing); // Marco: not followed
    expect(find.text('Ragù del giovedì'), findsNothing); // mine

    // My friends, drawing and name, each opening their page; nobody else.
    // Only two, so no "See all".
    expect(find.widgetWithText(PersonRow, 'Giulia Rossi'), findsOneWidget);
    expect(find.widgetWithText(PersonRow, 'Nonna Lia'), findsOneWidget);
    expect(find.text('Marco Bianchi'), findsNothing);
    expect(find.textContaining('See all'), findsNothing);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    // "Find people" is on the title line, above my friends.
    expect(_findPeople, findsOneWidget);
    expect(tester.getRect(_findPeople).bottom,
        lessThan(tester.getRect(find.widgetWithText(PersonRow, 'Giulia Rossi')).top));

    await tester.tap(find.widgetWithText(PersonRow, 'Giulia Rossi'));
    await tester.pumpAndSettle();
    expect(_top(router), '/user/u2');
    expect(find.text('Giulia Rossi'), findsWidgets);
  });

  testWidgets('phone: past three friends, Friends lists three and "See all" opens the rest', (tester) async {
    repo.follows.addAll(['u4', 'u5']); // four people
    final router = await pumpNotebook(tester, size: const Size(390, 844), location: '/friends');
    expect(tester.takeException(), isNull);
    expect(find.byType(PersonRow), findsNWidgets(3));
    final seeAll = find.text('See all 4 people ›');
    expect(seeAll, findsOneWidget);
    // Under the last friend, its words in line with their names, above the recipes.
    final last = tester.getRect(find.byType(PersonRow).last);
    expect(tester.getRect(seeAll).top, greaterThanOrEqualTo(last.bottom));
    expect(
        tester.getRect(seeAll).left,
        closeTo(tester.getRect(find.descendant(of: find.byType(PersonRow), matching: find.text('Giulia Rossi'))).left,
            0.5));
    expect(tester.getRect(seeAll).bottom, lessThan(tester.getRect(find.text('Savoury')).top));
    expect(_button('See all 4 people'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    await tester.tap(seeAll);
    await tester.pumpAndSettle();
    expect(_top(router), '/people');
  });

  testWidgets('wide: Friends lists my friends on the left, their recipes on the right', (tester) async {
    final router = await pumpNotebook(tester, size: const Size(1440, 900), location: '/friends');
    expect(tester.takeException(), isNull);

    // Left page: the people I follow, nobody else; a way to find more is on
    // the title line, above them, and not under the list.
    expect(find.widgetWithText(PersonRow, 'Giulia Rossi'), findsOneWidget);
    expect(find.widgetWithText(PersonRow, 'Nonna Lia'), findsOneWidget);
    expect(find.text('Marco Bianchi'), findsNothing);
    expect(_findPeople, findsOneWidget);
    final titleWords = find.descendant(of: find.byType(PageTitle), matching: find.text('Friends'));
    expect(_baseline(tester, _findPeople), closeTo(_baseline(tester, titleWords), 0.5), reason: 'on the title line');
    expect(tester.getRect(_findPeople).left, greaterThan(tester.getRect(titleWords).right));
    expect(tester.getRect(_findPeople).bottom,
        lessThan(tester.getRect(find.widgetWithText(PersonRow, 'Giulia Rossi')).top));

    // Right page: all their recipes, savoury and sweet together; no one else's.
    expect(find.text('Branzino al forno'), findsOneWidget); // Giulia, savoury
    expect(find.text('Crostata di albicocche'), findsOneWidget); // Nonna Lia, sweet
    expect(find.text('Pizza del venerdì'), findsNothing); // Marco: not followed
    expect(find.text('Ragù del giovedì'), findsNothing); // mine

    // Only the sweet ones, then only the savoury ones, then all again.
    await tester.tap(find.widgetWithText(TextButton, 'Sweet'));
    await tester.pumpAndSettle();
    expect(find.text('Crostata di albicocche'), findsOneWidget);
    expect(find.text('Branzino al forno'), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, 'Savoury'));
    await tester.pumpAndSettle();
    expect(find.text('Branzino al forno'), findsOneWidget);
    expect(find.text('Crostata di albicocche'), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, 'All'));
    await tester.pumpAndSettle();
    expect(find.text('Branzino al forno'), findsOneWidget);
    expect(find.text('Crostata di albicocche'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    // A friend opens their page.
    await tester.tap(find.widgetWithText(PersonRow, 'Giulia Rossi'));
    await tester.pumpAndSettle();
    expect(_top(router), '/user/u2');
  });

  testWidgets('Friends opens the list of people to follow', (tester) async {
    final router = await pumpNotebook(tester, location: '/friends');
    await tester.tap(find.ancestor(of: _findPeople, matching: find.byType(TextButton)));
    await tester.pumpAndSettle();
    expect(_top(router), '/people');
    // Suggested, and among everyone.
    expect(_button('Follow: Marco Bianchi'), findsNWidgets(2));
  });

  testWidgets('following nobody, Friends says where to find people', (tester) async {
    repo.follows.clear();
    final router = await pumpNotebook(tester, location: '/friends');
    expect(find.textContaining('Recipes from the people you follow appear here'), findsOneWidget);
    expect(find.text('Savoury'), findsNothing);

    // On the title line, and a big button under the note.
    expect(find.ancestor(of: _findPeople, matching: find.byType(TextButton)), findsNWidgets(2));
    await tester.tap(find.ancestor(of: _findPeople, matching: find.byType(TextButton)).last);
    await tester.pumpAndSettle();
    expect(_top(router), '/people');
  });

  testWidgets('/recipes opens the Recipes tab', (tester) async {
    final router = await pumpNotebook(tester, location: '/recipes');
    expect(router.routerDelegate.currentConfiguration.uri.path, '/recipes');
    expect(find.byType(RecipesScreen), findsOneWidget);
    expect(find.text('Branzino al forno'), findsOneWidget);
  });

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: My recipes lists only mine, and opens my page', (tester) async {
      final router = await pumpNotebook(tester, size: size, location: '/mine');
      expect(tester.takeException(), isNull);
      expect(find.text('Ragù del giovedì'), findsOneWidget); // mine
      expect(find.text('Branzino al forno'), findsNothing); // Giulia
      expect(find.text('Pizza del venerdì'), findsNothing); // Marco

      final myPage = find.text('Your page and settings ›');
      expect(myPage, findsOneWidget);
      await tester.tap(myPage);
      await tester.pumpAndSettle();
      expect(_top(router), '/me');
      expect(find.text('Sign out'), findsOneWidget);
    });
  }

  Finder kindUnder(String title) =>
      find.descendant(of: find.widgetWithText(RecipeRow, title), matching: find.text('Savoury'));

  testWidgets('wide: under the Savoury heading, my recipes do not say savoury again', (tester) async {
    await pumpNotebook(tester, location: '/mine');
    expect(find.text('Savoury'), findsOneWidget); // the heading
    expect(kindUnder('Ragù del giovedì'), findsNothing);
  });

  testWidgets('phone: All says each recipe\'s kind, one kind does not', (tester) async {
    await pumpNotebook(tester, size: const Size(390, 844), location: '/mine');
    expect(kindUnder('Ragù del giovedì'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Savoury'));
    await tester.pumpAndSettle();
    expect(kindUnder('Ragù del giovedì'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('People', () {
    // A person is listed twice when suggested: among the suggestions and
    // among everyone.
    Finder suggested(String id) => find.byKey(ValueKey('suggest-$id'));
    Finder inRow(Finder row, Finder what) => find.descendant(of: row, matching: what);

    for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
      testWidgets('$name: cooks I might like, then everyone, each with a follow button', (tester) async {
        final router = await pumpNotebook(tester, size: size, location: '/people');
        expect(tester.takeException(), isNull);

        // The people I don't follow yet who have recipes; no reasons, since
        // I have picked no tastes: a note says where to pick them.
        expect(find.text('Cooks you might like'), findsOneWidget);
        expect(suggested('u4'), findsOneWidget); // Marco
        expect(suggested('u5'), findsOneWidget); // Anna
        expect(suggested('u2'), findsNothing); // Giulia: followed
        expect(find.textContaining('recipes:'), findsNothing);
        expect(find.textContaining('like you:'), findsNothing);
        final note = find.textContaining('Pick your tastes on your page');
        expect(note, findsOneWidget);

        // Everyone but me, alphabetical, the ones I follow hugging.
        final all = find.text('Everyone');
        expect(all, findsOneWidget);
        expect(find.text('Other cooks'), findsNothing);
        expect(find.widgetWithText(PersonRow, 'Stefano'), findsNothing);
        expect(find.byType(PersonRow), findsNWidgets(6)); // 2 suggested + 4
        final giulia = _button('Follow: Giulia Rossi');
        expect(giulia, findsOneWidget);
        expect(_toggled(tester, giulia), isTrue);
        expect(_button('Follow: Nonna Lia'), findsOneWidget);
        expect(_button('Follow: Anna'), findsNWidgets(2));
        if (name == 'phone') {
          expect(tester.getTopLeft(suggested('u4')).dy, lessThan(tester.getTopLeft(all).dy));
          expect(tester.getTopLeft(giulia).dy, greaterThan(tester.getTopLeft(all).dy));
        }
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // Following from the suggestions keeps the row, hugging, and the
        // same person among everyone hugs too.
        final follow = inRow(suggested('u4'), _button('Follow: Marco Bianchi'));
        await tester.ensureVisible(follow);
        await tester.tap(follow);
        await tester.pumpAndSettle();
        expect(repo.follows, contains('u4'));
        expect(suggested('u4'), findsOneWidget);
        final marco = _button('Follow: Marco Bianchi');
        expect(marco, findsNWidgets(2));
        expect(_toggled(tester, marco.first), isTrue);
        expect(_toggled(tester, marco.last), isTrue);

        // And back, from the list of everyone.
        await tester.ensureVisible(marco.last);
        await tester.tap(marco.last);
        await tester.pumpAndSettle();
        expect(repo.follows, isNot(contains('u4')));
        expect(marco, findsNWidgets(2));
        expect(_toggled(tester, marco.first), isFalse);
        expect(_toggled(tester, marco.last), isFalse);

        // The note opens my page.
        await tester.ensureVisible(note);
        await tester.tap(note);
        await tester.pumpAndSettle();
        expect(_top(router), '/me');
      });

      testWidgets('$name: with my tastes, each suggestion says why', (tester) async {
        repo.myTastes = ['vegetarian', 'baking', 'sweet_tooth'];
        await pumpNotebook(tester, size: size, location: '/people');
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Pick your tastes'), findsNothing);

        // Marco: a recipe that is vegetarian and baking. Anna: a sweet tooth
        // like me, no recipe with my tags. Marco comes first.
        expect(inRow(suggested('u4'), find.text('recipes: 1 vegetarian, 1 baking')), findsOneWidget);
        expect(inRow(suggested('u5'), find.text('like you: Sweets')), findsOneWidget);
        expect(tester.getTopLeft(suggested('u4')).dy, lessThan(tester.getTopLeft(suggested('u5')).dy));
      });
    }

    testWidgets('nobody left to suggest', (tester) async {
      repo.follows.addAll(['u4', 'u5']);
      await pumpNotebook(tester, location: '/people');
      expect(find.text('Nobody to suggest yet.'), findsOneWidget);
      expect(find.byType(PersonRow), findsNWidgets(4));
    });

    testWidgets('a suggestion opens their page', (tester) async {
      final router = await pumpNotebook(tester, location: '/people');
      await tester.tap(inRow(suggested('u5'), find.text('Anna')));
      await tester.pumpAndSettle();
      expect(_top(router), '/user/u5');
    });
  });

  testWidgets('someone\'s page: Follow, then they hug; and back', (tester) async {
    await pumpNotebook(tester, location: '/user/u4');
    final follow = _button('Follow: Marco Bianchi');
    expect(follow, findsOneWidget);
    expect(find.text('Follow'), findsOneWidget);
    expect(tester.widget<HugIcon>(find.byType(HugIcon)).hugging, isFalse);

    await tester.tap(follow);
    await tester.pumpAndSettle();
    expect(repo.follows, contains('u4'));
    expect(find.text('Following'), findsOneWidget);
    expect(tester.widget<HugIcon>(find.byType(HugIcon)).hugging, isTrue);

    await tester.tap(_button('Follow: Marco Bianchi'));
    await tester.pumpAndSettle();
    expect(repo.follows, isNot(contains('u4')));
    expect(find.text('Follow'), findsOneWidget);
  });

  testWidgets('my own page has no follow button', (tester) async {
    await pumpNotebook(tester, location: '/me');
    expect(find.byType(FollowButton), findsNothing);
  });

  testWidgets('a follow that fails lets go again', (tester) async {
    await tester.pumpWidget(_app(FollowButton(
      following: false,
      name: 'Anna',
      onChanged: (_) async => throw StateError('offline'),
    )));
    await tester.tap(_button('Follow: Anna'));
    await tester.pumpAndSettle();
    expect(_toggled(tester, _button('Follow: Anna')), isFalse);
    expect(tester.widget<HugIcon>(find.byType(HugIcon)).hugging, isFalse);
  });

  testWidgets('a screen reader can follow and stop following', (tester) async {
    final handle = tester.ensureSemantics();
    var following = false;
    await tester.pumpWidget(_app(StatefulBuilder(
      builder: (context, setState) => FollowButton(
        following: following,
        name: 'Anna',
        onChanged: (f) async => setState(() => following = f),
      ),
    )));
    // One name whatever the state; the state is the toggle.
    tester.semantics.tap(find.semantics.byLabel('Follow: Anna'));
    await tester.pumpAndSettle();
    expect(following, isTrue);
    expect(_toggled(tester, _button('Follow: Anna')), isTrue);
    tester.semantics.tap(find.semantics.byLabel('Follow: Anna'));
    await tester.pumpAndSettle();
    expect(following, isFalse);
    handle.dispose();
  });

  testWidgets('the hug plays out over time, and at once without animations', (tester) async {
    HugPainter painter() => tester.widget<CustomPaint>(
          find.descendant(of: find.byType(HugIcon), matching: find.byType(CustomPaint)),
        ).painter! as HugPainter;

    await tester.pumpWidget(_app(const HugIcon(hugging: false)));
    expect(painter().t, 0);
    await tester.pumpWidget(_app(const HugIcon(hugging: true)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(painter().t, inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(painter().t, 1);

    await tester.pumpWidget(_app(const HugIcon(hugging: false), still: true));
    await tester.pump();
    expect(painter().t, 0);
  });

  test('the hug paints at every step without errors', () {
    for (final t in [0.0, 0.2, 0.4, 0.5, 0.7, 0.85, 1.0]) {
      final recorder = PictureRecorder();
      HugPainter(t: t, ink: Colors.black, paper: Colors.white, heart: Colors.red)
          .paint(Canvas(recorder), const Size(40, 40));
      recorder.endRecording();
    }
  });

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: the recipe page keeps comments folded until asked', (tester) async {
      await pumpNotebook(tester, size: size, location: '/recipe/r1');
      expect(tester.takeException(), isNull);
      const comment = 'Brava! I add a drop of Marsala to the coffee.';
      expect(find.text(comment), findsNothing);
      final heading = find.text('2 comments');
      expect(heading, findsOneWidget);

      await tester.ensureVisible(heading);
      await tester.tap(heading);
      await tester.pumpAndSettle();
      expect(find.text(comment), findsOneWidget);
      expect(tester.takeException(), isNull);

      // "Make it my way" written out, then small drawings with names.
      expect(find.text('Make it my way'), findsOneWidget);
      expect(find.byTooltip('Favorite'), findsOneWidget);
    });

    testWidgets("$name: a comment's author opens their profile", (tester) async {
      final router = await _openComments(tester, size);
      await _tapComment(tester, find.text('Nonna Lia'));
      expect(_top(router), '/user/u3');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('my own comment opens my profile', (tester) async {
    final router = await _openComments(tester, const Size(390, 844));
    await _tapComment(tester, find.descendant(of: find.byKey(const ValueKey('comments')), matching: find.text('Stefano')));
    expect(_top(router), '/user/u1');
  });

  testWidgets("tapping a comment's text stays on the recipe", (tester) async {
    final router = await _openComments(tester, const Size(390, 844));
    await _tapComment(tester, find.text('Brava! I add a drop of Marsala to the coffee.'));
    expect(_top(router), '/recipe/r1');
  });

  testWidgets('comments stand on the rules, under their heading', (tester) async {
    await _openComments(tester, const Size(390, 844));
    final heading = _baseline(tester, find.text('2 comments'));
    for (final words in ['Nonna Lia', 'Brava! I add a drop of Marsala to the coffee.', 'Stefano', 'Made it for Christmas, gone in ten minutes.']) {
      final text = find.descendant(of: find.byKey(const ValueKey('comments')), matching: find.text(words));
      final off = (_baseline(tester, text) - heading) % Rules.pitch;
      expect(math.min(off, Rules.pitch - off), lessThan(1.5), reason: words);
    }
  });

  testWidgets('everything on the recipe page is large enough to tap, comments folded or open', (tester) async {
    await pumpNotebook(tester, size: const Size(390, 844), location: '/recipe/r1');
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await _tapComment(tester, find.text('2 comments'));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: the comments heading is large enough to tap, closed and open', (tester) async {
      await pumpNotebook(tester, size: size, location: '/recipe/r1');
      Finder heading() => find.ancestor(of: find.text('2 comments'), matching: find.byType(PaperTap)).first;
      await tester.ensureVisible(heading());
      await tester.pumpAndSettle();
      expect(tester.getSize(heading()).height, greaterThanOrEqualTo(48), reason: 'closed');

      await _tapComment(tester, find.text('2 comments'));
      expect(tester.getSize(heading()).height, greaterThanOrEqualTo(48), reason: 'open');
    });
  }

  testWidgets('the "Add a comment" line is large enough to tap, and tapping around it writes in it', (tester) async {
    await _openComments(tester, const Size(390, 844));
    final field = find.descendant(of: find.byKey(const ValueKey('comments')), matching: find.byType(EditableText));
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    // Just above the line of writing, still inside the place to tap.
    final line = tester.getRect(field);
    await tester.tapAt(Offset(line.center.dx, line.top - 10));
    await tester.pump();
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
  });
}

/// The recipe r1 with its two comments unfolded.
Future<GoRouter> _openComments(WidgetTester tester, Size size) async {
  final router = await pumpNotebook(tester, size: size, location: '/recipe/r1');
  await _tapComment(tester, find.text('2 comments'));
  return router;
}

Future<void> _tapComment(WidgetTester tester, Finder f) async {
  expect(f, findsOneWidget);
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}
