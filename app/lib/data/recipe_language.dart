import 'package:flutter/foundation.dart';

import 'models.dart';

Set<String> _set(String words) => words.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toSet();

/// Frequent words per language: articles, prepositions, conjunctions, common
/// recipe verbs and a few staple ingredients. Only words that are not a real
/// word in any of the other three languages (so no `le`, `en`, `al`, `a`,
/// `in`, `pan`, `se`, `pour`, ...); a test keeps the four lists disjoint.
@visibleForTesting
final Map<String, Set<String>> languageWords = {
  'it': _set('''
    ed di dello della dei degli delle dal dalla nel nella nei nelle sul sulla nell dall sull
    tra che poi finché quando anche tutto tutti più bene minuti
    aggiungere aggiungi unire unisci mescolare mescola cuocere cuoci lasciare lascia versare versa
    mettere metti tagliare taglia sbattere sbatti portare servire servi quindi inforna scola copri
    fuoco forno teglia padella pentola stampo
    zucchero farina uova olio aglio cipolla tuorli spicchi rametto tazza freddo secchi amaro
  '''),
  'en': _set('''
    the of and with to for until then about add stir mix cook let leave put cut beat bring
    serve heat bake fold cover fry simmer soak dip lay keep is it them they so just before after
    over from into half each
    sugar flour eggs butter oil garlic onion cup tablespoon teaspoon pinch salt water oven fridge
    overnight soft
  '''),
  'es': _set('''
    el los unos unas para por hasta luego después minutos
    añadir añade mezclar mezcla cocer cuece dejar deja verter vierte poner pon cortar batir bate
    llevar sirve hornea hornear enfriar
    fuego horno sartén olla azúcar harina huevos mantequilla aceite ajo cebolla pimienta
    cucharada cucharadita pizca agua sus nevera rallado
  '''),
  'fr': _set('''
    des du au aux et ou dans avec jusqu puis ensuite
    ajouter ajoute mélanger mélange cuire cuis laisser laisse verser sers refroidir
    feu poêle sucre farine oeufs œufs beurre huile oignon cuillère cuillères soupe pincée sel eau
    est sont réfrigérateur crème gousses selon goût morceaux
  '''),
};

/// Guesses a recipe's language from its words: 'it', 'en', 'es' or 'fr', or
/// null when it is not confident (too little text, or a mix of languages).
/// A wrong confident answer is worse than null, so the bar is high.
String? detectRecipeLanguage(String text) {
  final tokens = text.toLowerCase().split(RegExp(r'[^\p{L}]+', unicode: true)).where((t) => t.isNotEmpty);
  final hits = {for (final code in languageWords.keys) code: 0};
  for (final token in tokens) {
    for (final entry in languageWords.entries) {
      if (entry.value.contains(token)) hits[entry.key] = hits[entry.key]! + 1;
    }
  }
  final ranked = hits.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final best = ranked[0];
  final runnerUp = ranked[1].value;
  if (best.value < 4 || best.value < runnerUp * 2) return null;
  return best.key;
}

/// The text the detector reads: description, ingredient lines and steps, one
/// per line. The title is left out (names like "Tiramisù" say little).
String recipeTextForDetection(RecipeDetail r) => [
      if (r.card.description != null) r.card.description!,
      for (final i in r.ingredients) i.line,
      for (final s in r.steps) s.body,
    ].join('\n');
