import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme.dart';
import 'skeleton.dart';

// ---------------------------------------------------------------- the grid

/// The page's ruled lines. Every line of text is [pitch] tall, and its
/// baseline sits [baseline] below the top of its line; the rule is drawn
/// [rule] below the top, so letters stand on it and descenders cross it.
abstract final class Rules {
  static const double pitch = Notebook.pitch;
  static const double baseline = 20;
  static const double rule = 21;

  /// [n] lines, in pixels.
  static double lines(num n) => n * pitch;
}

/// How the open notebook is laid out on this screen: a two-page spread on
/// wide screens, one page on phones. Provided by the notebook shell; without
/// it (login, tests) a single page.
class NotebookLayout extends InheritedWidget {
  const NotebookLayout({super.key, required this.wide, required super.child});

  final bool wide;

  /// Where the margin line is drawn, from the page's left edge.
  double get marginX => wide ? 56 : 40;

  /// Where writing starts, and how far it keeps from the page's right edge.
  double get textLeft => wide ? 76 : 54;
  double get textRight => wide ? 40 : 16;

  static NotebookLayout? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NotebookLayout>();

  static bool isWide(BuildContext context) => maybeOf(context)?.wide ?? false;

  @override
  bool updateShouldNotify(NotebookLayout old) => old.wide != wide;
}

/// Puts [child] on the page's ruled lines: shifts it down so its first
/// baseline stands on a rule, and rounds its height up to whole lines, so
/// whatever comes next starts on a line too.
///
/// A child without a baseline (a drawing, a field of icons), or any child
/// when [centre] is set, is centred in the lines it needs instead.
///
/// Assumes it starts at the top of a line: inside a [PageScroll], or after
/// other [OnRules] in a column. Wrapping something twice changes nothing.
class OnRules extends SingleChildRenderObjectWidget {
  const OnRules({super.key, this.centre = false, super.child});

  final bool centre;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderOnRules(centre);

  @override
  void updateRenderObject(BuildContext context, RenderOnRules renderObject) => renderObject.centre = centre;
}

class RenderOnRules extends RenderShiftedBox {
  RenderOnRules(this._centre) : super(null);

  bool _centre;
  set centre(bool v) {
    if (v == _centre) return;
    _centre = v;
    markNeedsLayout();
  }

  static const _p = Rules.pitch;

  static double _roundUp(double h) => h <= 0.01 ? 0 : (h / _p - 0.001).ceilToDouble() * _p;

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.constrain(Size.zero);
      return;
    }
    child.layout(constraints.copyWith(minHeight: 0, maxHeight: double.infinity), parentUsesSize: true);
    final h = child.size.height;
    final b = _centre ? null : child.getDistanceToBaseline(TextBaseline.alphabetic, onlyReal: true);
    double dy;
    if (b != null) {
      dy = (Rules.baseline - b) % _p;
      // A button or a row of them is pulled up so its label stands on the
      // nearer rule, hanging a little into the lines around it, instead of
      // taking an extra line. So is enlarged text, whose first baseline sits
      // low in its line. Judged on the first line, not the whole height, so
      // a wrapped text stands on the same rule as a one-line one beside it.
      if (dy > _p / 2 && b <= _p * 1.8 && dy - _p >= -10) dy -= _p;
    } else {
      dy = (_roundUp(h) - h) / 2;
    }
    (child.parentData! as BoxParentData).offset = Offset(0, dy);
    // Text may hang a little into the next line (the strut's lower leading,
    // descenders): it still takes the lines its baseline needs, no more.
    final lines = b == null ? _roundUp(dy + h) : math.max(_roundUp(dy + h - _p * 0.4), _roundUp(dy + b + 1));
    assert(lines >= 0);
    size = constraints.constrain(Size(child.size.width, lines));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.constrain(Size.zero);
    final s = child.getDryLayout(constraints.copyWith(minHeight: 0, maxHeight: double.infinity));
    return constraints.constrain(Size(s.width, _roundUp(s.height + (_centre ? 0 : _p / 2))));
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    final child = this.child;
    if (child == null) return null;
    final b = child.getDistanceToActualBaseline(baseline);
    return b == null ? null : b + (child.parentData! as BoxParentData).offset.dy;
  }

  @override
  double computeMinIntrinsicHeight(double width) => _roundUp(super.computeMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) => _roundUp(super.computeMaxIntrinsicHeight(width));
}

