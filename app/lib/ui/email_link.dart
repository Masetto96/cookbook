import 'package:material_ui/material_ui.dart';

import 'login_screen.dart';

/// The email of a link that failed while nobody was signed in (or `''` if the
/// link had none). The login page reads it to say the link has expired, then
/// clears it.
final expiredLink = ValueNotifier<String?>(null);

/// The button in a sign-in email opens the app at `/?token_hash=…&email=…`.
class EmailLink {
  const EmailLink({required this.tokenHash, this.email});

  final String tokenHash;
  final String? email;

  /// The link in [uri], or null if it has no token.
  static EmailLink? fromUri(Uri uri) {
    final token = uri.queryParameters['token_hash'];
    if (token == null || token.isEmpty) return null;
    // A raw "+" in the address arrives as a space; addresses have no spaces.
    final email = uri.queryParameters['email']?.replaceAll(' ', '+');
    return EmailLink(tokenHash: token, email: email);
  }
}

/// Signs in with [link]. If that fails while signed out (used, expired or no
/// network), [expiredLink] is set so the login page can offer a new one. If
/// someone was already signed in beforehand, a failure changes nothing. A
/// stalled network counts as failed after [timeout], so the app still starts.
///
/// A link for another address than the signed-in member's ([currentEmail]) is
/// left alone: opening someone else's email on a shared device must not
/// quietly switch accounts.
Future<void> openEmailLink(
  EmailLink link,
  EmailSignIn auth, {
  required bool Function() signedIn,
  String? Function()? currentEmail,
  Duration timeout = const Duration(seconds: 10),
}) async {
  final wasSignedIn = signedIn();
  if (wasSignedIn && link.email != null && link.email!.isNotEmpty) {
    final mine = currentEmail?.call();
    if (mine != null && mine.trim().toLowerCase() != link.email!.trim().toLowerCase()) return;
  }
  try {
    await auth.verifyLink(link.tokenHash).timeout(timeout);
  } catch (_) {
    if (!wasSignedIn) expiredLink.value = link.email ?? '';
  }
}

/// [uri] as a string without its query, keeping the hash (where the app's
/// route lives, and which may itself contain a `?`).
String addressWithoutQuery(Uri uri) {
  final text = uri.toString();
  final hash = text.indexOf('#');
  final head = hash < 0 ? text : text.substring(0, hash);
  final tail = hash < 0 ? '' : text.substring(hash);
  final query = head.indexOf('?');
  return (query < 0 ? head : head.substring(0, query)) + tail;
}
