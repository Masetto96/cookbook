/// Languages by their own names, the way their speakers look for them.
const languageNames = <String, String>{
  'it': 'Italiano',
  'en': 'English',
  'es': 'Español',
  'de': 'Deutsch',
  'fr': 'Français',
  'el': 'Ελληνικά',
};

/// The name of language [code] in that language, or the code itself.
String languageName(String code) => languageNames[code] ?? code;
