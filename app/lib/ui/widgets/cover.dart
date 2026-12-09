import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'cook_avatar.dart';

/// How a cover is drawn: the width of its spine (on the left), and where its
/// elastic band runs (its distance from the right edge, and its width; no
/// band when [bandWidth] is 0). [CoverGeometry.zoomed] is the same cover seen
/// close up.
class CoverGeometry {
  const CoverGeometry({this.spine = 26, this.bandRight = 30, this.bandWidth = 10, this.corner = 12});

  /// The cover seen close up, on the login.
  const CoverGeometry.zoomed() : this(spine: 40, bandRight: 46, bandWidth: 15, corner: 18);

  final double spine;
  final double bandRight;
  final double bandWidth;

  /// The rounding of the cover's free (right) corners.
  final double corner;

  /// No elastic band (the back cover).
  CoverGeometry get withoutBand => CoverGeometry(spine: spine, bandRight: bandRight, bandWidth: 0, corner: corner);

  /// Where the band starts, from the right edge: writing keeps clear of it.
  double get bandLeft => bandRight + bandWidth;
}

/// The notebook's cloth cover: pages underneath at the edges, the cloth with
/// a fine weave, the spine and its groove, and the elastic band.
class ClothPainter extends CustomPainter {
  const ClothPainter(this.n, {this.geometry = const CoverGeometry()});

  final Notebook n;
  final CoverGeometry geometry;

