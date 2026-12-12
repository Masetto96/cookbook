import '../l10n/app_localizations.dart';

/// A recipe's time in the reader's language: "45 min", "2 h", "1 h 30 min".
String formatDuration(AppLocalizations l, int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return [
    if (h > 0) '$h ${l.hoursShort}',
    if (m > 0 || h == 0) '$m ${l.minutesShort}',
  ].join(' ');
}

/// Rescales the leading amount of a free-text ingredient line.
/// Returns [line] unchanged when there is no leading number,
/// or when baseServings == servings.
///
/// Recognised leading amounts (after optional whitespace): `3`, `1.5`, `1,5`,
/// `1/2`, `1 1/2`, `½ ¼ ¾ ⅓ ⅔` (alone or after a whole number, `1½`), and
/// ranges of those joined by `-` or `–` (both ends are scaled). Only that
/// leading amount is replaced; the rest of the line is kept byte-for-byte.
///
/// Output rounding: ≥ 50 to the nearest 5; ≥ 10 to whole numbers; below 10
/// the input's style is kept: ASCII fractions (`1/4`) if the input used them,
/// decimals with one place and the same separator if the input was a decimal,
/// otherwise unicode fractions (`¼`). Values that are not close to a common
/// fraction fall back to one decimal place. Never rounds down to 0.
///
/// A web import writes "120 g (1 cup) flour": the metric amount, then the
/// original in brackets. When the servings differ, a bracket that comes right
/// after a metric unit (mg, g, kg, ml, cl, dl, l) and starts with a digit or a
/// fraction glyph is dropped, with the space before it, because it would no
/// longer match the scaled amount. Other brackets, like "2 eggs (large)" or
/// "2 cans (400 g each)", are kept.
String scaleIngredientLine(String line, int baseServings, int servings) {
  if (baseServings <= 0 || servings <= 0 || baseServings == servings) return line;

  final lead = RegExp(r'^\s*').matchAsPrefix(line)!.end;
  final first = _parseAmount(line, lead);
  if (first == null) return line;

  var end = first.end;
  _Amount? second;
  String? dash;
  final sep = _rangeSep.matchAsPrefix(line, first.end);
  if (sep != null) {
    second = _parseAmount(line, sep.end);
    if (second != null) {
      dash = sep[0];
      end = second.end;
    }
  }

  final style = _Style.of([first, if (second != null) second]);
  final factor = servings / baseServings;
  final scaled = second == null
      ? _format(first.value * factor, style)
      : '${_format(first.value * factor, style)}$dash${_format(second.value * factor, style)}';
  var rest = line.substring(end);
  final original = _bracketedOriginal.matchAsPrefix(rest);
  if (original != null) {
    rest = rest.substring(0, original.end - original[1]!.length) + rest.substring(original.end);
  }
  return line.substring(0, lead) + scaled + rest;
}

/// A metric unit right after an amount, then a space and a bracket that starts
/// with a digit or fraction glyph. Group 1 is the space and bracket to remove.
final _bracketedOriginal = RegExp('[ \\t]*(?:mg|kg|g|ml|dl|cl|l)( \\([\\d${_glyphs.keys.join()}][^)]*\\))');

const _glyphs = {'¼': 0.25, '⅓': 1 / 3, '½': 0.5, '⅔': 2 / 3, '¾': 0.75};

final _rangeSep = RegExp(r'[ \t]*[-–][ \t]*');
final _mixedAscii = RegExp(r'(\d+)[ \t]+(\d+)/(\d+)');
final _ascii = RegExp(r'(\d+)/(\d+)');
final _mixedGlyph = RegExp('(\\d+)[ \\t]*([${_glyphs.keys.join()}])');
final _glyph = RegExp('[${_glyphs.keys.join()}]');
final _decimal = RegExp(r'(\d+)([.,])(\d+)');
final _integer = RegExp(r'\d+');

class _Amount {
  const _Amount(this.value, this.end, {this.ascii = false, this.separator});
  final double value;
  final int end;
  final bool ascii;
  final String? separator;
}

/// Parses one amount starting exactly at [start], or returns null.
_Amount? _parseAmount(String s, int start) {
  var m = _mixedAscii.matchAsPrefix(s, start);
  if (m != null) {
    final d = int.parse(m[3]!);
    if (d == 0) return null;
    return _Amount(int.parse(m[1]!) + int.parse(m[2]!) / d, m.end, ascii: true);
  }
  m = _ascii.matchAsPrefix(s, start);
  if (m != null) {
    final d = int.parse(m[2]!);
    if (d == 0) return null;
    return _Amount(int.parse(m[1]!) / d, m.end, ascii: true);
  }
  m = _mixedGlyph.matchAsPrefix(s, start);
  if (m != null) return _Amount(int.parse(m[1]!) + _glyphs[m[2]]!, m.end);
  m = _glyph.matchAsPrefix(s, start);
  if (m != null) return _Amount(_glyphs[m[0]]!, m.end);
  m = _decimal.matchAsPrefix(s, start);
  if (m != null) {
    return _Amount(double.parse('${m[1]}.${m[3]}'), m.end, separator: m[2]);
  }
  m = _integer.matchAsPrefix(s, start);
  if (m != null) return _Amount(double.parse(m[0]!), m.end);
  return null;
}

enum _Notation { ascii, decimal, glyph }

class _Style {
  const _Style(this.notation, this.separator);
  final _Notation notation;
  final String separator;

  static _Style of(List<_Amount> amounts) {
    if (amounts.any((a) => a.ascii)) return const _Style(_Notation.ascii, '.');
    final sep = amounts.map((a) => a.separator).nonNulls.firstOrNull;
    if (sep != null) return _Style(_Notation.decimal, sep);
    return const _Style(_Notation.glyph, '.');
  }
}

const _common = [
  (0.25, '1/4', '¼'),
  (1 / 3, '1/3', '⅓'),
  (0.5, '1/2', '½'),
  (2 / 3, '2/3', '⅔'),
  (0.75, '3/4', '¾'),
];

/// How close (in units) a value must be to a whole or common fraction to snap.
const _snap = 0.06;

String _format(double v, _Style style) {
  if (v >= 50) return (5 * (v / 5).round()).toString();
  if (v >= 10) return v.round().toString();
  if (v < 0.1) v = 0.1; // smallest sensible amount; never "0"

  if (style.notation != _Notation.decimal) {
    final whole = v.floor();
    final rest = v - whole;
    if (rest < _snap && whole > 0) return '$whole';
    if (rest > 1 - _snap) return '${whole + 1}';
    final nearest =
        _common.reduce((a, b) => (rest - a.$1).abs() <= (rest - b.$1).abs() ? a : b);
    if ((rest - nearest.$1).abs() <= _snap) {
      if (style.notation == _Notation.ascii) {
        return whole == 0 ? nearest.$2 : '$whole ${nearest.$2}';
      }
      return whole == 0 ? nearest.$3 : '$whole${nearest.$3}';
    }
  }
  return _oneDecimal(v, style.separator);
}

String _oneDecimal(double v, String separator) {
  final tenths = (v * 10).round();
  if (tenths % 10 == 0) return '${tenths ~/ 10}';
  return '${tenths ~/ 10}$separator${tenths % 10}';
}
