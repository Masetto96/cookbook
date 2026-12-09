import 'package:web/web.dart' as web;

import 'email_link.dart';

/// Replaces the current history entry with the same address minus the query
/// (the hash, where the app's route lives, is kept).
void clearAddressQuery() {
  final clean = addressWithoutQuery(Uri.parse(web.window.location.href));
  web.window.history.replaceState(null, '', clean);
}
