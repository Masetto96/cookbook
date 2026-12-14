import 'dart:math' as math;
import 'dart:ui';

/// The WCAG contrast ratio of two colours (1 to 21).
double contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}
