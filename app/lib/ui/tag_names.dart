import '../l10n/app_localizations.dart';

/// What a tag is called on a recipe ("Vegetarian"): a key from
/// [RecipeTag.all]. An unknown key is shown as it is.
String recipeTagName(AppLocalizations l, String key) => switch (key) {
      'vegetarian' => l.tagVegetarian,
      'vegan' => l.tagVegan,
      'gluten_free' => l.tagGlutenFree,
      'fish' => l.tagFish,
      'meat' => l.tagMeat,
      'pasta' => l.tagPasta,
      'soups' => l.tagSoups,
      'snacks' => l.tagSnacks,
      'spicy' => l.tagSpicy,
      'comfort' => l.tagComfort,
      'quick' => l.tagQuick,
      'slow' => l.tagSlow,
      'one_pot' => l.tagOnePot,
      'baking' => l.tagBaking,
      'budget' => l.tagBudget,
      'leftovers' => l.tagLeftovers,
      _ => key,
    };

/// What a tag is called on a person's page ("Vegetables"): a key from
/// [TasteTag.all]. An unknown key is shown as it is.
String tasteTagName(AppLocalizations l, String key) => switch (key) {
      'vegetarian' => l.tasteVegetarian,
      'vegan' => l.tasteVegan,
      'gluten_free' => l.tasteGlutenFree,
      'fish' => l.tasteFish,
      'meat' => l.tasteMeat,
      'pasta' => l.tastePasta,
      'soups' => l.tasteSoups,
      'snacks' => l.tasteSnacks,
      'spicy' => l.tasteSpicy,
      'comfort' => l.tasteComfort,
      'quick' => l.tasteQuick,
      'slow' => l.tasteSlow,
      'one_pot' => l.tasteOnePot,
      'baking' => l.tasteBaking,
      'budget' => l.tasteBudget,
      'leftovers' => l.tasteLeftovers,
      'sweet_tooth' => l.tasteSweetTooth,
      'crowd' => l.tasteCrowd,
      'learning' => l.tasteLearning,
      _ => key,
    };
