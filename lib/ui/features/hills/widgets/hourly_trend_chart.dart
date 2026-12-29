import 'dart:math' as math;

import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/domain/use_cases/scottish_intelligence.dart';
import 'package:scotsnow/domain/use_cases/wind_direction_helper.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/instrument_panel.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';
import 'package:scotsnow/ui/core/widgets/wind_direction_badge.dart';

enum HourlyTrendMetric {
  temp('Temp °C'),
  freeze('Freeze m'),
  gusts('Gusts mph');

  const HourlyTrendMetric(this.label);
  final String label;
}

/// Interactive 24h / 7-Day Slopes-elevation trend chart with exact 0°C Y-axis
/// alignment, circular wind-direction badges, per-resort wind-hold line, and
/// touch scrubbing.
class HourlyTrendChartCard extends StatefulWidget {
  const HourlyTrendChartCard({
    super.key,
    required this.hours,
    this.hours7d = const [],
    this.hill,
    this.forecast,
    this.useCombinedDesktopChart,
  });

  final List<HourlyForecastPoint> hours;
  final List<HourlyForecastPoint> hours7d;
  final SkiHill? hill;
  final HillForecast? forecast;
  final bool? useCombinedDesktopChart;

  /// Snaps temperature Y-axis bounds to clean integer multiples so `0.0°`
  /// ALWAYS lands on an exact Y-axis tick and aligns with the dashed `0°` line.
  static ({double minV, double maxV, List<double> ticks}) computeTempAxisBounds(
    List<double> values,
  ) {
    final rawMin = values.isEmpty ? -2.0 : math.min(values.reduce(math.min), -2.0);
    final rawMax = values.isEmpty ? 2.0 : math.max(values.reduce(math.max), 2.0);
    final rawSpan = rawMax - rawMin;

    final int step = rawSpan <= 8
        ? 2
        : (rawSpan <= 15 ? 3 : (rawSpan <= 24 ? 4 : 5));

    final minTick = (rawMin / step).floor() * step;
    final maxTick = (rawMax / step).ceil() * step;
    final ticks = <double>[];
    for (var t = minTick; t <= maxTick; t += step) {
      ticks.add(t.toDouble());
    }
    if (!ticks.contains(0.0)) {
      ticks.add(0.0);
      ticks.sort();
    }
    return (
      minV: minTick.toDouble(),
      maxV: maxTick.toDouble(),
      ticks: ticks,
    );
  }

  @override
  State<HourlyTrendChartCard> createState() => _HourlyTrendChartCardState();
}

class _HourlyTrendChartCardState extends State<HourlyTrendChartCard> {
  HourlyTrendMetric _metric = HourlyTrendMetric.temp;
  bool _show7Days = false;
  bool _showTemp = true;
  bool _showGusts = true;
  bool _showFreeze = true;
  final ValueNotifier<int?> _scrubIndex = ValueNotifier<int?>(null);

  List<HourlyForecastPoint> get _activeSeries =>
      (_show7Days && widget.hours7d.isNotEmpty) ? widget.hours7d : widget.hours;

  @override
  void dispose() {
    _scrubIndex.dispose();
    super.dispose();
  }

