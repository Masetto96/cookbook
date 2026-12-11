import '../data/models.dart';
import '../l10n/app_localizations.dart';
import 'format.dart';
import 'widgets/utensil_icon.dart';

/// A recipe as plain text, to paste into a message: the title and headings
/// between asterisks, which WhatsApp and Telegram show in bold and which
/// read fine anywhere else. The ingredients are scaled to [servings], the
/// number of people the page is showing.
String recipeAsText(AppLocalizations l, RecipeDetail recipe, {required int servings}) {
  final card = recipe.card;
  final out = StringBuffer()
    ..writeln('*${card.title.trim()}*')
    ..writeln(l.recipeByAuthor(card.authorDisplayName));
  final description = card.description?.trim();
  if (description != null && description.isNotEmpty) {
    out
      ..writeln()
      ..writeln(description);
  }

  out
    ..writeln()
    ..writeln([l.forPeople(servings), if (card.totalMinutes case final m?) formatDuration(l, m)].join(' · '));

  if (recipe.ingredients.isNotEmpty) {
    out
      ..writeln()
      ..writeln('*${l.ingredients}*');
    for (final ing in recipe.ingredients) {
      out.writeln('- ${scaleIngredientLine(ing.line, card.servings, servings).trim()}');
    }
  }

  if (card.utensils.isNotEmpty) {
    out
      ..writeln()
      ..writeln('*${l.utensils}*');
    for (final u in card.utensils) {
      out.writeln('- ${utensilLabel(l, u)}');
    }
  }

  if (recipe.steps.isNotEmpty) {
    out
      ..writeln()
      ..writeln('*${l.steps}*');
    for (final (i, s) in recipe.steps.indexed) {
      if (i > 0) out.writeln();
      out.writeln('${i + 1}. ${s.body.trim()}');
    }
  }

  final forkNote = card.forkNote?.trim();
  if (forkNote != null && forkNote.isNotEmpty) {
    out
      ..writeln()
      ..writeln('${l.whatChanged}: $forkNote');
  }

  // The whole address, so the message shows it as a link.
  if (card.sourceUrl != null) {
    out
      ..writeln()
      ..writeln(l.adaptedFrom(card.sourceUrl!));
  }

  return out.toString().trimRight();
}
