import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

/// A recipe's texts in the reader's language.
class RecipeTranslation {
  const RecipeTranslation({
    required this.sourceLanguage,
    this.description,
    this.forkNote,
    required this.ingredients,
    required this.steps,
  });

  final String sourceLanguage;
  final String? description;
  final String? forkNote;
  final List<String> ingredients;
  final List<String> steps;
}

sealed class TranslationResult {}

class Translated extends TranslationResult {
  Translated(this.translation);
  final RecipeTranslation translation;
}

/// The recipe is already in the asked language.
class SameLanguage extends TranslationResult {
  SameLanguage(this.language);
  final String language;
}

/// Any failure: the function's errors, no network, a malformed answer.
class TranslationUnavailable implements Exception {
  const TranslationUnavailable();
}

/// Calls the `translate-recipe` function and returns its JSON; throws on
/// non-2xx. Replaced in tests.
typedef TranslateRecipeClient = Future<Map<String, dynamic>> Function(
    {required String recipeId, required String language, String? sourceHint});

TranslateRecipeClient translateRecipeClient = _invokeFunction;

Future<Map<String, dynamic>> _invokeFunction(
    {required String recipeId, required String language, String? sourceHint}) async {
  final response = await Supabase.instance.client.functions.invoke('translate-recipe', body: {
    'recipe_id': recipeId,
    'language': language,
    if (sourceHint != null) 'source_hint': sourceHint,
  });
  final data = response.data;
  if (data is! Map) throw const TranslationUnavailable();
  return Map<String, dynamic>.from(data);
}

/// Throws [TranslationUnavailable] on any failure or malformed answer.
Future<TranslationResult> translateRecipe(String recipeId, String language, {String? sourceHint}) async {
  try {
    final data = await translateRecipeClient(recipeId: recipeId, language: language, sourceHint: sourceHint);
    final source = data['source_language'];
    switch (data['status']) {
      case 'same_language':
        if (source is String) return SameLanguage(source);
      case 'translated':
        final ingredients = data['ingredients'];
        final steps = data['steps'];
        final description = data['description'];
        final forkNote = data['fork_note'];
        if (source is String &&
            ingredients is List &&
            ingredients.every((e) => e is String) &&
            steps is List &&
            steps.every((e) => e is String) &&
            (description == null || description is String) &&
            (forkNote == null || forkNote is String)) {
          return Translated(RecipeTranslation(
            sourceLanguage: source,
            description: description as String?,
            forkNote: forkNote as String?,
            ingredients: List<String>.from(ingredients),
            steps: List<String>.from(steps),
          ));
        }
    }
  } catch (_) {
    // Fall through: every failure looks the same to the reader.
  }
  throw const TranslationUnavailable();
}

/// [r] with the translated description, fork note, ingredients and steps;
/// title and the rest unchanged.
RecipeDetail applyTranslation(RecipeDetail r, RecipeTranslation t) => RecipeDetail(
      card: r.card.withTexts(description: t.description, forkNote: t.forkNote),
      ingredients: [for (final line in t.ingredients) Ingredient(line)],
      steps: [for (final body in t.steps) RecipeStep(body)],
      parent: r.parent,
      forks: r.forks,
      isFavorite: r.isFavorite,
    );

const _rememberedKey = 'translated_recipes';

/// Whether this device opens [recipeId] translated.
Future<bool> isRememberedTranslated(String recipeId) async {
  final prefs = await SharedPreferences.getInstance();
  return (prefs.getStringList(_rememberedKey) ?? const []).contains(recipeId);
}

Future<void> rememberTranslated(String recipeId, bool translated) async {
  final prefs = await SharedPreferences.getInstance();
  final ids = {...?prefs.getStringList(_rememberedKey)};
  if (translated ? !ids.add(recipeId) : !ids.remove(recipeId)) return;
  await prefs.setStringList(_rememberedKey, ids.toList());
}
