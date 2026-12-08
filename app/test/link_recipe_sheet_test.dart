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

/// Opens the sheet from a button and keeps what it returns.
Future<List<RecipeDraft?>> _open(WidgetTester tester) async {
  final results = <RecipeDraft?>[];
  await tester.pumpWidget(MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async => results.add(await showLinkRecipeSheet(context)),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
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
    pickPdf = () async => PickedImage(Uint8List.fromList([0x25, 0x50, 0x44, 0x46]), 'torta.pdf', 'application/pdf');
  });

  testWidgets('shows the link field, the other ways in and the notes', (tester) async {
    await _open(tester);
    expect(find.text('A recipe from a link'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Read it'), findsOneWidget);
    expect(find.text('Paste the text'), findsOneWidget);
    expect(find.text('Add screenshots'), findsOneWidget);
    expect(find.text('Upload a PDF'), findsOneWidget);
    expect(
      find.text('We keep the ingredients, write the method in our own words and link back to the original.'),
      findsOneWidget,
    );
    expect(find.text("You'll be able to check and change everything before saving."), findsOneWidget);
  });

  testWidgets('reading a link returns the draft with its source', (tester) async {
    answers.add(_answer());
    final results = await _open(tester);
    await tester.enterText(find.byType(TextField), _url);
    await tester.tap(find.widgetWithText(FilledButton, 'Read it'));
    await tester.pumpAndSettle();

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
    await tester.enterText(find.byType(TextField), 'https://www.instagram.com/p/abc/');
    await tester.tap(find.widgetWithText(FilledButton, 'Read it'));
    await tester.pumpAndSettle();

    expect(find.text("Couldn't open this page. Paste the text or add a screenshot instead."), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2), reason: 'the paste box opened');
    expect(results, isEmpty, reason: 'still open');

    await tester.enterText(find.byType(TextField).last, 'Biscotti: 250 g farina, 125 g burro. Impastare.');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Read the text'));
    await tester.tap(find.widgetWithText(FilledButton, 'Read the text'));
    await tester.pumpAndSettle();

    expect(sent.last.text, 'Biscotti: 250 g farina, 125 g burro. Impastare.');
    expect(sent.last.url, 'https://www.instagram.com/p/abc/');
    expect(results.single, isNotNull);
  });

  testWidgets('a bad link says so', (tester) async {
    answers.add(_error('bad_link', 400));
    await _open(tester);
    await tester.enterText(find.byType(TextField), 'ftp://x');
    await tester.tap(find.widgetWithText(FilledButton, 'Read it'));
    await tester.pumpAndSettle();
    expect(find.text("That doesn't look like a link to a web page. Check it and try again."), findsOneWidget);
  });

  testWidgets('Read it needs a link', (tester) async {
    await _open(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Read it'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
  });

  testWidgets('screenshots are sent with the link as their source', (tester) async {
    answers.add(_answer(source: 'https://www.instagram.com/p/abc/'));
    final results = await _open(tester);
    await tester.enterText(find.byType(TextField), 'https://www.instagram.com/p/abc/');
    await tester.tap(find.text('Add screenshots'));
    await tester.pumpAndSettle();

    expect(sent.single.url, 'https://www.instagram.com/p/abc/');
    expect(sent.single.images.map((i) => (i.name, i.mimeType, i.bytes.length)), [
      ('a.png', 'image/png', 3),
      ('b.jpg', 'image/jpeg', 2),
    ]);
    expect(results.single?.sourceUrl, 'https://www.instagram.com/p/abc/');
  });

  testWidgets('no screenshots chosen: nothing is sent', (tester) async {
    pickScreenshots = () async => [];
    await _open(tester);
    await tester.tap(find.text('Add screenshots'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
  });

  testWidgets('a PDF is sent without the link and returns the draft', (tester) async {
    answers.add(_answer(source: null)..['description'] = 'La torta della nonna Pina.');
    final results = await _open(tester);
    await tester.enterText(find.byType(TextField), _url);
    await tester.tap(find.text('Upload a PDF'));
    await tester.pumpAndSettle();

    final request = sent.single;
    expect(request.pdf?.name, 'torta.pdf');
    expect(request.pdf?.mimeType, 'application/pdf');
    expect(request.url, isNull, reason: 'a family document has no source');
    expect(request.text, isNull);
    expect(request.images, isEmpty);
    expect(results.single?.sourceUrl, isNull);
    expect(results.single?.description, 'La torta della nonna Pina.');
  });

  testWidgets('a PDF without text suggests screenshots and opens the other ways in', (tester) async {
    answers.add(_error('no_text'));
    final results = await _open(tester);
    await tester.tap(find.text('Upload a PDF'));
    await tester.pumpAndSettle();

    expect(
      find.text("This PDF has no text in it, it's probably a scan. Add screenshots of it instead."),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNWidgets(2), reason: 'the paste box opened');
    expect(results, isEmpty, reason: 'still open');
  });

  testWidgets('a PDF too long for one recipe says so', (tester) async {
    answers.add(_error('too_large', 413));
    await _open(tester);
    await tester.tap(find.text('Upload a PDF'));
    await tester.pumpAndSettle();
    expect(find.text('This PDF is too long to read as one recipe. Upload a PDF with just one recipe.'), findsOneWidget);
  });

  for (final (how, picker) in [
    ('known before reading', () async => throw const PdfTooLarge()),
    ('found after reading', () async => PickedImage(Uint8List(maxPdfBytes + 1), 'big.pdf', 'application/pdf')),
  ]) {
    testWidgets('a PDF over 10 MB is refused before sending ($how)', (tester) async {
      pickPdf = picker;
      await _open(tester);
      await tester.tap(find.text('Upload a PDF'));
      await tester.pumpAndSettle();
      expect(sent, isEmpty);
      expect(
        find.text('This PDF file is over 10 MB. Save it again without photos, or with smaller ones.'),
        findsOneWidget,
      );
    });
  }

  testWidgets('a PDF that can\'t be opened says so, not "this page"', (tester) async {
    answers.add(_error('cant_read', 400));
    await _open(tester);
    await tester.tap(find.text('Upload a PDF'));
    await tester.pumpAndSettle();
    expect(
      find.text("Couldn't open this PDF. If it has a password, save it without one, or add screenshots instead."),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNWidgets(2), reason: 'the paste box opened');
  });

  testWidgets('no PDF chosen: nothing is sent', (tester) async {
    pickPdf = () async => null;
    await _open(tester);
    await tester.tap(find.text('Upload a PDF'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    expect(find.byIcon(Icons.error_outline), findsNothing);
  });
}
