import 'package:flutter/foundation.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/platform_env.dart';

/// ScotSnow v1.4.0 Design System:
/// - Dark Mode: "Atmospheric Glass" (deep nocturnal slate, condition glows, 1px specular rims)
/// - Light Mode: "Crisp Glacial Daylight" (high-contrast snow-glare legibility)
/// - Typography: Space Grotesk (display/headers/verdicts) + Plus Jakarta Sans (metrics/body)
class AppTheme {
  const AppTheme._();

  // --- Core Brand & Condition Tokens ---
  static const double cardRadius = 10.0;
  static const double controlRadius = 6.0;
  static const double buttonRadius = 8.0;

  static const Color iceCyan = Color(0xFF22D3EE);
  static const Color vividGlacialCyan = Color(0xFF00D8F5);
  static const Color alpineTeal = Color(0xFF0D6E7A);
  static const Color deepGlacialCyan = Color(0xFF0B5B64);
  static const Color lightIceBlue = Color(0xFF0EA5E9);
  static const Color powderViolet = Color(0xFFA78BFA);
  static const Color emeraldOpen = Color(0xFF12C48B);
  static const Color lightEmerald = Color(0xFF059669);
  static const Color amberWarn = Color(0xFFF59E0B);
  static const Color lightAmber = Color(0xFFD97706);
  static const Color ochreGlow = Color(0xFFF0B35A);
  static const Color crimsonAlert = Color(0xFFF04444);
  static const Color lightCrimson = Color(0xFFDC2626);
  static const Color frostSlate = Color(0xFFA8C4D0);
  static const Color stormSlate = Color(0xFF64748B);
  static const Color lightNeutralSlate = Color(0xFF546876);

  static Color heavySnowColor(bool isDark) => isDark ? iceCyan : lightIceBlue;
  static Color amberSemantic(bool isDark) => isDark ? amberWarn : lightAmber;
  static Color neutralStatusColor(bool isDark) =>
      isDark ? frostSlate : lightNeutralSlate;
  static Color emeraldSemantic(bool isDark) =>
      isDark ? emeraldOpen : lightEmerald;
  static Color crimsonSemantic(bool isDark) =>
      isDark ? crimsonAlert : lightCrimson;