/// [lines] empty lines of the page.
class Gap extends StatelessWidget {
  const Gap([this.lines = 1, Key? key]) : super(key: key);

  final int lines;

  @override
  Widget build(BuildContext context) => SizedBox(height: Rules.lines(lines));
}

// ---------------------------------------------------------------- the page

/// The notebook's paper on the table: a soft shadow, the pages underneath
/// peeking out at the edges, and the page itself. The child is clipped to it.
class PaperSheet extends StatelessWidget {
  const PaperSheet({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: PaperSheetPainter(context.notebook),
        child: ClipRRect(borderRadius: const BorderRadius.all(Radius.circular(3)), child: child),
      );
}

/// Paints a [PaperSheet].
class PaperSheetPainter extends CustomPainter {
  const PaperSheetPainter(this.n);

  final Notebook n;

  @override
  void paint(Canvas canvas, Size size) {
    final page = Offset.zero & size;
    // A soft shadow on the table.
    canvas.drawRRect(
      RRect.fromRectAndRadius(page.translate(0, 6).inflate(3), const Radius.circular(6)),
      Paint()
        ..color = n.shadow.withValues(alpha: n.isNight ? 0.35 : 0.10)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    // The pages underneath: each a little bigger and lower than the next.
    final edge = Paint()
      ..color = n.shadow.withValues(alpha: n.isNight ? 0.5 : 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final (i, color) in n.sheets.indexed) {
      final d = (n.sheets.length - i) * 2.0;
      final r = RRect.fromRectAndRadius(
        Rect.fromLTRB(page.left - d, page.top + d, page.right + d, page.bottom + d * 1.3),
        const Radius.circular(3),
      );
      canvas.drawRRect(r, Paint()..color = color);
      canvas.drawLine(r.outerRect.bottomLeft + const Offset(2, -0.5), r.outerRect.bottomRight + const Offset(-2, -0.5), edge);
    }
    canvas.drawRRect(RRect.fromRectAndRadius(page, const Radius.circular(3)), Paint()..color = n.paper);
  }

  @override
  bool shouldRepaint(PaperSheetPainter old) => old.n != n;
}

/// A sheet of the notebook: ruled lines that move with whatever scrolls on
/// it, and the margin line. The paper itself is painted by the notebook.
class RuledPaper extends StatefulWidget {
  const RuledPaper({super.key, required this.child, this.margin = true});

  final Widget child;

  /// Draw the margin line.
  final bool margin;

  @override
  State<RuledPaper> createState() => _RuledPaperState();
}

class _RuledPaperState extends State<RuledPaper> {
  final _offset = ValueNotifier<double>(0);

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollMetricsNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) _offset.value = n.metrics.pixels;
    return false;
  }

  bool _onUpdate(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) _offset.value = n.metrics.pixels;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    final layout = NotebookLayout.maybeOf(context);
    return CustomPaint(
      painter: _RulesPainter(
        offset: _offset,
        rule: n.rule,
        margin: widget.margin ? n.margin : null,
        marginX: layout?.marginX ?? 40,
      ),
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: _onScroll,
        child: NotificationListener<ScrollNotification>(onNotification: _onUpdate, child: widget.child),
      ),
    );
  }
}

class _RulesPainter extends CustomPainter {
  _RulesPainter({required this.offset, required this.rule, required this.margin, required this.marginX})
      : super(repaint: offset);

  final ValueNotifier<double> offset;
  final Color rule;
  final Color? margin;
  final double marginX;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = rule
      ..strokeWidth = 1;
    final first = (Rules.rule - offset.value) % Rules.pitch;
    for (var y = first; y < size.height; y += Rules.pitch) {
      final yy = y.floorToDouble() + 0.5;
      canvas.drawLine(Offset(0, yy), Offset(size.width, yy), paint);
    }
    if (margin != null) {
      final x = marginX.floorToDouble() + 0.75;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = margin!
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_RulesPainter old) =>
      old.offset != offset || old.rule != rule || old.margin != margin || old.marginX != marginX;
}

