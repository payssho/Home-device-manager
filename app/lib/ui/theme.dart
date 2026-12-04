import 'package:material_ui/material_ui.dart';

/// Identité visuelle « veilleuse » : une pièce dans la pénombre que les
/// lumières de la maison éclairent. Le seul accent fort de l'interface est la
/// couleur réelle de chaque lumière ; l'ambre ne sert qu'aux actions.
///
/// Tokens (sombre / clair) :
/// - nuit / jour : fond de la pièce
/// - surface / surfaceHaute : éléments posés dessus
/// - trait : séparations et contours
/// - texte / texteDiscret
/// - ambre : actions (veilleuse)
/// - alerte : erreurs
class Palette {
  const Palette._({
    required this.background,
    required this.surface,
    required this.surfaceHigh,
    required this.line,
    required this.text,
    required this.textMuted,
    required this.amber,
    required this.onAmber,
    required this.alert,
  });

  final Color background;
  final Color surface;
  final Color surfaceHigh;
  final Color line;
  final Color text;
  final Color textMuted;
  final Color amber;
  final Color onAmber;
  final Color alert;

  static const night = Palette._(
    background: Color(0xFF0F1320),
    surface: Color(0xFF181D2B),
    surfaceHigh: Color(0xFF232A3B),
    line: Color(0xFF2E3548),
    text: Color(0xFFEEE7DA),
    textMuted: Color(0xFFA2A8B6),
    amber: Color(0xFFFFB45E),
    onAmber: Color(0xFF2B1700),
    alert: Color(0xFFFF8A7A),
  );

  static const day = Palette._(
    background: Color(0xFFEDF0F4),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFE1E5EC),
    line: Color(0xFFD0D6DF),
    text: Color(0xFF141824),
    textMuted: Color(0xFF555D6E),
    amber: Color(0xFF9E5000),
    onAmber: Color(0xFFFFFFFF),
    alert: Color(0xFFB3261E),
  );
}

/// Rayons : grands pour ce qu'on manipule (variateur, panneaux), moyens pour
/// les lignes, pilule pour les boutons.
abstract final class Radii {
  static const panel = 32.0;
  static const row = 20.0;
}

ThemeData buildTheme(Brightness brightness) {
  final p = brightness == Brightness.dark ? Palette.night : Palette.day;
  final scheme =
      ColorScheme.fromSeed(seedColor: p.amber, brightness: brightness).copyWith(
        primary: p.amber,
        onPrimary: p.onAmber,
        secondaryContainer: p.surfaceHigh,
        onSecondaryContainer: p.text,
        surface: p.background,
        onSurface: p.text,
        onSurfaceVariant: p.textMuted,
        surfaceContainerLowest: p.background,
        surfaceContainerLow: p.surface,
        surfaceContainer: p.surface,
        surfaceContainerHigh: p.surfaceHigh,
        surfaceContainerHighest: p.surfaceHigh,
        outline: p.line,
        outlineVariant: p.line,
        error: p.alert,
      );

  const display = 'BricolageDisplay';
  TextStyle body(double size, FontWeight weight, double height) => TextStyle(
    fontFamily: 'Bricolage',
    fontSize: size,
    fontWeight: weight,
    height: height,
  );
  TextStyle title(double size) => TextStyle(
    fontFamily: display,
    fontSize: size,
    fontWeight: FontWeight.w600,
    height: 1.1,
    letterSpacing: -0.5,
  );

  // Échelle : 44 / 26 / 17 / 15 / 13.
  final text = TextTheme(
    displayLarge: title(44),
    displayMedium: title(44),
    displaySmall: title(44),
    headlineLarge: title(26),
    headlineMedium: title(26),
    headlineSmall: title(26),
    titleLarge: title(26),
    titleMedium: body(17, FontWeight.w500, 1.3),
    titleSmall: body(15, FontWeight.w500, 1.3),
    bodyLarge: body(17, FontWeight.w400, 1.4),
    bodyMedium: body(15, FontWeight.w400, 1.45),
    bodySmall: body(13, FontWeight.w400, 1.4),
    labelLarge: body(15, FontWeight.w500, 1.2),
    labelMedium: body(13, FontWeight.w500, 1.2),
    labelSmall: body(13, FontWeight.w500, 1.2),
  ).apply(bodyColor: p.text, displayColor: p.text);

  final pill = WidgetStatePropertyAll(const StadiumBorder() as OutlinedBorder);
  const buttonSize = WidgetStatePropertyAll(Size(64, 56));

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.background,
    fontFamily: 'Bricolage',
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleMedium,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        shape: pill,
        minimumSize: buttonSize,
        textStyle: WidgetStatePropertyAll(text.labelLarge),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 24),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        shape: pill,
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        textStyle: WidgetStatePropertyAll(text.labelLarge),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        textStyle: WidgetStatePropertyAll(text.labelLarge),
        side: WidgetStatePropertyAll(BorderSide(color: p.line)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.surface,
      selectedColor: p.amber,
      labelStyle: text.labelLarge,
      secondaryLabelStyle: text.labelLarge?.copyWith(color: p.onAmber),
      checkmarkColor: p.onAmber,
      side: BorderSide(color: p.line),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: p.amber,
      inactiveTrackColor: p.surfaceHigh,
      thumbColor: p.amber,
      trackHeight: 12,
      overlayShape: SliderComponentShape.noOverlay,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: p.line,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.panel)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.text,
      contentTextStyle: text.bodyMedium?.copyWith(color: p.background),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    listTileTheme: ListTileThemeData(
      minVerticalPadding: 12,
      titleTextStyle: text.titleMedium,
      subtitleTextStyle: text.bodySmall?.copyWith(color: p.textMuted),
      iconColor: p.textMuted,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surfaceHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.amber,
      linearTrackColor: p.surfaceHigh,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      },
    ),
  );
}
