import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Width of the single text column, on every screen.
const double maxColumnWidth = 680;

/// Horizontal padding that keeps content in a centred column of at most
/// [maxColumnWidth], with 16–24 px margins on narrower screens.
///
/// Used as the padding of scroll views (rather than wrapping them in a
/// narrow box) so the whole window scrolls, not just the column.
EdgeInsets pageInsets(BuildContext context, {double top = 0, double bottom = 0}) {
  final width = MediaQuery.sizeOf(context).width;
  final margin = width < 400 ? 16.0 : (width < 600 ? 20.0 : 24.0);
  final side = math.max(margin, (width - maxColumnWidth) / 2);
  return EdgeInsets.fromLTRB(side, top, side, bottom);
}

// ------------------------------------------------------------------ rulings

/// Geometry of text written on ruled lines: every line box is exactly
/// [pitch] tall (forced strut), and the rule sits just under the baseline.
abstract final class Ruling {
  static final _offsets = <TextStyle, double>{};
  static bool _listening = false;

  /// Distance between two rules: the line height of [style].
  static double pitch(TextStyle style) => style.fontSize! * style.height!;

  /// Forces every line of [style] to the same height, whatever the glyphs.
  static StrutStyle strut(TextStyle style) => StrutStyle.fromTextStyle(
        style,
        forceStrutHeight: true,
        leadingDistribution: TextLeadingDistribution.even,
      );

  /// Distance from the top of a line box to the alphabetic baseline.
  static double baseline(TextStyle style) {
    if (!_listening) {
      // Web fonts arrive after the first frame and change the metrics.
      PaintingBinding.instance.systemFonts.addListener(_offsets.clear);
      _listening = true;
    }
    return _offsets.putIfAbsent(style, () {
      final painter = TextPainter(
        text: TextSpan(text: 'Hg', style: style),
        strutStyle: strut(style),
        textDirection: TextDirection.ltr,
      )..layout();
      final baseline = painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      painter.dispose();
      return baseline;
    });
  }

  /// Distance from the top of a line box to its rule: letters sit on the
  /// line, descenders cross it, as on a real card.
  static double ruleOffset(TextStyle style) => baseline(style) + style.fontSize! * 0.1;

  /// The y positions of the rules for text starting at [top] and ending at
  /// [bottom]. Snapped to half pixels so 1 px lines stay crisp.
  static Iterable<double> rules(TextStyle style, double top, double bottom) sync* {
    final step = pitch(style);
    for (var y = top + ruleOffset(style); y < bottom; y += step) {
      yield y.floorToDouble() + 0.5;
    }
  }
}

/// Paints blue rules under each line of [child], whose text must use
/// [style] with [Ruling.strut] (see [RuledText]). The rules run [bleed]
/// beyond the child on both sides, to the edges of the card.
class RuledLines extends StatelessWidget {
  const RuledLines({super.key, required this.style, required this.child, this.bleed = 0});

  final TextStyle style;
  final double bleed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RulesPainter(style: style, bleed: bleed),
      child: child,
    );
  }
}

class _RulesPainter extends CustomPainter {
  _RulesPainter({required this.style, required this.bleed})
      : super(repaint: PaintingBinding.instance.systemFonts);

  final TextStyle style;
  final double bleed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Paper.ruleBlue
      ..strokeWidth = 1;
    for (final y in Ruling.rules(style, 0, size.height)) {
      canvas.drawLine(Offset(-bleed, y), Offset(size.width + bleed, y), paint);
    }
  }

  @override
  bool shouldRepaint(_RulesPainter old) => old.style != style || old.bleed != bleed;
}

/// A line of text that keeps to the rules: every line box is one pitch tall.
class RuledText extends StatelessWidget {
  const RuledText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Text(text, style: style, strutStyle: Ruling.strut(style));
}

