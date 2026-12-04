import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// The cookbook's colours: paper, a blue-ruled index card, fountain-pen ink.
///
/// Contrast (WCAG) of the text colours, on [page] / [card]:
/// ink 11.4 / 11.8, graphite 12.9 / 13.4, pencil 5.1 / 5.3, error 7.1 / 7.4.
/// [ruleBlue], [marginRed], [hairline] and [edge] are decoration, never text.
abstract final class Paper {
  static const page = Color(0xFFFBFAF6);
  static const card = Color(0xFFFFFEFB);
  static const ruleBlue = Color(0xFFC9D6E8);
  static const marginRed = Color(0xFFD9A3A3);

  /// Blue-black fountain-pen ink: titles, links, primary buttons, focus.
  static const ink = Color(0xFF24365E);

  /// Body text.
  static const graphite = Color(0xFF2E2E33);

  /// Secondary text, hints, quiet icons.
  static const pencil = Color(0xFF6B6B70);

  /// Thin rules between list entries.
  static const hairline = Color(0xFFE3DFD5);

  /// The edge of the index card, menus and dialogs.
  static const edge = Color(0xFFD3CDC1);

  static const error = Color(0xFF9A2F2F);

  /// Ruled lines of a field that has the keyboard focus.
  static const ruleFocused = Color(0xFF8790A3);
}

/// Text styles that are not part of Material's [TextTheme].
///
/// Kalam (handwriting) is for recipe titles and the app name only;
/// everything else is Literata.
///
/// Always build a different weight with [literata] (not `copyWith`): the
/// google_fonts family name carries the weight, and `copyWith(fontWeight:)`
/// would only fake-bold the regular file.
abstract final class PaperType {
  static TextStyle literata(TextStyle? base, {FontWeight? weight, FontStyle? style, Color? color}) =>
      GoogleFonts.literata(textStyle: base, fontWeight: weight, fontStyle: style, color: color);

  static TextStyle _kalam(double size, double height) => GoogleFonts.kalam(
        fontSize: size,
        height: height,
        color: Paper.ink,
      ).copyWith(
        // Kalam has no ⅓ ⅔ ⅛: let Literata draw them.
        fontFamilyFallback: [GoogleFonts.literata().fontFamily!],
      );

  /// The app's name ("Cookbook" / "Ricettario").
  static TextStyle get appName => _kalam(48, 1.15);

  /// A recipe's title on its own page; smaller on phones.
  static TextStyle recipeTitle({required bool compact}) => _kalam(compact ? 32 : 40, 1.2);

  /// A recipe's title in a list.
  static TextStyle get recipeTitleInList => _kalam(24, 1.25);

  /// Text written on the ruled lines of the card (ingredients, and the
  /// ingredients/method fields in the editor). Line height = rule spacing.
  static TextStyle get ruled => GoogleFonts.literata(
        fontSize: 17,
        height: ruledPitch / 17,
        color: Paper.graphite,
      ).copyWith(leadingDistribution: TextLeadingDistribution.even);

  /// Distance between two blue rules, in logical pixels.
  static const double ruledPitch = 32;

  /// A method step: generous line height for reading at the stove.
  static TextStyle get step => GoogleFonts.literata(
        fontSize: 17,
        height: 1.65,
        color: Paper.graphite,
      );
}

const _radius = BorderRadius.all(Radius.circular(4));
const _shape = RoundedRectangleBorder(borderRadius: _radius);

