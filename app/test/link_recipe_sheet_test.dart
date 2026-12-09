import 'dart:async';
import 'dart:typed_data';

import 'package:cookbook/data/recipe_draft.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/link/link_recipe_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _url = 'https://www.giallozafferano.it/ricetta/pasta-e-ceci';

Map<String, dynamic> _answer({String? source = _url}) => {
      'title': 'Pasta e ceci',
      'kind': 'savoury',
      'servings': 4,
      'description': '',
      'ingredients': ['200 g ceci', '250 g ditalini'],
      'steps': ['Cuoci i ceci.', 'Aggiungi la pasta.'],
      'utensils': ['pot'],
      'source_url': source ?? '',
    };

FunctionException _error(String code, [int status = 422]) =>
    FunctionException(status: status, details: {'error': code, 'message': code});

final _pdf = PickedImage(Uint8List.fromList([0x25, 0x50, 0x44, 0x46]), 'torta.pdf', 'application/pdf');
const _insta = 'https://www.instagram.com/p/abc/';

/// Opens the sheet from a button, in [mode], and keeps what it returns.
Future<List<RecipeDraft?>> _open(
  WidgetTester tester, {
  LinkMode mode = LinkMode.link,
  List<PickedImage> images = const [],
  PickedImage? pdf,
  bool settle = true,
}) async {
  final results = <RecipeDraft?>[];
  await tester.pumpWidget(MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async =>
              results.add(await showLinkRecipeSheet(context, mode: mode, images: images, pdf: pdf)),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // Still waiting: the spinner never settles.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }
  return results;
}

void main() {
  late List<LinkRequest> sent;
  late List<Object> answers; // a Map to answer with, or an exception to throw

  setUp(() {
    sent = [];
    answers = [];
    linkRecipeClient = (request) async {
      sent.add(request);
      final next = answers.removeAt(0);
      if (next is Map<String, dynamic>) return next;
      throw next;
    };
    pickScreenshots = () async => [
          PickedImage(Uint8List.fromList([1, 2, 3]), 'a.png', 'image/png'),
          PickedImage(Uint8List.fromList([4, 5]), 'b.jpg', 'image/jpeg'),
        ];
  });

  Future<void> tapButton(WidgetTester tester, String label) async {
    final f = find.widgetWithText(FilledButton, label);
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  group('link mode', () {
    testWidgets('no PDF button, and the other ways only after a page can\'t be read', (tester) async {
      answers.add(_error('cant_read'));
      await _open(tester);
      expect(find.text('A recipe from a link'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Read it'), findsOneWidget);
      expect(find.text('Upload a PDF'), findsNothing);
      expect(find.text('Paste the text'), findsNothing);
      expect(find.text('Add screenshots'), findsNothing);
      expect(
        find.text('We keep the ingredients, write the method in our own words and link back to the original.'),
        findsOneWidget,
      );
      expect(find.text("You'll be able to check and change everything before saving."), findsOneWidget);

      await tester.enterText(find.byType(TextField), _insta);
      await tapButton(tester, 'Read it');
      expect(find.text('Upload a PDF'), findsNothing);
      expect(find.text('Paste the text'), findsOneWidget);
      expect(find.text('Add screenshots'), findsOneWidget);
    });

    testWidgets('the link field is ready to type in', (tester) async {
      await _open(tester);
      final field = find.descendant(of: find.byType(TextField), matching: find.byType(EditableText));
      expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
    });

    testWidgets('reading a link returns the draft with its source', (tester) async {
      answers.add(_answer());
      final results = await _open(tester);
      await tester.enterText(find.byType(TextField), _url);
      await tapButton(tester, 'Read it');

      expect(sent.single.url, _url);
      expect(sent.single.text, isNull);
      expect(sent.single.images, isEmpty);
      final draft = results.single!;
      expect(draft.title, 'Pasta e ceci');
      expect(draft.ingredients, ['200 g ceci', '250 g ditalini']);
      expect(draft.sourceUrl, _url);
    });

    testWidgets('a page that can\'t be read offers the text box, keeping the link', (tester) async {
      answers
        ..add(_error('cant_read'))
        ..add(_answer());
      final results = await _open(tester);
      await tester.enterText(find.byType(TextField), _insta);
      await tapButton(tester, 'Read it');

      expect(find.text("Couldn't open this page. Paste the text or add a screenshot instead."), findsOneWidget);
      expect(results, isEmpty, reason: 'still open');
      await tester.tap(find.text('Paste the text'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(2), reason: 'the paste box opened');

      await tester.enterText(find.byType(TextField).last, 'Biscotti: 250 g farina, 125 g burro. Impastare.');
      await tapButton(tester, 'Read the text');

      expect(sent.last.text, 'Biscotti: 250 g farina, 125 g burro. Impastare.');
      expect(sent.last.url, _insta);
      expect(results.single, isNotNull);
    });

    testWidgets('a bad link says so', (tester) async {
      answers.add(_error('bad_link', 400));
      await _open(tester);
      await tester.enterText(find.byType(TextField), 'ftp://x');
      await tapButton(tester, 'Read it');
      expect(find.text("That doesn't look like a link to a web page. Check it and try again."), findsOneWidget);
    });

    testWidgets('Read it needs a link', (tester) async {
      await _open(tester);
      await tapButton(tester, 'Read it');
      expect(sent, isEmpty);
    });

    testWidgets('screenshots after a page can\'t be read are sent with the link as their source', (tester) async {
      answers
        ..add(_error('cant_read'))
        ..add(_answer(source: _insta));
      final results = await _open(tester);
      await tester.enterText(find.byType(TextField), _insta);
      await tapButton(tester, 'Read it');
      await tester.tap(find.text('Add screenshots'));
      await tester.pumpAndSettle();

      expect(sent.last.url, _insta);
      expect(sent.last.images.map((i) => (i.name, i.mimeType, i.bytes.length)), [
        ('a.png', 'image/png', 3),
        ('b.jpg', 'image/jpeg', 2),
      ]);
      expect(results.single?.sourceUrl, _insta);
    });
  });

  group('text mode', () {
    const caption = 'Biscotti: 250 g farina, 125 g burro. Impastare.';

    testWidgets('the text box is focused; the link is optional and credited', (tester) async {
      answers
        ..add(_answer(source: null))
        ..add(_answer(source: _insta));
      var results = await _open(tester, mode: LinkMode.text);
      expect(find.text('Paste the text'), findsOneWidget, reason: 'the title');
      expect(find.text('Where did you find it? (optional)'), findsOneWidget);
      expect(find.textContaining('We keep the ingredients'), findsOneWidget);
      final box = find.byType(TextField).first;
      expect(tester.widget<EditableText>(find.descendant(of: box, matching: find.byType(EditableText))).focusNode.hasFocus, isTrue);

      await tester.enterText(box, caption);
      await tapButton(tester, 'Read the text');
      expect(sent.single.text, caption);
      expect(sent.single.url, isNull);
      expect(results.single, isNotNull);

      results = await _open(tester, mode: LinkMode.text);
      await tester.enterText(find.byType(TextField).first, caption);
      await tester.enterText(find.byType(TextField).last, _insta);
      await tapButton(tester, 'Read the text');
      expect(sent.last.text, caption);
      expect(sent.last.url, _insta);
    });

    testWidgets('Read the text needs some text', (tester) async {
      await _open(tester, mode: LinkMode.text);
      await tapButton(tester, 'Read the text');
      expect(sent, isEmpty);
    });
  });

  group('screenshots mode', () {
    late List<PickedImage> two;
    setUp(() async => two = await pickScreenshots());

    testWidgets('says how many, sends them with the optional link', (tester) async {
      answers
        ..add(_answer(source: null))
        ..add(_answer(source: _insta));
      final results = await _open(tester, mode: LinkMode.screenshots, images: two);
      expect(find.text('Add screenshots'), findsOneWidget, reason: 'the title');
      expect(find.text('2 screenshots'), findsOneWidget);
      expect(find.text('Where did you find it? (optional)'), findsOneWidget);

      await tapButton(tester, 'Read them');
      expect(sent.single.images.map((i) => i.name), ['a.png', 'b.jpg']);
      expect(sent.single.url, isNull);
      expect(results.single, isNotNull);

      await _open(tester, mode: LinkMode.screenshots, images: two);
      await tester.enterText(find.byType(TextField), _insta);
      await tapButton(tester, 'Read them');
      expect(sent.last.images, hasLength(2));
      expect(sent.last.url, _insta);
    });

    testWidgets('one screenshot says so', (tester) async {
      await _open(tester, mode: LinkMode.screenshots, images: [two.first]);
      expect(find.text('1 screenshot'), findsOneWidget);
    });
  });

  group('pdf mode', () {
    testWidgets('reads at once, without a link, no credit note', (tester) async {
      answers.add(_answer(source: null)..['description'] = 'La torta della nonna Pina.');
      final results = await _open(tester, mode: LinkMode.pdf, pdf: _pdf);

      final request = sent.single;
      expect(request.pdf?.name, 'torta.pdf');
      expect(request.pdf?.mimeType, 'application/pdf');
      expect(request.url, isNull, reason: 'a family document has no source');
      expect(request.text, isNull);
      expect(request.images, isEmpty);
      expect(results.single?.sourceUrl, isNull);
      expect(results.single?.description, 'La torta della nonna Pina.');
    });

    testWidgets('while reading: the title, the waiting line, no credit note', (tester) async {
      final reply = Completer<Map<String, dynamic>>();
      linkRecipeClient = (request) {
        sent.add(request);
        return reply.future;
      };
      await _open(tester, mode: LinkMode.pdf, pdf: _pdf, settle: false);
      expect(find.text('Upload a PDF'), findsOneWidget, reason: 'the title');
      expect(find.text('Reading the recipe…'), findsOneWidget);
      expect(find.textContaining('We keep the ingredients'), findsNothing);
      expect(find.text("You'll be able to check and change everything before saving."), findsOneWidget);
      reply.complete(_answer(source: null));
      await tester.pumpAndSettle();
    });

    testWidgets('no text offers screenshots, sent without a link', (tester) async {
      answers
        ..add(_error('no_text'))
        ..add(_answer(source: null));
      final results = await _open(tester, mode: LinkMode.pdf, pdf: _pdf);

      expect(
        find.text("This PDF has no text in it, it's probably a scan. Add screenshots of it instead."),
        findsOneWidget,
      );
      expect(results, isEmpty, reason: 'still open');
      expect(find.text('Paste the text'), findsNothing);
      await tester.tap(find.text('Add screenshots'));
      await tester.pumpAndSettle();

      expect(sent.last.images, hasLength(2));
      expect(sent.last.url, isNull);
      expect(sent.last.pdf, isNull);
      expect(results.single, isNotNull);
    });

    testWidgets('a passing failure can be tried again with the same PDF', (tester) async {
      answers
        ..add(const FunctionException(status: 0))
        ..add(_answer(source: null));
      final results = await _open(tester, mode: LinkMode.pdf, pdf: _pdf);
      expect(find.text('No connection. Check your internet, then try again.'), findsOneWidget);
      expect(results, isEmpty, reason: 'still open');

      await tapButton(tester, 'Try again');
      expect(sent, hasLength(2));
      expect(sent.last.pdf?.name, 'torta.pdf');
      expect(sent.last.url, isNull);
      expect(results.single, isNotNull);
    });

    testWidgets('a PDF that is not a recipe has nothing to try again', (tester) async {
      answers.add(_error('not_a_recipe'));
      await _open(tester, mode: LinkMode.pdf, pdf: _pdf);
      expect(find.widgetWithText(FilledButton, 'Try again'), findsNothing);
    });

    testWidgets('too long for one recipe says so', (tester) async {
      answers.add(_error('too_large', 413));
      await _open(tester, mode: LinkMode.pdf, pdf: _pdf);
      expect(find.text('This PDF is too long to read as one recipe. Upload a PDF with just one recipe.'), findsOneWidget);
    });

    testWidgets('one that can\'t be opened says so, not "this page", and offers screenshots', (tester) async {
      answers.add(_error('cant_read', 400));
      await _open(tester, mode: LinkMode.pdf, pdf: _pdf);
      expect(
        find.text("Couldn't open this PDF. If it has a password, save it without one, or add screenshots instead."),
        findsOneWidget,
      );
      expect(find.text('Add screenshots'), findsOneWidget);
    });
  });
}
