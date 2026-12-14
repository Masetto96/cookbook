import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// The drawings a cook can pick as their avatar (`profiles.avatar_key`).
/// New ones go at the end: a cook's ring is drawn from their drawing's place
/// in the list ([HandRing.seed]).
const avatarKeys = [
  'spoon',
  'whisk',
  'moka',
  'lemon',
  'garlic',
  'tomato',
  'chili',
  'mushroom',
  'cheese',
  'rolling_pin',
  'broccoli',
  'carrot',
  'olives',
  'apple',
];

/// The name of an avatar drawing (one of [avatarKeys]), in the app's language.
String avatarLabel(AppLocalizations l, String key) => switch (key) {
      'spoon' => l.avatarSpoon,
      'whisk' => l.avatarWhisk,
      'moka' => l.avatarMoka,
      'lemon' => l.avatarLemon,
      'garlic' => l.avatarGarlic,
      'tomato' => l.avatarTomato,
      'chili' => l.avatarChili,
      'mushroom' => l.avatarMushroom,
      'cheese' => l.avatarCheese,
      'rolling_pin' => l.avatarRollingPin,
      'broccoli' => l.avatarBroccoli,
      'carrot' => l.avatarCarrot,
      'olives' => l.avatarOlives,
      'apple' => l.avatarApple,
      _ => key,
    };

/// The inks an avatar or a recipe's drawing can be drawn in
/// (`profiles.avatar_color`, `recipes.icon_color`), on the day notebook.
/// New ones go at the end. Every ink is text-safe on the paper (WCAG
/// contrast on cream, 5 or more): ink 8.6, tomato 5.0, basil 5.0,
/// saffron 5.0, plum 6.6, olive 5.4, berry 5.8, paprika 5.0, cocoa 6.7,
/// sea 5.3, blueberry 5.4, lavender 5.8.
const avatarColors = <String, Color>{
  'ink': Palette.twilightIndigo,
  'tomato': Palette.deepPeach,
  'basil': Color(0xFF3A6E57),
  'saffron': Color(0xFF825E0F),
  'plum': Color(0xFF73416B),
  'olive': Color(0xFF5E6428),
  'berry': Color(0xFFA1305A),
  'paprika': Color(0xFF9F4E0F),
  'cocoa': Color(0xFF70482E),
  'sea': Color(0xFF1F6A7A),
  'blueberry': Color(0xFF33609E),
  'lavender': Color(0xFF5C4FA0),
};

/// The same inks on the night notebook: lighter, so they read on the dark
/// paper (contrast on it: ink 8.9, tomato 6.2, basil 7.3, saffron 9.0,
/// plum 6.5, olive 7.9, berry 6.5, paprika 6.9, cocoa 6.9, sea 7.6,
/// blueberry 7.3, lavender 6.9).
const avatarColorsNight = <String, Color>{
  'ink': Palette.nightInk,
  'tomato': Color(0xFFEC9A84),
  'basil': Color(0xFF9CC7B1),
  'saffron': Palette.apricotCream,
  'plum': Color(0xFFD9A2CF),
  'olive': Color(0xFFC5C97F),
  'berry': Color(0xFFEE9BB8),
  'paprika': Color(0xFFF0A868),
  'cocoa': Color(0xFFD9B093),
  'sea': Color(0xFF8FCBD6),
  'blueberry': Color(0xFF9DBFF0),
  'lavender': Color(0xFFB9B0EE),
};

/// The colour of the ink [key] on the current notebook (day or night).
Color avatarInk(BuildContext context, String key) {
  final inks = context.notebook.isNight ? avatarColorsNight : avatarColors;
  return inks[knownAvatarColor(key)]!;
}

const _fallbackKey = 'spoon';
const _fallbackColor = 'ink';

/// The drawing a key is shown as: itself, or the spoon for a key this app
/// doesn't know (e.g. one saved by a newer version).
String knownAvatarKey(String key) => avatarKeys.contains(key) ? key : _fallbackKey;

/// The ink a key is shown in: itself, or plain ink for one this app doesn't know.
String knownAvatarColor(String key) => avatarColors.containsKey(key) ? key : _fallbackColor;

// The drawings are 48 units wide with 2.5-unit strokes; the ring is drawn
// with (a touch less than) the same pen, whatever the size.
const _drawingShare = 0.8;
const _strokeShare = 2.5 / 48 * _drawingShare;

ColorFilter _tint(Color color) => ColorFilter.mode(color, BlendMode.srcIn);

/// A cook's avatar: a pen drawing (one of [avatarKeys]: a spoon, a lemon,
/// a tomato...) circled by hand, both in one ink, on the card colour.
///
/// Unknown keys fall back to the wooden spoon in blue-black ink.
class CookAvatar extends StatelessWidget {
  const CookAvatar({
    super.key,
    required this.avatarKey,
    required this.colorKey,
    this.size = 40,
    this.semanticLabel,
  });