ThemeData buildPaperTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: Paper.ink,
    onPrimary: Paper.card,
    primaryContainer: Paper.page,
    onPrimaryContainer: Paper.ink,
    secondary: Paper.ink,
    onSecondary: Paper.card,
    secondaryContainer: Paper.page,
    onSecondaryContainer: Paper.ink,
    tertiary: Paper.ink,
    onTertiary: Paper.card,
    error: Paper.error,
    onError: Paper.card,
    errorContainer: Paper.page,
    onErrorContainer: Paper.error,
    surface: Paper.page,
    onSurface: Paper.graphite,
    onSurfaceVariant: Paper.pencil,
    surfaceDim: Paper.page,
    surfaceBright: Paper.card,
    surfaceContainerLowest: Paper.card,
    surfaceContainerLow: Paper.card,
    surfaceContainer: Paper.card,
    surfaceContainerHigh: Paper.card,
    surfaceContainerHighest: Paper.page,
    outline: Paper.pencil,
    outlineVariant: Paper.hairline,
    shadow: Colors.transparent,
    scrim: Color(0x662E2E33),
    inverseSurface: Paper.graphite,
    onInverseSurface: Paper.card,
    inversePrimary: Paper.ruleBlue,
    surfaceTint: Colors.transparent,
  );

  TextStyle s(double size, double height,
          {FontWeight weight = FontWeight.w400, Color color = Paper.graphite}) =>
      TextStyle(fontSize: size, height: height, fontWeight: weight, color: color, letterSpacing: 0);

  final text = GoogleFonts.literataTextTheme(TextTheme(
    displayLarge: s(48, 1.15),
    displayMedium: s(40, 1.15),
    displaySmall: s(32, 1.2),
    headlineLarge: s(32, 1.25),
    headlineMedium: s(28, 1.25),
    headlineSmall: s(24, 1.3),
    titleLarge: s(24, 1.3, weight: FontWeight.w600),
    titleMedium: s(21, 1.3, weight: FontWeight.w600),
    titleSmall: s(17, 1.35, weight: FontWeight.w600),
    bodyLarge: s(17, 1.55),
    bodyMedium: s(16, 1.5),
    bodySmall: s(15, 1.45, color: Paper.pencil),
    labelLarge: s(16, 1.25, weight: FontWeight.w500),
    labelMedium: s(14, 1.25, weight: FontWeight.w500),
    labelSmall: s(13, 1.25, weight: FontWeight.w500),
  ));

  final buttonText = text.labelLarge!;
  final underlinedButtonText = buttonText.copyWith(
    decoration: TextDecoration.underline,
    decorationThickness: 2,
  );

  // Keyboard focus must be easy to see: buttons get an ink outline (or, for
  // ink-filled buttons, an underlined label), on top of a light overlay.
  WidgetStateProperty<BorderSide?> focusSide({BorderSide? normal}) =>
      WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.focused)) return const BorderSide(color: Paper.ink, width: 2);
        if (normal != null && states.contains(WidgetState.disabled)) {
          return normal.copyWith(color: Paper.hairline);
        }
        return normal;
      });

  WidgetStateProperty<Color?> overlay(Color base) => WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) return base.withValues(alpha: 0.14);
        if (states.contains(WidgetState.focused)) return base.withValues(alpha: 0.10);
        if (states.contains(WidgetState.hovered)) return base.withValues(alpha: 0.06);
        return null;
      });

  const underline = UnderlineInputBorder(
    borderRadius: BorderRadius.zero,
    borderSide: BorderSide(color: Paper.pencil),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: Paper.page,
    canvasColor: Paper.page,
    dividerColor: Paper.hairline,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Paper.ink.withValues(alpha: 0.06),
    hoverColor: Paper.ink.withValues(alpha: 0.04),
    focusColor: Paper.ink.withValues(alpha: 0.10),
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    iconTheme: const IconThemeData(color: Paper.graphite, size: 22),
    appBarTheme: AppBarTheme(
      backgroundColor: Paper.page,
      foregroundColor: Paper.graphite,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      centerTitle: false,
      titleSpacing: 16,
      titleTextStyle: PaperType.literata(text.headlineSmall, weight: FontWeight.w500),
      shape: const Border(bottom: BorderSide(color: Paper.hairline)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? Paper.hairline : Paper.ink,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? Paper.pencil : Paper.card,
        ),
        overlayColor: overlay(Paper.card),
        textStyle: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.focused) ? underlinedButtonText : buttonText,
        ),
        elevation: const WidgetStatePropertyAll(0),
        shape: const WidgetStatePropertyAll(_shape),
        minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 22)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? Paper.pencil : Paper.ink,
        ),
        overlayColor: overlay(Paper.ink),
        side: focusSide(normal: const BorderSide(color: Paper.ink)),
        textStyle: WidgetStatePropertyAll(buttonText),
        elevation: const WidgetStatePropertyAll(0),
        shape: const WidgetStatePropertyAll(_shape),
        minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? Paper.pencil : Paper.ink,
        ),
        overlayColor: overlay(Paper.ink),
        side: focusSide(),
        textStyle: WidgetStatePropertyAll(buttonText),
        shape: const WidgetStatePropertyAll(_shape),
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? Paper.hairline : Paper.graphite,
        ),
        overlayColor: overlay(Paper.ink),
        side: focusSide(),
        shape: const WidgetStatePropertyAll(_shape),
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: Paper.ink,
      foregroundColor: Paper.card,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      disabledElevation: 0,
      shape: _shape,
      focusColor: Paper.card.withValues(alpha: 0.18),
      hoverColor: Paper.card.withValues(alpha: 0.08),
      splashColor: Colors.transparent,
      extendedTextStyle: PaperType.literata(buttonText, weight: FontWeight.w600),
      extendedPadding: const EdgeInsets.symmetric(horizontal: 20),
      extendedIconLabelSpacing: 8,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: false,
      isDense: false,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      contentPadding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
      labelStyle: text.bodyLarge!.copyWith(color: Paper.pencil),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith((s) => text.bodyLarge!.copyWith(
            color: s.contains(WidgetState.error)
                ? Paper.error
                : s.contains(WidgetState.focused)
                    ? Paper.ink
                    : Paper.pencil,
          )),
      hintStyle: text.bodyLarge!.copyWith(color: Paper.pencil),
      helperStyle: text.bodySmall,
      helperMaxLines: 3,
      errorStyle: text.bodySmall!.copyWith(color: Paper.error),
      errorMaxLines: 3,
      prefixIconColor: Paper.pencil,
      suffixIconColor: Paper.pencil,
      border: underline,
      enabledBorder: underline,
      disabledBorder: underline.copyWith(borderSide: const BorderSide(color: Paper.hairline)),
      focusedBorder: underline.copyWith(borderSide: const BorderSide(color: Paper.ink, width: 2)),
      errorBorder: underline.copyWith(borderSide: const BorderSide(color: Paper.error)),
      focusedErrorBorder: underline.copyWith(borderSide: const BorderSide(color: Paper.error, width: 2)),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: Paper.ink,
      selectionColor: Paper.ruleBlue,
      selectionHandleColor: Paper.ink,
    ),
    dividerTheme: const DividerThemeData(color: Paper.hairline, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(
      iconColor: Paper.pencil,
      textColor: Paper.graphite,
      titleTextStyle: text.bodyLarge,
      subtitleTextStyle: text.bodySmall,
      minTileHeight: 56,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Paper.page,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      height: 64,
      indicatorColor: Colors.transparent,
      overlayColor: overlay(Paper.ink),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected)
          ? PaperType.literata(text.labelMedium, weight: FontWeight.w700, color: Paper.ink)
          : text.labelMedium!.copyWith(color: Paper.pencil)),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            size: 22,
            color: s.contains(WidgetState.selected) ? Paper.ink : Paper.pencil,
          )),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Paper.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: _radius, side: BorderSide(color: Paper.edge)),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyLarge,
      barrierColor: const Color(0x662E2E33),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Paper.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: _radius, side: BorderSide(color: Paper.edge)),
      textStyle: text.bodyLarge,
      labelTextStyle: WidgetStatePropertyAll(text.bodyLarge),
      iconColor: Paper.graphite,
    ),
    menuTheme: const MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Paper.card),
        elevation: WidgetStatePropertyAll(0),
        side: WidgetStatePropertyAll(BorderSide(color: Paper.edge)),
        shape: WidgetStatePropertyAll(_shape),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Paper.graphite,
      contentTextStyle: text.bodyMedium!.copyWith(color: Paper.card),
      actionTextColor: Paper.ruleBlue,
      elevation: 0,
      shape: const RoundedRectangleBorder(),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: const BoxDecoration(color: Paper.graphite, borderRadius: _radius),
      textStyle: text.bodySmall!.copyWith(color: Paper.card),
      waitDuration: const Duration(milliseconds: 400),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Paper.ink,
      circularTrackColor: Colors.transparent,
      refreshBackgroundColor: Paper.card,
      strokeWidth: 2,
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Paper.ink : Paper.pencil,
      ),
      overlayColor: overlay(Paper.ink),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Paper.ink : Colors.transparent,
      ),
      checkColor: const WidgetStatePropertyAll(Paper.card),
      side: const BorderSide(color: Paper.pencil, width: 1.5),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(2))),
    ),
    cardTheme: const CardThemeData(
      color: Paper.card,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(2)),
        side: BorderSide(color: Paper.edge),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Paper.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
    ),
  );
}
