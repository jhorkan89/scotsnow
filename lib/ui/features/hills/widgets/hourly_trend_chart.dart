import 'dart:math' as math;

import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/domain/use_cases/scottish_intelligence.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/instrument_panel.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';

enum HourlyTrendMetric {
  temp('Temp °C'),
  freeze('Freeze m'),
  gusts('Gusts mph');

  const HourlyTrendMetric(this.label);
  final String label;
}

/// Interactive 24h / 7-Day trend chart with Y/X axes, threshold lines, and touch scrubbing.
class HourlyTrendChartCard extends StatefulWidget {
  const HourlyTrendChartCard({
    super.key,
    required this.hours,
    this.hours7d = const [],
    this.hill,
    this.forecast,
  });

  final List<HourlyForecastPoint> hours;
  final List<HourlyForecastPoint> hours7d;
  final SkiHill? hill;
  final HillForecast? forecast;

  @override
  State<HourlyTrendChartCard> createState() => _HourlyTrendChartCardState();
}

class _HourlyTrendChartCardState extends State<HourlyTrendChartCard> {
  HourlyTrendMetric _metric = HourlyTrendMetric.temp;
  bool _show7Days = false;
  final ValueNotifier<int?> _scrubIndex = ValueNotifier<int?>(null);

  List<HourlyForecastPoint> get _activeSeries =>
      (_show7Days && widget.hours7d.isNotEmpty) ? widget.hours7d : widget.hours;

  @override
  void dispose() {
    _scrubIndex.dispose();
    super.dispose();
  }

  void _updateScrub(double localX, double width) {
    final series = _activeSeries;
    if (series.isEmpty || width <= 0) return;
    const leftGutter = 40.0;
    const rightPad = 10.0;
    final chartW = math.max(1.0, width - leftGutter - rightPad);
    final ratio = ((localX - leftGutter) / chartW).clamp(0.0, 1.0);
    final idx = (ratio * (series.length - 1)).round();
    if (_scrubIndex.value != idx) {
      _scrubIndex.value = idx;
    }
  }

