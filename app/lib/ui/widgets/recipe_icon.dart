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

/// A recipe's drawing, in its ink ([colorKey], one of [RecipeIconColors.all];
/// the notebook's ink when null), or in [color] when given. Decoration unless
/// given a [semanticLabel]: it usually sits next to the recipe's title.
class RecipeIcon extends StatelessWidget {
  const RecipeIcon(this.iconKey, {super.key, this.size = 28, this.colorKey, this.color, this.semanticLabel});

  final String iconKey;
  final double size;
  final String? colorKey;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final key = RecipeIcons.all.contains(iconKey) ? iconKey : RecipeIcons.all.first;
    return SvgPicture.asset(
      'assets/recipe_icons/$key.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color ?? avatarInk(context, colorKey ?? RecipeIconColors.ink), BlendMode.srcIn),
      semanticsLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
    );
  }
}

/// The recipe's drawing, big, with a pencil mark: tapping it opens a menu of
/// the twelve to pick from ([RecipeIconPicker]); picking one closes it.
/// Faint while it is the automatic one ([selected] null, showing [fallback]).
class RecipeIconMenu extends StatefulWidget {
  const RecipeIconMenu({
    super.key,
    required this.selected,
    required this.fallback,
    required this.onChanged,
    this.size = 72,
  });

  final String? selected;
  final String fallback;
  final ValueChanged<String?> onChanged;
  final double size;

  @override
  State<RecipeIconMenu> createState() => _RecipeIconMenuState();
}

class _RecipeIconMenuState extends State<RecipeIconMenu> {
  final _menu = MenuController();
  // The menu hands focus back here when it closes.
  final _anchorFocus = FocusNode(debugLabel: 'RecipeIconMenu');
  bool _focused = false;

  @override
  void dispose() {
    _anchorFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final shown = widget.selected ?? widget.fallback;
    final name = widget.selected == null ? l.recipeIconAutomatic(recipeIconLabel(l, shown)) : recipeIconLabel(l, shown);

    return MenuAnchor(
      controller: _menu,
      childFocusNode: _anchorFocus,
      alignmentOffset: const Offset(0, 6),
      menuChildren: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: SizedBox(
            // Six to a row: 46 each, 2 apart.
            width: 6 * 46 + 5 * 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l.recipeIconHelper, style: n.small.copyWith(color: n.pencil, height: 1.3)),
                const SizedBox(height: 10),
                RecipeIconPicker(
                  selected: widget.selected,
                  fallback: widget.fallback,
                  // Into the menu, so the keyboard can pick and Escape closes it.
                  autofocus: true,
                  onChanged: (key) {
                    widget.onChanged(key);
                    _menu.close();
                  },
                ),
              ],
            ),
          ),
        ),
      ],
      builder: (context, menu, _) => Semantics(
        container: true,
        button: true,
        expanded: menu.isOpen,
        label: l.recipeIconChange,
        value: name,
        child: Tooltip(
          message: l.recipeIconChange,
          excludeFromSemantics: true,
          child: InkWell(
            focusNode: _anchorFocus,
            onTap: () => menu.isOpen ? menu.close() : menu.open(),
            onFocusChange: (f) => setState(() => _focused = f),
            borderRadius: const BorderRadius.all(Radius.circular(6)),
            child: ExcludeSemantics(
              child: Container(
                padding: const EdgeInsets.all(2),
                foregroundDecoration: _focused
                    ? BoxDecoration(
                        border: Border.all(color: n.ink, width: 2),
                        borderRadius: const BorderRadius.all(Radius.circular(6)),
                      )
                    : null,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    RecipeIcon(
                      shown,
                      size: widget.size,
                      color: widget.selected == null ? n.ink.withValues(alpha: 0.35) : n.ink,
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.edit_outlined, size: 18, color: n.pencil),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pick the recipe's drawing from the twelve. The chosen one is circled in
/// ink; tapping it again goes back to automatic ([selected] null), where the
/// kind's default ([fallback]) is circled faintly. With [autofocus], the
/// circled one takes the focus when it appears.
class RecipeIconPicker extends StatelessWidget {
  const RecipeIconPicker({
    super.key,
    required this.selected,
    required this.fallback,
    required this.onChanged,
    this.autofocus = false,
  });

  final String? selected;
  final String fallback;
  final ValueChanged<String?> onChanged;
  final bool autofocus;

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
            autofocus: autofocus && key == (selected ?? fallback),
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
    this.autofocus = false,
  });

  final String label;
  final String iconKey;
  final int seed;
  final bool selected;
  final bool automatic;
  final VoidCallback onTap;
  final bool autofocus;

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
          autofocus: widget.autofocus,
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