/// The input border of a text area written on ruled lines: one blue rule
/// under every line (also under empty ones, down to the field's bottom).
/// The rules darken to ink while the field has focus, and turn red on error.
///
/// [textTop] is where the first line starts, from the top of the field's
/// container (the decoration's top content padding).
class RuledInputBorder extends InputBorder {
  const RuledInputBorder({
    required this.style,
    this.textTop = 0,
    this.bleed = 0,
    super.borderSide = const BorderSide(color: Paper.ruleBlue),
  });

  final TextStyle style;
  final double textTop;
  final double bleed;

  /// The four borders an [InputDecoration] needs, for one ruled field.
  static InputDecoration decoration({
    required TextStyle style,
    double bleed = 0,
    String? hintText,
    String? helperText,
  }) {
    RuledInputBorder border(Color color, [double width = 1]) =>
        RuledInputBorder(style: style, bleed: bleed, borderSide: BorderSide(color: color, width: width));
    return InputDecoration(
      hintText: hintText,
      hintStyle: style.copyWith(color: Paper.pencil),
      hintMaxLines: 20,
      helperText: helperText,
      isDense: true,
      contentPadding: const EdgeInsets.only(bottom: 6),
      border: border(Paper.ruleBlue),
      enabledBorder: border(Paper.ruleBlue),
      disabledBorder: border(Paper.hairline),
      focusedBorder: border(Paper.ruleFocused),
      errorBorder: border(Paper.error.withValues(alpha: 0.5)),
      focusedErrorBorder: border(Paper.error),
    );
  }

  @override
  bool get isOutline => false;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  RuledInputBorder copyWith({BorderSide? borderSide}) => RuledInputBorder(
      style: style, textTop: textTop, bleed: bleed, borderSide: borderSide ?? this.borderSide);

  @override
  RuledInputBorder scale(double t) => copyWith(borderSide: borderSide.scale(t));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => Path()..addRect(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()..addRect(rect);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is RuledInputBorder) return copyWith(borderSide: BorderSide.lerp(a.borderSide, borderSide, t));
    return super.lerpFrom(a, t);
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is RuledInputBorder) return copyWith(borderSide: BorderSide.lerp(borderSide, b.borderSide, t));
    return super.lerpTo(b, t);
  }

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    final paint = borderSide.toPaint()..strokeWidth = 1;
    for (final y in Ruling.rules(style, rect.top + textTop, rect.bottom)) {
      canvas.drawLine(Offset(rect.left - bleed, y), Offset(rect.right + bleed, y), paint);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is RuledInputBorder &&
      other.style == style &&
      other.textTop == textTop &&
      other.bleed == bleed &&
      other.borderSide == borderSide;

  @override
  int get hashCode => Object.hash(style, textTop, bleed, borderSide);
}

// --------------------------------------------------------------- the card

/// The recipe as an index card: the title written above one margin-red
/// line, the rest below it. Flat: a hairline edge, no shadow.
class IndexCard extends StatelessWidget {
  const IndexCard({super.key, required this.heading, required this.children, this.headingGap = 10});

  /// Written above the red line (the recipe title, or the title field).
  final Widget heading;

  /// Space between [heading] and the red line.
  final double headingGap;

  final List<Widget> children;

  /// Horizontal padding inside the card: ruled lines bleed this far.
  static double insetOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CardInset>()?.inset ?? 0;

  /// Phones get a tighter card and a smaller title.
  static bool isCompact(BuildContext context) => MediaQuery.sizeOf(context).width < 520;

