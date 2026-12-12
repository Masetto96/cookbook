import 'package:material_ui/material_ui.dart';

/// How strong a skeleton is drawn: faint, in the colour the words would have.
const double _alpha = 0.25;

/// A faint circle where a drawing will be, while it loads.
class SkeletonDot extends StatelessWidget {
  const SkeletonDot({super.key, required this.size, required this.color});

  final double size;

  /// The colour the words would have; drawn faint.
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: color.withValues(alpha: _alpha), shape: BoxShape.circle),
        ),
      );
}

/// A faint rounded bar where words (a name) will be, while they load.
class SkeletonBar extends StatelessWidget {
  const SkeletonBar({super.key, required this.height, this.width = 64, required this.color});

  final double height;
  final double width;

  /// The colour the words would have; drawn faint.
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: color.withValues(alpha: _alpha),
            borderRadius: BorderRadius.circular(height / 2),
          ),
        ),
      );
}
