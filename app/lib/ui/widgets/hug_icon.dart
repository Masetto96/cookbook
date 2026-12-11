import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// Two little people drawn in ink: standing apart ([hugging] false), or
/// hugging, cheek to cheek, with a small heart above them ([hugging] true).
/// Changing [hugging] plays the hug (or lets go), unless animations are off.
///
/// The follow button's drawing: you follow someone, you hug them.
class HugIcon extends StatelessWidget {
  const HugIcon({super.key, required this.hugging, this.size = 32, this.color});

  final bool hugging;
  final double size;

  /// The ink; the notebook's ink by default.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: hugging ? 1 : 0),
        duration: still ? Duration.zero : const Duration(milliseconds: 650),
        curve: Curves.linear,
        builder: (context, t, _) => CustomPaint(
          size: Size.square(size),
          painter: HugPainter(
            t: t,
            ink: color ?? n.ink,
            paper: n.paper,
            heart: n.margin,
          ),
        ),
      ),
    );
  }
}

/// Paints a [HugIcon] at progress [t]: 0 apart, 1 hugging.
///
/// Drawn in a 48 × 48 box with a 2.5 stroke, like the other drawings.
/// The phases: the two step towards each other and lean in (0–0.55), their
/// arms reach around each other (0.35–0.85), the heart pops up (0.7–1).
class HugPainter extends CustomPainter {
  const HugPainter({required this.t, required this.ink, required this.paper, required this.heart});

  final double t;
  final Color ink;
  final Color paper;
  final Color heart;

  static const _stroke = 2.5;

  double _phase(double from, double to, Curve curve) =>
      curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48, size.height / 48);

    final step = _phase(0, 0.55, Curves.easeInOutCubic);
    final reach = _phase(0.35, 0.85, Curves.easeOutCubic);
    final pop = _phase(0.7, 1, Curves.elasticOut);

    // Where each stands (the middle of their feet) and how far they lean in.
    final leftX = lerpDouble(12.5, 15, step)!;
    final rightX = lerpDouble(35.5, 33, step)!;
    final lean = lerpDouble(0, 7, step)! * math.pi / 180;
    // A small bounce while they step: up and down once.
    final hop = math.sin(step * math.pi) * 1.6;

    final line = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = paper;
    // A wide paper-coloured stroke under a line that passes in front of
    // another, so the line behind is hidden where they cross.
    final knockout = Paint()
      ..color = paper
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke + 3
      ..strokeCap = StrokeCap.round;

    // Shoulder to shoulder, then each puts an arm round the other: the
    // right one's arm first, the left one's over it.
    final right = _Person(x: rightX, lean: -lean, lift: hop);
    final left = _Person(x: leftX, lean: lean, lift: hop);
    // Both stand on the same ground, even leaning.
    canvas.save();
    canvas.clipRect(const Rect.fromLTRB(-4, -4, 52, 42 + _stroke / 2));
    right.paint(canvas, line, fill);
    left.paint(canvas, line, fill);
    if (reach > 0) {
      for (final (arm, hand) in [right.armAround(left, toRight: false), left.armAround(right, toRight: true)]) {
        final drawn = _partOf(arm, reach);
        canvas.drawPath(drawn, knockout);
        canvas.drawPath(drawn, line);
        // The hand, once the arm is all the way round.
        final h = _phase(0.75, 0.9, Curves.easeOut);
        if (h > 0) canvas.drawCircle(hand, 2.1 * h, Paint()..color = ink);
      }
    }
    canvas.restore();

    if (pop > 0) _heart(canvas, Offset(24, lerpDouble(10, 6.5, pop)!), 5.2 * pop);

    canvas.restore();
  }

  /// The first [fraction] of [path], as if drawn with a pen.
  static Path _partOf(Path path, double fraction) {
    final out = Path();
    for (final m in path.computeMetrics()) {
      out.addPath(m.extractPath(0, m.length * fraction), Offset.zero);
    }
    return out;
  }

  void _heart(Canvas canvas, Offset c, double r) {
    if (r <= 0.2) return;
    final p = Path()
      ..moveTo(c.dx, c.dy + r * 0.9)
      ..cubicTo(c.dx - r * 1.5, c.dy - r * 0.1, c.dx - r * 0.9, c.dy - r * 1.3, c.dx, c.dy - r * 0.45)
      ..cubicTo(c.dx + r * 0.9, c.dy - r * 1.3, c.dx + r * 1.5, c.dy - r * 0.1, c.dx, c.dy + r * 0.9)
      ..close();
    canvas.drawPath(p, Paint()..color = heart);
  }

  @override
  bool shouldRepaint(HugPainter old) =>
      old.t != t || old.ink != ink || old.paper != paper || old.heart != heart;
}