/// What is written on one page: a scrolling column, starting two lines down,
/// between the margin and the page's edge. Every child is put [OnRules].
class PageScroll extends StatelessWidget {
  const PageScroll({
    super.key,
    required this.children,
    this.onNearEnd,
    this.onRefresh,
    this.controller,
    this.maxWidth = 640,
    this.sides,
  });

  final List<Widget> children;

  /// Called when the reader gets near the end (to load more).
  final VoidCallback? onNearEnd;

  /// Pull down to reload (phones).
  final Future<void> Function()? onRefresh;
  final ScrollController? controller;

  /// The longest line, so text stays readable on very wide pages.
  final double maxWidth;

  /// Where writing starts and how far it keeps from the right edge, instead
  /// of the page's margins (writing on something else than a page).
  final ({double left, double right})? sides;

  @override
  Widget build(BuildContext context) {
    final layout = NotebookLayout.maybeOf(context);
    final left = sides?.left ?? layout?.textLeft ?? 54;
    final right = sides?.right ?? layout?.textRight ?? 16;
    Widget list = LayoutBuilder(
      builder: (context, box) {
        final extra = math.max(0.0, box.maxWidth - left - right - maxWidth);
        // Not lazy: forms keep every field alive (for validation).
        return SingleChildScrollView(
          controller: controller,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(left, Rules.lines(2), right + extra, Rules.lines(4)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final c in children) OnRules(child: c)],
          ),
        );
      },
    );
    if (onNearEnd != null) {
      list = NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.depth == 0 && n.metrics.extentAfter < 600) onNearEnd!();
          return false;
        },
        child: list,
      );
    }
    if (onRefresh != null) {
      list = RefreshIndicator(onRefresh: onRefresh!, child: list);
    }
    return list;
  }
}

/// The open notebook's pages for one screen: on wide screens [left] and
/// [right] side by side (a spread), on phones [phone] (by default both,
/// one after the other). Each is usually a [PageScroll].
class NotebookPages extends StatelessWidget {
  const NotebookPages({super.key, required this.left, required this.right, this.phone});

  final Widget left;
  final Widget right;
  final Widget? phone;

  @override
  Widget build(BuildContext context) {
    if (!NotebookLayout.isWide(context)) return RuledPaper(child: phone ?? left);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The keyboard goes through the left page, then the right, not
        // across both by height.
        Expanded(child: FocusTraversalGroup(child: RuledPaper(child: left))),
        Expanded(child: FocusTraversalGroup(child: RuledPaper(child: right))),
      ],
    );
  }
}

// ------------------------------------------------------------ writing

/// A page's title, in handwriting, on two lines of the page, then a blank
/// line (unless [gap] is false: a line that belongs to the title follows).
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key, this.gap = true, this.leading, this.trailing, this.skeleton = false});

  final String text;
  final bool gap;

  /// Still loading (my name, before my profile arrives): a faint bar in place
  /// of the words, on the same line. Screen readers still hear [text].
  final bool skeleton;

  /// A drawing before the words (about 40 tall), level with their first line.
  final Widget? leading;

  /// A small action at the end of the line (a link in pencil), its words
  /// standing on the same rule as the title's. It gets the width the title
  /// leaves, never less than [trailingAtLeast]: it should fit itself to that
  /// (see [LayoutBuilder]).
  final Widget? trailing;

  static const double trailingAtLeast = 64;

  @override
  Widget build(BuildContext context) {
    final style = context.notebook.pageTitle;
    final words = skeleton
        ? Semantics(
            label: text,
            child: Stack(
              alignment: const Alignment(-1, 0.3),
              children: [
                // An empty line of the title, so the bar keeps its place on the rules.
                Opacity(opacity: 0, child: Text(' ', style: style, strutStyle: strutFor(context, style))),
                SkeletonBar(
                  width: 140,
                  height: MediaQuery.textScalerOf(context).scale(style.fontSize!) * 0.7,
                  color: style.color ?? context.notebook.ink,
                ),
              ],
            ),
          )
        : Text(text, style: style, strutStyle: strutFor(context, style));
    final trailing = this.trailing;
    // The title comes first: the action gets what is left of the line, and
    // at least a little, so a small action of its own (a drawing) still fits.
    final title = trailing == null
        ? words
        : LayoutBuilder(builder: (context, box) {
            final painter = TextPainter(
              text: TextSpan(text: text, style: style),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: 1,
            )..layout();
            final width = painter.width;
            painter.dispose();
            final room = math.max(box.maxWidth - width - 12, PageTitle.trailingAtLeast);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(child: words),
                const SizedBox(width: 12),
                ConstrainedBox(constraints: BoxConstraints(maxWidth: room), child: trailing),
              ],
            );
          });
    final leading = this.leading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: OnRules(
            child: leading == null
                ? title
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Centred on the capitals of the first line.
                      Padding(padding: const EdgeInsets.only(top: 8, right: 12), child: leading),
                      Expanded(child: title),
                    ],
                  ),
          ),
        ),
        if (gap) const Gap(),
      ],
    );
  }
}

