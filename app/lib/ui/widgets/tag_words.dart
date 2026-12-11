import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'paper.dart';

/// Words to tick, any number of them: the chosen ones highlighted, like the
/// utensils. Used for a recipe's tags, my tastes, and the search's tag.
class WordToggles extends StatelessWidget {
  const WordToggles({super.key, required this.options, required this.selected, required this.onToggle});

  /// Each value with its name, in the order to show them.
  final List<(String, String)> options;
  final Set<String> selected;

  /// Called with the value that was tapped (to add it or take it away).
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final n = context.notebook;
    return Transform.translate(
      // The first word lines up with the writing.
      offset: const Offset(-8, 0),
      child: Wrap(
        spacing: 2,
        runSpacing: 12,
        children: [
          for (final (value, label) in options)
            Semantics(
              toggled: selected.contains(value),
              child: TextButton(
                onPressed: () => onToggle(value),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: selected.contains(value) ? n.ink : n.pencil,
                ),
                child: Highlighted(
                  on: selected.contains(value),
                  child: Text(
                    label,
                    style: (selected.contains(value) ? n.bodyStrong : n.body.copyWith(color: n.pencil))
                        .copyWith(height: 1.3),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A few tags written small, in pencil, on one line: "Vegetarian · Baking".
class TagWords extends StatelessWidget {
  const TagWords(this.names, {super.key});

  final List<String> names;

  @override
  Widget build(BuildContext context) => Lines(names.join(' · '), style: context.notebook.small);
}
