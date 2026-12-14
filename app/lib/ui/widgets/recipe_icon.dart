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
      'rice' => l.recipeIconRice,
      'legumes' => l.recipeIconLegumes,
      'ovendish' => l.recipeIconOvenDish,
      'greens' => l.recipeIconGreens,
      'burger' => l.recipeIconBurger,
      'saucepan' => l.recipeIconSaucepan,
      // One this app doesn't know is drawn as the pot.
      _ => l.recipeIconPot,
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
/// them all to pick from ([RecipeIconPicker]); picking one closes it.
/// Faint while it is the automatic one ([selected] null, showing [fallback]).
/// Drawn in [color] (a key of [RecipeIconColors.all]; null for ink); with
/// [onColorChanged] the menu also offers the inks ([RecipeInkPicker]), and
/// picking one leaves it open.
class RecipeIconMenu extends StatefulWidget {
  const RecipeIconMenu({
    super.key,
    required this.selected,
    required this.fallback,
    required this.onChanged,
    this.color,
    this.onColorChanged,
    this.size = 72,
  });

  final String? selected;
  final String fallback;
  final ValueChanged<String?> onChanged;
  final String? color;
  final ValueChanged<String?>? onColorChanged;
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
    // A drawing this app doesn't know shows as the automatic one.
    final known = RecipeIcons.all.contains(widget.selected) ? widget.selected : null;
    final shown = known ?? widget.fallback;
    final ink = avatarInk(context, widget.color ?? RecipeIconColors.ink);
    final name = known == null ? l.recipeIconAutomatic(recipeIconLabel(l, shown)) : recipeIconLabel(l, shown);

    return MenuAnchor(
      controller: _menu,
      childFocusNode: _anchorFocus,
      alignmentOffset: const Offset(0, 6),
      menuChildren: [
        Padding(
          // 8 at the sides: with the menu's own margin, six still fit a row
          // on the narrowest phone (320 wide).
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
          child: SizedBox(
            // Six to a row: drawings and inks are 48 each.
            width: 6 * 48,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                RecipeIconPicker(
                  selected: widget.selected,
                  fallback: widget.fallback,
                  color: widget.color,
                  // Into the menu, so the keyboard can pick and Escape closes it.
                  autofocus: true,
                  onChanged: (key) {
                    widget.onChanged(key);
                    _menu.close();
                  },
                ),
                if (widget.onColorChanged case final onColorChanged?) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    container: true,
                    explicitChildNodes: true,
                    label: l.avatarInk,
                    child: RecipeInkPicker(selected: widget.color, onChanged: onColorChanged),
                  ),
                ],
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
                      color: widget.selected == null ? ink.withValues(alpha: 0.6) : ink,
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

/// Pick the recipe's drawing from [RecipeIcons.all]. The chosen one is circled in
/// ink; tapping it again goes back to automatic ([selected] null), where the
/// kind's default ([fallback]) is circled faintly. With [autofocus], the
/// circled one takes the focus when it appears. The drawings are in [color]
/// (a key of [RecipeIconColors.all]; null for ink).
class RecipeIconPicker extends StatelessWidget {
  const RecipeIconPicker({
    super.key,
    required this.selected,
    required this.fallback,
    required this.onChanged,
    this.color,
    this.autofocus = false,
  });

  final String? selected;
  final String fallback;
  final ValueChanged<String?> onChanged;
  final String? color;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // A drawing this app doesn't know (saved by a newer one) shows as the
    // automatic one; it stays saved until another is picked.
    final known = RecipeIcons.all.contains(selected) ? selected : null;
    return Wrap(
      runSpacing: 12,
      children: [
        for (final (i, key) in RecipeIcons.all.indexed)
          _IconChoice(
            label: known == null && key == fallback
                ? l.recipeIconAutomatic(recipeIconLabel(l, key))
                : recipeIconLabel(l, key),
            iconKey: key,
            ink: avatarInk(context, color ?? RecipeIconColors.ink),
            seed: i,
            selected: key == known,
            automatic: known == null && key == fallback,
            autofocus: autofocus && key == (known ?? fallback),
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
    required this.ink,
    required this.seed,
    required this.selected,
    required this.automatic,
    required this.onTap,
    this.autofocus = false,
  });

  final String label;
  final String iconKey;
  final Color ink;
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
            ? HandRing(color: n.pencil.withValues(alpha: 0.75), seed: widget.seed, inset: 1)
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
            child: _OptionCircle(
              focused: _focused,
              child: CustomPaint(
                painter: ring,
                child: Center(
                  child: RecipeIcon(
                    widget.iconKey,
                    size: 28,
                    color: widget.selected || widget.automatic ? widget.ink : widget.ink.withValues(alpha: 0.72),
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

/// The name of an ink (a key of [RecipeIconColors.all]), in the app's language.
String inkLabel(AppLocalizations l, String key) => switch (key) {
      'tomato' => l.inkTomato,
      'basil' => l.inkBasil,
      'saffron' => l.inkSaffron,
      'plum' => l.inkPlum,
      'olive' => l.inkOlive,
      'berry' => l.inkBerry,
      'paprika' => l.inkPaprika,
      'cocoa' => l.inkCocoa,
      'sea' => l.inkSea,
      'blueberry' => l.inkBlueberry,
      'lavender' => l.inkLavender,
      _ => l.inkInk,
    };

/// Pick the ink of the recipe's drawing: a dot of each ink, six to a row, the chosen one
/// circled by hand. Ink is the default: it shows chosen when [selected] is
/// null, and picking it gives null.
class RecipeInkPicker extends StatelessWidget {
  const RecipeInkPicker({super.key, required this.selected, required this.onChanged});

  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // An ink this app doesn't know is drawn in ink: that one is circled.
    final current = RecipeIconColors.all.contains(selected) ? selected : RecipeIconColors.ink;
    return Wrap(
      spacing: 0,
      runSpacing: 4,
      children: [
        for (final (i, key) in RecipeIconColors.all.indexed)
          _InkChoice(
            label: inkLabel(l, key),
            ink: avatarInk(context, key),
            seed: i + 7,
            selected: key == current,
            onTap: () => onChanged(key == RecipeIconColors.ink ? null : key),
          ),
      ],
    );
  }
}

class _InkChoice extends StatefulWidget {
  const _InkChoice({
    required this.label,
    required this.ink,
    required this.seed,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color ink;
  final int seed;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_InkChoice> createState() => _InkChoiceState();
}

class _InkChoiceState extends State<_InkChoice> {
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
            child: _OptionCircle(
              focused: _focused,
              child: CustomPaint(
                painter: widget.selected ? HandRing(color: widget.ink, seed: widget.seed, inset: 1) : null,
                child: Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CustomPaint(
                      painter: HandRing(color: widget.ink, seed: widget.label.length, fill: widget.ink),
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

/// One 48 px option of the drawing menu, with a ring while it has the
/// keyboard focus. The options touch (six to a row on the narrowest phone),
/// so the ring is drawn a little inside the edge, clear of the next one.
class _OptionCircle extends StatelessWidget {
  const _OptionCircle({required this.focused, required this.child});

  final bool focused;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: 48,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (focused)
              Padding(
                padding: const EdgeInsets.all(2),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: CircleBorder(side: BorderSide(color: context.notebook.ink, width: 2)),
                  ),
                ),
              ),
            child,
          ],
        ),
      );
}