/// One of the two: a round head and rounded shoulders, standing on y = 42,
/// leaning [lean] radians (positive: to the right) about their feet.
class _Person {
  const _Person({required this.x, required this.lean, required this.lift});

  final double x;
  final double lean;
  final double lift;

  static const _feet = 42.0;
  static const _headY = 15.0;
  static const _headR = 5.6;

  /// A point given relative to the feet when standing straight, after leaning.
  Offset at(double dx, double dy) {
    final c = math.cos(lean), s = math.sin(lean);
    // dy is upwards from the feet; leaning right moves high points right.
    return Offset(x + dx * c + dy * s, _feet - lift - (dy * c - dx * s));
  }

  Offset get head => at(0, _feet - _headY);

  Path get body {
    final p = Path();
    final a = at(-9.5, 0), b = at(-9.5, 10), c = at(-6.5, 16.5), d = at(0, 16.5);
    final e = at(6.5, 16.5), f = at(9.5, 10), g = at(9.5, 0);
    p
      ..moveTo(a.dx, a.dy)
      ..cubicTo(b.dx, b.dy, c.dx, c.dy, d.dx, d.dy)
      ..cubicTo(e.dx, e.dy, f.dx, f.dy, g.dx, g.dy);
    return p;
  }

  void paint(Canvas canvas, Paint line, Paint fill) {
    final b = body;
    canvas.drawPath(Path.from(b)..close(), fill);
    canvas.drawPath(b, line);
    canvas.drawCircle(head, _headR, fill);
    canvas.drawCircle(head, _headR, line);
  }

  /// From this one's inner shoulder, across the other's back, down to the
  /// hand on their far side ([toRight]: the other stands on the right).
  /// The left one's arm goes higher, the right one's lower.
  (Path, Offset) armAround(_Person other, {required bool toRight}) {
    final side = toRight ? 1.0 : -1.0;
    final high = toRight;
    final from = at(side * 6, high ? 13.5 : 10.5);
    final c1 = other.at(-side * 1, high ? 17 : 12.5);
    final c2 = other.at(side * 7, high ? 15 : 10);
    final hand = other.at(side * 9.5, high ? 9.5 : 5);
    return (
      Path()
        ..moveTo(from.dx, from.dy)
        ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, hand.dx, hand.dy),
      hand,
    );
  }
}

/// "Follow" with the two people apart, or "Following" with them hugging.
/// Changes at once when tapped and calls [onChanged]; if that fails, it
/// lets go again (the caller shows the error).
class FollowButton extends StatefulWidget {
  const FollowButton({
    super.key,
    required this.following,
    required this.onChanged,
    this.name,
    this.compact = false,
  });

  final bool following;

  /// Saves the new state; throws if it could not.
  final Future<void> Function(bool follow) onChanged;

  /// Whose button it is, for screen readers ("Follow Giulia").
  final String? name;

  /// Only the drawing (in a list), the words in a tooltip.
  final bool compact;

  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  late bool _following = widget.following;
  bool _busy = false;

  @override
  void didUpdateWidget(FollowButton old) {
    super.didUpdateWidget(old);
    if (old.following != widget.following && !_busy) _following = widget.following;
  }

  Future<void> _toggle() async {
    if (_busy) return;
    final next = !_following;
    setState(() {
      _following = next;
      _busy = true;
    });
    try {
      await widget.onChanged(next);
    } catch (_) {
      if (mounted) setState(() => _following = !next);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final label = _following ? l.following : l.follow;
    final tooltip = _following ? l.unfollow : l.follow;
    // Screen readers hear one name, "Follow: Giulia", and whether it is on;
    // a name that flips with the state would read "Stop following, on".
    final semantics = widget.name == null ? l.follow : '${l.follow}: ${widget.name}';
    final icon = HugIcon(hugging: _following, size: widget.compact ? 34 : 32);

    return Semantics(
      button: true,
      toggled: _following,
      label: semantics,
      // The button's own tap is excluded with its semantics: give it back.
      onTap: _toggle,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: widget.compact
            ? IconButton(onPressed: _toggle, icon: icon, padding: const EdgeInsets.all(4))
            : TextButton.icon(
                onPressed: _toggle,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.fromLTRB(6, 2, 14, 2),
                  foregroundColor: n.ink,
                  side: BorderSide(color: _following ? n.ink.withValues(alpha: 0.25) : n.ink, width: 1.5),
                  shape: const StadiumBorder(),
                ),
                icon: icon,
                label: Text(label, style: n.bodyStrong.copyWith(height: 1.2)),
              ),
      ),
    );
  }
}
