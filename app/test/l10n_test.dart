import 'dart:convert';
import 'dart:io';

import 'package:cookbook/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _arb(String code) =>
    jsonDecode(File('lib/l10n/app_$code.arb').readAsStringSync()) as Map<String, dynamic>;

void main() {
  test('the four languages have exactly the same keys and placeholders', () {
    final en = _arb('en');
    final keys = en.keys.where((k) => !k.startsWith('@')).toSet();
    for (final code in ['it', 'es', 'fr']) {
      final arb = _arb(code);
      expect(arb.keys.where((k) => !k.startsWith('@')).toSet(), keys, reason: code);
      for (final k in keys) {
        // Placeholder names come from the English template's metadata.
        final meta = en['@$k'] as Map<String, dynamic>?;
        final placeholders = (meta?['placeholders'] as Map<String, dynamic>? ?? {}).keys;
        for (final p in placeholders) {
          expect(arb[k] as String, contains('{$p'), reason: '$code.$k keeps {$p}');
        }
      }
    }
  });

  test('supported locales are the four', () {
    expect(AppLocalizations.supportedLocales.map((l) => l.languageCode).toSet(), {'it', 'en', 'es', 'fr'});
  });

  test('no "2 minutes" left in the voice copy', () {
    for (final code in ['it', 'en', 'es', 'fr']) {
      final l = lookupAppLocalizations(Locale(code));
      expect(l.voiceLimit, contains('3'), reason: code);
      expect(l.voiceErrTooLong, contains('3'), reason: code);
    }
  });

  test('the French privacy notes say the voice is not kept, not "not recorded"', () {
    final fr = lookupAppLocalizations(const Locale('fr'));
    for (final note in [fr.newRecipeNotePrivacy, fr.voicePrivacy]) {
      expect(note, isNot(contains('enregistr')));
      expect(note, contains('conserv'));
    }
  });

  test('the privacy page lists nothing the app no longer keeps (collections were dropped)', () {
    for (final code in ['it', 'en', 'es', 'fr']) {
      final what = lookupAppLocalizations(Locale(code)).privacyWhat.toLowerCase();
      for (final word in ['collection', 'raccolt', 'colecci']) {
        expect(what, isNot(contains(word)), reason: code);
      }
    }
  });

  test('the Italian hidden-profile note is gender-neutral', () {
    final it = lookupAppLocalizations(const Locale('it')).hiddenProfile;
    expect(it, isNot(contains('gli altri')));
    expect(it, contains('*'));
  });
}
