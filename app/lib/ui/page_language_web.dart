import 'package:web/web.dart' as web;

/// Sets `<html lang>` to [languageTag] ("it", "en", "es", "fr").
void setPageLanguage(String languageTag) {
  final html = web.document.documentElement;
  if (html != null && html.getAttribute('lang') != languageTag) html.setAttribute('lang', languageTag);
}
