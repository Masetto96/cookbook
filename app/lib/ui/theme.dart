import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The raw swatches. Widgets never use these directly: they read the
/// [Notebook] of the current theme, which picks the day or night version.
abstract final class Palette {
  // The five colours of the app, the emails and the app icon (knife, pencil, spoon).
  static const cream = Color(0xFFF6ECD6); // the paper (eggshell F4F1DE until 2026-12)
  static const burntPeach = Color(0xFFE07A5F); // the spoon, the eraser
  static const twilightIndigo = Color(0xFF3D405B); // the ink, the pencil's lead
  static const mutedTeal = Color(0xFF81B29A); // the knife
  static const apricotCream = Color(0xFFF2CC8F); // the pencil

  /// Burnt peach, deeper: dark enough for small text on the paper, and for
  /// light writing on it.
  static const deepPeach = Color(0xFFA8452C);

  /// The table the notebook lies on.
  static const table = Color(0xFFEADCBE);

  /// The ruled lines: muted teal, faded, like the app icon's.
  static const paleTeal = Color(0xFFB5CEB9);

  // Night notebook: indigo-black paper, eggshell ink, a little dimmed: bright
  // enough to read (8.9:1), without the glare of a brighter white.
  static const nightPaper = Color(0xFF2A2C40);
  static const nightTable = Color(0xFF1B1C29);
  static const nightInk = Color(0xFFD3D1C4);
}

/// Everything the notebook is drawn with, for one theme (day or night).
///
/// Text colours and their WCAG contrast on [paper]:
/// day: ink 8.6, pencil 5.2, error 5.0; night: ink 8.9, pencil 6.8, error 7.0.
/// [margin] and [rule] are decoration, never text.
/// The writing on the wide tabs is large (20 px bold), so 3:1 is enough; the
/// lowest is on the day peach and teal tabs (3.4 and 4.2). The phone's tabs
/// ([phoneTabs]) have small writing and need 4.5:1: their peach and teal are
/// lighter by day (4.6 and 4.7) and the peach by night (4.8).
@immutable
class Notebook extends ThemeExtension<Notebook> {
  const Notebook({
    required this.brightness,
    required this.table,
    required this.paper,
    required this.sheets,
    required this.ink,
    required this.pencil,
    required this.error,
    required this.rule,
    required this.margin,
    required this.shadow,
    required this.highlight,
    required this.tabs,
    required this.onTabs,
    required this.phoneTabs,
    required this.toggleTab,
    required this.cover,
    required this.spine,
    required this.onCover,
    required this.band,
    required this.titleFamily,
    required this.bodyFamily,
  });

  final Brightness brightness;

  /// Behind the notebook.
  final Color table;

  /// The page.
  final Color paper;

  /// The pages underneath, seen at the edges (lowest first).
  final List<Color> sheets;

  /// Titles, text, icons, focus outlines.
  final Color ink;

  /// Secondary text: authors, hints, counts.
  final Color pencil;
  final Color error;

  /// The ruled lines.
  final Color rule;

  /// The margin line.
  final Color margin;

  /// The spine's shadow and the shadow of the page on the tabs.
  final Color shadow;

  /// A highlighter stroke: chosen utensils, selected text.
  final Color highlight;

  /// The index tabs, in order: search, my recipes, friends, recipes, new, about.
  final List<Color> tabs;

  /// The writing on each of [tabs].
  final List<Color> onTabs;

  /// The same tabs on a phone, where their writing is small: lighter where
  /// [tabs] are too dark for it.
  final List<Color> phoneTabs;

  /// The little tab with the day/night switch.
  final Color toggleTab;

  /// The notebook's cloth cover, its spine, the writing on it (never small
  /// text), and the elastic band that keeps it shut.
  final Color cover;
  final Color spine;
  final Color onCover;
  final Color band;

  /// Font families (null in tests, without google_fonts).
  final String? titleFamily;
  final String? bodyFamily;

  bool get isNight => brightness == Brightness.dark;

