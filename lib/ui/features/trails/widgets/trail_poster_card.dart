import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/trail_models.dart';
import '../../../../domain/use_cases/trail_weather_analytics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/atmospheric_glass.dart';
import 'trail_theme.dart';
import 'trail_waymarker_badge.dart';

/// Poster-style Route Tile for Tab 1 (`TrailsScreen`).
class TrailPosterCard extends StatelessWidget {
  const TrailPosterCard({
    super.key,
    required this.route,
    required this.points,
    required this.briefing,
    required this.onTap,
    this.onDeleteCustom,
  });

  final TrailRoute route;
  final List<TrailTrackPoint> points;
  final TrailForecastBriefing? briefing;
  final VoidCallback onTap;
  final VoidCallback? onDeleteCustom;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final verdict = TrailWeatherAnalytics.evaluateRouteVerdict(
      route: route,
      briefing: briefing,
    );
    final verdictColor = TrailColors.forVerdict(verdict, isDark: isDark);

    final highAnchor = briefing?.highAnchor;
    final bog = highAnchor != null
        ? TrailWeatherAnalytics.classifyBogFactor(highAnchor.past72hRainMm)
        : BogFactor.damp;
    final bogColor = TrailColors.forBogFactor(bog, isDark: isDark);

    final highTemp = highAnchor != null
        ? TrailWeatherAnalytics.lapseAdjustTempC(
            baseTempC: highAnchor.currentTempC,
            baseEleM: highAnchor.eleM.toDouble(),
            targetEleM: route.highPointM.toDouble(),
          )
        : null;
    final highGust = highAnchor?.currentGustMph;
    final rain72 = highAnchor?.rain72hConsensus;
    final bestDay = TrailWeatherAnalytics.bestDayLabel72h(briefing);

    final titleColor =
        isDark ? AppTheme.darkPrimaryText : AppTheme.lightInkPrimary;
    final mutedColor =
        isDark ? AppTheme.darkMutedText : AppTheme.lightInkMuted;
    final borderColor = TrailColors.border(context);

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
                    child: TrailPosterBackdrop(
                      route: route,
                      points: points,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Top row: Waymarker + Route Name + Conditions Verdict pill
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TrailWaymarkerBadge(
                              type: route.waymarkerType,
                              size: 36,
                              accentColor: verdictColor,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    route.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.displayStyle(
                                      fontSize: 17.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.4,
                                      color: titleColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${route.startPoint.name} → ${route.endPoint.name} · ${TrailUnits.formatMiles(route.distanceKm)} · ${TrailUnits.formatAscentM(route.ascentM)}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.telemetryStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: mutedColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: verdictColor.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color:
                                          verdictColor.withValues(alpha: 0.55),
                                    ),
                                  ),
                                  child: Text(
                                    verdict.label,
                                    style: AppTheme.telemetryStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: verdictColor,
                                    ),
                                  ),
                                ),
                                if (onDeleteCustom != null)
                                  IconButton(
                                    tooltip: 'Remove GPX route',
                                    visualDensity: VisualDensity.compact,
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: colors.onSurfaceVariant,
                                    ),
                                    onPressed: onDeleteCustom,
                                  ),
                              ],
                            ),
                          ],
                        ),

                        const SizedBox(height: 62),

                        // Bottom 3-stat strip (zero truncation)
                        Container(
                          decoration: BoxDecoration(
                            color: (isDark
                                    ? TrailColors.abyssBg
                                    : AppTheme.glacialSurfaceHigh)
                                .withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: borderColor, width: 1),
                          ),
                          child: IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _StatCell(
                                  label: 'HIGH POINT',
                                  value: highTemp != null && highGust != null
                                      ? '${TrailUnits.formatTempC(highTemp)} · ${TrailUnits.formatWindMph(highGust)}'
                                      : TrailUnits.formatElevationM(
                                          route.highPointM,
                                        ),
                                  valueColor: titleColor,
                                ),
                                Container(width: 1, color: borderColor),
                                _StatCell(
                                  label: 'UNDERFOOT',
                                  value: highAnchor != null
                                      ? '${bog.label} · ${TrailUnits.formatRainMm(highAnchor.past72hRainMm, decimals: 0)}'
                                      : bog.label,
                                  valueColor: bogColor,
                                ),
                                Container(width: 1, color: borderColor),
                                _StatCell(
                                  label: 'NEXT 72H',
                                  value: rain72 != null
                                      ? '${TrailUnits.formatRainMm(rain72, decimals: 0)} · $bestDay'
                                      : bestDay,
                                  valueColor: TrailColors.ukmoCyan,
                                ),
                              ],
                            ),
                          ),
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

