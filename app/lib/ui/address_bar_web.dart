import 'package:web/web.dart' as web;

/// Replaces the current history entry with the same address minus the query
/// (the hash, where the app's route lives, is kept).
void clearAddressQuery() {
  final url = Uri.parse(web.window.location.href).replace(query: '');
  final clean = url.toString().replaceFirst(RegExp(r'\?(?=#|$)'), '');
  web.window.history.replaceState(null, '', clean);
}
