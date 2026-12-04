import 'package:cookbook/ui/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseQuantity', () {
    test('accepts common inputs', () {
      expect(parseQuantity(''), isNull);
      expect(parseQuantity('2'), 2);
      expect(parseQuantity('0,5'), 0.5);
      expect(parseQuantity('1.5'), 1.5);
      expect(parseQuantity('1/2'), 0.5);
      expect(parseQuantity('1 1/2'), 1.5);
    });

    test('rejects nonsense', () {
      expect(() => parseQuantity('abc'), throwsFormatException);
      expect(() => parseQuantity('-1'), throwsFormatException);
      expect(() => parseQuantity('1/0'), throwsFormatException);
    });
  });

  group('scaling and formatting', () {
    test('scales by servings', () {
      expect(scaleQuantity(320, 4, 2), 160);
      expect(scaleQuantity(null, 4, 2), isNull);
    });

    test('formats grams and fractions', () {
      expect(formatQuantity(163, 'g'), '165');
      expect(formatQuantity(12.4, 'g'), '12');
      expect(formatQuantity(0.5, 'tsp'), '1/2');
      expect(formatQuantity(2.25, 'cup'), '2 1/4');
      expect(formatQuantity(3, null), '3');
      expect(formatQuantity(1.25, 'kg'), '1.25');
    });
  });
}
