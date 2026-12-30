import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/platform/platform_env.dart';
import '../../../../domain/models/trail_models.dart';
import '../../../core/theme/app_theme.dart';

/// Dark Slate Telemetry palette & typography for Trails Mode.
class TrailColors {
  const TrailColors._();

  static const Color abyssBg = Color(0xFF080E14);
  static const Color cardSurface = Color(0xFF0F1722);
  static const Color hairline = Color(0xFF1E2D3D);

  static const Color ukmoCyan = Color(0xFF22D3EE);
  static const Color emerald = Color(0xFF10B981);
  static const Color amberWarn = Color(0xFFF59E0B);
  static const Color redAlert = Color(0xFFEF4444);
  static const Color freezingIceBlue = Color(0xFF38BDF8);

  static Color surface(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? cardSurface
        : AppTheme.glacialSurface;
  }

  static Color bg(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? abyssBg
        : AppTheme.glacialBg;
  }

  static Color border(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? hairline
        : AppTheme.lightBorderSubtle;
  }

  static Color forUnderfoot(UnderfootState state, {bool isDark = true}) {
    switch (state) {
      case UnderfootState.firm:
        return isDark ? emerald : AppTheme.lightEmerald;
      case UnderfootState.damp:
        return isDark ? ukmoCyan : AppTheme.deepGlacialCyan;
      case UnderfootState.boggy:
        return isDark ? amberWarn : AppTheme.lightAmber;
      case UnderfootState.peatSoup:
        return isDark ? redAlert : AppTheme.lightCrimson;
    }
  }

  static String hexForUnderfoot(UnderfootState state) {
    switch (state) {
      case UnderfootState.firm:
        return '#10B981';
      case UnderfootState.damp:
        return '#22D3EE';
      case UnderfootState.boggy:
        return '#F59E0B';
      case UnderfootState.peatSoup:
        return '#EF4444';
    }
  }

  static Color forMidgeRisk(MidgeRisk risk, {bool isDark = true}) {
    switch (risk) {
      case MidgeRisk.low:
        return isDark ? emerald : AppTheme.lightEmerald;
      case MidgeRisk.moderate:
        return isDark ? amberWarn : AppTheme.lightAmber;
      case MidgeRisk.high:
        return isDark ? redAlert : AppTheme.lightCrimson;
    }
  }

  static Color forSeasonSuitability(TrailSeasonSuitability s) {
    switch (s) {
      case TrailSeasonSuitability.ideal:
        return emerald;
      case TrailSeasonSuitability.shoulder:
        return amberWarn;
      case TrailSeasonSuitability.winter:
        return freezingIceBlue;
    }
  }

  static Color forSky(TrailSkyCondition sky) {
    switch (sky) {
      case TrailSkyCondition.dry:
        return emerald;
      case TrailSkyCondition.cloudy:
        return AppTheme.frostSlate;
      case TrailSkyCondition.drizzle:
      case TrailSkyCondition.lightRain:
        return ukmoCyan;
      case TrailSkyCondition.moderateRain:
        return amberWarn;
      case TrailSkyCondition.heavyRain:
        return redAlert;
      case TrailSkyCondition.sleet:
      case TrailSkyCondition.snow:
        return freezingIceBlue;
    }
  }

  static IconData iconForSky(TrailSkyCondition sky) {
    switch (sky) {
      case TrailSkyCondition.dry:
        return Icons.wb_sunny_rounded;
      case TrailSkyCondition.cloudy:
        return Icons.cloud_outlined;
      case TrailSkyCondition.drizzle:
      case TrailSkyCondition.lightRain:
        return Icons.grain_rounded;
      case TrailSkyCondition.moderateRain:
      case TrailSkyCondition.heavyRain:
        return Icons.water_drop_rounded;
      case TrailSkyCondition.sleet:
        return Icons.grain_rounded;
      case TrailSkyCondition.snow:
        return Icons.ac_unit_rounded;
    }
  }