  static const _dayTabs = [
    Palette.apricotCream, Palette.mutedTeal, Palette.burntPeach, Palette.apricotCream, //
    Palette.twilightIndigo, Palette.deepPeach,
  ];
  static const _dayOnTabs = [
    Palette.twilightIndigo, Palette.twilightIndigo, Palette.twilightIndigo, Palette.twilightIndigo, //
    Palette.cream, Palette.cream,
  ];
  static const _nightTabs = [
    Color(0xFFC9A56C), Color(0xFF6E9A84), Color(0xFFC56A52), Color(0xFFC9A56C), //
    Color(0xFF50547A), Color(0xFFA04F3A),
  ];
  static const _dayPhoneTabs = [
    Palette.apricotCream, Color(0xFF92BBA4), Color(0xFFE69E85), Palette.apricotCream, //
    Palette.twilightIndigo, Palette.deepPeach,
  ];
  static const _nightPhoneTabs = [
    Color(0xFFC9A56C), Color(0xFF6E9A84), Color(0xFFC8715B), Color(0xFFC9A56C), //
    Color(0xFF50547A), Color(0xFFA04F3A),
  ];
  static const _nightOnTabs = [
    Palette.nightTable, Palette.nightTable, Palette.nightTable, Palette.nightTable, //
    Palette.nightInk, Palette.nightInk,
  ];

  static Notebook day({String? titleFamily, String? bodyFamily}) => Notebook(
        brightness: Brightness.light,
        table: Palette.table,
        paper: Palette.cream,
        sheets: const [Color(0xFFE8DBBE), Color(0xFFEEE2C8), Color(0xFFF2E7CF)],
        ink: Palette.twilightIndigo,
        pencil: const Color(0xFF5F6178),
        error: Palette.deepPeach,
        rule: Palette.paleTeal,
        margin: Palette.burntPeach,
        shadow: Palette.twilightIndigo,
        highlight: Palette.apricotCream,
        tabs: _dayTabs,
        onTabs: _dayOnTabs,
        phoneTabs: _dayPhoneTabs,
        toggleTab: const Color(0xFFE4D7BA),
        cover: Palette.twilightIndigo,
        spine: const Color(0xFF2B2D42),
        onCover: Palette.cream,
        band: Palette.burntPeach,
        titleFamily: titleFamily,
        bodyFamily: bodyFamily,
      );

  static Notebook night({String? titleFamily, String? bodyFamily}) => Notebook(
        brightness: Brightness.dark,
        table: Palette.nightTable,
        paper: Palette.nightPaper,
        sheets: const [Color(0xFF1F2030), Color(0xFF232536), Color(0xFF27293B)],
        ink: Palette.nightInk,
        pencil: const Color(0xFFB4B6C6),
        error: const Color(0xFFF2A893),
        rule: Palette.paleTeal.withValues(alpha: 0.22),
        margin: Palette.burntPeach.withValues(alpha: 0.55),
        shadow: const Color(0xFF000000),
        highlight: const Color(0xFF5E4B2A),
        tabs: _nightTabs,
        onTabs: _nightOnTabs,
        phoneTabs: _nightPhoneTabs,
        toggleTab: const Color(0xFF3A3D57),
        cover: Palette.twilightIndigo,
        spine: const Color(0xFF2B2D42),
        onCover: Palette.nightInk,
        band: const Color(0xFFC56A52),
        titleFamily: titleFamily,
        bodyFamily: bodyFamily,
      );

  /// For writing straight on the cover's cloth (the login, the back cover):
  /// [n]'s cover is the paper, written on in its [onCover] colour, and the
  /// lines and quiet text are that colour, fainter. On the day and the night
  /// cover alike: both are dark cloth.
  static Notebook onCloth(Notebook n) => Notebook(
        brightness: Brightness.dark,
        table: n.table,
        paper: n.cover,
        sheets: n.sheets,
        ink: n.onCover,
        pencil: n.onCover.withValues(alpha: 0.8),
        error: const Color(0xFFF7B4A2),
        rule: n.onCover.withValues(alpha: 0.4),
        margin: n.margin,
        shadow: n.shadow,
        // Deep peach, not the band's burnt peach: light writing must still read on it.
        highlight: n.isNight ? const Color(0xFF8E3B27) : Palette.deepPeach,
        tabs: n.tabs,
        onTabs: n.onTabs,
        phoneTabs: n.phoneTabs,
        toggleTab: n.toggleTab,
        cover: n.cover,
        spine: n.spine,
        onCover: n.onCover,
        band: n.band,
        titleFamily: n.titleFamily,
        bodyFamily: n.bodyFamily,
      );