  final String avatarKey;
  final String colorKey;
  final double size;

  /// Read out by screen readers; without it the avatar is decoration (it
  /// usually sits next to the cook's name).
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final key = knownAvatarKey(avatarKey);
    final color = avatarInk(context, colorKey);
    final avatar = SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: HandRing(color: color, seed: avatarKeys.indexOf(key), fill: context.notebook.paper),
        child: Center(
          child: SvgPicture.asset(
            'assets/avatars/$key.svg',
            // Small avatars give the drawing a little more of the circle.
            width: size * (size < 32 ? 0.86 : _drawingShare),
            height: size * (size < 32 ? 0.86 : _drawingShare),
            colorFilter: _tint(color),
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: avatar);
    return Semantics(image: true, label: semanticLabel, child: ExcludeSemantics(child: avatar));
  }
}

/// The cookbook's mark: a wooden spoon and a pencil, crossed. The app icon is
/// the same mark on a ruled page.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 40, this.color, this.semanticLabel}) : coloured = false;

  /// In the app icon's colours (green knife, yellow pencil, orange spoon)
  /// instead of one ink; the one-ink version draws the details paler.
  /// Flat and bright, so it reads on day and night paper.
  const AppLogo.coloured({super.key, this.size = 40, this.semanticLabel})
      : coloured = true,
        color = null;

  final double size;

  /// Defaults to the notebook's ink. Not used by [AppLogo.coloured].
  final Color? color;

  final bool coloured;

  /// Usually the app's name; without it the logo is decoration.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
        coloured ? 'assets/logo_colour.svg' : 'assets/logo.svg',
        width: size,
        height: size,
        colorFilter: coloured ? null : _tint(color ?? context.notebook.ink),
        semanticsLabel: semanticLabel,
        excludeFromSemantics: semanticLabel == null,
      );
}

/// Pick a drawing and an ink: a live preview, the drawings and the
/// inks. The chosen drawing and ink are circled, as if by pen.
///
/// Without [showPreview] the preview is left to the caller, e.g. the profile
/// editor, which shows it on the other page. [choiceSize] is each option's
/// size (at least 52, to tap); the drawings and inks grow with it.
///
/// Labels default to English; pass translated ones in.
class AvatarPicker extends StatefulWidget {
  const AvatarPicker({
    super.key,
    this.initialKey = _fallbackKey,
    this.initialColor = _fallbackColor,
    required this.onChanged,
    this.drawingLabel = 'Drawing',
    this.colorLabel = 'Color',
    this.previewLabel = 'Your avatar',
    this.drawingNames = defaultDrawingNames,
    this.colorNames = defaultColorNames,
    this.showPreview = true,
    this.choiceSize = 52,
  }) : assert(choiceSize >= 52, 'each option must stay big enough to tap');

  final String initialKey;
  final String initialColor;
  final void Function(String key, String color) onChanged;

  /// Names of the two groups, for screen readers only: the drawings and
  /// the ink dots speak for themselves on screen.
  final String drawingLabel;
  final String colorLabel;

  /// Read out with the current drawing and ink, e.g. "Your avatar: Lemon, Basil".
  final String previewLabel;

  /// Names of the drawings, by key (missing names fall back to the key).
  final Map<String, String> drawingNames;

  /// Names of the inks, by key (missing names fall back to the key).
  final Map<String, String> colorNames;

  final bool showPreview;
  final double choiceSize;

  static const defaultDrawingNames = {
    'spoon': 'Wooden spoon',
    'whisk': 'Whisk',
    'moka': 'Moka pot',
    'lemon': 'Lemon',
    'garlic': 'Garlic',
    'tomato': 'Tomato',
    'chili': 'Chili pepper',
    'mushroom': 'Mushroom',
    'cheese': 'Cheese',
    'rolling_pin': 'Rolling pin',
    'broccoli': 'Broccoli',
    'carrot': 'Carrot',
    'olives': 'Olives',
    'apple': 'Apple',
  };

  static const defaultColorNames = {
    'ink': 'Ink',
    'tomato': 'Tomato',
    'basil': 'Basil',
    'saffron': 'Saffron',
    'plum': 'Plum',
    'olive': 'Olive',
    'berry': 'Berry',
    'paprika': 'Paprika',
    'cocoa': 'Cocoa',
    'sea': 'Sea',
    'blueberry': 'Blueberry',
    'lavender': 'Lavender',
  };

  @override
  State<AvatarPicker> createState() => _AvatarPickerState();
}

class _AvatarPickerState extends State<AvatarPicker> {
  // As given, even a key this app doesn't know (saved by a newer one): it is
  // shown as the fallback, and kept unless that half is changed.
  late String _key = widget.initialKey;
  late String _color = widget.initialColor;

