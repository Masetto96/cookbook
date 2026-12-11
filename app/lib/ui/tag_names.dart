import '../l10n/app_localizations.dart';

/// What a tag is called on a recipe ("Vegetarian"): a key from
/// [RecipeTag.all]. An unknown key is shown as it is.
String recipeTagName(AppLocalizations l, String key) => switch (key) {
      'vegetarian' => l.tagVegetarian,
      'vegan' => l.tagVegan,
      'gluten_free' => l.tagGlutenFree,
      'fish' => l.tagFish,
      'meat' => l.tagMeat,
      'spicy' => l.tagSpicy,
      'quick' => l.tagQuick,
      'slow' => l.tagSlow,
      'baking' => l.tagBaking,
      _ => key,
    };

/// What a tag is called on a person's page ("Veggie lover"): a key from
/// [TasteTag.all]. An unknown key is shown as it is.
String tasteTagName(AppLocalizations l, String key) => switch (key) {
      'vegetarian' => l.tasteVegetarian,
      'vegan' => l.tasteVegan,
      'gluten_free' => l.tasteGlutenFree,
      'fish' => l.tasteFish,
      'meat' => l.tasteMeat,
      'spicy' => l.tasteSpicy,
      'quick' => l.tasteQuick,
      'slow' => l.tasteSlow,
      'baking' => l.tasteBaking,
      'sweet_tooth' => l.tasteSweetTooth,
      'crowd' => l.tasteCrowd,
      'learning' => l.tasteLearning,
      _ => key,
    };
