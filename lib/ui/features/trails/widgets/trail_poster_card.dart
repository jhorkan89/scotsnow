import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/trail_models.dart';
import '../../../../domain/use_cases/trail_weather_analytics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/atmospheric_glass.dart';
import 'trail_theme.dart';
import 'trail_waymarker_badge.dart';

/// Piste-map-style Route Tile for Tab 1 (`TrailsScreen`).
/// Renders a dark topographic contour/loch backdrop with the route's real
/// polyline coloured segment-by-segment by Underfoot State under a `#080E14`
/// gradient scrim, plus tight telemetry boxes and micro-icon logistics strip.
class TrailPosterCard extends StatelessWidget {
  const TrailPosterCard({
    super.key,
    required this.route,
    required this.points,
    required this.briefing,
    required this.summary,
    required this.onTap,
    this.onDeleteCustom,
  });

  final TrailRoute route;
  final List<TrailTrackPoint> points;
  final TrailForecastBriefing? briefing;
  final TrailRouteSummary summary;
  final VoidCallback onTap;
  final VoidCallback? onDeleteCustom;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final underfootColor =
        TrailColors.forUnderfoot(summary.underfoot, isDark: isDark);
    final skyColor = TrailColors.forSky(summary.dominantSky);
    final skyIcon = TrailColors.iconForSky(summary.dominantSky);

    final titleColor =
        isDark ? AppTheme.darkPrimaryText : AppTheme.lightInkPrimary;
    final mutedColor =
        isDark ? AppTheme.darkMutedText : AppTheme.lightInkMuted;
    final borderColor = TrailColors.border(context);

    final segmentStates =
        TrailWeatherAnalytics.segmentUnderfootList(points, briefing);