  @override
  Widget build(BuildContext context) {
    final series = _activeSeries;
    if (series.isEmpty) return const SizedBox.shrink();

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
                  _show7Days ? '7-Day Trend' : 'Next 24h Trend',
                  style: AppTheme.displayStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              if (widget.hours7d.isNotEmpty)
                SizedBox(
                  width: 148,
                  child: InstrumentSegmentedBar<bool>(
                    dense: true,
                    segments: const [
                      InstrumentSegment(value: false, label: '24h'),
                      InstrumentSegment(value: true, label: '7 Days'),
                    ],
                    selected: _show7Days,
                    onSelected: (v) {
                      setState(() {
                        _show7Days = v;
                        _scrubIndex.value = null;
                      });
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          InstrumentSegmentedBar<HourlyTrendMetric>(
            dense: true,
            segments: HourlyTrendMetric.values
                .map((m) => InstrumentSegment(value: m, label: m.label))
                .toList(),
            selected: _metric,
            onSelected: (m) => setState(() => _metric = m),
          ),
          const SizedBox(height: 10),
          ValueListenableBuilder<int?>(
            valueListenable: _scrubIndex,
            builder: (context, idx, _) {
              final pt = series[(idx ?? 0).clamp(0, series.length - 1)];
              final timeStr = _show7Days
                  ? intl.DateFormat('EEE HH:mm').format(pt.time)
                  : intl.DateFormat('HH:mm').format(pt.time);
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
                      const Icon(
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
                  height: 176,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppTheme.abyssBg.withValues(alpha: 0.42)
                        : AppTheme.glacialSurfaceHigh.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.75),
                    ),
                  ),
                  child: ValueListenableBuilder<int?>(
                    valueListenable: _scrubIndex,
                    builder: (context, activeIndex, _) {
                      return CustomPaint(
                        size: Size(constraints.maxWidth, 176),
                        painter: _HourlyTrendPainter(
                          hours: series,
                          metric: _metric,
                          accent: accent,
                          activeIndex: activeIndex,
                          isDark: isDark,
                          show7Days: _show7Days,
                          hill: widget.hill,
                          labelColor: colors.onSurfaceVariant,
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
    required this.show7Days,
    required this.hill,
    required this.labelColor,
  });

  final List<HourlyForecastPoint> hours;
  final HourlyTrendMetric metric;
  final Color accent;
  final int? activeIndex;
  final bool isDark;
  final bool show7Days;
  final SkiHill? hill;
  final Color labelColor;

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

    const leftGutter = 40.0;
    const rightPad = 10.0;
    const topPad = 26.0;
    const bottomAxisH = 22.0;
    final chartW = size.width - leftGutter - rightPad;
    final chartH = size.height - topPad - bottomAxisH;
    if (chartW <= 0 || chartH <= 0) return;

    // -1. Hourly WMO weather icons plotted along the top edge.
    if (show7Days) {
      var lastDay = -1;
      for (var i = 0; i < hours.length; i++) {
        final t = hours[i].time;
        if (t.day != lastDay && t.hour >= 11 && t.hour <= 14) {
          lastDay = t.day;
          final x = leftGutter + (i / (hours.length - 1)) * chartW;
          _drawWeatherIcon(canvas, hours[i].weatherCode, Offset(x - 6, 4));
        }
      }
    } else {
      for (var i = 0; i < hours.length; i += 3) {
        final x = leftGutter + (i / (hours.length - 1)) * chartW;
        _drawWeatherIcon(canvas, hours[i].weatherCode, Offset(x - 6, 4));
      }
    }

    // 0. Daytime lift-hour shading (09:00-16:00) in 7-Day mode.
    if (show7Days) {
      final shadePaint = Paint()
        ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.04);
      final stepW = chartW / (hours.length - 1);
      for (var i = 0; i < hours.length; i++) {
        final h = hours[i].time.hour;
        if (h >= 9 && h <= 16) {
          final x = leftGutter + i * stepW;
          canvas.drawRect(
            Rect.fromLTWH(x - stepW * 0.5, topPad, stepW, chartH),
            shadePaint,
          );
        }
      }
    }

    // 1. Metric bounds including critical thresholds.
    final values = hours.map(_valueOf).whereType<double>().toList();
    if (values.isEmpty) return;
    var minV = values.reduce(math.min);
    var maxV = values.reduce(math.max);
    if (metric == HourlyTrendMetric.temp) {
      minV = math.min(minV, -2.0);
      maxV = math.max(maxV, 2.0);
    } else if (metric == HourlyTrendMetric.gusts) {
      minV = math.min(minV, 10.0);
      maxV = math.max(maxV, 50.0);
    } else if (metric == HourlyTrendMetric.freeze && hill != null) {
      minV = math.min(minV, hill!.baseElevationM.toDouble() - 100);
      maxV = math.max(maxV, hill!.summitElevationM.toDouble() + 100);
    }
    final span = math.max(1.0, maxV - minV);

    double yForValue(double v) {
      final norm = ((v - minV) / span).clamp(0.0, 1.0);
      return topPad + (1.0 - norm) * chartH;
    }

    // 2. Y-axis scale labels + horizontal gridlines (4 ticks).
    final gridPaint = Paint()
      ..color = labelColor.withValues(alpha: 0.16)
      ..strokeWidth = 0.8;
    for (var step = 0; step <= 3; step++) {
      final frac = step / 3.0;
      final v = minV + span * frac;
      final y = topPad + (1.0 - frac) * chartH;
      canvas.drawLine(
        Offset(leftGutter, y),
        Offset(size.width - rightPad, y),
        gridPaint,
      );
      final label = switch (metric) {
        HourlyTrendMetric.temp => '${v.round()}°',
        HourlyTrendMetric.freeze => '${v.round()}m',
        HourlyTrendMetric.gusts => '${v.round()}',
      };
      _drawText(
        canvas,
        label,
        Offset(4, y - 6),
        width: leftGutter - 8,
        align: TextAlign.right,
      );
    }

    // 3. Critical riding threshold dashed lines.
    if (metric == HourlyTrendMetric.temp) {
      _drawDashedHorizontal(
        canvas,
        leftGutter,
        size.width - rightPad,
        yForValue(0.0),
        AppTheme.iceCyan.withValues(alpha: 0.65),
      );
    } else if (metric == HourlyTrendMetric.gusts) {
      _drawDashedHorizontal(
        canvas,
        leftGutter,
        size.width - rightPad,
        yForValue(45.0),
        AppTheme.crimsonAlert.withValues(alpha: 0.72),
      );
    } else if (metric == HourlyTrendMetric.freeze && hill != null) {
      _drawDashedHorizontal(
        canvas,
        leftGutter,
        size.width - rightPad,
        yForValue(hill!.baseElevationM.toDouble()),
        AppTheme.emeraldOpen.withValues(alpha: 0.6),
      );
      _drawDashedHorizontal(
        canvas,
        leftGutter,
        size.width - rightPad,
        yForValue(hill!.summitElevationM.toDouble()),
        AppTheme.amberWarn.withValues(alpha: 0.6),
      );
    }

    // 4. Baseline hourly snowfall bars.
    final maxSnow = math.max(
      2.0,
      hours.map((h) => h.snowfallCm).fold<double>(0.0, math.max),
    );
    final barW = math.max(1.5, (chartW / hours.length) * 0.52);
    final snowPaint = Paint()
      ..color = AppTheme.iceCyan.withValues(alpha: isDark ? 0.28 : 0.24);
    for (var i = 0; i < hours.length; i++) {
      final cm = hours[i].snowfallCm;
      if (cm <= 0) continue;
      final x = leftGutter + (i / (hours.length - 1)) * chartW - barW / 2;
      final h = (cm / maxSnow).clamp(0.05, 1.0) * (chartH * 0.42);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, topPad + chartH - h, barW, h),
          const Radius.circular(2),
        ),
        snowPaint,
      );
    }

    // 5. Smooth translucent area fill + Metric line.
    final linePath = Path();
    final areaPath = Path();
    var started = false;
    Offset? firstPt;
    Offset? lastPt;
    final points = <Offset?>[];
    for (var i = 0; i < hours.length; i++) {
      final v = _valueOf(hours[i]);
      if (v == null) {
        points.add(null);
        continue;
      }
      final x = leftGutter + (i / (hours.length - 1)) * chartW;
      final pt = Offset(x, yForValue(v));
      points.add(pt);
      if (!started) {
        linePath.moveTo(pt.dx, pt.dy);
        areaPath.moveTo(pt.dx, topPad + chartH);
        areaPath.lineTo(pt.dx, pt.dy);
        firstPt = pt;
        started = true;
      } else {
        linePath.lineTo(pt.dx, pt.dy);
        areaPath.lineTo(pt.dx, pt.dy);
      }
      lastPt = pt;
    }

    if (started && firstPt != null && lastPt != null) {
      areaPath.lineTo(lastPt.dx, topPad + chartH);
      areaPath.close();
      canvas.drawPath(
        areaPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accent.withValues(alpha: isDark ? 0.24 : 0.18),
              accent.withValues(alpha: 0.0),
            ],
          ).createShader(
            Rect.fromLTWH(leftGutter, topPad, chartW, chartH),
          ),
      );
    }