  static List<BoxShadow> cardShadows(bool isDark) => isDark
      ? const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x0D0F2334),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ];

  // --- Dark "High-Contrast Hill + Glacial Slate" Surface Tokens ---
  static const Color abyssBg = Color(0xFF080E14);
  static const Color darkDockBg = Color(0xCC0D1720);
  static const Color alpineSurface = Color(0xFF101B24);
  static const Color alpineSurfaceGlassTop = Color(0xFF182938);
  static const Color alpineSurfaceHigh = Color(0xFF162431);
  static const Color darkPrimaryText = Color(0xFFF1F5F9);
  static const Color darkMutedText = Color(0xFF94A8B8);
  static const Color darkBorderSubtle = Color(0xFF1E3342);

  // --- Light "Softened Overcast Alpine" Surface Tokens ---
  static const Color glacialBg = Color(0xFFE7EEF1);
  static const Color lightDockBg = Color(0xEBEFF4F6);
  static const Color glacialSurface = Color(0xFFEFF4F6);
  static const Color glacialSurfaceGlassTop = Color(0xFFEFF4F6);
  static const Color glacialSurfaceHigh = Color(0xFFE2EBF0);
  static const Color lightInkPrimary = Color(0xFF0F1D24);
  static const Color lightInkMuted = Color(0xFF4F6472);
  static const Color lightBorderSubtle = Color(0xFFD4DFE5);

  /// Standard expressive motion constants across the app.
  static const Duration motionFast = Duration(milliseconds: 180);
  static const Duration motionBase = Duration(milliseconds: 260);
  static const Duration motionEntrance = Duration(milliseconds: 320);
  static const Curve motionCurve = Curves.easeOutCubic;

  static const List<String> _displayFallbacks = [
    'Space Grotesk',
    'Roboto',
    'sans-serif',
  ];
  static const List<String> _bodyFallbacks = [
    'Plus Jakarta Sans',
    'Inter',
    'Roboto',
    'sans-serif',
  ];

  static bool get _isFlutterTest => !kIsWeb && isFlutterTestEnv;

  /// Disables live HTTP font fetching in widget/unit tests so offline test
  /// runners never hit the network or throw unhandled font-loader futures.
  static void ensureFontSafety() {
    if (_isFlutterTest) {
      GoogleFonts.config.allowRuntimeFetching = false;
    }
  }

  static bool get _shouldUseRuntimeGoogleFonts {
    ensureFontSafety();
    return !_isFlutterTest && GoogleFonts.config.allowRuntimeFetching;
  }

  /// Tight-tracked Space Grotesk style for resort names, screen headers, and verdicts.
  static TextStyle displayStyle({
    double? fontSize,
    FontWeight fontWeight = FontWeight.w800,
    double letterSpacing = -0.4,
    double? height,
    Color? color,
  }) {
    final fallback = TextStyle(
      fontFamilyFallback: _displayFallbacks,
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      height: height,
      color: color,
    );
    if (!_shouldUseRuntimeGoogleFonts) return fallback;
    try {
      final style = GoogleFonts.spaceGrotesk(
        textStyle: fallback,
        fontSize: fontSize,
        fontWeight: fontWeight,
        letterSpacing: letterSpacing,
        height: height,
        color: color,
      );
      GoogleFonts.pendingFonts().ignore();
      return style;
    } catch (_) {
      return fallback;
    }
  }

  /// Clean geometric sans style for body copy, captions, and UI controls.
  static TextStyle bodyStyle({
    double? fontSize,
    FontWeight fontWeight = FontWeight.w500,
    double? letterSpacing,
    double? height,
    Color? color,
  }) {
    final fallback = TextStyle(
      fontFamilyFallback: _bodyFallbacks,
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      height: height,
      color: color,
    );
    if (!_shouldUseRuntimeGoogleFonts) return fallback;
    try {
      final style = GoogleFonts.plusJakartaSans(
        textStyle: fallback,
        fontSize: fontSize,
        fontWeight: fontWeight,
        letterSpacing: letterSpacing,
        height: height,
        color: color,
      );
      GoogleFonts.pendingFonts().ignore();
      return style;
    } catch (_) {
      return fallback;
    }
  }

  /// Tabular-numeral geometric sans style for all temperatures, snow depths,
  /// wind speeds, elevations, lift counts, and drive times.
  static TextStyle telemetryStyle({
    double? fontSize,
    FontWeight fontWeight = FontWeight.w800,
    double letterSpacing = -0.3,
    double? height,
    Color? color,
  }) {
    return bodyStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      height: height,
      color: color,
    ).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static TextTheme _buildTextTheme(Color primary, Color muted) {
    return TextTheme(
      displaySmall: displayStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.7,
        color: primary,
      ),
      headlineMedium: displayStyle(
        fontSize: 24,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        color: primary,
      ),
      titleLarge: displayStyle(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.45,
        color: primary,
      ),
      titleMedium: displayStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: primary,
      ),
      titleSmall: displayStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.15,
        color: primary,
      ),
      bodyLarge: bodyStyle(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: primary,
      ),
      bodyMedium: bodyStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
        color: primary,
      ),
      bodySmall: bodyStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: muted,
      ),
      labelLarge: bodyStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.1,
        color: primary,
      ),
      labelMedium: bodyStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.3,
        color: muted,
      ),
      labelSmall: bodyStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
        color: muted,
      ),
    );
  }

  static ThemeData darkAlpine() {
    final textTheme = _buildTextTheme(darkPrimaryText, darkMutedText);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: abyssBg,
      textTheme: textTheme,
      colorScheme: const ColorScheme.dark(
        primary: iceCyan,
        primaryContainer: alpineTeal,
        secondary: vividGlacialCyan,
        surface: alpineSurface,
        surfaceContainerHighest: alpineSurfaceHigh,
        onPrimary: abyssBg,
        onPrimaryContainer: darkPrimaryText,
        onSurface: darkPrimaryText,
        onSurfaceVariant: darkMutedText,
        outline: darkBorderSubtle,
        outlineVariant: darkBorderSubtle,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: alpineSurface,
        selectedColor: iceCyan,
        secondarySelectedColor: iceCyan,
        labelStyle: bodyStyle(
          color: darkPrimaryText,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: bodyStyle(
          color: abyssBg,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
        checkmarkColor: abyssBg,
        side: const BorderSide(color: darkBorderSubtle, width: 1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(controlRadius),
        ),
      ),
      cardTheme: CardThemeData(
        color: alpineSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: const BorderSide(color: darkBorderSubtle, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: alpineSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: const BorderSide(color: darkBorderSubtle, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: darkBorderSubtle, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
          ),
          side: const BorderSide(color: darkBorderSubtle, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: darkBorderSubtle,
        thickness: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: abyssBg,
        foregroundColor: darkPrimaryText,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: displayStyle(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.45,
          color: darkPrimaryText,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: alpineSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(cardRadius)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: alpineTeal.withValues(alpha: 0.35),
        labelTextStyle: WidgetStateProperty.all(
          bodyStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  static ThemeData daylightSnow() {
    final textTheme = _buildTextTheme(lightInkPrimary, lightInkMuted);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: glacialBg,
      textTheme: textTheme,
      colorScheme: const ColorScheme.light(
        primary: deepGlacialCyan,
        primaryContainer: glacialSurfaceHigh,
        secondary: deepGlacialCyan,
        surface: glacialSurface,
        surfaceContainerHighest: glacialSurfaceHigh,
        onPrimary: Colors.white,
        onPrimaryContainer: deepGlacialCyan,
        onSurface: lightInkPrimary,
        onSurfaceVariant: lightInkMuted,
        outline: lightBorderSubtle,
        outlineVariant: lightBorderSubtle,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: glacialSurfaceHigh,
        selectedColor: deepGlacialCyan,
        secondarySelectedColor: deepGlacialCyan,
        labelStyle: bodyStyle(
          color: lightInkPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: bodyStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
        checkmarkColor: Colors.white,
        side: const BorderSide(color: lightBorderSubtle, width: 1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(controlRadius),
        ),
      ),
      cardTheme: CardThemeData(
        color: glacialSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: const BorderSide(color: lightBorderSubtle, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: glacialSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: const BorderSide(color: lightBorderSubtle, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: lightBorderSubtle, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
          ),
          side: const BorderSide(color: lightBorderSubtle, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: lightBorderSubtle,
        thickness: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: glacialBg,
        foregroundColor: lightInkPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: displayStyle(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.45,
          color: lightInkPrimary,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: glacialSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(cardRadius)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: deepGlacialCyan.withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.all(
          bodyStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
