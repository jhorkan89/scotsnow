import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/trail_models.dart';
import '../../../core/theme/app_theme.dart';
import 'trail_theme.dart';

/// Scrubbable Elevation Profile with dashed Cloud Base / Clag ceiling
/// (translucent cloud fill above it) and icy-blue dashed 0°C Freezing Level
/// when freezing level drops within 300m of the route's high point.
class TrailElevationChart extends StatelessWidget {
  const TrailElevationChart({
    super.key,
    required this.points,
    required this.scrubFraction,
    required this.onScrubChanged,
    required this.clagAltitudeM,
    required this.freezingLevelM,
    required this.highPointM,
  });

  final List<TrailTrackPoint> points;
  final double scrubFraction;
  final ValueChanged<double> onScrubChanged;
  final double clagAltitudeM;
  final double freezingLevelM;
  final int highPointM;

  void _handleLocalDx(double dx, double width) {
    if (width <= 0) return;
    onScrubChanged((dx / width).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = TrailColors.border(context);
    final showFreezingLine = freezingLevelM <= (highPointM + 300.0);

    return Container(
      key: const ValueKey('trail_elevation_chart'),
      height: 138,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0A1118) : AppTheme.glacialSurfaceHigh,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) =>
                _handleLocalDx(d.localPosition.dx, constraints.maxWidth),
            onHorizontalDragStart: (d) =>
                _handleLocalDx(d.localPosition.dx, constraints.maxWidth),
            onHorizontalDragUpdate: (d) =>
                _handleLocalDx(d.localPosition.dx, constraints.maxWidth),
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _ElevationChartPainter(
                      points: points,
                      scrubFraction: scrubFraction,
                      clagAltitudeM: clagAltitudeM,
                      freezingLevelM: showFreezingLine ? freezingLevelM : null,
                      isDark: isDark,
                    ),
                  ),
                ),
                Positioned(
                  top: 6,
                  left: 10,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      _LegendPill(
                        label: 'Clag ${clagAltitudeM.round()}m',
                        color: TrailColors.amberWarn,
                      ),
                      if (showFreezingLine)
                        _LegendPill(
                          label: '0°C ${freezingLevelM.round()}m',
                          color: TrailColors.freezingIceBlue,
                        ),
                    ],
                  ),
                ),
                Positioned(
                  bottom: 5,
                  right: 8,
                  child: Text(
                    'Drag to scrub',
                    style: AppTheme.telemetryStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant
                          .withValues(alpha: 0.75),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _LegendPill extends StatelessWidget {
  const _LegendPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: TrailColors.abyssBg.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Text(
        label,
        style: AppTheme.telemetryStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _ElevationChartPainter extends CustomPainter {
  const _ElevationChartPainter({
    required this.points,
    required this.scrubFraction,
    required this.clagAltitudeM,
    required this.freezingLevelM,
    required this.isDark,
  });

  final List<TrailTrackPoint> points;
  final double scrubFraction;
  final double clagAltitudeM;
  final double? freezingLevelM;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || points.length < 2) return;

    var minEle = points.first.eleM;
    var maxEle = points.first.eleM;
    for (final p in points) {
      if (p.eleM < minEle) minEle = p.eleM;
      if (p.eleM > maxEle) maxEle = p.eleM;
    }
    final chartMin = math.max(0.0, minEle - 40.0);
    final chartMax = math.max(
      maxEle + 120.0,
      math.max(clagAltitudeM + 60.0, (freezingLevelM ?? 0.0) + 60.0),
    );
    final spanEle = math.max(50.0, chartMax - chartMin);
    final totalKm = math.max(0.01, points.last.cumulativeKm);

    double yForEle(double ele) {
      final t = ((ele - chartMin) / spanEle).clamp(0.0, 1.0);
      return size.height - 14.0 - t * (size.height - 32.0);
    }

    // 1. Translucent cloud fill above Clag ceiling
    final clagY = yForEle(clagAltitudeM);
    if (clagY > 0) {
      canvas.drawRect(
        Rect.fromLTRB(0, 0, size.width, clagY),
        Paint()
          ..color = (isDark ? Colors.white : TrailColors.hairline)
              .withValues(alpha: isDark ? 0.08 : 0.06),
      );
    }

    // 2. Terrain fill & ridge line
    final fillPath = Path()..moveTo(0, size.height);
    final linePath = Path();
    for (var i = 0; i < points.length; i++) {
      final x = (points[i].cumulativeKm / totalKm) * size.width;
      final y = yForEle(points[i].eleM);
      fillPath.lineTo(x, y);
      if (i == 0) {
        linePath.moveTo(x, y);
      } else {
        linePath.lineTo(x, y);
      }
    }
    fillPath
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            TrailColors.ukmoCyan.withValues(alpha: 0.30),
            TrailColors.ukmoCyan.withValues(alpha: 0.04),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      linePath,
      Paint()
        ..color = TrailColors.ukmoCyan
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // 3. Dashed Cloud Base / Clag line
    _drawDashedLine(
      canvas,
      y: clagY,
      width: size.width,
      color: TrailColors.amberWarn.withValues(alpha: 0.85),
    );

    // 4. Optional icy-blue dashed 0°C Freezing Level line
    if (freezingLevelM != null) {
      final freezeY = yForEle(freezingLevelM!);
      _drawDashedLine(
        canvas,
        y: freezeY,
        width: size.width,
        color: TrailColors.freezingIceBlue.withValues(alpha: 0.9),
      );
    }

    // 5. Scrubber hairline + glowing position dot
    final scrubX = (scrubFraction.clamp(0.0, 1.0) * size.width);
    final targetKm = scrubFraction.clamp(0.0, 1.0) * totalKm;
    var scrubEle = points.first.eleM;
    for (var i = 1; i < points.length; i++) {
      if (points[i].cumulativeKm >= targetKm) {
        final a = points[i - 1];
        final b = points[i];
        final span = math.max(1e-6, b.cumulativeKm - a.cumulativeKm);
        final t = ((targetKm - a.cumulativeKm) / span).clamp(0.0, 1.0);
        scrubEle = a.eleM + (b.eleM - a.eleM) * t;
        break;
      }
    }
    final scrubY = yForEle(scrubEle);

    canvas.drawLine(
      Offset(scrubX, 0),
      Offset(scrubX, size.height),
      Paint()
        ..color = Colors.white.withValues(alpha: isDark ? 0.55 : 0.45)
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(
      Offset(scrubX, scrubY),
      7.0,
      Paint()..color = TrailColors.ukmoCyan.withValues(alpha: 0.30),
    );
    canvas.drawCircle(
      Offset(scrubX, scrubY),
      4.0,
      Paint()..color = TrailColors.ukmoCyan,
    );
  }

  void _drawDashedLine(
    Canvas canvas, {
    required double y,
    required double width,
    required Color color,
  }) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    var x = 0.0;
    while (x < width) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 5.0, width), y),
        paint,
      );
      x += 9.0;
    }
  }

  @override
  bool shouldRepaint(covariant _ElevationChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.scrubFraction != scrubFraction ||
        oldDelegate.clagAltitudeM != clagAltitudeM ||
        oldDelegate.freezingLevelM != freezingLevelM ||
        oldDelegate.isDark != isDark;
  }
}