    canvas.drawPath(
      linePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = accent,
    );

    // 6. Directional wind arrows along Gusts curve.
    if (metric == HourlyTrendMetric.gusts) {
      final arrowPaint = Paint()
        ..color = accent.withValues(alpha: 0.9)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      final stride = show7Days ? math.max(6, hours.length ~/ 12) : 3;
      for (var i = 0; i < points.length; i += stride) {
        final pt = points[i];
        final dirDeg = hours[i].windDirectionDeg;
        if (pt == null || dirDeg == null) continue;
        final flowRad = ((dirDeg + 180) % 360) * math.pi / 180.0;
        final arrowY = (pt.dy - 10.0).clamp(topPad + 4, topPad + chartH - 4);
        canvas.save();
        canvas.translate(pt.dx, arrowY);
        canvas.rotate(flowRad);
        canvas.drawLine(const Offset(0, 4), const Offset(0, -4), arrowPaint);
        canvas.drawLine(const Offset(0, -4), const Offset(-2.5, -1.2), arrowPaint);
        canvas.drawLine(const Offset(0, -4), const Offset(2.5, -1.2), arrowPaint);
        canvas.restore();
      }
    }

    // 7. X-axis labels.
    if (show7Days) {
      var lastDay = -1;
      for (var i = 0; i < hours.length; i++) {
        final t = hours[i].time;
        if (t.day != lastDay) {
          lastDay = t.day;
          final x = leftGutter + (i / (hours.length - 1)) * chartW;
          if (x < size.width - rightPad - 24) {
            _drawText(
              canvas,
              intl.DateFormat('EEE').format(t),
              Offset(x, topPad + chartH + 5),
              width: 34,
              align: TextAlign.left,
            );
          }
        }
      }
    } else {
      final indices = [
        0,
        hours.length ~/ 4,
        hours.length ~/ 2,
        (hours.length * 3) ~/ 4,
        hours.length - 1,
      ];
      for (final idx in indices) {
        if (idx < 0 || idx >= hours.length) continue;
        final x = leftGutter + (idx / (hours.length - 1)) * chartW;
        _drawText(
          canvas,
          intl.DateFormat('HH:mm').format(hours[idx].time),
          Offset((x - 16).clamp(leftGutter, size.width - rightPad - 32), topPad + chartH + 5),
          width: 34,
          align: TextAlign.center,
        );
      }
    }

