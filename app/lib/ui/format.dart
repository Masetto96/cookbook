import '../l10n/app_localizations.dart';

/// Scales a quantity for a different number of servings.
double? scaleQuantity(double? quantity, int baseServings, int servings) {
  if (quantity == null || baseServings <= 0) return quantity;
  return quantity * servings / baseServings;
}

/// Formats quantities the way a cook would write them:
/// 320 g, 1.5 kg, 1/2 tsp, 2 1/4 cup, 3 eggs.
String formatQuantity(double value, String? unit) {
  // Weights/volumes in g/ml: whole numbers, rounded to 5 above 50.
  if (unit == 'g' || unit == 'ml') {
    if (value >= 50) return (5 * (value / 5).round()).toString();
    return value.round().clamp(1, 1 << 30).toString();
  }
  // Spoons, cups and countable things: use common fractions.
  if (const {'tsp', 'tbsp', 'cup', 'piece', 'clove', 'slice', 'bunch', 'can', null}
      .contains(unit)) {
    return _fraction(value);
  }
  return _decimal(value);
}

String _decimal(double v) {
  final rounded = (v * 100).round() / 100;
  if (rounded == rounded.roundToDouble()) return rounded.toInt().toString();
  return rounded.toString();
}

const _fractions = [(0.25, '1/4'), (1 / 3, '1/3'), (0.5, '1/2'), (2 / 3, '2/3'), (0.75, '3/4')];

String _fraction(double v) {
  final whole = v.floor();
  final rest = v - whole;
  if (rest < 0.1) return '${whole == 0 ? 1 : whole}';
  if (rest > 0.9) return '${whole + 1}';
  final nearest = _fractions.reduce((a, b) => (rest - a.$1).abs() < (rest - b.$1).abs() ? a : b);
  if ((rest - nearest.$1).abs() > 0.06) return _decimal(v);
  return whole == 0 ? nearest.$2 : '$whole ${nearest.$2}';
}

String unitLabel(AppLocalizations l, String? unit) => switch (unit) {
      null => '',
      'tsp' => l.unitTsp,
      'tbsp' => l.unitTbsp,
      'cup' => l.unitCup,
      'piece' => l.unitPiece,
      'pinch' => l.unitPinch,
      'clove' => l.unitClove,
      'slice' => l.unitSlice,
      'bunch' => l.unitBunch,
      'can' => l.unitCan,
      _ => unit, // g, kg, ml, l are the same everywhere
    };

String formatMinutes(AppLocalizations l, int minutes) {
  if (minutes < 60) return l.minutesShort(minutes);
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? l.hoursShort(h) : '${l.hoursShort(h)} ${l.minutesShort(m)}';
}

/// Parses what people type as a quantity: "2", "0,5", "1.5", "1/2", "1 1/2".
/// Returns null for empty input (= to taste), throws FormatException otherwise.
double? parseQuantity(String input) {
  final s = input.trim().replaceAll(',', '.');
  if (s.isEmpty) return null;
  final mixed = RegExp(r'^(\d+)\s+(\d+)/(\d+)$').firstMatch(s);
  if (mixed != null) {
    return int.parse(mixed[1]!) + int.parse(mixed[2]!) / int.parse(mixed[3]!);
  }
  final frac = RegExp(r'^(\d+)/(\d+)$').firstMatch(s);
  if (frac != null) {
    final d = int.parse(frac[2]!);
    if (d == 0) throw const FormatException('division by zero');
    return int.parse(frac[1]!) / d;
  }
  final v = double.parse(s);
  if (v <= 0) throw const FormatException('must be positive');
  return v;
}

/// Inverse of [parseQuantity] for pre-filling the editor.
String quantityToInput(double? q) {
  if (q == null) return '';
  if (q == q.roundToDouble()) return q.toInt().toString();
  return q.toString();
}
