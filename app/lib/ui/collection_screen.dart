import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'widgets/dialogs.dart';
import 'recipe_list.dart';

class CollectionScreen extends StatefulWidget {
  const CollectionScreen({super.key, required this.collectionId, required this.name});

  final String collectionId;
  final String name;

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  late String _name = widget.name;
  late Future<List<RecipeCard>> _recipes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => setState(() {
        _recipes = Repository.instance.collectionRecipes(widget.collectionId);
      });

  Future<void> _rename() async {
    final name = await askForText(context, AppLocalizations.of(context).rename, initial: _name);
    if (name == null || name.isEmpty) return;
    await Repository.instance.renameCollection(widget.collectionId, name);
    setState(() => _name = name);
  }

  Future<void> _delete() async {
    if (!await confirm(context, AppLocalizations.of(context).deleteCollectionConfirm)) return;
    await Repository.instance.deleteCollection(widget.collectionId);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_name),
        actions: [
          IconButton(onPressed: _rename, icon: const Icon(Icons.edit_outlined), tooltip: l.rename),
          IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline), tooltip: l.delete),
        ],
      ),
      body: FutureBuilder(
        future: _recipes,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text(l.genericError));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          return RecipeGrid(recipes: snap.data!, emptyText: l.emptyCollection, onReturn: _load);
        },
      ),
    );
  }
}