/// Forces every line of [style] to the same height, whatever the glyphs: a
/// whole number of rules, at the text size the phone asks for (see
/// [Ruling.style]).
StrutStyle strutFor(BuildContext context, TextStyle style) =>
    Ruling.strut(style, scaler: MediaQuery.textScalerOf(context));

/// Text written on the lines: [style] (body text by default), every line
/// one rule tall.
class Lines extends StatelessWidget {
  const Lines(this.text, {super.key, this.style, this.maxLines, this.overflow, this.semanticsLabel});

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final s = style ?? context.notebook.body;
    return OnRules(
      child: Text(
        text,
        style: s,
        strutStyle: strutFor(context, s),
        maxLines: maxLines,
        overflow: overflow,
        semanticsLabel: semanticsLabel,
      ),
    );
  }
}

/// An error written on the page, in the error ink. Screen readers read it
/// out when it appears or changes.
class ErrorLines extends StatelessWidget {
  const ErrorLines(this.text, {super.key, this.style});

  final String text;

  /// Defaults to body text; the colour is always the error ink.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Lines(text, style: (style ?? n.body).copyWith(color: n.error)),
    );
  }
}

/// Says [message] to screen readers now, for a change they can't see.
void announce(BuildContext context, String message) =>
    SemanticsService.sendAnnouncement(View.of(context), message, Directionality.of(context));

/// A heading on the page ("Ingredients", "Method", "3 comments").
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.text, {super.key, this.trailing});

  final String text;

  /// Quiet words after the heading, on the same line.
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    return Semantics(
      header: true,
      child: OnRules(
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: text),
            if (trailing != null) TextSpan(text: '   $trailing', style: n.small),
          ]),
          style: n.heading,
          strutStyle: strutFor(context, n.heading),
        ),
      ),
    );
  }
}

/// A tappable part of the page (a list entry) with a clear ink outline under
/// keyboard focus. No ripple: paper doesn't splash.
class PaperTap extends StatefulWidget {
  const PaperTap({super.key, required this.onTap, required this.child, this.semanticLabel});

  final VoidCallback? onTap;
  final Widget child;
  final String? semanticLabel;

  @override
  State<PaperTap> createState() => _PaperTapState();
}

class _PaperTapState extends State<PaperTap> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    final showRing = _focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Semantics(
      label: widget.semanticLabel,
      button: true,
      child: InkWell(
        onTap: widget.onTap,
        onFocusChange: (f) => setState(() => _focused = f),
        borderRadius: const BorderRadius.all(Radius.circular(4)),
        hoverColor: n.highlight.withValues(alpha: n.isNight ? 0.18 : 0.28),
        child: Container(
          foregroundDecoration: showRing
              ? BoxDecoration(
                  border: Border.all(color: n.ink, width: 2),
                  borderRadius: const BorderRadius.all(Radius.circular(4)),
                )
              : null,
          child: widget.child,
        ),
      ),
    );
  }
}

/// A row of words to choose one from ("All  Savoury  Sweet"); the chosen
/// one is in ink with a highlighter stroke under it. [selected] may be null
/// (nothing chosen yet).
class WordChoice<T> extends StatelessWidget {
  const WordChoice({super.key, required this.options, required this.selected, required this.onSelected});

