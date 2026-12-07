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
}