  @override
  void paint(Canvas canvas, Size size) {
    final g = geometry;
    final radius = BorderRadius.horizontal(left: const Radius.circular(4), right: Radius.circular(g.corner));
    final shape = radius.toRRect(Offset.zero & size);

    // A soft shadow on the table, and the pages' edges peeking out below.
    canvas.drawRRect(
      shape.shift(const Offset(0, 7)).inflate(2),
      Paint()
        ..color = n.shadow.withValues(alpha: n.isNight ? 0.45 : 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    final pages = radius.toRRect(Rect.fromLTRB(g.spine, 4, size.width - 3, size.height + 4));
    canvas.drawRRect(pages, Paint()..color = n.sheets.last);
    for (var i = 1; i <= 2; i++) {
      final y = size.height + i * 1.4;
      canvas.drawLine(
        Offset(g.spine + 4, y),
        Offset(size.width - 10, y),
        Paint()
          ..color = n.shadow.withValues(alpha: n.isNight ? 0.5 : 0.18)
          ..strokeWidth = 0.8,
      );
    }

    // The cloth, with a fine diagonal weave.
    canvas.drawRRect(shape, Paint()..color = n.cover);
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = _weave(n.onCover.withValues(alpha: n.isNight ? 0.025 : 0.035)),
    );

    // The spine: darker cloth, a light edge and the groove where it bends.
    canvas.drawRect(Rect.fromLTWH(0, 0, g.spine, size.height), Paint()..color = n.spine);
    canvas.drawLine(
      Offset(g.spine, 0),
      Offset(g.spine, size.height),
      Paint()
        ..color = n.onCover.withValues(alpha: 0.12)
        ..strokeWidth = 1,
    );
    final groove = Rect.fromLTWH(g.spine + 4, 0, g.spine * 0.23, size.height);
    canvas.drawRect(
      groove,
      Paint()
        ..shader = LinearGradient(colors: [
          n.shadow.withValues(alpha: n.isNight ? 0.5 : 0.3),
          n.shadow.withValues(alpha: 0),
        ]).createShader(groove),
    );

    // The elastic band, with its shadow on the cloth.
    if (g.bandWidth > 0) {
      final x = size.width - g.bandLeft;
      final shadow = Rect.fromLTWH(x - 5, 0, 5, size.height);
      canvas.drawRect(
        shadow,
        Paint()
          ..shader = LinearGradient(colors: [
            n.shadow.withValues(alpha: 0),
            n.shadow.withValues(alpha: n.isNight ? 0.45 : 0.3),
          ]).createShader(shadow),
      );
      canvas.drawRect(Rect.fromLTWH(x, 0, g.bandWidth, size.height), Paint()..color = n.band);
      final edge = Paint()
        ..color = n.shadow.withValues(alpha: 0.25)
        ..strokeWidth = 1;
      canvas.drawLine(Offset(x + 0.5, 0), Offset(x + 0.5, size.height), edge);
      canvas.drawLine(Offset(x + g.bandWidth - 0.5, 0), Offset(x + g.bandWidth - 0.5, size.height), edge);
    }
    canvas.restore();
  }

  /// The weave's lines are [_weavePitch] apart, rising to the right.
  static const _weavePitch = 4.0;

  /// The tile is drawn at this scale, so it stays crisp on dense screens.
  static const _weaveScale = 3.0;

  static final _weaveTiles = <Color, ui.Image>{};

  /// The weave as one small tile, repeated over the cloth. Drawn line by line
  /// it took hundreds of draws, and the web draws the whole scene again every
  /// frame: typing on the login lagged. One tile per colour, kept for good.
  static ImageShader _weave(Color color) {
    final tile = _weaveTiles.putIfAbsent(color, () {
      const t = _weavePitch;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(_weaveScale);
      final line = Paint()
        ..color = color
        ..strokeWidth = 1;
      // The lines where x + y is a multiple of the pitch: the diagonal, and
      // the corners where the next tiles' lines come in.
      for (var s = 0.0; s <= 2 * t; s += t) {
        canvas.drawLine(Offset(s - t, t), Offset(s, 0), line);
      }
      final px = (t * _weaveScale).round();
      return recorder.endRecording().toImageSync(px, px);
    });
    const k = 1 / _weaveScale;
    return ImageShader(
      tile,
      TileMode.repeated,
      TileMode.repeated,
      Float64List.fromList([k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
      filterQuality: FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(ClothPainter old) =>
      old.n != n ||
      old.geometry.spine != geometry.spine ||
      old.geometry.bandRight != geometry.bandRight ||
      old.geometry.bandWidth != geometry.bandWidth ||
      old.geometry.corner != geometry.corner;
}

/// The label pasted on the front cover, like the one on a school exercise
/// book: paper with a double border and the logo in colour. Cream paper and
/// crimson-violet ink by day and by night, like the app icon: on the night
/// paper the logo's crimson-violet pencil tip would vanish.
///
/// [semanticLabel] names the logo for screen readers (the app's name);
/// without it the label is decoration.
class CoverLabel extends StatelessWidget {
  const CoverLabel({super.key, required this.logoSize, this.semanticLabel});

  final double logoSize;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    final logo = AppLogo.coloured(size: logoSize, semanticLabel: semanticLabel);
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Palette.cream,
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        boxShadow: [
          BoxShadow(color: n.shadow.withValues(alpha: n.isNight ? 0.5 : 0.3), blurRadius: 4, offset: const Offset(0, 2)),
        ],
      ),
      child: Container(
        padding: EdgeInsets.all(logoSize * 0.09),
        decoration: BoxDecoration(
          border: Border.all(color: Palette.crimsonViolet.withValues(alpha: 0.55), width: 1.2),
          borderRadius: const BorderRadius.all(Radius.circular(6)),
        ),
        child: semanticLabel == null ? logo : Semantics(header: true, child: logo),
      ),
    );
  }
}

/// [child] is written straight on the cover's cloth: light writing, faint
/// lines, light buttons ([Notebook.onCloth]).
class OnCloth extends StatelessWidget {
  const OnCloth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final brightness = context.notebook.brightness;
    return Theme(
      data: buildNotebookTheme(brightness, onCloth: true),
      child: DefaultTextStyle.merge(style: TextStyle(color: context.notebook.onCover), child: child),
    );
  }
}