  /// The notebook of the current theme (the day one if the theme has none,
  /// e.g. in a bare test app).
  static Notebook of(BuildContext context) => Theme.of(context).extension<Notebook>() ?? day();

  // ------------------------------------------------------------------ type

  /// Distance between two ruled lines; every line of text is this tall.
  static const double pitch = 28;

  /// Handwriting at [size], each line [lines] rules tall.
  TextStyle title(double size, {int lines = 2}) => _title(size, lines);

  TextStyle _title(double size, int lines, {Color? color}) => TextStyle(
        fontFamily: titleFamily,
        fontFamilyFallback: bodyFamily == null ? null : [bodyFamily!],
        fontSize: size,
        height: lines * pitch / size,
        fontWeight: FontWeight.w700,
        color: color ?? ink,
        letterSpacing: 0,
      );

  TextStyle _body(double size, {FontWeight weight = FontWeight.w400, Color? color, FontStyle? style}) => TextStyle(
        fontFamily: bodyFamily,
        fontSize: size,
        height: pitch / size,
        fontWeight: weight,
        fontStyle: style,
        color: color ?? ink,
        letterSpacing: 0,
        leadingDistribution: TextLeadingDistribution.even,
      );

  /// A page's title ("Recipes", "Search"): two lines of the page.
  TextStyle get pageTitle => _title(38, 2);

  /// A recipe's title on its own page.
  TextStyle recipeTitle({required bool compact}) => _title(compact ? 34 : 40, 2);

  /// A recipe's title in a list, on one line.
  TextStyle get listTitle => _title(22, 1);

  /// The writing on a wide index tab.
  TextStyle get tabLabel => _title(20, 1).copyWith(height: 1.1);

  /// Body text, on the lines.
  TextStyle get body => _body(16);
  TextStyle get bodyStrong => _body(16, weight: FontWeight.w700);
  TextStyle get bodyItalic => _body(16, style: FontStyle.italic);

  /// A recipe's ingredients and method: a little bigger, to read while cooking.
  TextStyle get recipeText => _body(18);
  TextStyle get recipeTextStrong => _body(18, weight: FontWeight.w700);

  /// Secondary text, on the lines.
  TextStyle get small => _body(14, color: pencil);

  /// "Ingredients", "Method": a heading written in the page's ink.
  TextStyle get heading => _body(17, weight: FontWeight.w800);

  @override
  Notebook copyWith() => this;

  @override
  Notebook lerp(Notebook? other, double t) => (other == null || t < 0.5) ? this : other;
}

/// Shorthand: `context.notebook.ink`.
extension NotebookOf on BuildContext {
  Notebook get notebook => Notebook.of(this);
}

/// Whether to load the fonts from Google Fonts. Tests switch it off.
bool useGoogleFonts = true;

const _radius = BorderRadius.all(Radius.circular(4));
const _shape = RoundedRectangleBorder(borderRadius: _radius);

/// The app's theme: day ([Brightness.light]) or night notebook; with
/// [onCloth], for writing on that notebook's cover ([Notebook.onCloth]).
ThemeData buildNotebookTheme(Brightness brightness, {bool onCloth = false}) =>
    _themes.putIfAbsent((brightness, onCloth, useGoogleFonts), () => _buildTheme(brightness, onCloth));

final _themes = <(Brightness, bool, bool), ThemeData>{};

