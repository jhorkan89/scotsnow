import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/trail_models.dart';
import '../../../core/theme/app_theme.dart';
import 'trail_theme.dart';

/// Smooth scrubbable Elevation Profile coloured along the track by Underfoot State,
/// with Y-axis elevation ticks, horizontal gridlines, vertical stage dividers,
/// and conditional dashed `Clag` / `0°C` lines when near/below the route high point.
class TrailElevationChart extends StatelessWidget {
  const TrailElevationChart({
    super.key,
    required this.points,
    required this.pointUnderfoot,
    required this.stageDistanceKms,
    required this.scrubFraction,
    required this.onScrubChanged,
    required this.clagAltitudeM,
    required this.freezingLevelM,
    required this.highPointM,
  });

  final List<TrailTrackPoint> points;
  final List<UnderfootState> pointUnderfoot;
  final List<double> stageDistanceKms;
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
    final showClag = clagAltitudeM <= (highPointM + 180.0);
    final showFreezing = freezingLevelM <= (highPointM + 200.0);

    return Container(
      key: const ValueKey('trail_elevation_chart'),
      height: 146,
      decoration: BoxDecoration(
        color: isDark ? TrailColors.abyssBg : AppTheme.glacialSurfaceHigh,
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
                      pointUnderfoot: pointUnderfoot,
                      stageDistanceKms: stageDistanceKms,
                      scrubFraction: scrubFraction,
                      clagAltitudeM: showClag ? clagAltitudeM : null,
                      freezingLevelM: showFreezing ? freezingLevelM : null,
                      isDark: isDark,
                    ),
                  ),
                ),
                if (showClag || showFreezing)
                  Positioned(
                    top: 6,
                    right: 8,
                    child: Wrap(
                      spacing: 6,
                      children: [
                        if (showClag)
                          _LegendPill(
                            label: 'Clag ${clagAltitudeM.round()}m',
                            color: TrailColors.amberWarn,
                          ),
                        if (showFreezing)
                          _LegendPill(
                            label: '0°C ${freezingLevelM.round()}m',
                            color: TrailColors.freezingIceBlue,
                          ),
                      ],
                    ),
                  ),
                Positioned(
                  bottom: 4,
                  right: 8,
                  child: Text(
                    'Scrub track',
                    style: TrailTypography.mono(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant
                          .withValues(alpha: 0.72),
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
        color: TrailColors.abyssBg.withValues(alpha: 0.84),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Text(
        label,
        style: TrailTypography.mono(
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
    required this.pointUnderfoot,
    required this.stageDistanceKms,
    required this.scrubFraction,
    required this.clagAltitudeM,
    required this.freezingLevelM,
    required this.isDark,
  });

  final List<TrailTrackPoint> points;
  final List<UnderfootState> pointUnderfoot;
  final List<double> stageDistanceKms;
  final double scrubFraction;
  final double? clagAltitudeM;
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
    final chartMin = math.max(0.0, (minEle / 50.0).floor() * 50.0);
    final rawMax = math.max(maxEle + 60.0, 200.0);
    final tickStep = rawMax <= 500
        ? 100
        : (rawMax <= 1000 ? 200 : 400);
    final chartMax = (rawMax / tickStep).ceil() * tickStep.toDouble();
    final spanEle = math.max(50.0, chartMax - chartMin);
    final totalKm = math.max(0.01, points.last.cumulativeKm);

    const leftPad = 36.0;
    const rightPad = 8.0;
    final plotW = math.max(10.0, size.width - leftPad - rightPad);

    double xForKm(double km) =>
        leftPad + ((km / totalKm).clamp(0.0, 1.0) * plotW);

    double yForEle(double ele) {
      final t = ((ele - chartMin) / spanEle).clamp(0.0, 1.0);
      return size.height - 14.0 - t * (size.height - 30.0);
    }

    // 1. Horizontal gridlines + Y-axis elevation ticks
    final gridPaint = Paint()
      ..color = TrailColors.hairline.withValues(alpha: 0.7)
      ..strokeWidth = 0.8;
    for (var ele = chartMin; ele <= chartMax; ele += tickStep) {
      final y = yForEle(ele);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width - rightPad, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: '${ele.round()}m',
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w600,
            color: isDark ? const Color(0xFF94A8B8) : const Color(0xFF4F6472),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(4, y - tp.height / 2));
    }

    // 2. Vertical stage dividers
    final divPaint = Paint()
      ..color = TrailColors.hairline.withValues(alpha: 0.85)
      ..strokeWidth = 1.0;
    for (final stageKm in stageDistanceKms) {
      if (stageKm <= 0.2 || stageKm >= totalKm - 0.2) continue;
      final sx = xForKm(stageKm);
      canvas.drawLine(Offset(sx, 10), Offset(sx, size.height - 14), divPaint);
    }

    // 3. Subtle gradient fill under elevation curve
    final fillPath = Path()..moveTo(leftPad, size.height - 14.0);
    for (var i = 0; i < points.length; i++) {
      fillPath.lineTo(
        xForKm(points[i].cumulativeKm),
        yForEle(points[i].eleM),
      );
    }
    fillPath
      ..lineTo(xForKm(totalKm), size.height - 14.0)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            TrailColors.ukmoCyan.withValues(alpha: 0.24),
            TrailColors.ukmoCyan.withValues(alpha: 0.02),
          ],
        ).createShader(Offset.zero & size),
    );

    // 4. Smooth elevation line coloured along the track by Underfoot State
    for (var i = 1; i < points.length; i++) {
      final p1 = Offset(
        xForKm(points[i - 1].cumulativeKm),
        yForEle(points[i - 1].eleM),
      );
      final p2 = Offset(
        xForKm(points[i].cumulativeKm),
        yForEle(points[i].eleM),
      );
      final uf = i < pointUnderfoot.length
          ? pointUnderfoot[i]
          : UnderfootState.damp;
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = TrailColors.forUnderfoot(uf, isDark: isDark)
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      );
    }

    // 5. Conditional Clag & 0°C Freezing Level lines
    if (clagAltitudeM != null) {
      final clagY = yForEle(clagAltitudeM!);
      _drawDashedLine(
        canvas,
        xStart: leftPad,
        xEnd: size.width - rightPad,
        y: clagY,
        color: TrailColors.amberWarn.withValues(alpha: 0.85),
      );
    }
    if (freezingLevelM != null) {
      final freezeY = yForEle(freezingLevelM!);
      _drawDashedLine(
        canvas,
        xStart: leftPad,
        xEnd: size.width - rightPad,
        y: freezeY,
        color: TrailColors.freezingIceBlue.withValues(alpha: 0.9),
      );
    }

    // 6. Scrubber hairline + glowing dot
    final targetKm = scrubFraction.clamp(0.0, 1.0) * totalKm;
    final scrubX = xForKm(targetKm);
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
      Offset(scrubX, 6),
      Offset(scrubX, size.height - 10),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.6)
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
    required double xStart,
    required double xEnd,
    required double y,
    required Color color,
  }) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    var x = xStart;
    while (x < xEnd) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 5.0, xEnd), y),
        paint,
      );
      x += 9.0;
    }
  }

  @override
  bool shouldRepaint(covariant _ElevationChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.pointUnderfoot != pointUnderfoot ||
        oldDelegate.scrubFraction != scrubFraction ||
        oldDelegate.clagAltitudeM != clagAltitudeM ||
        oldDelegate.freezingLevelM != freezingLevelM ||
        oldDelegate.isDark != isDark;
  }
}
