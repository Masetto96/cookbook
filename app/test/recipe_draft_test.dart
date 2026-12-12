import 'dart:convert';

import 'package:cookbook/data/models.dart';
import 'package:cookbook/data/recipe_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads a full draft from the function', () {
    final d = RecipeDraft.fromJson({
      'title': 'Torta di mele',
      'kind': 'sweet',
      'servings': 8,
      'description': 'Quella della nonna.',
      'ingredients': ['200 g farina', '3 uova', 'sale q.b.'],
      'steps': ['Accendi il forno a 180 gradi.', 'Mescola e inforna.'],
      'utensils': ['oven', 'whisk'],
      'transcript': 'Torta di mele per otto persone...',
    });
    expect(d.title, 'Torta di mele');
    expect(d.kind, 'sweet');
    expect(d.servings, 8);
    expect(d.description, 'Quella della nonna.');
    expect(d.ingredients, ['200 g farina', '3 uova', 'sale q.b.']);
    expect(d.steps, hasLength(2));
    expect(d.utensils, ['oven', 'whisk']);
    expect(d.transcript, startsWith('Torta di mele'));
  });

  test('falls back to safe defaults', () {
    final d = RecipeDraft.fromJson({});
    expect(d.title, '');
    expect(d.kind, 'savoury');
    expect(d.servings, 4);
    expect(d.ingredients, isEmpty);
    expect(d.steps, isEmpty);
    expect(d.utensils, isEmpty);
    expect(d.transcript, '');
  });

  test('cleans malformed values', () {
    final d = RecipeDraft.fromJson({
      'title': '  Pasta  ',
      'kind': 'dolce',
      'servings': 500,
      'ingredients': ['  pasta  ', '', 3, null, '   '],
      'steps': 'not a list',
      'utensils': ['oven', 'microwave', 'oven'],
    });
    expect(d.title, 'Pasta');
    expect(d.kind, 'savoury');
    expect(d.servings, 100);
    expect(d.ingredients, ['pasta']);
    expect(d.steps, isEmpty);
    expect(d.utensils, ['oven']);
    expect(RecipeDraft.fromJson({'servings': 0}).servings, 1);
    expect(RecipeDraft.fromJson({'servings': 2.6}).servings, 3);
  });

  test('a time of 1 minute to a week, else none', () {
    expect(RecipeDraft.fromJson({'total_minutes': 45}).totalMinutes, 45);
    expect(RecipeDraft.fromJson({'total_minutes': 89.6}).totalMinutes, 90);
    expect(RecipeDraft.fromJson({'total_minutes': 10080}).totalMinutes, 10080);
    expect(RecipeDraft.fromJson({'total_minutes': 10081}).totalMinutes, isNull);
    expect(RecipeDraft.fromJson({'total_minutes': 0}).totalMinutes, isNull);
    expect(RecipeDraft.fromJson({'total_minutes': null}).totalMinutes, isNull);
    expect(RecipeDraft.fromJson({'total_minutes': '45'}).totalMinutes, isNull);
    expect(RecipeDraft.fromJson({}).totalMinutes, isNull);
  });

  test('a draft from a link carries its source', () {
    expect(RecipeDraft.fromJson({'source_url': 'https://x.it/a'}).sourceUrl, 'https://x.it/a');
    expect(RecipeDraft.fromJson({'source_url': ''}).sourceUrl, isNull);
    expect(RecipeDraft.fromJson({'source_url': 'javascript:alert(1)'}).sourceUrl, isNull);
    expect(RecipeDraft.fromJson({}).sourceUrl, isNull);
  });

  test('a recipe card reads its source and names the site', () {
    RecipeCard card(Object? source) => RecipeCard.fromMap({
          'id': 'r',
          'author_id': 'u',
          'author_username': 'u',
          'author_display_name': 'U',
          'title': 'T',
          'source_url': source,
        });
    final c = card('https://www.giallozafferano.it/ricetta/pasta');
    expect(c.sourceUrl, 'https://www.giallozafferano.it/ricetta/pasta');
    expect(c.sourceHost, 'giallozafferano.it');
    expect(card('https://blog.example.com/x').sourceHost, 'blog.example.com');
    expect(card(null).sourceUrl, isNull);
    expect(card(null).sourceHost, isNull);
  });

  test('an import survives JSON and back', () {
    final x = ImportedDraft(
      RecipeDraft.fromJson({
        'title': 'Torta di mele',
        'kind': 'sweet',
        'servings': 8,
        'total_minutes': 45,
        'description': 'Quella della nonna.',
        'ingredients': ['200 g farina', '3 uova'],
        'steps': ['Accendi il forno.', 'Inforna.'],
        'utensils': ['oven', 'whisk'],
        'transcript': 'Torta di mele per otto',
        'source_url': 'https://example.com/r',
      }),
      byVoice: true,
    );
    final y = ImportedDraft.fromJson(jsonDecode(jsonEncode(x.toJson())) as Map<String, dynamic>);
    final a = x.draft, b = y.draft;
    expect(b.title, a.title);
    expect(b.kind, 'sweet');
    expect(b.servings, 8);
    expect(b.totalMinutes, 45);
    expect(b.description, a.description);
    expect(b.ingredients, a.ingredients);
    expect(b.steps, a.steps);
    expect(b.utensils, a.utensils);
    expect(b.transcript, a.transcript);
    expect(b.sourceUrl, 'https://example.com/r');
    expect(y.byVoice, isTrue);
  });

  test('an import without by_voice is not by voice', () {
    final y = ImportedDraft.fromJson({
      'draft': {'title': 'X'},
    });
    expect(y.draft.title, 'X');
    expect(y.byVoice, isFalse);
  });
}