    return TactilePressScale(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          boxShadow: AppTheme.cardShadows(isDark),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                border: Border.all(color: borderColor, width: 1),
                color: TrailColors.surface(context),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: _PisteRouteCanvas(
                      route: route,
                      points: points,
                      segmentStates: segmentStates,
                      isDark: isDark,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Top Row: Waymarker + Route Name + Best Pill + Sky Icon/Word
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TrailWaymarkerBadge(
                              type: route.waymarkerType,
                              size: 32,
                              accentColor: underfootColor,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    route.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TrailTypography.label(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: titleColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        '${TrailUnits.formatMiles(route.distanceKm, decimals: 0)} · ${route.typicalDaysLabel}',
                                        style: TrailTypography.mono(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: mutedColor,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: TrailColors.emerald
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                          border: Border.all(
                                            color: TrailColors.emerald
                                                .withValues(alpha: 0.4),
                                          ),
                                        ),
                                        child: Text(
                                          route.bestMonthsLabel,
                                          style: TrailTypography.mono(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            color: TrailColors.emerald,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: skyColor.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(
                                      color: skyColor.withValues(alpha: 0.48),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(skyIcon, size: 12, color: skyColor),
                                      const SizedBox(width: 4),
                                      Text(
                                        summary.dominantSky.shortWord,
                                        style: TrailTypography.mono(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: skyColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (onDeleteCustom != null)
                                  IconButton(
                                    tooltip: 'Remove GPX',
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 28,
                                      minHeight: 28,
                                    ),
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 16,
                                      color: colors.onSurfaceVariant,
                                    ),
                                    onPressed: onDeleteCustom,
                                  ),
                              ],
                            ),
                          ],
                        ),

                        const SizedBox(height: 18),

                        // 1-line Pack Call Pill
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: underfootColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: underfootColor.withValues(alpha: 0.42),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.hiking_rounded,
                                size: 12,
                                color: underfootColor,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  summary.packCall.footwearShortPill,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TrailTypography.label(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: underfootColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 8),

                        // 3 Tight Glassmorphic Status Boxes
                        Container(
                          decoration: BoxDecoration(
                            color: (isDark
                                    ? TrailColors.abyssBg
                                    : AppTheme.glacialSurfaceHigh)
                                .withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(color: borderColor, width: 1),
                          ),
                          child: IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _StatusBox(
                                  label: 'SKY (72H)',
                                  icon: skyIcon,
                                  value:
                                      '${summary.dominantSky.shortWord} · ${summary.next72hRainMm.round()}mm',
                                  color: skyColor,
                                ),
                                Container(width: 1, color: borderColor),
                                _StatusBox(
                                  label: 'UNDERFOOT (72H)',
                                  icon: Icons.terrain_rounded,
                                  value:
                                      '${summary.underfoot.label} · ${summary.past72hRainMm.round()}mm',
                                  color: underfootColor,
                                ),
                                Container(width: 1, color: borderColor),
                                _StatusBox(
                                  label: 'WIND',
                                  icon: Icons.air_rounded,
                                  value:
                                      'Gusts ${summary.maxGustMph.round()} mph',
                                  color: summary.maxGustMph >= 35
                                      ? TrailColors.amberWarn
                                      : titleColor,
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 8),

                        // Bottom Micro-Icon Strip
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final badge in route.microBadges)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: TrailColors.abyssBg
                                      .withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: borderColor),
                                ),
                                child: Text(
                                  badge,
                                  style: TrailTypography.label(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: mutedColor,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBox extends StatelessWidget {
  const _StatusBox({
    required this.label,
    required this.icon,
    required this.value,
    required this.color,
  });

  final String label;
  final IconData icon;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TrailTypography.mono(
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: muted,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 11, color: color),
                  const SizedBox(width: 3),
                  Text(
                    value,
                    maxLines: 1,
                    softWrap: false,
                    style: TrailTypography.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PisteRouteCanvas extends StatelessWidget {
  const _PisteRouteCanvas({
    required this.route,
    required this.points,
    required this.segmentStates,
    required this.isDark,
  });

  final TrailRoute route;
  final List<TrailTrackPoint> points;
  final List<UnderfootState> segmentStates;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(
          painter: _PisteTopoPainter(
            route: route,
            points: points,
            segmentStates: segmentStates,
            isDark: isDark,
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.42, 1.0],
              colors: isDark
                  ? const [
                      Color(0xD8080E14),
                      Color(0x70080E14),
                      Color(0xF5080E14),
                    ]
                  : const [
                      Color(0xEBEFF4F6),
                      Color(0xA6E7EEF1),
                      Color(0xF5EFF4F6),
                    ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PisteTopoPainter extends CustomPainter {
  const _PisteTopoPainter({
    required this.route,
    required this.points,
    required this.segmentStates,
    required this.isDark,
  });

  final TrailRoute route;
  final List<TrailTrackPoint> points;
  final List<UnderfootState> segmentStates;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final contourPaint = Paint()
      ..color = (isDark ? TrailColors.hairline : AppTheme.lightBorderSubtle)
          .withValues(alpha: isDark ? 0.50 : 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (var i = 1; i <= 5; i++) {
      final r = size.width * (0.18 * i);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.width * 0.68, size.height * 0.42),
          width: r * 1.45,
          height: r * 0.72,
        ),
        contourPaint,
      );
    }

    final pts = points.isNotEmpty
        ? points
        : route.stops
            .map(
              (s) => TrailTrackPoint(
                lat: s.lat,
                lon: s.lon,
                eleM: s.eleM.toDouble(),
                cumulativeKm: s.km,
              ),
            )
            .toList();
    if (pts.length < 2) return;

    var minLat = pts.first.lat;
    var maxLat = pts.first.lat;
    var minLon = pts.first.lon;
    var maxLon = pts.first.lon;
    for (final p in pts) {
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lon < minLon) minLon = p.lon;
      if (p.lon > maxLon) maxLon = p.lon;
    }
    final latSpan = math.max(0.01, maxLat - minLat);
    final lonSpan = math.max(0.01, maxLon - minLon);

    final padX = size.width * 0.14;
    final padY = size.height * 0.22;
    final drawW = math.max(10.0, size.width - padX * 2);
    final drawH = math.max(10.0, size.height - padY * 2);

    Offset toOffset(double lat, double lon) {
      final nx = (lon - minLon) / lonSpan;
      final ny = 1.0 - (lat - minLat) / latSpan;
      return Offset(padX + nx * drawW, padY + ny * drawH);
    }

    for (var i = 1; i < pts.length; i++) {
      final p1 = toOffset(pts[i - 1].lat, pts[i - 1].lon);
      final p2 = toOffset(pts[i].lat, pts[i].lon);
      final uf = i < segmentStates.length
          ? segmentStates[i]
          : UnderfootState.damp;
      final segColor = TrailColors.forUnderfoot(uf, isDark: isDark);
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = segColor.withValues(alpha: 0.25)
          ..strokeWidth = 5.5
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = segColor.withValues(alpha: 0.90)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PisteTopoPainter oldDelegate) =>
      oldDelegate.route.id != route.id ||
      oldDelegate.points.length != points.length ||
      oldDelegate.segmentStates != segmentStates ||
      oldDelegate.isDark != isDark;
}