  final List<(T, String)> options;
  final T? selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    return Transform.translate(
      // The first word lines up with the writing.
      offset: const Offset(-8, 0),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          for (final (value, label) in options)
            Semantics(
              selected: value == selected,
              inMutuallyExclusiveGroup: true,
              child: TextButton(
                onPressed: () {
                  if (value != selected) onSelected(value);
                },
                style: TextButton.styleFrom(
                  foregroundColor: value == selected ? n.ink : n.pencil,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Highlighted(
                  on: value == selected,
                  child: Text(
                    label,
                    style: value == selected ? n.bodyStrong.copyWith(height: 1.3) : n.body.copyWith(color: n.pencil, height: 1.3),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A highlighter stroke behind the lower half of [child] when [on].
class Highlighted extends StatelessWidget {
  const Highlighted({super.key, required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!on) return child;
    return CustomPaint(painter: _HighlightPainter(context.notebook.highlight), child: child);
  }
}

class _HighlightPainter extends CustomPainter {
  const _HighlightPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTRB(-3, size.height * 0.45, size.width + 3, size.height * 0.95);
    canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(2)), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_HighlightPainter old) => old.color != color;
}

/// "Name . . . . . 12 recipes": the dotted leader of an address book.
class DottedLeaderRow extends StatelessWidget {
  const DottedLeaderRow({super.key, required this.leading, required this.trailing});

  final Widget leading;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          ConstrainedBox(constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.7), child: leading),
          Expanded(
            child: ExcludeSemantics(
              child: Text(
                ' .' * 120,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                style: n.small.copyWith(color: n.pencil.withValues(alpha: 0.5)),
              ),
            ),
          ),
          const SizedBox(width: 6),
          ConstrainedBox(constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.3 - 6), child: trailing),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ fields

/// Geometry of text written on ruled lines, for [RuledInputBorder].
abstract final class Ruling {
  static final _offsets = <(TextStyle, TextScaler), double>{};
  static final _heights = <(TextStyle, double), double>{};
  static bool _listening = false;

  /// Enlarged letters still fit in a line this much taller than their own
  /// height (accents and descenders rarely meet).
  static const _fit = 1.05;

  static void _listen() {
    if (_listening) return;
    // Web fonts arrive after the first frame and change the metrics.
    PaintingBinding.instance.systemFonts.addListener(() {
      _offsets.clear();
      _heights.clear();
    });
    _listening = true;
  }

  /// Distance between two lines of [style]: as many rules as the style asks
  /// for, more if the phone enlarges the letters past them. At the normal
  /// size, the style's own line height.
  static double pitch(TextStyle style, {TextScaler scaler = TextScaler.noScaling}) {
    final size = style.fontSize!;
    final scaled = scaler.scale(size);
    if (scaled == size) return size * style.height!;
    final asked = math.max(1, (size * style.height! / Rules.pitch).round());
    final needed = (_naturalHeight(style, scaled) / (Rules.pitch * _fit)).ceil();
    return math.max(asked, needed) * Rules.pitch;
  }

  /// [style] with lines [pitch] tall at the phone's text size: without it,
  /// the line height grows with the letters and lines drift off the rules.
  static TextStyle style(TextStyle style, {TextScaler scaler = TextScaler.noScaling}) {
    final scaled = scaler.scale(style.fontSize!);
    if (scaled == style.fontSize) return style;
    return style.copyWith(height: pitch(style, scaler: scaler) / scaled);
  }

  /// Forces every line of [style] to [pitch], whatever the glyphs.
  static StrutStyle strut(TextStyle style, {TextScaler scaler = TextScaler.noScaling}) => StrutStyle.fromTextStyle(
        Ruling.style(style, scaler: scaler),
        forceStrutHeight: true,
        leadingDistribution: TextLeadingDistribution.even,
      );

  /// The height of one line of [style]'s font at [size], without spacing.
  static double _naturalHeight(TextStyle style, double size) {
    _listen();
    return _heights.putIfAbsent((style, size), () {
      final painter = TextPainter(
        text: TextSpan(
          text: 'Hg',
          style: TextStyle(
            fontFamily: style.fontFamily,
            fontFamilyFallback: style.fontFamilyFallback,
            fontSize: size,
            fontWeight: style.fontWeight,
            fontStyle: style.fontStyle,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final height = painter.height;
      painter.dispose();
      return height;
    });
  }

  /// Distance from the top of a line box to the alphabetic baseline.
  static double baseline(TextStyle style, {TextScaler scaler = TextScaler.noScaling}) {
    _listen();
    return _offsets.putIfAbsent((style, scaler), () {
      final painter = TextPainter(
        text: TextSpan(text: 'Hg', style: style),
        strutStyle: strut(style, scaler: scaler),
        textScaler: scaler,
        textDirection: TextDirection.ltr,
      )..layout();
      final baseline = painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      painter.dispose();
      return baseline;
    });
  }

  /// Distance from the top of a line box to its rule, as on the page.
  static double ruleOffset(TextStyle style, {TextScaler scaler = TextScaler.noScaling}) =>
      baseline(style, scaler: scaler) + (Rules.rule - Rules.baseline);

  /// The y positions of the rules for text starting at [top] and ending at
  /// [bottom]. Snapped to half pixels so 1 px lines stay crisp.
  static Iterable<double> rules(TextStyle style, double top, double bottom,
      {TextScaler scaler = TextScaler.noScaling}) sync* {
    final step = pitch(style, scaler: scaler);
    for (var y = top + ruleOffset(style, scaler: scaler); y < bottom; y += step) {
      yield y.floorToDouble() + 0.5;
    }
  }
}

/// The border of a field written on the page's lines: a rule under every
/// line of the field (also under empty ones). Quiet pencil until the field
/// has focus, then ink; error colour on error.
class RuledInputBorder extends InputBorder {
  const RuledInputBorder({
    required this.style,
    this.scaler = TextScaler.noScaling,
    this.textTop = 0,
    this.bleed = 0,
    super.borderSide = const BorderSide(),
  });

  final TextStyle style;

  /// The phone's text size, as the field's text is drawn at.
  final TextScaler scaler;
  final double textTop;
  final double bleed;

  /// The decoration of one ruled field, in the colours of [notebook], its
  /// text drawn at [scaler] (the field's `MediaQuery.textScalerOf`).
  static InputDecoration decoration({
    required TextStyle style,
    required TextScaler scaler,
    Notebook? notebook,
    double bleed = 0,
    String? hintText,
    String? helperText,
  }) {
    final n = notebook ?? Notebook.day();
    RuledInputBorder border(Color color, [double width = 1]) => RuledInputBorder(
        style: style, scaler: scaler, bleed: bleed, borderSide: BorderSide(color: color, width: width));
    return InputDecoration(
      hintText: hintText,
      // A hint has no strut: its lines get the ruled height from the style.
      hintStyle: Ruling.style(style, scaler: scaler).copyWith(color: n.pencil),
      hintMaxLines: 20,
      helperText: helperText,
      isDense: true,
      contentPadding: EdgeInsets.zero,
      // 3:1 on the paper, day and night: a field must be seen to be a field.
      border: border(n.pencil.withValues(alpha: 0.75)),
      enabledBorder: border(n.pencil.withValues(alpha: 0.75)),
      disabledBorder: border(n.pencil.withValues(alpha: 0.35)),
      focusedBorder: border(n.ink, 1.5),
      errorBorder: border(n.error),
      focusedErrorBorder: border(n.error, 1.5),
    );
  }

  @override
  bool get isOutline => false;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  RuledInputBorder copyWith({BorderSide? borderSide}) => RuledInputBorder(
        style: style,
        scaler: scaler,
        textTop: textTop,
        bleed: bleed,
        borderSide: borderSide ?? this.borderSide,
      );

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
    final paint = borderSide.toPaint()..strokeWidth = borderSide.width;
    for (final y in Ruling.rules(style, rect.top + textTop, rect.bottom, scaler: scaler)) {
      canvas.drawLine(Offset(rect.left - bleed, y), Offset(rect.right + bleed, y), paint);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is RuledInputBorder &&
      other.style == style &&
      other.scaler == scaler &&
      other.textTop == textTop &&
      other.bleed == bleed &&
      other.borderSide == borderSide;

  @override
  int get hashCode => Object.hash(style, scaler, textTop, bleed, borderSide);
}

/// A field written on the page's lines: an optional quiet label on the line
/// above, the field (one or more lines), and an optional note below.
class RuledField extends StatelessWidget {
  const RuledField({
    super.key,
    required this.controller,
    this.label,
    this.hint,
    this.note,
    this.style,
    this.minLines = 1,
    this.maxLines = 1,
    this.maxLength,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.sentences,
    this.autofillHints,
    this.obscureText = false,
    this.autofocus = false,
    this.enabled = true,
    this.prefix,
    this.suffix,
    this.focusNode,
  });

  final TextEditingController controller;
  final String? label;
  final String? hint;
  final String? note;
  final TextStyle? style;
  final int minLines;

  /// null = grows with the text.
  final int? maxLines;
  final int? maxLength;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final bool obscureText;
  final bool autofocus;
  final bool enabled;

  /// A small drawing before the text (e.g. a magnifying glass).
  final Widget? prefix;

  /// A small control after the text (e.g. an eye that shows a password).
  final Widget? suffix;

  /// To focus the field from a larger place to tap around it.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    final s = style ?? n.body;
    final multi = maxLines != 1;
    final field = TextFormField(
      controller: controller,
      focusNode: focusNode,
      style: s,
      strutStyle: strutFor(context, s),
      minLines: minLines,
      maxLines: maxLines,
      maxLength: maxLength,
      buildCounter: maxLength == null
          ? null
          : (context, {required currentLength, required isFocused, maxLength}) =>
              currentLength > maxLength! * 0.9 ? Text('$currentLength / $maxLength', style: n.small) : null,
      keyboardType: keyboardType ?? (multi ? TextInputType.multiline : null),
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      autofillHints: autofillHints,
      obscureText: obscureText,
      autofocus: autofocus,
      enabled: enabled,
      validator: validator,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      decoration: RuledInputBorder.decoration(style: s, scaler: MediaQuery.textScalerOf(context), notebook: n, hintText: hint).copyWith(
        labelText: null,
        semanticCounterText: '',
        prefixIcon: prefix,
        prefixIconConstraints: prefix == null ? null : const BoxConstraints(minWidth: 30, minHeight: 20, maxHeight: 24),
        suffixIcon: suffix,
        // One line tall, like the text: a taller control would make the field
        // two lines high and hang below the rule.
        suffixIconConstraints:
            suffix == null ? null : const BoxConstraints(minWidth: 48, minHeight: Rules.pitch, maxHeight: Rules.pitch),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Read once, as the field's name.
        if (label != null) ExcludeSemantics(child: Lines(label!, style: n.small)),
        // The hint is read by the field itself, empty or filled: only a
        // written label is added, or a field with just a hint says it twice.
        OnRules(child: label == null ? field : Semantics(label: label, child: field)),
        if (note != null) Lines(note!, style: n.small),
      ],
    );
  }
}

/// For a larger place to tap around a field: focuses it, or, already
/// focused, brings the keyboard back (Android's Back hides it and leaves the
/// focus where it was).
void focusOrShowKeyboard(FocusNode focus) {
  final editable = focus.context?.findAncestorStateOfType<EditableTextState>();
  if (editable != null) {
    editable.requestKeyboard();
  } else {
    focus.requestFocus();
  }
}

/// The eye at the end of a password field: shows or hides what is typed.
/// One line tall, level with the text; 48 px wide. Screen readers hear one
/// name, "Show password", on or off.
class PasswordEye extends StatelessWidget {
  const PasswordEye({super.key, required this.shown, required this.onChanged});

  final bool shown;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    void flip() => onChanged(!shown);
    return Semantics(
      button: true,
      toggled: shown,
      label: l.passwordShow,
      onTap: flip,
      excludeSemantics: true,
      child: IconButton(
        padding: EdgeInsets.zero,
        iconSize: 20,
        constraints: const BoxConstraints(minWidth: 48, minHeight: Rules.pitch),
        tooltip: shown ? l.passwordHide : l.passwordShow,
        icon: Icon(shown ? Icons.visibility_off_outlined : Icons.visibility_outlined),
        onPressed: flip,
      ),
    );
  }
}
