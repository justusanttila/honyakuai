import 'package:material_ui/material_ui.dart';

/// The app's look: ink on warm paper, like the icon, with the icon's coral
/// kept for a few small marks of activity (progress bars, the selected tab,
/// chapters being translated). Buttons are ink, so coral never reads as a
/// button and errors, a crimson rose, never read as either.
abstract final class AppTheme {
  /// The icon's coral on light pages.
  static const coralLight = Color(0xFFD8361E);

  /// The icon's coral on dark pages, a step lighter so it reads there.
  static const coralDark = Color(0xFFFF7A5E);

  static Color coralOf(Brightness brightness) =>
      brightness == Brightness.dark ? coralDark : coralLight;

  static ThemeData light() => _theme(Brightness.light);

  static ThemeData dark() => _theme(Brightness.dark);

  static ColorScheme scheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return ColorScheme.fromSeed(
      seedColor: const Color(0xFF5A544E),
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
    ).copyWith(
      primary: dark ? const Color(0xFFE8E4DE) : const Color(0xFF1E1E1E),
      onPrimary: dark ? const Color(0xFF1E1E1E) : const Color(0xFFFBF9F6),
      primaryContainer: dark
          ? const Color(0xFF34312E)
          : const Color(0xFFE9E4DC),
      onPrimaryContainer: dark
          ? const Color(0xFFE8E4DE)
          : const Color(0xFF1E1E1E),
      secondaryContainer: dark
          ? const Color(0xFF2E2B28)
          : const Color(0xFFEDE8E1),
      onSecondaryContainer: dark
          ? const Color(0xFFE8E4DE)
          : const Color(0xFF1E1E1E),
      tertiary: coralOf(brightness),
      onTertiary: dark ? const Color(0xFF4A0E04) : Colors.white,
      surface: dark ? const Color(0xFF151412) : const Color(0xFFFBF9F6),
      surfaceContainerLowest: dark ? const Color(0xFF100F0E) : Colors.white,
      surfaceContainerLow: dark
          ? const Color(0xFF1B1A18)
          : const Color(0xFFF6F3EE),
      surfaceContainer: dark
          ? const Color(0xFF201E1C)
          : const Color(0xFFF1EDE7),
      surfaceContainerHigh: dark
          ? const Color(0xFF2A2825)
          : const Color(0xFFEBE7E0),
      surfaceContainerHighest: dark
          ? const Color(0xFF34312E)
          : const Color(0xFFE5E0D8),
      error: dark ? const Color(0xFFFFB1C5) : const Color(0xFFA8004F),
      onError: dark ? const Color(0xFF5E1131) : Colors.white,
      errorContainer: dark ? const Color(0xFF7D2948) : const Color(0xFFFFD9E1),
      onErrorContainer: dark
          ? const Color(0xFFFFD9E1)
          : const Color(0xFF3F0018),
    );
  }

  static ThemeData _theme(Brightness brightness) => from(scheme(brightness));

  /// The app's look in [colors]: for a panel in the colours of the page it
  /// lies on.
  static ThemeData from(ColorScheme colors) {
    return ThemeData(
      colorScheme: colors,
      useMaterial3: true,
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.tertiary,
      ),
      tabBarTheme: TabBarThemeData(indicatorColor: colors.tertiary),
    );
  }
}
