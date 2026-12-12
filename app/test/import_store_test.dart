import 'package:cookbook/data/import_slot.dart';
import 'package:cookbook/data/import_store.dart';
import 'package:cookbook/data/recipe_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final pasta = ImportedDraft(RecipeDraft.fromJson({'title': 'Pasta e ceci'}));

  setUp(forgetImport);

  test('keeps the latest import under its id', () {
    keepImport('a1', pasta);
    expect(keptImport('a1')?.draft.title, 'Pasta e ceci');
    expect(keptImport('zz'), isNull);
    expect(keptImport(null), isNull);
  });

  test('a newer import replaces the older', () {
    keepImport('a1', pasta);
    keepImport('b2', ImportedDraft(RecipeDraft.fromJson({'title': 'Pane'}), byVoice: true));
    expect(keptImport('a1'), isNull);
    expect(keptImport('b2')?.draft.title, 'Pane');
    expect(keptImport('b2')?.byVoice, isTrue);
  });

  test('forgetImport empties the slot', () {
    keepImport('a1', pasta);
    forgetImport();
    expect(keptImport('a1'), isNull);
    expect(readImportSlot(), isNull);
  });

  test('a corrupt slot reads as nothing', () {
    writeImportSlot('{not json');
    expect(keptImport('a1'), isNull);
    writeImportSlot('{"id":"a1","imported":5}');
    expect(keptImport('a1'), isNull);
    writeImportSlot('[1, 2]');
    expect(keptImport('a1'), isNull);
  });

  test('ids are 8 base-36 characters and differ', () {
    final a = newImportId(), b = newImportId();
    expect(a, matches(RegExp(r'^[0-9a-z]{8}$')));
    expect(b, matches(RegExp(r'^[0-9a-z]{8}$')));
    expect(a, isNot(b));
  });
}
