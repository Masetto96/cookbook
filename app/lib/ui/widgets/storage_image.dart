import 'package:material_ui/material_ui.dart';

import '../../data/repository.dart';
import '../theme.dart';

/// Shows a photo from the private bucket (via a signed URL),
/// or a neutral placeholder when there is none.
class StorageImage extends StatefulWidget {
  const StorageImage(this.path, {super.key, this.fit = BoxFit.cover, this.placeholderIcon = Icons.restaurant});

  final String? path;
  final BoxFit fit;
  final IconData placeholderIcon;

  @override
  State<StorageImage> createState() => _StorageImageState();
}

class _StorageImageState extends State<StorageImage> {
  Future<String>? _url;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(StorageImage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _resolve();
  }

  void _resolve() {
    _url = widget.path == null ? null : Repository.instance.photoUrl(widget.path!);
  }

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: Paper.page,
      child: Center(child: Icon(widget.placeholderIcon, color: Paper.pencil)),
    );
    if (_url == null) return placeholder;

    return FutureBuilder<String>(
      future: _url,
      builder: (context, snap) {
        if (!snap.hasData) return placeholder;
        return Image.network(
          snap.data!,
          fit: widget.fit,
          errorBuilder: (_, __, ___) => placeholder,
        );
      },
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.path, required this.name, this.radius = 18});

  final String? path;
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (path == null) {
      // The initial in a pencilled circle.
      return Container(
        width: radius * 2,
        height: radius * 2,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Paper.card,
          shape: BoxShape.circle,
          border: Border.all(color: Paper.edge),
        ),
        child: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: PaperType.literata(
            TextStyle(fontSize: radius * 0.9, height: 1),
            weight: FontWeight.w500,
            color: Paper.ink,
          ),
        ),
      );
    }
    return ClipOval(
      child: SizedBox.square(
        dimension: radius * 2,
        child: StorageImage(path, placeholderIcon: Icons.person),
      ),
    );
  }
}