  static String emojiForPoi(TrailPoiCategory cat) {
    switch (cat) {
      case TrailPoiCategory.wildCamp:
        return '⛺';
      case TrailPoiCategory.bothy:
        return '🏚️';
      case TrailPoiCategory.hostel:
        return '🛏️';
      case TrailPoiCategory.shop:
        return '🛒';
      case TrailPoiCategory.pub:
        return '🍺';
      case TrailPoiCategory.water:
        return '💧';
      case TrailPoiCategory.warning:
        return '⚠️';
    }
  }

  static IconData iconForPoi(TrailPoiCategory cat) {
    switch (cat) {
      case TrailPoiCategory.wildCamp:
        return Icons.holiday_village_outlined;
      case TrailPoiCategory.bothy:
        return Icons.cabin_outlined;
      case TrailPoiCategory.hostel:
        return Icons.hotel_outlined;
      case TrailPoiCategory.shop:
        return Icons.shopping_bag_outlined;
      case TrailPoiCategory.pub:
        return Icons.local_bar_outlined;
      case TrailPoiCategory.water:
        return Icons.water_drop_outlined;
      case TrailPoiCategory.warning:
        return Icons.warning_amber_rounded;
    }
  }

  static const ColorFilter _darkTopoMatrix = ColorFilter.matrix(<double>[
    -0.82, 0.0, 0.0, 0.0, 232.0,
    0.0, -0.82, 0.0, 0.0, 240.0,
    0.0, 0.0, -0.78, 0.0, 246.0,
    0.0, 0.0, 0.0, 1.0, 0.0,
  ]);

  /// Dark-tinted OpenTopoMap tiles (never uses `tile.openstreetmap.org`).
  /// Returns an empty layer during `flutter test`.
  static Widget buildDarkTopoTileLayer() {
    if (isFlutterTestEnv) {
      return const SizedBox.shrink();
    }
    return TileLayer(
      urlTemplate: 'https://tile.opentopomap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'uk.co.scotsnow.app',
      tileBuilder: (context, tileWidget, tile) => ColorFiltered(
        colorFilter: _darkTopoMatrix,
        child: tileWidget,
      ),
      tileProvider: NetworkTileProvider(
        cachingProvider: DisabledMapCachingProvider(),
        silenceExceptions: true,
      ),
    );
  }
}

/// Inter labels + JetBrains Mono (tabular numerals) for Trails Mode metrics.
class TrailTypography {
  const TrailTypography._();

  static bool get _allowRuntimeFonts {
    AppTheme.ensureFontSafety();
    return (kIsWeb || !isFlutterTestEnv) &&
        GoogleFonts.config.allowRuntimeFetching;
  }

  static TextStyle label({
    double? fontSize,
    FontWeight fontWeight = FontWeight.w600,
    double? letterSpacing,
    Color? color,
  }) {
    final base = TextStyle(
      fontFamilyFallback: const ['Inter', 'Roboto', 'sans-serif'],
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      color: color,
    );
    if (!_allowRuntimeFonts) return base;
    try {
      final style = GoogleFonts.inter(
        textStyle: base,
        fontSize: fontSize,
        fontWeight: fontWeight,
        letterSpacing: letterSpacing,
        color: color,
      );
      GoogleFonts.pendingFonts().ignore();
      return style;
    } catch (_) {
      return base;
    }
  }

  static TextStyle mono({
    double? fontSize,
    FontWeight fontWeight = FontWeight.w700,
    double? letterSpacing,
    Color? color,
  }) {
    final base = TextStyle(
      fontFamilyFallback: const ['JetBrains Mono', 'Roboto Mono', 'monospace'],
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    if (!_allowRuntimeFonts) return base;
    try {
      final style = GoogleFonts.jetBrainsMono(
        textStyle: base,
        fontSize: fontSize,
        fontWeight: fontWeight,
        letterSpacing: letterSpacing,
        color: color,
      ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
      GoogleFonts.pendingFonts().ignore();
      return style;
    } catch (_) {
      return base;
    }
  }
}
