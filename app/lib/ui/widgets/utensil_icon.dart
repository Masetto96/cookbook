import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// The name of a utensil (a key of `Utensil.all`), in the app's language.
String utensilLabel(AppLocalizations l, String key) => switch (key) {
      'oven' => l.utensilOven,
      'stove' => l.utensilStove,
      'pot' => l.utensilPot,
      'pan' => l.utensilPan,
      'baking_tin' => l.utensilBakingTin,
      'mixer' => l.utensilMixer,
      'blender' => l.utensilBlender,
      'whisk' => l.utensilWhisk,
      'rolling_pin' => l.utensilRollingPin,
      'scale' => l.utensilScale,
      _ => key,
    };

/// A small line drawing of a utensil, in the same pen as the avatars:
/// one stroke weight, round ends. Decoration: the label always goes with it.
class UtensilIcon extends StatelessWidget {
  const UtensilIcon(this.utensil, {super.key, this.size = 24, this.color});

  final String utensil;
  final double size;
  /// Defaults to the notebook's ink.
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(painter: _UtensilPainter(utensil, color ?? context.notebook.ink)),
        ),
      );
}

class _UtensilPainter extends CustomPainter {
  const _UtensilPainter(this.utensil, this.color);

  final String utensil;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 24-unit grid.
    canvas.scale(size.width / 24);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final dot = Paint()..color = color;
    final thick = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    void line(double x1, double y1, double x2, double y2, [Paint? p]) =>
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), p ?? pen);
    RRect rrect(double l, double t, double r, double b, double radius) =>
        RRect.fromLTRBR(l, t, r, b, Radius.circular(radius));

    switch (utensil) {
      case 'oven':
        canvas.drawRRect(rrect(3, 3.5, 21, 21, 2), pen);
        line(3, 8, 21, 8);
        canvas.drawCircle(const Offset(7, 5.8), 0.9, dot);
        canvas.drawCircle(const Offset(10.5, 5.8), 0.9, dot);
        line(14, 5.8, 18, 5.8);
        canvas.drawRRect(rrect(6.5, 11, 17.5, 18, 1), pen);
      case 'stove':
        canvas.drawRRect(rrect(2.5, 5.5, 21.5, 18.5, 2), pen);
        canvas.drawCircle(const Offset(8, 12), 3.6, pen);
        canvas.drawCircle(const Offset(16, 12), 3.6, pen);
        canvas.drawCircle(const Offset(8, 12), 1.1, dot);
        canvas.drawCircle(const Offset(16, 12), 1.1, dot);
      case 'pot':
        canvas.drawPath(
          Path()
            ..moveTo(5, 10.5)
            ..lineTo(5, 17.5)
            ..quadraticBezierTo(5, 20, 7.5, 20)
            ..lineTo(16.5, 20)
            ..quadraticBezierTo(19, 20, 19, 17.5)
            ..lineTo(19, 10.5),
          pen,
        );
        line(3.5, 10.5, 20.5, 10.5);
        line(5, 13, 2.5, 13);
        line(19, 13, 21.5, 13);
        canvas.drawPath(
          Path()
            ..moveTo(6, 8.5)
            ..quadraticBezierTo(12, 3.5, 18, 8.5),
          pen,
        );
        canvas.drawCircle(const Offset(12, 5), 1, dot);
      case 'pan':
        canvas.drawCircle(const Offset(9.5, 13.5), 6.5, pen);
        canvas.drawCircle(const Offset(9.5, 13.5), 4, pen..strokeWidth = 1.1);
        pen.strokeWidth = 1.6;
        line(14.5, 9.3, 21.5, 3.5, thick);
      case 'baking_tin':
        canvas.drawPath(
          Path()
            ..moveTo(2.5, 9)
            ..lineTo(21.5, 9)
            ..moveTo(4, 9)
            ..lineTo(5.8, 18)
            ..lineTo(18.2, 18)
            ..lineTo(20, 9),
          pen,
        );
        for (final x in [8.5, 12.0, 15.5]) {
          line(x, 11.5, x, 15.5);
        }
      case 'mixer':
        // A hand mixer: body, handle, two beaters.
        canvas.drawRRect(rrect(3, 7.5, 19.5, 12.5, 2.5), pen);
        canvas.drawPath(
          Path()
            ..moveTo(6.5, 7.5)
            ..quadraticBezierTo(6.5, 3.5, 10, 3.5)
            ..lineTo(14, 3.5)
            ..quadraticBezierTo(17.5, 3.5, 17.5, 7.5),
          pen,
        );
        line(8.5, 12.5, 8.5, 16);
        line(14, 12.5, 14, 16);
        canvas.drawOval(Rect.fromCenter(center: const Offset(8.5, 18.5), width: 3.4, height: 5), pen);
        canvas.drawOval(Rect.fromCenter(center: const Offset(14, 18.5), width: 3.4, height: 5), pen);
      case 'blender':
        canvas.drawPath(
          Path()
            ..moveTo(5.5, 3)
            ..lineTo(18.5, 3)
            ..lineTo(16.5, 14.5)
            ..lineTo(7.5, 14.5)
            ..close(),
          pen,
        );
        line(8, 7, 10.5, 7);
        line(8.6, 10, 10.5, 10);
        canvas.drawRRect(rrect(6, 14.5, 18, 21, 1.5), pen);
        canvas.drawCircle(const Offset(12, 17.8), 1, dot);
      case 'whisk':
        line(12, 14, 12, 21.5, thick);
        canvas.drawPath(
          Path()
            ..moveTo(10.8, 14)
            ..cubicTo(4.5, 9.5, 7, 2, 12, 2)
            ..cubicTo(17, 2, 19.5, 9.5, 13.2, 14),
          pen,
        );
        canvas.drawPath(
          Path()
            ..moveTo(11.4, 14)
            ..cubicTo(8.6, 9.5, 9.6, 2.4, 12, 2)
            ..cubicTo(14.4, 2.4, 15.4, 9.5, 12.6, 14),
          pen..strokeWidth = 1.2,
        );
        pen.strokeWidth = 1.6;
      case 'rolling_pin':
        canvas.save();
        canvas.translate(12, 12);
        canvas.rotate(-0.35);
        canvas.drawRRect(rrect(-6.5, -3.2, 6.5, 3.2, 2), pen);
        line(-10.5, 0, -6.5, 0, thick);
        line(6.5, 0, 10.5, 0, thick);
        canvas.restore();
      case 'scale':
        canvas.drawPath(
          Path()
            ..moveTo(5.5, 12)
            ..lineTo(18.5, 12)
            ..lineTo(20.5, 20.5)
            ..lineTo(3.5, 20.5)
            ..close(),
          pen,
        );
        canvas.drawCircle(const Offset(12, 16.3), 2.4, pen);
        line(12, 16.3, 13.2, 14.9);
        line(12, 12, 12, 9);
        canvas.drawPath(
          Path()
            ..moveTo(5, 7.5)
            ..quadraticBezierTo(12, 11, 19, 7.5),
          pen,
        );
      default:
        canvas.drawCircle(const Offset(12, 12), 3, dot);
    }
  }

  @override
  bool shouldRepaint(_UtensilPainter old) => old.utensil != utensil || old.color != color;
}