ThemeData _buildTheme(Brightness brightness, bool onCloth) {
  // Handwriting: Caveat's bold cut (google_fonts names each cut a family of its own).
  final title = useGoogleFonts ? GoogleFonts.caveat(fontWeight: FontWeight.w700).fontFamily : null;
  final body = useGoogleFonts ? GoogleFonts.nunito().fontFamily : null;
  // Load the weights the app uses.
  if (useGoogleFonts) {
    for (final w in [FontWeight.w400, FontWeight.w700, FontWeight.w800]) {
      GoogleFonts.nunito(fontWeight: w);
    }
    GoogleFonts.nunito(fontStyle: FontStyle.italic);
  }
  final notebook = brightness == Brightness.dark
      ? Notebook.night(titleFamily: title, bodyFamily: body)
      : Notebook.day(titleFamily: title, bodyFamily: body);
  final n = onCloth ? Notebook.onCloth(notebook) : notebook;
  brightness = n.brightness;
  final night = n.isNight;
  final onInk = n.paper;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: n.ink,
    onPrimary: onInk,
    primaryContainer: n.paper,
    onPrimaryContainer: n.ink,
    secondary: n.ink,
    onSecondary: onInk,
    secondaryContainer: n.highlight,
    onSecondaryContainer: n.ink,
    tertiary: n.ink,
    onTertiary: onInk,
    error: n.error,
    onError: n.paper,
    errorContainer: n.paper,
    onErrorContainer: n.error,
    surface: n.paper,
    onSurface: n.ink,
    onSurfaceVariant: n.pencil,
    surfaceDim: n.paper,
    surfaceBright: n.paper,
    surfaceContainerLowest: n.paper,
    surfaceContainerLow: n.paper,
    surfaceContainer: n.paper,
    surfaceContainerHigh: n.paper,
    surfaceContainerHighest: n.paper,
    outline: n.pencil,
    outlineVariant: n.rule,
    shadow: Colors.transparent,
    scrim: n.shadow.withValues(alpha: 0.4),
    inverseSurface: n.ink,
    onInverseSurface: n.paper,
    inversePrimary: n.highlight,
    surfaceTint: Colors.transparent,
  );

  TextStyle s(double size, {FontWeight weight = FontWeight.w400, Color? color}) => TextStyle(
        fontFamily: body,
        fontSize: size,
        height: Notebook.pitch / size,
        fontWeight: weight,
        color: color ?? n.ink,
        letterSpacing: 0,
        leadingDistribution: TextLeadingDistribution.even,
      );

  final text = TextTheme(
    displayLarge: n.pageTitle,
    displayMedium: n.pageTitle,
    displaySmall: n.pageTitle,
    headlineLarge: n.pageTitle,
    headlineMedium: n.pageTitle,
    headlineSmall: s(22, weight: FontWeight.w700),
    titleLarge: s(20, weight: FontWeight.w800),
    titleMedium: n.heading,
    titleSmall: s(16, weight: FontWeight.w800),
    bodyLarge: s(16),
    bodyMedium: s(16),
    bodySmall: s(14, color: n.pencil),
    labelLarge: s(16, weight: FontWeight.w700).copyWith(height: 1.25),
    labelMedium: s(14, weight: FontWeight.w700).copyWith(height: 1.25),
    labelSmall: s(13, weight: FontWeight.w700).copyWith(height: 1.25),
  );

  final buttonText = text.labelLarge!;
  final underlinedButtonText = buttonText.copyWith(decoration: TextDecoration.underline, decorationThickness: 2);

  // Switched off: faded, but still there to see (about 2.5:1 on the paper).
  final disabled = n.pencil.withValues(alpha: 0.6);

  // Keyboard focus must be easy to see: an ink outline (or, for ink-filled
  // buttons, an underlined label), on top of a light overlay.
  WidgetStateProperty<BorderSide?> focusSide({BorderSide? normal}) => WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.focused)) return BorderSide(color: n.ink, width: 2);
        if (normal != null && states.contains(WidgetState.disabled)) return normal.copyWith(color: disabled);
        return normal;
      });

  WidgetStateProperty<Color?> overlay(Color base) => WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) return base.withValues(alpha: 0.14);
        if (states.contains(WidgetState.focused)) return base.withValues(alpha: 0.10);
        if (states.contains(WidgetState.hovered)) return base.withValues(alpha: 0.06);
        return null;
      });

  final underline = UnderlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: n.pencil));

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    textTheme: text,
    extensions: [n],
    fontFamily: body,
    scaffoldBackgroundColor: n.table,
    canvasColor: n.paper,
    dividerColor: n.rule,
    splashFactory: NoSplash.splashFactory,
    highlightColor: n.ink.withValues(alpha: 0.06),
    hoverColor: n.ink.withValues(alpha: 0.05),
    focusColor: n.ink.withValues(alpha: 0.10),
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    iconTheme: IconThemeData(color: n.ink, size: 22),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? n.ink.withValues(alpha: 0.10) : n.ink,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? n.pencil : onInk,
        ),
        overlayColor: overlay(onInk),
        textStyle: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.focused) ? underlinedButtonText : buttonText,
        ),
        elevation: const WidgetStatePropertyAll(0),
        shape: const WidgetStatePropertyAll(_shape),
        minimumSize: const WidgetStatePropertyAll(Size(64, 44)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 22)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? n.pencil : n.ink),
        overlayColor: overlay(n.ink),
        side: focusSide(normal: BorderSide(color: n.ink, width: 1.5)),
        textStyle: WidgetStatePropertyAll(buttonText),
        elevation: const WidgetStatePropertyAll(0),
        shape: const WidgetStatePropertyAll(_shape),
        minimumSize: const WidgetStatePropertyAll(Size(64, 44)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? n.pencil : n.ink),
        overlayColor: overlay(n.ink),
        side: focusSide(),
        textStyle: WidgetStatePropertyAll(buttonText),
        shape: const WidgetStatePropertyAll(_shape),
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? disabled : n.ink),
        overlayColor: overlay(n.ink),
        side: focusSide(),
        shape: const WidgetStatePropertyAll(_shape),
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: false,
      isDense: true,
      floatingLabelBehavior: FloatingLabelBehavior.never,
      contentPadding: EdgeInsets.zero,
      labelStyle: text.bodyLarge!.copyWith(color: n.pencil),
      hintStyle: text.bodyLarge!.copyWith(color: n.pencil),
      helperStyle: text.bodySmall,
      helperMaxLines: 3,
      errorStyle: text.bodySmall!.copyWith(color: n.error),
      errorMaxLines: 3,
      prefixIconColor: n.pencil,
      suffixIconColor: n.pencil,
      border: underline,
      enabledBorder: underline,
      disabledBorder: underline.copyWith(borderSide: BorderSide(color: n.rule)),
      focusedBorder: underline.copyWith(borderSide: BorderSide(color: n.ink, width: 2)),
      errorBorder: underline.copyWith(borderSide: BorderSide(color: n.error)),
      focusedErrorBorder: underline.copyWith(borderSide: BorderSide(color: n.error, width: 2)),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: n.ink,
      selectionColor: n.highlight.withValues(alpha: night ? 0.8 : 0.7),
      selectionHandleColor: n.ink,
    ),
    dividerTheme: DividerThemeData(color: n.rule, thickness: 1, space: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: n.paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: _radius, side: BorderSide(color: n.pencil)),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyLarge,
      barrierColor: n.shadow.withValues(alpha: 0.35),
    ),
    // A slip of the same paper, outlined in pencil, lifted a little off the page.
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(n.paper),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shadowColor: WidgetStatePropertyAll(n.shadow),
        elevation: const WidgetStatePropertyAll(3),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: _radius, side: BorderSide(color: n.pencil))),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: n.ink,
      contentTextStyle: text.bodyMedium!.copyWith(color: n.paper, height: 1.4),
      actionTextColor: n.highlight,
      elevation: 0,
      width: 520,
      shape: const RoundedRectangleBorder(borderRadius: _radius),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: n.ink, borderRadius: _radius),
      textStyle: text.bodySmall!.copyWith(color: n.paper, height: 1.3),
      waitDuration: const Duration(milliseconds: 400),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: n.ink,
      linearTrackColor: n.rule,
      circularTrackColor: Colors.transparent,
      refreshBackgroundColor: n.paper,
      strokeWidth: 2,
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? n.ink : n.pencil),
      overlayColor: overlay(n.ink),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: n.paper,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: n.pencil,
      elevation: 0,
      modalElevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(6))),
    ),
  );
}

// ---------------------------------------------------------- day and night

/// Day or night notebook. Follows the device until the person taps the
/// sun/moon switch; that choice is remembered on this device.
class ThemeModeController extends ValueNotifier<ThemeMode> {
  ThemeModeController() : super(ThemeMode.system);

  static const prefsKey = 'notebook_theme';

  /// Reads the remembered choice, if any.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      value = switch (prefs.getString(prefsKey)) {
        'dark' => ThemeMode.dark,
        'light' => ThemeMode.light,
        _ => ThemeMode.system,
      };
    } catch (e) {
      debugPrint('Could not read the theme choice: $e');
    }
  }

  /// Switches to [brightness] and remembers it.
  Future<void> choose(Brightness brightness) async {
    final dark = brightness == Brightness.dark;
    value = dark ? ThemeMode.dark : ThemeMode.light;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, dark ? 'dark' : 'light');
    } catch (e) {
      debugPrint('Could not remember the theme choice: $e');
    }
  }
}

/// The app-wide day/night choice.
final themeMode = ThemeModeController();