class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.telemetryStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: muted,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                softWrap: false,
                style: AppTheme.telemetryStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: valueColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Renders `assets/images/trails/<id>_topo.jpeg` if bundled in the AssetManifest,
/// or falls back to a painted dark topographic contour canvas with the actual
/// route polyline & milestone stop dots under a readability scrim.
class TrailPosterBackdrop extends StatefulWidget {
  const TrailPosterBackdrop({
    super.key,
    required this.route,
    required this.points,
  });

  final TrailRoute route;
  final List<TrailTrackPoint> points;

  static Future<Set<String>>? _manifestKeysFuture;

  static Future<Set<String>> _loadManifestKeys() {
    return _manifestKeysFuture ??= () async {
      try {
        final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
        return manifest.listAssets().toSet();
      } catch (_) {
        return <String>{};
      }
    }();
  }

  @override
  State<TrailPosterBackdrop> createState() => _TrailPosterBackdropState();
}

class _TrailPosterBackdropState extends State<TrailPosterBackdrop> {
  bool _hasPosterAsset = false;

  @override
  void initState() {
    super.initState();
    _checkPoster();
  }

  @override
  void didUpdateWidget(covariant TrailPosterBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.route.posterAssetPath != widget.route.posterAssetPath) {
      _checkPoster();
    }
  }

  Future<void> _checkPoster() async {
    final keys = await TrailPosterBackdrop._loadManifestKeys();
    final has = keys.contains(widget.route.posterAssetPath);
    if (mounted && has != _hasPosterAsset) {
      setState(() => _hasPosterAsset = has);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_hasPosterAsset)
          Image.asset(
            widget.route.posterAssetPath,
            fit: BoxFit.cover,
            cacheWidth: 960,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          )
        else
          CustomPaint(
            painter: _TopoPosterPainter(
              route: widget.route,
              points: widget.points,
              isDark: isDark,
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.45, 1.0],
              colors: isDark
                  ? const [
                      Color(0xB8080E14),
                      Color(0x55080E14),
                      Color(0xF0080E14),
                    ]
                  : const [
                      Color(0xE8EFF4F6),
                      Color(0x99E7EEF1),
                      Color(0xF2EFF4F6),
                    ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TopoPosterPainter extends CustomPainter {
  const _TopoPosterPainter({
    required this.route,
    required this.points,
    required this.isDark,
  });

  final TrailRoute route;
  final List<TrailTrackPoint> points;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final contourPaint = Paint()
      ..color = (isDark ? TrailColors.hairline : AppTheme.lightBorderSubtle)
          .withValues(alpha: isDark ? 0.55 : 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // Subtle topographic contour arcs
    for (var i = 1; i <= 6; i++) {
      final r = size.width * (0.16 * i);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.width * 0.72, size.height * 0.46),
          width: r * 1.4,
          height: r * 0.75,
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
    final padY = size.height * 0.24;
    final drawW = math.max(10.0, size.width - padX * 2);
    final drawH = math.max(10.0, size.height - padY * 2);

    Offset toOffset(double lat, double lon) {
      final nx = (lon - minLon) / lonSpan;
      final ny = 1.0 - (lat - minLat) / latSpan;
      return Offset(padX + nx * drawW, padY + ny * drawH);
    }

    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final o = toOffset(pts[i].lat, pts[i].lon);
      if (i == 0) {
        path.moveTo(o.dx, o.dy);
      } else {
        path.lineTo(o.dx, o.dy);
      }
    }

    // Soft cyan glow + crisp route line
    canvas.drawPath(
      path,
      Paint()
        ..color = TrailColors.ukmoCyan.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = TrailColors.ukmoCyan.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Milestone stop dots
    final dotFill = Paint()..color = TrailColors.ukmoCyan;
    final dotHalo = Paint()
      ..color = (isDark ? TrailColors.abyssBg : Colors.white)
          .withValues(alpha: 0.9);
    for (final stop in route.stops) {
      final o = toOffset(stop.lat, stop.lon);
      canvas.drawCircle(o, 4.0, dotHalo);
      canvas.drawCircle(o, 2.5, dotFill);
    }
  }

  @override
  bool shouldRepaint(covariant _TopoPosterPainter oldDelegate) =>
      oldDelegate.route.id != route.id ||
      oldDelegate.points.length != points.length ||
      oldDelegate.isDark != isDark;
}
