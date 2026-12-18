import 'package:material_ui/material_ui.dart';

/// Alpine Slate (default) & High-Contrast Daylight Snow themes for ScotSnow.
class AppTheme {
  const AppTheme._();

  static const Color iceCyan = Color(0xFF38BDF8);
  static const Color powderViolet = Color(0xFFA78BFA);
  static const Color emeraldOpen = Color(0xFF10B981);
  static const Color amberWarn = Color(0xFFF59E0B);
  static const Color crimsonAlert = Color(0xFFEF4444);

  static ThemeData darkAlpine() {
    const bg = Color(0xFF0B1220);
    const surface = Color(0xFF131E32);
    const surfaceHigh = Color(0xFF1B2942);
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(
        primary: iceCyan,
        secondary: powderViolet,
        surface: surface,
        surfaceContainerHighest: surfaceHigh,
        onPrimary: Color(0xFF041322),
        onSurface: Color(0xFFF1F5F9),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF233451)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        foregroundColor: Color(0xFFF1F5F9),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF0F182A),
        indicatorColor: iceCyan.withValues(alpha: 0.18),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  static ThemeData daylightSnow() {
    const bg = Color(0xFFF4F7FB);
    const surface = Colors.white;
    const primaryBlue = Color(0xFF0284C7);
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.light(
        primary: primaryBlue,
        secondary: Color(0xFF7C3AED),
        surface: surface,
        surfaceContainerHighest: Color(0xFFE2E8F0),
        onPrimary: Colors.white,
        onSurface: Color(0xFF0F172A),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        foregroundColor: Color(0xFF0F172A),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: primaryBlue.withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