  @override
  Widget build(BuildContext context) {
    final compact = isCompact(context);
    final inset = compact ? 20.0 : 36.0;
    return _CardInset(
      inset: inset,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Paper.card,
          border: Border.all(color: Paper.edge),
          borderRadius: const BorderRadius.all(Radius.circular(2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(inset, compact ? 18 : 28, inset, headingGap),
              child: heading,
            ),
            const SizedBox(height: 1.5, child: ColoredBox(color: Paper.marginRed)),
            Padding(
              padding: EdgeInsets.fromLTRB(inset, 16, inset, compact ? 24 : 36),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardInset extends InheritedWidget {
  const _CardInset({required this.inset, required super.child});

  final double inset;

  @override
  bool updateShouldNotify(_CardInset old) => old.inset != inset;
}

// ------------------------------------------------------------ small parts

/// A tappable row (a list entry) with a clear ink outline under keyboard
/// focus. No ripple: paper doesn't splash.
class PaperTap extends StatefulWidget {
  const PaperTap({super.key, required this.onTap, required this.child});

  final VoidCallback? onTap;
  final Widget child;

  @override
  State<PaperTap> createState() => _PaperTapState();
}

class _PaperTapState extends State<PaperTap> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final showRing = _focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return InkWell(
      onTap: widget.onTap,
      onFocusChange: (f) => setState(() => _focused = f),
      borderRadius: const BorderRadius.all(Radius.circular(4)),
      child: Container(
        foregroundDecoration: showRing
            ? BoxDecoration(
                border: Border.all(color: Paper.ink, width: 2),
                borderRadius: const BorderRadius.all(Radius.circular(4)),
              )
            : null,
        child: widget.child,
      ),
    );
  }
}

/// A row of words to choose one from ("All  Savoury  Sweet"); the chosen
/// one is in ink and underlined, like a word circled on a page.
class WordChoice<T> extends StatelessWidget {
  const WordChoice({super.key, required this.options, required this.selected, required this.onSelected});

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.bodyLarge!;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final (i, (value, label)) in options.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Semantics(
            selected: value == selected,
            inMutuallyExclusiveGroup: true,
            child: TextButton(
              onPressed: () {
                if (value != selected) onSelected(value);
              },
              style: TextButton.styleFrom(
                foregroundColor: value == selected ? Paper.ink : Paper.pencil,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(
                label,
                style: value == selected
                    ? PaperType.literata(base, weight: FontWeight.w600, color: Paper.ink).copyWith(
                        decoration: TextDecoration.underline,
                        decorationColor: Paper.ink,
                        decorationThickness: 1.5,
                      )
                    : base.copyWith(color: Paper.pencil),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// "Name . . . . . 12 recipes": the dotted leader of an address book or a
/// table of contents. Aligned on the text baseline.
class DottedLeaderRow extends StatelessWidget {
  const DottedLeaderRow({super.key, required this.leading, required this.trailing, this.dotStyle});

  final Widget leading;
  final Widget trailing;
  final TextStyle? dotStyle;

  @override
  Widget build(BuildContext context) {
    final style = dotStyle ?? Theme.of(context).textTheme.bodySmall!;
    // The name keeps its natural width (up to 70%); the dots fill the rest.
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.7),
            child: leading,
          ),
          Expanded(
            child: ExcludeSemantics(
              child: Text(
                ' .' * 120,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                style: style.copyWith(color: Paper.edge),
              ),
            ),
          ),
          const SizedBox(width: 6),
          trailing,
        ],
      ),
    );
  }
}

/// A dashed outline: an empty spot on the page where a photo can go.
class DashedOutline extends StatelessWidget {
  const DashedOutline({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(foregroundPainter: _DashPainter(), child: child);
}

class _DashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Paper.pencil.withValues(alpha: 0.6)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    const dash = 6.0, gap = 5.0;
    final rect = (Offset.zero & size).deflate(0.5);
    void line(Offset a, Offset b) {
      final length = (b - a).distance;
      final dir = (b - a) / length;
      for (var d = 0.0; d < length; d += dash + gap) {
        canvas.drawLine(a + dir * d, a + dir * math.min(d + dash, length), paint);
      }
    }

    line(rect.topLeft, rect.topRight);
    line(rect.topRight, rect.bottomRight);
    line(rect.bottomRight, rect.bottomLeft);
    line(rect.bottomLeft, rect.topLeft);
  }

  @override
  bool shouldRepaint(_DashPainter old) => false;
}

/// A heading inside the page or the card ("Ingredients", "Method", "3 comments").
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}
