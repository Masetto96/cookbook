import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The raw swatches. Widgets never use these directly: they read the
/// [Notebook] of the current theme, which picks the day or night version.
abstract final class Palette {
  // The five colours of the app icon (knife, pencil, spoon).
  static const crimsonViolet = Color(0xFF550527); // the pencil's lead
  static const forestMoss = Color(0xFF688E26); // the knife
  static const orange = Color(0xFFFAA613); // the pencil
  static const moltenOrange = Color(0xFFF44708); // the spoon
  static const oxblood = Color(0xFFA10702); // the eraser, the spoon's bowl

  /// The paper, cream like the app icon's.
  static const cream = Color(0xFFF7EFDF);

  /// The table the notebook lies on.
  static const table = Color(0xFFECE1C8);

  /// The ruled lines, beige like the app icon's: [beige] is the icon's,
  /// [ruleBeige] a shade deeper so a 1 px line still shows on the paper.
  static const beige = Color(0xFFE4D6B8);
  static const ruleBeige = Color(0xFFD9C8A2);

  // Night notebook: plum-black paper, cream ink.
  static const nightPaper = Color(0xFF2E1F26);
  static const nightTable = Color(0xFF1E1418);
  static const nightInk = Color(0xFFF0E6D2);
}

/// Everything the notebook is drawn with, for one theme (day or night).
///
/// Text colours and their WCAG contrast on [paper]:
/// day: ink 12.8, pencil 5.8, error 7.2; night: ink 12.7, pencil 7.4, error 7.6.
/// [margin], [rule] and the tab colours are decoration, never small text.
/// The writing on the tabs is large (20 px bold), so 3:1 is enough; the
/// lowest is on the day moss and molten tabs (3.8 and 4.0).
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

  /// The index tabs, in order: search, my recipes, friends' recipes, favorites, new, about.
  final List<Color> tabs;

  /// The writing on each of [tabs].
  final List<Color> onTabs;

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
    Palette.orange, Palette.forestMoss, Palette.moltenOrange, Palette.orange, //
    Palette.crimsonViolet, Palette.oxblood,
  ];
  static const _dayOnTabs = [
    Palette.crimsonViolet, Palette.crimsonViolet, Palette.crimsonViolet, Palette.crimsonViolet, //
    Palette.cream, Palette.cream,
  ];
  static const _nightTabs = [
    Color(0xFFC98A1E), Color(0xFF6C8A3A), Color(0xFFD0582A), Color(0xFFC98A1E), //
    Color(0xFF6E2E45), Color(0xFF9A3328),
  ];
  static const _nightOnTabs = [
    Palette.nightTable, Palette.nightTable, Palette.nightTable, Palette.nightTable, //
    Palette.nightInk, Palette.nightInk,
  ];

  static Notebook day({String? titleFamily, String? bodyFamily}) => Notebook(
        brightness: Brightness.light,
        table: Palette.table,
        paper: Palette.cream,
        sheets: const [Color(0xFFE7DCC1), Color(0xFFEEE4CD), Color(0xFFF3EAD7)],
        ink: Palette.crimsonViolet,
        pencil: const Color(0xFF864B5E),
        error: Palette.oxblood,
        rule: Palette.ruleBeige,
        margin: const Color(0xFFF58A5E), // molten orange, faded
        shadow: Palette.crimsonViolet,
        highlight: const Color(0xFFF8CA79), // orange, faded
        tabs: _dayTabs,
        onTabs: _dayOnTabs,
        toggleTab: const Color(0xFFE5D8BE),
        cover: Palette.crimsonViolet,
        spine: const Color(0xFF3C0219),
        onCover: Palette.cream,
        band: Palette.moltenOrange,
        titleFamily: titleFamily,
        bodyFamily: bodyFamily,
      );

  static Notebook night({String? titleFamily, String? bodyFamily}) => Notebook(
        brightness: Brightness.dark,
        table: Palette.nightTable,
        paper: Palette.nightPaper,
        sheets: const [Color(0xFF22171B), Color(0xFF261A20), Color(0xFF2A1C23)],
        ink: Palette.nightInk,
        pencil: const Color(0xFFBFAFA5),
        error: const Color(0xFFFF9A7A),
        rule: Palette.beige.withValues(alpha: 0.22),
        margin: Palette.moltenOrange.withValues(alpha: 0.55),
        shadow: const Color(0xFF000000),
        highlight: const Color(0xFF6E4410),
        tabs: _nightTabs,
        onTabs: _nightOnTabs,
        toggleTab: const Color(0xFF43303A),
        cover: const Color(0xFF4A1A2E),
        spine: const Color(0xFF33101F),
        onCover: Palette.nightInk,
        band: const Color(0xFFC0532A),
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
        // Oxblood, not the band's molten orange: light writing must still read on it.
        highlight: n.isNight ? const Color(0xFF8E2A22) : Palette.oxblood,
        tabs: n.tabs,
        onTabs: n.onTabs,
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

  // Keyboard focus must be easy to see: an ink outline (or, for ink-filled
  // buttons, an underlined label), on top of a light overlay.
  WidgetStateProperty<BorderSide?> focusSide({BorderSide? normal}) => WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.focused)) return BorderSide(color: n.ink, width: 2);
        if (normal != null && states.contains(WidgetState.disabled)) return normal.copyWith(color: n.rule);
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
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? n.rule : n.ink),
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
