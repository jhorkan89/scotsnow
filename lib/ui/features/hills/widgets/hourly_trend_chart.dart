import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/domain/use_cases/scottish_intelligence.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';

enum HourlyTrendMetric {
  temp('Temp °C'),
  freeze('Freeze m'),
  gusts('Gusts mph');

  const HourlyTrendMetric(this.label);
  final String label;
}

/// Interactive 24-hour trend chart with touch scrubbing and zero parent rebuilds.
class HourlyTrendChartCard extends StatefulWidget {
  const HourlyTrendChartCard({
    super.key,
    required this.hours,
    this.hill,
    this.forecast,
  });

  final List<HourlyForecastPoint> hours;
  final SkiHill? hill;
  final HillForecast? forecast;

  @override
  State<HourlyTrendChartCard> createState() => _HourlyTrendChartCardState();
}

class _HourlyTrendChartCardState extends State<HourlyTrendChartCard> {
  HourlyTrendMetric _metric = HourlyTrendMetric.temp;
  final ValueNotifier<int?> _scrubIndex = ValueNotifier<int?>(null);

  @override
  void dispose() {
    _scrubIndex.dispose();
    super.dispose();
  }

  void _updateScrub(double localX, double width) {
    if (widget.hours.isEmpty || width <= 0) return;
    final ratio = (localX / width).clamp(0.0, 1.0);
    final idx = (ratio * (widget.hours.length - 1)).round();
    if (_scrubIndex.value != idx) {
      _scrubIndex.value = idx;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.hours.isEmpty) return const SizedBox.shrink();

    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = switch (_metric) {
      HourlyTrendMetric.temp => AppTheme.iceCyan,
      HourlyTrendMetric.freeze => AppTheme.powderViolet,
      HourlyTrendMetric.gusts => AppTheme.amberWarn,
    };

    return AtmosphericGlassCard(
      glowColor: accent,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Next 24h Trend',
                  style: AppTheme.displayStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              Text(
                'Drag to inspect',
                style: AppTheme.bodyStyle(
                  fontSize: 11,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: HourlyTrendMetric.values.map((m) {
                final selected = _metric == m;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(m.label),
                    selected: selected,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _metric = m),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          ValueListenableBuilder<int?>(
            valueListenable: _scrubIndex,
            builder: (context, idx, _) {
              final pt = widget.hours[(idx ?? 0).clamp(0, widget.hours.length - 1)];
              final timeStr = DateFormat('HH:mm').format(pt.time);
              final tempStr = pt.baseTempC != null
                  ? '${pt.baseTempC!.toStringAsFixed(1)}°C'
                  : '--';
              final freezeStr = pt.freezingLevelM != null
                  ? '${pt.freezingLevelM!.round()}m'
                  : '--';
              final gustStr = pt.summitGustMph != null
                  ? '${pt.summitGustMph!.round()} mph'
                  : '--';
              return Text(
                '$timeStr • Base $tempStr • Freeze $freezeStr • Gust $gustStr • ${pt.snowfallCm.toStringAsFixed(1)} cm',
                style: AppTheme.telemetryStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                  color: idx != null ? colors.primary : colors.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
              );
            },
          ),
          const SizedBox(height: 10),
          if (_metric == HourlyTrendMetric.gusts &&
              widget.hill != null &&
              widget.forecast != null) ...[
            Builder(
              builder: (context) {
                final loading = ScottishIntelligence.evaluateWindLoading(
                  hill: widget.hill!,
                  forecast: widget.forecast!,
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.explore_outlined,
                        size: 14,
                        color: AppTheme.amberWarn,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          loading.summaryLine,
                          style: AppTheme.bodyStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
          LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) =>
                    _updateScrub(d.localPosition.dx, constraints.maxWidth),
                onHorizontalDragStart: (d) =>
                    _updateScrub(d.localPosition.dx, constraints.maxWidth),
                onHorizontalDragUpdate: (d) =>
                    _updateScrub(d.localPosition.dx, constraints.maxWidth),
                child: Container(
                  height: 124,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppTheme.abyssBg.withValues(alpha: 0.42)
                        : AppTheme.glacialSurfaceHigh.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.75),
                    ),
                  ),
                  child: ValueListenableBuilder<int?>(
                    valueListenable: _scrubIndex,
                    builder: (context, activeIndex, _) {
                      return CustomPaint(
                        size: Size(constraints.maxWidth, 124),
                        painter: _HourlyTrendPainter(
                          hours: widget.hours,
                          metric: _metric,
                          accent: accent,
                          activeIndex: activeIndex,
                          isDark: isDark,
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HourlyTrendPainter extends CustomPainter {
  const _HourlyTrendPainter({
    required this.hours,
    required this.metric,
    required this.accent,
    required this.activeIndex,
    required this.isDark,
  });

  final List<HourlyForecastPoint> hours;
  final HourlyTrendMetric metric;
  final Color accent;
  final int? activeIndex;
  final bool isDark;

  double? _valueOf(HourlyForecastPoint pt) {
    switch (metric) {
      case HourlyTrendMetric.temp:
        return pt.baseTempC;
      case HourlyTrendMetric.freeze:
        return pt.freezingLevelM;
      case HourlyTrendMetric.gusts:
        return pt.summitGustMph;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (hours.length < 2 || size.isEmpty) return;

    const padH = 12.0;
    const padV = 16.0;
    final chartW = size.width - padH * 2;
    final chartH = size.height - padV * 2;

    // 1. Baseline hourly snowfall bars.
    final maxSnow = math.max(
      2.0,
      hours.map((h) => h.snowfallCm).fold<double>(0.0, math.max),
    );
    final barW = (chartW / hours.length) * 0.52;
    final snowPaint = Paint()
      ..color = AppTheme.iceCyan.withValues(alpha: isDark ? 0.28 : 0.24);
    for (var i = 0; i < hours.length; i++) {
      final cm = hours[i].snowfallCm;
      if (cm <= 0) continue;
      final x = padH + (i / (hours.length - 1)) * chartW - barW / 2;
      final h = (cm / maxSnow).clamp(0.05, 1.0) * (chartH * 0.45);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, size.height - padV - h, barW, h),
          const Radius.circular(3),
        ),
        snowPaint,
      );
    }

    // 2. Metric line.
    final values = hours.map(_valueOf).whereType<double>().toList();
    if (values.isEmpty) return;
    final minV = values.reduce(math.min);
    final maxV = values.reduce(math.max);
    final span = math.max(1.0, maxV - minV);

    final linePath = Path();
    var started = false;
    final points = <Offset?>[];
    for (var i = 0; i < hours.length; i++) {
      final v = _valueOf(hours[i]);
      if (v == null) {
        points.add(null);
        continue;
      }
      final x = padH + (i / (hours.length - 1)) * chartW;
      final norm = (v - minV) / span;
      final y = padV + (1.0 - norm) * chartH;
      final pt = Offset(x, y);
      points.add(pt);
      if (!started) {
        linePath.moveTo(pt.dx, pt.dy);
        started = true;
      } else {
        linePath.lineTo(pt.dx, pt.dy);
      }
    }

    canvas.drawPath(
      linePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = accent,
    );

    // 3. Directional wind arrows along Gusts curve.
    if (metric == HourlyTrendMetric.gusts) {
      final arrowPaint = Paint()
        ..color = accent.withValues(alpha: 0.9)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      for (var i = 0; i < points.length; i += 3) {
        final pt = points[i];
        final dirDeg = hours[i].windDirectionDeg;
        if (pt == null || dirDeg == null) continue;
        // Meteorological wind_direction_10m is "from"; flow is +180 deg.
        final flowRad = ((dirDeg + 180) % 360) * math.pi / 180.0;
        final arrowY = (pt.dy - 11.0).clamp(8.0, size.height - 8.0);
        canvas.save();
        canvas.translate(pt.dx, arrowY);
        canvas.rotate(flowRad);
        canvas.drawLine(const Offset(0, 4), const Offset(0, -4), arrowPaint);
        canvas.drawLine(const Offset(0, -4), const Offset(-2.5, -1.2), arrowPaint);
        canvas.drawLine(const Offset(0, -4), const Offset(2.5, -1.2), arrowPaint);
        canvas.restore();
      }
    }

    // 4. Active scrub crosshair + dot.
    if (activeIndex != null &&
        activeIndex! >= 0 &&
        activeIndex! < points.length) {
      final pt = points[activeIndex!];
      if (pt != null) {
        canvas.drawLine(
          Offset(pt.dx, 8),
          Offset(pt.dx, size.height - 8),
          Paint()
            ..color = accent.withValues(alpha: 0.45)
            ..strokeWidth = 1.2,
        );
        canvas.drawCircle(
          pt,
          5.0,
          Paint()..color = accent,
        );
        canvas.drawCircle(
          pt,
          2.2,
          Paint()..color = isDark ? AppTheme.abyssBg : Colors.white,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HourlyTrendPainter oldDelegate) {
    return oldDelegate.hours != hours ||
        oldDelegate.metric != metric ||
        oldDelegate.accent != accent ||
        oldDelegate.activeIndex != activeIndex ||
        oldDelegate.isDark != isDark;
  }
}
