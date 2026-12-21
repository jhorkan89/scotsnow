import 'package:material_ui/material_ui.dart';

/// Scottish Alpine (default) & High-Contrast Daylight Snow themes for ScotSnow.
class AppTheme {
  const AppTheme._();

  static const Color iceCyan = Color(0xFF58D5E8);
  static const Color powderViolet = Color(0xFFA78BFA);
  static const Color emeraldOpen = Color(0xFF10B981);
  static const Color amberWarn = Color(0xFFF59E0B);
  static const Color crimsonAlert = Color(0xFFEF4444);

  static ThemeData darkAlpine() {
    const bg = Color(0xFF0B1119);
    const surface = Color(0xFF17232E);
    const surfaceHigh = Color(0xFF1F2F3D);
    const primaryText = Color(0xFFF4F7F9);
    const mutedText = Color(0xFF9FB0BE);
    const borderSubtle = Color(0xFF263847);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(
        primary: iceCyan,
        secondary: iceCyan,
        surface: surface,
        surfaceContainerHighest: surfaceHigh,
        onPrimary: bg,
        onSurface: primaryText,
        onSurfaceVariant: mutedText,
        outline: borderSubtle,
        outlineVariant: borderSubtle,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: iceCyan,
        secondarySelectedColor: iceCyan,
        labelStyle: const TextStyle(
          color: primaryText,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: const TextStyle(
          color: bg,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        checkmarkColor: bg,
        side: const BorderSide(color: borderSubtle, width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: borderSubtle, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: borderSubtle,
        thickness: 1,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        foregroundColor: primaryText,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF101923),
        indicatorColor: iceCyan.withValues(alpha: 0.16),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  static ThemeData daylightSnow() {
    const bg = Color(0xFFF4F7F9);
    const surface = Colors.white;
    const surfaceHigh = Color(0xFFE6EDF2);
    const primaryCyan = Color(0xFF0E7C90);
    const inkPrimary = Color(0xFF0B1119);
    const inkMuted = Color(0xFF435565);
    const borderSubtle = Color(0xFFD0DCE4);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.light(
        primary: primaryCyan,
        primaryContainer: iceCyan,
        secondary: primaryCyan,
        surface: surface,
        surfaceContainerHighest: surfaceHigh,
        onPrimary: Colors.white,
        onPrimaryContainer: inkPrimary,
        onSurface: inkPrimary,
        onSurfaceVariant: inkMuted,
        outline: borderSubtle,
        outlineVariant: borderSubtle,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: primaryCyan,
        secondarySelectedColor: primaryCyan,
        labelStyle: const TextStyle(
          color: inkPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        checkmarkColor: Colors.white,
        side: const BorderSide(color: borderSubtle, width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: borderSubtle, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: borderSubtle,
        thickness: 1,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        foregroundColor: inkPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: primaryCyan.withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
