import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/platform/platform_env.dart';
import '../../../../domain/models/trail_models.dart';
import '../../../core/theme/app_theme.dart';

/// ScotSnow Trails visual tokens matching Snow Mode's exact design language.
class TrailColors {
  const TrailColors._();

  static const Color abyssBg = Color(0xFF080E14);
  static const Color cardSurface = Color(0xFF101923);
  static const Color hairline = Color(0xFF1E2D3D);

  static const Color ukmoCyan = Color(0xFF22D3EE);
  static const Color ecmwfPurple = Color(0xFFA855F7);
  static const Color gfsGreen = Color(0xFF22C55E);
  static const Color amberWarn = Color(0xFFF59E0B);
  static const Color freezingIceBlue = Color(0xFF38BDF8);
  static const Color sosCrimson = Color(0xFFF04444);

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

  static Color forVerdict(TrailVerdict verdict, {bool isDark = true}) {
    switch (verdict) {
      case TrailVerdict.goodWindow:
        return isDark ? gfsGreen : AppTheme.lightEmerald;
      case TrailVerdict.breezyShowery:
        return isDark ? amberWarn : AppTheme.lightAmber;
      case TrailVerdict.boggyExposed:
        return isDark ? sosCrimson : AppTheme.lightCrimson;
    }
  }

  static Color forBogFactor(BogFactor bog, {bool isDark = true}) {
    switch (bog) {
      case BogFactor.firm:
        return isDark ? gfsGreen : AppTheme.lightEmerald;
      case BogFactor.damp:
        return isDark ? ukmoCyan : AppTheme.deepGlacialCyan;
      case BogFactor.boggy:
        return isDark ? amberWarn : AppTheme.lightAmber;
      case BogFactor.saturated:
        return isDark ? sosCrimson : AppTheme.lightCrimson;
    }
  }

  static Color forMidgeRisk(MidgeRisk risk, {bool isDark = true}) {
    switch (risk) {
      case MidgeRisk.low:
        return isDark ? gfsGreen : AppTheme.lightEmerald;
      case MidgeRisk.moderate:
        return isDark ? amberWarn : AppTheme.lightAmber;
      case MidgeRisk.high:
        return isDark ? sosCrimson : AppTheme.lightCrimson;
    }
  }

  static Color forExposure(TrailExposureTier tier) {
    switch (tier) {
      case TrailExposureTier.sheltered:
        return gfsGreen;
      case TrailExposureTier.breezy:
        return ukmoCyan;
      case TrailExposureTier.exposed:
        return amberWarn;
      case TrailExposureTier.severe:
        return sosCrimson;
    }
  }

  /// Lightweight live OSM TileLayer (never bulk-scrapes/caches tiles; returns
  /// empty layer in `flutter test` so widget tests never hit network tiles).
  static Widget buildOsmTileLayer() {
    if (isFlutterTestEnv) {
      return const SizedBox.shrink();
    }
    return TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'uk.co.scotsnow.app',
      tileProvider: NetworkTileProvider(
        cachingProvider: DisabledMapCachingProvider(),
        silenceExceptions: true,
      ),
    );
  }
}
