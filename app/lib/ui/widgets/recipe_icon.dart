import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import 'cook_avatar.dart';

/// The name of a recipe drawing (a key of [RecipeIcons.all]), in the app's language.
String recipeIconLabel(AppLocalizations l, String key) => switch (key) {
      'pot' => l.recipeIconPot,
      'pasta' => l.recipeIconPasta,
      'soup' => l.recipeIconSoup,
      'bread' => l.recipeIconBread,
      'pizza' => l.recipeIconPizza,
      'fish' => l.recipeIconFish,
      'meat' => l.recipeIconMeat,
      'salad' => l.recipeIconSalad,
      'cake' => l.recipeIconCake,
      'biscuits' => l.recipeIconBiscuits,
      'tart' => l.recipeIconTart,
      'jar' => l.recipeIconJar,
      _ => key,
    };

/// A recipe's drawing, in the notebook's ink (or [color]). Decoration unless
/// given a [semanticLabel]: it usually sits next to the recipe's title.
class RecipeIcon extends StatelessWidget {
  const RecipeIcon(this.iconKey, {super.key, this.size = 28, this.color, this.semanticLabel});

  final String iconKey;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final key = RecipeIcons.all.contains(iconKey) ? iconKey : RecipeIcons.all.first;
    return SvgPicture.asset(
      'assets/recipe_icons/$key.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color ?? context.notebook.ink, BlendMode.srcIn),
      semanticsLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
    );
  }
}

/// Pick the recipe's drawing from the twelve. The chosen one is circled in
/// ink; tapping it again goes back to automatic ([selected] null), where the
/// kind's default ([fallback]) is circled faintly.
class RecipeIconPicker extends StatelessWidget {
  const RecipeIconPicker({super.key, required this.selected, required this.fallback, required this.onChanged});

  final String? selected;
  final String fallback;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Wrap(
      spacing: 2,
      runSpacing: 12,
      children: [
        for (final (i, key) in RecipeIcons.all.indexed)
          _IconChoice(
            label: selected == null && key == fallback
                ? l.recipeIconAutomatic(recipeIconLabel(l, key))
                : recipeIconLabel(l, key),
            iconKey: key,
            seed: i,
            selected: key == selected,
            automatic: selected == null && key == fallback,
            onTap: () => onChanged(key == selected ? null : key),
          ),
      ],
    );
  }
}

class _IconChoice extends StatefulWidget {
  const _IconChoice({
    required this.label,
    required this.iconKey,
    required this.seed,
    required this.selected,
    required this.automatic,
    required this.onTap,
  });

  final String label;
  final String iconKey;
  final int seed;
  final bool selected;
  final bool automatic;
  final VoidCallback onTap;

  @override
  State<_IconChoice> createState() => _IconChoiceState();
}

class _IconChoiceState extends State<_IconChoice> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    final ring = widget.selected
        ? HandRing(color: n.ink, seed: widget.seed, inset: 1)
        : widget.automatic
            ? HandRing(color: n.pencil.withValues(alpha: 0.5), seed: widget.seed, inset: 1)
            : null;
    return Semantics(
      container: true,
      button: true,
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
                shape: CircleBorder(side: _focused ? BorderSide(color: n.ink, width: 2) : BorderSide.none),
              ),
              child: SizedBox.square(
                dimension: 46,
                child: CustomPaint(
                  painter: ring,
                  child: Center(
                    child: RecipeIcon(
                      widget.iconKey,
                      size: 28,
                      color: widget.selected || widget.automatic ? n.ink : n.ink.withValues(alpha: 0.72),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