  void _updateScrub(double localX, double width, {required bool isDesktop}) {
    final series = _activeSeries;
    if (series.isEmpty || width <= 0) return;
    final leftGutter = isDesktop ? 44.0 : 40.0;
    final rightPad = isDesktop ? 46.0 : 12.0;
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

    final isDesktop = widget.useCombinedDesktopChart ??
        MediaQuery.sizeOf(context).width >= 900.0;
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tempColor = AppTheme.heavySnowColor(isDark);
    final gustColor = AppTheme.amberSemantic(isDark);
    const freezeColor = AppTheme.powderViolet;
    final accent = isDesktop
        ? tempColor
        : switch (_metric) {
            HourlyTrendMetric.temp => tempColor,
            HourlyTrendMetric.freeze => freezeColor,
            HourlyTrendMetric.gusts => gustColor,
          };

    final chartHeight =
        isDesktop ? 240.0 : (_metric == HourlyTrendMetric.gusts ? 190.0 : 178.0);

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
                  width: isDesktop ? 140 : 148,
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
          if (isDesktop)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _SeriesLegendToggle(
                  key: const ValueKey('legend_toggle_temp'),
                  label: 'Temp °C (L)',
                  color: tempColor,
                  active: _showTemp,
                  onTap: () => setState(() => _showTemp = !_showTemp),
                ),
                _SeriesLegendToggle(
                  key: const ValueKey('legend_toggle_gusts'),
                  label: 'Gusts mph (R)',
                  color: gustColor,
                  active: _showGusts,
                  onTap: () => setState(() => _showGusts = !_showGusts),
                ),
                _SeriesLegendToggle(
                  key: const ValueKey('legend_toggle_freeze'),
                  label: 'Freeze m',
                  color: freezeColor,
                  active: _showFreeze,
                  dashed: true,
                  onTap: () => setState(() => _showFreeze = !_showFreeze),
                ),
              ],
            )
          else
            InstrumentSegmentedBar<HourlyTrendMetric>(
              key: const ValueKey('hourly_mobile_metric_bar'),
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
              final slopesTemp = pt.slopesTempC;
              final tempStr = slopesTemp != null
                  ? '${slopesTemp.toStringAsFixed(1)}°C'
                  : '--';
              final freezeStr = pt.freezingLevelM != null
                  ? '${pt.freezingLevelM!.round()}m'
                  : '--';
              final gustText = WindDirectionHelper.formatInlineWind(
                pt.slopesGustMph,
                pt.slopesWindDirDeg,
              );
              return Text(
                '$timeStr • Slopes $tempStr • Freeze $freezeStr • Gust $gustText • ${pt.snowfallCm.toStringAsFixed(1)} cm',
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
          if ((isDesktop ? _showGusts : _metric == HourlyTrendMetric.gusts) &&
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
                        color: gustColor,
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
                onTapDown: (d) => _updateScrub(
                  d.localPosition.dx,
                  constraints.maxWidth,
                  isDesktop: isDesktop,
                ),
                onHorizontalDragStart: (d) => _updateScrub(
                  d.localPosition.dx,
                  constraints.maxWidth,
                  isDesktop: isDesktop,
                ),
                onHorizontalDragUpdate: (d) => _updateScrub(
                  d.localPosition.dx,
                  constraints.maxWidth,
                  isDesktop: isDesktop,
                ),
                child: Container(
                  key: isDesktop
                      ? const ValueKey('hourly_combined_desktop_chart')
                      : null,
                  height: chartHeight,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0C161F)
                        : AppTheme.glacialSurfaceHigh,
                    borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.8),
                    ),
                  ),
                  child: ValueListenableBuilder<int?>(
                    valueListenable: _scrubIndex,
                    builder: (context, activeIndex, _) {
                      return CustomPaint(
                        size: Size(
                          constraints.maxWidth,
                          chartHeight,
                        ),
                        painter: isDesktop
                            ? _CombinedDesktopTrendPainter(
                                hours: series,
                                showTemp: _showTemp,
                                showGusts: _showGusts,
                                showFreeze: _showFreeze,
                                tempColor: tempColor,
                                gustColor: gustColor,
                                freezeColor: freezeColor,
                                activeIndex: activeIndex,
                                isDark: isDark,
                                show7Days: _show7Days,
                                hill: widget.hill,
                                labelColor: colors.onSurfaceVariant,
                              )
                            : _HourlyTrendPainter(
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

class _SeriesLegendToggle extends StatelessWidget {
  const _SeriesLegendToggle({
    super.key,
    required this.label,
    required this.color,
    required this.active,
    required this.onTap,
    this.dashed = false,
  });

  final String label;
  final Color color;
  final bool active;
  final VoidCallback onTap;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveColor = active ? color : colors.onSurfaceVariant;

    return Material(
      color: active
          ? color.withValues(alpha: isDark ? 0.14 : 0.10)
          : colors.surfaceContainerHighest.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(AppTheme.controlRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.controlRadius),
            border: Border.all(
              color: active
                  ? color.withValues(alpha: 0.55)
                  : colors.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dashed)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 5, height: 2, color: effectiveColor),
                    const SizedBox(width: 2),
                    Container(width: 5, height: 2, color: effectiveColor),
                  ],
                )
              else
                Container(
                  width: 12,
                  height: 2.5,
                  decoration: BoxDecoration(
                    color: effectiveColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              const SizedBox(width: 6),
              Text(
                label,
                style: AppTheme.telemetryStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: active ? colors.onSurface : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CombinedDesktopTrendPainter extends CustomPainter {
  const _CombinedDesktopTrendPainter({
    required this.hours,
    required this.showTemp,
    required this.showGusts,
    required this.showFreeze,
    required this.tempColor,
    required this.gustColor,
    required this.freezeColor,
    required this.activeIndex,
    required this.isDark,
    required this.show7Days,
    required this.hill,
    required this.labelColor,
  });

  final List<HourlyForecastPoint> hours;
  final bool showTemp;
  final bool showGusts;
  final bool showFreeze;
  final Color tempColor;
  final Color gustColor;
  final Color freezeColor;
  final int? activeIndex;
  final bool isDark;
  final bool show7Days;
  final SkiHill? hill;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (hours.length < 2 || size.isEmpty) return;

    const leftGutter = 44.0;
    const rightPad = 46.0;
    const topPad = 26.0;
    const bottomAxisH = 22.0;
    final chartW = size.width - leftGutter - rightPad;
    final chartH = size.height - topPad - bottomAxisH;
    if (chartW <= 0 || chartH <= 0) return;

    // 1. Top WMO weather icons.
    if (show7Days) {
      var lastDay = -1;
      for (var i = 0; i < hours.length; i++) {
        final t = hours[i].time;
        if (t.day != lastDay && t.hour >= 11 && t.hour <= 14) {
          lastDay = t.day;
          final x = leftGutter + (i / (hours.length - 1)) * chartW;
          _paintWeatherIcon(
            canvas,
            hours[i].weatherCode,
            Offset(x - 6, 4),
            isDark: isDark,
            labelColor: labelColor,
          );
        }
      }
    } else {
      for (var i = 0; i < hours.length; i += 3) {
        final x = leftGutter + (i / (hours.length - 1)) * chartW;
        _paintWeatherIcon(
          canvas,
          hours[i].weatherCode,
          Offset(x - 6, 4),
          isDark: isDark,
          labelColor: labelColor,
        );
      }
    }

    // 2. Daytime 09:00-16:00 shading in 7-Day mode.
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

    // 3. Left Y-axis: Temp °C bounds.
    final tempValues = hours.map((h) => h.slopesTempC).whereType<double>().toList();
    final tempBounds = HourlyTrendChartCard.computeTempAxisBounds(tempValues);
    final tempSpan = math.max(1.0, tempBounds.maxV - tempBounds.minV);
    double yForTemp(double v) {
      final norm = ((v - tempBounds.minV) / tempSpan).clamp(0.0, 1.0);
      return topPad + (1.0 - norm) * chartH;
    }

    // 4. Right Y-axis: Gusts mph bounds.
    final gustValues = hours.map((h) => h.slopesGustMph).whereType<double>().toList();
    final windHoldMph = (hill?.windHoldMph ?? 45).toDouble();
    final rawMaxGust = gustValues.isEmpty ? 30.0 : gustValues.reduce(math.max);
    final maxGustCeil = (((math.max(rawMaxGust, windHoldMph + 8.0)) / 10.0).ceil() * 10)
        .toDouble();
    const minGust = 0.0;
    final gustTicks = [
      for (var i = 0; i <= 3; i++) minGust + (maxGustCeil - minGust) * (i / 3.0),
    ];
    double yForGust(double v) {
      final norm = ((v - minGust) / math.max(1.0, maxGustCeil - minGust))
          .clamp(0.0, 1.0);
      return topPad + (1.0 - norm) * chartH;
    }

    // 5. Freeze level bounds (muted band & dashed line).
    final freezeValues =
        hours.map((h) => h.freezingLevelM).whereType<double>().toList();
    var minFreeze = freezeValues.isEmpty ? 400.0 : freezeValues.reduce(math.min);
    var maxFreeze = freezeValues.isEmpty ? 1200.0 : freezeValues.reduce(math.max);
    if (hill != null) {
      minFreeze = math.min(minFreeze, hill!.baseElevationM.toDouble() - 100);
      maxFreeze = math.max(maxFreeze, hill!.summitElevationM.toDouble() + 100);
    }
    final freezeSpan = math.max(1.0, maxFreeze - minFreeze);
    double yForFreeze(double v) {
      final norm = ((v - minFreeze) / freezeSpan).clamp(0.0, 1.0);
      return topPad + (1.0 - norm) * chartH;
    }

    // 6. Horizontal gridlines & Left Temp labels.
    final gridPaint = Paint()
      ..color = labelColor.withValues(alpha: 0.16)
      ..strokeWidth = 0.8;
    for (final t in tempBounds.ticks) {
      final y = yForTemp(t);
      canvas.drawLine(
        Offset(leftGutter, y),
        Offset(size.width - rightPad, y),
        gridPaint,
      );
      _paintText(
        canvas,
        '${t.round()}°',
        Offset(4, y - 6),
        width: leftGutter - 10,
        align: TextAlign.right,
        color: showTemp ? tempColor.withValues(alpha: 0.9) : labelColor,
      );
    }

    // Right Gust labels.
    for (final g in gustTicks) {
      final y = yForGust(g);
      _paintText(
        canvas,
        '${g.round()} mph',
        Offset(size.width - rightPad + 4, y - 6),
        width: rightPad - 8,
        align: TextAlign.left,
        color: showGusts ? gustColor.withValues(alpha: 0.9) : labelColor,
      );
    }

    // 7. Critical reference lines: 0°C & Wind Hold.
    if (showTemp) {
      _paintDashedHorizontal(
        canvas,
        leftGutter,
        size.width - rightPad,
        yForTemp(0.0),
        tempColor.withValues(alpha: 0.60),
      );
    }
    if (showGusts) {
      final holdY = yForGust(windHoldMph);
      final holdColor = AppTheme.crimsonSemantic(isDark);
      _paintDashedHorizontal(
        canvas,
        leftGutter,
        size.width - rightPad,
        holdY,
        holdColor.withValues(alpha: 0.72),
      );
      final holdTp = TextPainter(
        text: TextSpan(
          text: '${windHoldMph.round()} mph Hold',
          style: TextStyle(
            fontSize: 9.0,
            fontWeight: FontWeight.w800,
            color: holdColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      holdTp.paint(
        canvas,
        Offset(
          size.width - rightPad - holdTp.width - 4,
          (holdY - 12).clamp(topPad + 2, topPad + chartH - 12),
        ),
      );
    }

    // 8. Baseline hourly snowfall bars.
    final maxSnow = math.max(
      2.0,
      hours.map((h) => h.snowfallCm).fold<double>(0.0, math.max),
    );
    final barW = math.max(1.5, (chartW / hours.length) * 0.48);
    final snowPaint = Paint()
      ..color = tempColor.withValues(alpha: isDark ? 0.24 : 0.18);
    for (var i = 0; i < hours.length; i++) {
      final cm = hours[i].snowfallCm;
      if (cm <= 0) continue;
      final x = leftGutter + (i / (hours.length - 1)) * chartW - barW / 2;
      final h = (cm / maxSnow).clamp(0.05, 1.0) * (chartH * 0.35);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, topPad + chartH - h, barW, h),
          const Radius.circular(2),
        ),
        snowPaint,
      );
    }

    // 9. Freeze level muted band & dashed line.
    final freezePoints = <Offset?>[];
    if (showFreeze && freezeValues.isNotEmpty) {
      final freezePath = Path();
      final freezeArea = Path();
      Offset? firstF;
      Offset? lastF;
      for (var i = 0; i < hours.length; i++) {
        final f = hours[i].freezingLevelM;
        if (f == null) {
          freezePoints.add(null);
          continue;
        }
        final x = leftGutter + (i / (hours.length - 1)) * chartW;
        final pt = Offset(x, yForFreeze(f));
        freezePoints.add(pt);
        if (firstF == null) {
          firstF = pt;
          freezePath.moveTo(pt.dx, pt.dy);
          freezeArea.moveTo(pt.dx, topPad + chartH);
          freezeArea.lineTo(pt.dx, pt.dy);
        } else {
          freezePath.lineTo(pt.dx, pt.dy);
          freezeArea.lineTo(pt.dx, pt.dy);
        }
        lastF = pt;
      }
      if (lastF != null) {
        freezeArea.lineTo(lastF.dx, topPad + chartH);
        freezeArea.close();
        canvas.drawPath(
          freezeArea,
          Paint()..color = freezeColor.withValues(alpha: isDark ? 0.08 : 0.06),
        );
      }
      _paintDashedPath(
        canvas,
        freezePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.7
          ..strokeCap = StrokeCap.round
          ..color = freezeColor.withValues(alpha: isDark ? 0.80 : 0.72),
      );
    }

    // 10. Gusts line (amber).
    final gustPoints = <Offset?>[];
    if (showGusts && gustValues.isNotEmpty) {
      final gustPath = Path();
      var started = false;
      for (var i = 0; i < hours.length; i++) {
        final g = hours[i].slopesGustMph;
        if (g == null) {
          gustPoints.add(null);
          continue;
        }
        final x = leftGutter + (i / (hours.length - 1)) * chartW;
        final pt = Offset(x, yForGust(g));
        gustPoints.add(pt);
        if (!started) {
          gustPath.moveTo(pt.dx, pt.dy);
          started = true;
        } else {
          gustPath.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(
        gustPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = gustColor,
      );
    }

    // 11. Temp line + subtle gradient fill (cyan/teal).
    final tempPoints = <Offset?>[];
    if (showTemp && tempValues.isNotEmpty) {
      final tempPath = Path();
      final tempArea = Path();
      Offset? firstT;
      Offset? lastT;
      for (var i = 0; i < hours.length; i++) {
        final t = hours[i].slopesTempC;
        if (t == null) {
          tempPoints.add(null);
          continue;
        }
        final x = leftGutter + (i / (hours.length - 1)) * chartW;
        final pt = Offset(x, yForTemp(t));
        tempPoints.add(pt);
        if (firstT == null) {
          firstT = pt;
          tempPath.moveTo(pt.dx, pt.dy);
          tempArea.moveTo(pt.dx, topPad + chartH);
          tempArea.lineTo(pt.dx, pt.dy);
        } else {
          tempPath.lineTo(pt.dx, pt.dy);
          tempArea.lineTo(pt.dx, pt.dy);
        }
        lastT = pt;
      }
      if (lastT != null) {
        tempArea.lineTo(lastT.dx, topPad + chartH);
        tempArea.close();
        canvas.drawPath(
          tempArea,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                tempColor.withValues(alpha: isDark ? 0.20 : 0.14),
                tempColor.withValues(alpha: 0.0),
              ],
            ).createShader(
              Rect.fromLTWH(leftGutter, topPad, chartW, chartH),
            ),
        );
      }
      canvas.drawPath(
        tempPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = tempColor,
      );
    }

    // 12. Shared bottom time axis.
    if (show7Days) {
      var lastDay = -1;
      for (var i = 0; i < hours.length; i++) {
        final t = hours[i].time;
        if (t.day != lastDay) {
          lastDay = t.day;
          final x = leftGutter + (i / (hours.length - 1)) * chartW;
          if (x < size.width - rightPad - 24) {
            _paintText(
              canvas,
              intl.DateFormat('EEE').format(t),
              Offset(x, topPad + chartH + 5),
              width: 34,
              align: TextAlign.left,
              color: labelColor.withValues(alpha: 0.85),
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
        _paintText(
          canvas,
          intl.DateFormat('HH:mm').format(hours[idx].time),
          Offset(
            (x - 16).clamp(leftGutter, size.width - rightPad - 32),
            topPad + chartH + 5,
          ),
          width: 34,
          align: TextAlign.center,
          color: labelColor.withValues(alpha: 0.85),
        );
      }
    }

    // 13. Active scrub crosshair + dots for all visible series.
    if (activeIndex != null &&
        activeIndex! >= 0 &&
        activeIndex! < hours.length) {
      final x = leftGutter + (activeIndex! / (hours.length - 1)) * chartW;
      canvas.drawLine(
        Offset(x, topPad),
        Offset(x, topPad + chartH),
        Paint()
          ..color = labelColor.withValues(alpha: 0.40)
          ..strokeWidth = 1.1,
      );
      void drawDot(List<Offset?> pts, Color c) {
        if (activeIndex! < pts.length && pts[activeIndex!] != null) {
          final pt = pts[activeIndex!]!;
          canvas.drawCircle(pt, 4.5, Paint()..color = c);
          canvas.drawCircle(
            pt,
            2.0,
            Paint()..color = isDark ? AppTheme.abyssBg : Colors.white,
          );
        }
      }
      if (showFreeze) drawDot(freezePoints, freezeColor);
      if (showGusts) drawDot(gustPoints, gustColor);
      if (showTemp) drawDot(tempPoints, tempColor);
    }
  }

  void _paintDashedPath(Canvas canvas, Path path, Paint paint) {
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      const dashLen = 6.0;
      const gapLen = 4.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLen, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLen + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CombinedDesktopTrendPainter oldDelegate) {
    return oldDelegate.hours != hours ||
        oldDelegate.showTemp != showTemp ||
        oldDelegate.showGusts != showGusts ||
        oldDelegate.showFreeze != showFreeze ||
        oldDelegate.activeIndex != activeIndex ||
        oldDelegate.isDark != isDark ||
        oldDelegate.show7Days != show7Days ||
        oldDelegate.hill != hill;
  }
}

void _paintDashedHorizontal(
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

void _paintText(
  Canvas canvas,
  String text,
  Offset offset, {
  required double width,
  required TextAlign align,
  required Color color,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontSize: 9.5,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    ),
    textAlign: align,
    textDirection: TextDirection.ltr,
  )..layout(minWidth: width, maxWidth: width);
  tp.paint(canvas, offset);
}

void _paintWeatherIcon(
  Canvas canvas,
  int? code,
  Offset offset, {
  required bool isDark,
  required Color labelColor,
}) {
  final condition = WmoWeatherCondition.fromCode(code);
  final icon = StatusPill.iconForWmoCondition(condition);
  final iconColor = switch (condition) {
    WmoWeatherCondition.clear => AppTheme.amberSemantic(isDark),
    WmoWeatherCondition.snow => AppTheme.heavySnowColor(isDark),
    WmoWeatherCondition.rain ||
    WmoWeatherCondition.sleet =>
      AppTheme.heavySnowColor(isDark),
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
        return pt.slopesTempC;
      case HourlyTrendMetric.freeze:
        return pt.freezingLevelM;
      case HourlyTrendMetric.gusts:
        return pt.slopesGustMph;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (hours.length < 2 || size.isEmpty) return;

    const leftGutter = 40.0;
    const rightPad = 12.0;
    final topPad = metric == HourlyTrendMetric.gusts ? 38.0 : 26.0;
    const bottomAxisH = 22.0;
    final chartW = size.width - leftGutter - rightPad;
    final chartH = size.height - topPad - bottomAxisH;
    if (chartW <= 0 || chartH <= 0) return;

    // -1. Top timeline indicators: WindDirectionBadge pills in Gusts mode; WMO icons otherwise
    if (metric == HourlyTrendMetric.gusts) {
      final indices = <int>[];
      if (show7Days) {
        var lastDay = -1;
        for (var i = 0; i < hours.length; i++) {
          final t = hours[i].time;
          if (t.day != lastDay && t.hour >= 11 && t.hour <= 14) {
            lastDay = t.day;
            indices.add(i);
          }
        }
      } else {
        for (var i = 0; i < hours.length; i += 4) {
          indices.add(i);
        }
      }
      for (final idx in indices) {
        final x = leftGutter + (idx / (hours.length - 1)) * chartW;
        WindDirectionBadge.paintOnCanvas(
          canvas,
          Offset(x.clamp(leftGutter + 10, size.width - rightPad - 10), 19.0),
          speedMph: hours[idx].slopesGustMph,
          windDirectionDeg: hours[idx].slopesWindDirDeg,
          diameter: 22.0,
          isDark: isDark,
        );
      }
    } else if (show7Days) {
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

    late final double minV;
    late final double maxV;
    late final List<double> yTicks;

    if (metric == HourlyTrendMetric.temp) {
      final bounds = HourlyTrendChartCard.computeTempAxisBounds(values);
      minV = bounds.minV;
      maxV = bounds.maxV;
      yTicks = bounds.ticks;
    } else if (metric == HourlyTrendMetric.gusts) {
      final windHold = (hill?.windHoldMph ?? 45).toDouble();
      minV = math.min(values.reduce(math.min), 10.0);
      maxV = math.max(values.reduce(math.max), windHold + 8.0);
      final span = math.max(1.0, maxV - minV);
      yTicks = [for (var s = 0; s <= 3; s++) minV + span * (s / 3.0)];
    } else {
      var lo = values.reduce(math.min);
      var hi = values.reduce(math.max);
      if (hill != null) {
        lo = math.min(lo, hill!.baseElevationM.toDouble() - 100);
        hi = math.max(hi, hill!.summitElevationM.toDouble() + 100);
      }
      minV = lo;
      maxV = hi;
      final span = math.max(1.0, maxV - minV);
      yTicks = [for (var s = 0; s <= 3; s++) minV + span * (s / 3.0)];
    }

    final span = math.max(1.0, maxV - minV);

    double yForValue(double v) {
      final norm = ((v - minV) / span).clamp(0.0, 1.0);
      return topPad + (1.0 - norm) * chartH;
    }

    // 2. Y-axis scale labels + horizontal gridlines.
    final gridPaint = Paint()
      ..color = labelColor.withValues(alpha: 0.16)
      ..strokeWidth = 0.8;
    for (final v in yTicks) {
      final y = yForValue(v);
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
        AppTheme.heavySnowColor(isDark).withValues(alpha: 0.72),
      );
    } else if (metric == HourlyTrendMetric.gusts) {
      final windHoldMph = hill?.windHoldMph ?? 45;
      final windHoldLabel = hill?.windHoldLabel ?? 'Upper Tows';
      final holdY = yForValue(windHoldMph.toDouble());
      final holdColor = AppTheme.crimsonSemantic(isDark);
      _drawDashedHorizontal(
        canvas,
        leftGutter,
        size.width - rightPad,
        holdY,
        holdColor.withValues(alpha: 0.80),
      );
      final labelTp = TextPainter(
        text: TextSpan(
          text: '$windHoldMph mph Wind Hold ($windHoldLabel)',
          style: TextStyle(
            fontSize: 9.0,
            fontWeight: FontWeight.w800,
            color: holdColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      labelTp.paint(
        canvas,
        Offset(
          size.width - rightPad - labelTp.width - 4,
          (holdY - 12).clamp(topPad + 2, topPad + chartH - 12),
        ),
      );
    } else if (metric == HourlyTrendMetric.freeze && hill != null) {
      _drawDashedHorizontal(
        canvas,
        leftGutter,
        size.width - rightPad,
        yForValue(hill!.baseElevationM.toDouble()),
        AppTheme.emeraldSemantic(isDark).withValues(alpha: 0.65),
      );
      _drawDashedHorizontal(
        canvas,
        leftGutter,
        size.width - rightPad,
        yForValue(hill!.summitElevationM.toDouble()),
        AppTheme.amberSemantic(isDark).withValues(alpha: 0.65),
      );
    }

    // 4. Baseline hourly snowfall bars.
    final maxSnow = math.max(
      2.0,
      hours.map((h) => h.snowfallCm).fold<double>(0.0, math.max),
    );
    final barW = math.max(1.5, (chartW / hours.length) * 0.52);
    final snowPaint = Paint()
      ..color = AppTheme.heavySnowColor(isDark).withValues(alpha: isDark ? 0.28 : 0.22);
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

    // 6. X-axis labels.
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
          Offset(
            (x - 16).clamp(leftGutter, size.width - rightPad - 32),
            topPad + chartH + 5,
          ),
          width: 34,
          align: TextAlign.center,
        );
      }
    }

    // 7. Active scrub crosshair + dot.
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
      WmoWeatherCondition.clear => AppTheme.amberSemantic(isDark),
      WmoWeatherCondition.snow => AppTheme.heavySnowColor(isDark),
      WmoWeatherCondition.rain ||
      WmoWeatherCondition.sleet =>
        AppTheme.heavySnowColor(isDark),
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
