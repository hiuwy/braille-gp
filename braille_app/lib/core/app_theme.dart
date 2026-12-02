import 'package:material_ui/material_ui.dart';

const String monoFont = 'monospace';

ThemeData buildAppTheme(Brightness brightness, VisualDensity density) {
  final dark = brightness == Brightness.dark;

  final background = dark ? const Color(0xFF1B1D21) : const Color(0xFFF3F4F6);
  final surface = dark ? const Color(0xFF24272C) : const Color(0xFFFFFFFF);
  final surfaceHigh = dark ? const Color(0xFF30343A) : const Color(0xFFE4E7EB);
  final text = dark ? const Color(0xFFD7D9DD) : const Color(0xFF1E2227);
  final muted = dark ? const Color(0xFF9AA0A9) : const Color(0xFF59606A);
  final accent = dark ? const Color(0xFF6FD3CB) : const Color(0xFF0B7C76);
  final onAccent = dark ? const Color(0xFF0E2422) : const Color(0xFFFFFFFF);
  final error = dark ? const Color(0xFFFF7A7A) : const Color(0xFFB3261E);
  final onError = dark ? const Color(0xFF3A0B0B) : const Color(0xFFFFFFFF);
  final outlineVariant =
      dark ? const Color(0xFF3A3E45) : const Color(0xFFD0D4DA);

  final scheme = ColorScheme(
    brightness: brightness,
    primary: accent,
    onPrimary: onAccent,
    secondary: accent,
    onSecondary: onAccent,
    secondaryContainer: surfaceHigh,
    onSecondaryContainer: text,
    error: error,
    onError: onError,
    surface: surface,
    onSurface: text,
    onSurfaceVariant: muted,
    surfaceContainerHighest: surfaceHigh,
    outline: muted,
    outlineVariant: outlineVariant,
  );

  final base = ThemeData(brightness: brightness, useMaterial3: true);
  final baseText = base.textTheme.apply(bodyColor: text, displayColor: text);

  TextStyle mono(TextStyle? style, FontWeight weight) {
    return (style ?? const TextStyle())
        .copyWith(fontFamily: monoFont, fontWeight: weight);
  }

  final textTheme = baseText.copyWith(
    headlineMedium: mono(baseText.headlineMedium, FontWeight.w600),
    headlineSmall: mono(baseText.headlineSmall, FontWeight.w600),
    titleLarge: mono(baseText.titleLarge, FontWeight.w600),
    titleMedium: mono(baseText.titleMedium, FontWeight.w600),
    titleSmall: mono(baseText.titleSmall, FontWeight.w600),
    labelLarge: mono(baseText.labelLarge, FontWeight.w600),
    labelMedium: mono(baseText.labelMedium, FontWeight.w600),
  );

  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(10),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    visualDensity: density,
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: text,
      titleTextStyle: textTheme.titleLarge?.copyWith(color: text),
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(88, 48),
        shape: buttonShape,
        textStyle: textTheme.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(88, 48),
        shape: buttonShape,
        textStyle: textTheme.labelLarge,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: surfaceHigh,
        foregroundColor: text,
        minimumSize: const Size(48, 48),
        shape: buttonShape,
      ),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 6,
      activeTrackColor: accent,
      inactiveTrackColor: surfaceHigh,
      thumbColor: accent,
      overlayColor: accent.withValues(alpha: 0.16),
      valueIndicatorColor: accent,
      valueIndicatorTextStyle: TextStyle(
        fontFamily: monoFont,
        color: onAccent,
      ),
    ),
    dividerTheme: DividerThemeData(
      color: outlineVariant,
      thickness: 1,
      space: 1,
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: surface,
      selectedItemColor: accent,
      unselectedItemColor: muted,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
      selectedLabelStyle: const TextStyle(
        fontFamily: monoFont,
        fontWeight: FontWeight.bold,
      ),
      unselectedLabelStyle: const TextStyle(fontFamily: monoFont),
    ),
  );
}