  void _set({String? key, String? color}) {
    final k = key ?? _key, c = color ?? _color;
    if (k == _key && c == _color) return;
    setState(() {
      _key = k;
      _color = c;
    });
    widget.onChanged(k, c);
  }

  String _drawingName(String k) => widget.drawingNames[k] ?? k;
  String _colorName(String c) => widget.colorNames[c] ?? c;

  @override
  Widget build(BuildContext context) {
    final ink = avatarInk(context, _color);

    final drawings = Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final k in avatarKeys)
          _Choice(
            label: _drawingName(k),
            selected: k == knownAvatarKey(_key),
            size: widget.choiceSize,
            ringColor: ink,
            seed: avatarKeys.indexOf(k),
            onTap: () => _set(key: k),
            child: SvgPicture.asset(
              'assets/avatars/$k.svg',
              width: widget.choiceSize * 34 / 52,
              height: widget.choiceSize * 34 / 52,
              colorFilter: _tint(ink),
              excludeFromSemantics: true,
            ),
          ),
      ],
    );

    final inks = Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final c in avatarColors.keys)
          _Choice(
            label: _colorName(c),
            selected: c == knownAvatarColor(_color),
            size: widget.choiceSize,
            ringColor: avatarInk(context, c),
            seed: avatarColors.keys.toList().indexOf(c) + 7,
            onTap: () => _set(color: c),
            child: SizedBox.square(
              dimension: widget.choiceSize * 22 / 52,
              child: CustomPaint(
                painter: HandRing(color: avatarInk(context, c), seed: c.length, fill: avatarInk(context, c)),
              ),
            ),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.showPreview) ...[
          Semantics(
            liveRegion: true,
            label: '${widget.previewLabel}: ${_drawingName(knownAvatarKey(_key))}, ${_colorName(knownAvatarColor(_color))}',
            child: CookAvatar(avatarKey: _key, colorKey: _color, size: 96),
          ),
          const SizedBox(height: 20),
        ],
        Semantics(container: true, explicitChildNodes: true, label: widget.drawingLabel, child: drawings),
        const SizedBox(height: 20),
        Semantics(container: true, explicitChildNodes: true, label: widget.colorLabel, child: inks),
      ],
    );
  }
}

/// One option of the picker: [size] px to tap (52 or more), circled by pen
/// when [selected], an ink-blue focus outline for the keyboard.
class _Choice extends StatefulWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.size,
    required this.ringColor,
    required this.seed,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool selected;
  final double size;
  final Color ringColor;
  final int seed;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: widget.selected,
      label: widget.label,
      child: Tooltip(
        message: widget.label,
        excludeFromSemantics: true,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (f) => setState(() => _focused = f),
          customBorder: const CircleBorder(),
          child: ExcludeSemantics(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: CircleBorder(
                  side: _focused ? BorderSide(color: context.notebook.ink, width: 2) : BorderSide.none,
                ),
              ),
              child: SizedBox.square(
                dimension: widget.size,
                child: CustomPaint(
                  painter: widget.selected
                      ? HandRing(color: widget.ringColor, seed: widget.seed, inset: 3)
                      : null,
                  child: Center(child: widget.child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A circle drawn by hand: slightly out of round, the pen overshooting where
/// it started. [seed] varies the wobble so no two rings are the same.
class HandRing extends CustomPainter {
  const HandRing({required this.color, required this.seed, this.fill, this.inset = 0});

  final Color color;
  final int seed;
  final Color? fill;
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    // A touch lighter than the drawing, so the drawing leads.
    final stroke = math.max(1.0, side * _strokeShare * 0.85);
    final c = size.center(Offset.zero);
    final r = side / 2 - stroke * 1.6 - inset;
    final phase = seed * 1.7;
    final start = -math.pi * 0.62 + seed * 0.9;
    const sweep = math.pi * 2.07; // past the start, so the two ends cross
    const steps = 80;

    double ease(double t) => t * t * (3 - 2 * t);

    Offset at(double t) {
      final a = start + sweep * t;
      final wobble = 1 + 0.016 * math.sin(2 * a + phase) + 0.008 * math.sin(3 * a - phase);
      // The pen sets down a little inside the line and lifts off a little
      // outside it: the ends cross instead of meeting.
      final drift = t < 0.12
          ? -stroke * 0.5 * (1 - ease(t / 0.12))
          : t > 0.9
              ? stroke * 0.7 * ease((t - 0.9) / 0.1)
              : 0.0;
      return c + Offset(math.cos(a), math.sin(a)) * (r * wobble + drift);
    }

    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i <= steps; i++) {
      final p = at(i / steps);
      path.lineTo(p.dx, p.dy);
    }

    if (fill != null) {
      canvas.drawCircle(c, r * 0.99, Paint()..color = fill!);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(HandRing old) =>
      old.color != color || old.seed != seed || old.fill != fill || old.inset != inset;
}