    // 8. Active scrub crosshair + dot.
    if (activeIndex != null &&
        activeIndex! >= 0 &&
        activeIndex! < points.length) {
      final pt = points[activeIndex!];
      if (pt != null) {
        canvas.drawLine(
          Offset(pt.dx, topPad),
          Offset(pt.dx, topPad + chartH),
          Paint()
            ..color = accent.withValues(alpha: 0.45)
            ..strokeWidth = 1.2,
        );
        canvas.drawCircle(pt, 5.0, Paint()..color = accent);
        canvas.drawCircle(
          pt,
          2.2,
          Paint()..color = isDark ? AppTheme.abyssBg : Colors.white,
        );
      }
    }
  }

  void _drawDashedHorizontal(
    Canvas canvas,
    double startX,
    double endX,
    double y,
    Color color,
  ) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.1;
    var x = startX;
    while (x < endX) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 5.0, endX), y),
        paint,
      );
      x += 9.0;
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset, {
    required double width,
    required TextAlign align,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: labelColor.withValues(alpha: 0.85),
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
    )..layout(minWidth: width, maxWidth: width);
    tp.paint(canvas, offset);
  }

  void _drawWeatherIcon(Canvas canvas, int? code, Offset offset) {
    final condition = WmoWeatherCondition.fromCode(code);
    final icon = StatusPill.iconForWmoCondition(condition);
    final iconColor = switch (condition) {
      WmoWeatherCondition.clear => AppTheme.amberWarn,
      WmoWeatherCondition.snow => AppTheme.iceCyan,
      WmoWeatherCondition.rain || WmoWeatherCondition.sleet => AppTheme.iceCyan,
      _ => labelColor.withValues(alpha: 0.85),
    };
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: 12,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: iconColor,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _HourlyTrendPainter oldDelegate) {
    return oldDelegate.hours != hours ||
        oldDelegate.metric != metric ||
        oldDelegate.accent != accent ||
        oldDelegate.activeIndex != activeIndex ||
        oldDelegate.isDark != isDark ||
        oldDelegate.show7Days != show7Days ||
        oldDelegate.hill != hill;
  }
}
