import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Scale bounds & clean integer tick marks for snowfall comparison/breakdown bars.
class SnowScaleSpec {
  const SnowScaleSpec({
    required this.ceilingCm,
    required this.ticksCm,
  });

  final double ceilingCm;
  final List<int> ticksCm;

  static SnowScaleSpec compute(
    double maxDataCm, {
    double minCeiling = 10.0,
    double step = 5.0,
  }) {
    final target = math.max(minCeiling, maxDataCm);
    final ceiling = (target / step).ceil() * step;
    final tickStep = ceiling <= 15
        ? 5
        : (ceiling <= 30 ? 10 : (ceiling <= 60 ? 20 : 25));
    final ticks = <int>[];
    for (var v = 0; v <= ceiling.round(); v += tickStep) {
      ticks.add(v);
    }
    if (ticks.last != ceiling.round()) {
      ticks.add(ceiling.round());
    }
    return SnowScaleSpec(ceilingCm: ceiling, ticksCm: ticks);
  }
}

/// Paints subtle vertical dashed scale gridlines plus an optional consensus marker.
class DashedScaleGridPainter extends CustomPainter {
  const DashedScaleGridPainter({
    required this.scale,
    required this.lineColor,
    this.consensusCm,
    this.consensusColor,
  });

  final SnowScaleSpec scale;
  final Color lineColor;
  final double? consensusCm;
  final Color? consensusColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || scale.ceilingCm <= 0) return;
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 0.8;

    for (final tick in scale.ticksCm) {
      final frac = (tick / scale.ceilingCm).clamp(0.0, 1.0);
      final x = (frac * size.width).clamp(0.5, size.width - 0.5);
      var y = 0.0;
      while (y < size.height) {
        canvas.drawLine(
          Offset(x, y),
          Offset(x, math.min(y + 3.0, size.height)),
          paint,
        );
        y += 6.0;
      }
    }

    if (consensusCm != null && consensusCm! > 0 && consensusColor != null) {
      final frac = (consensusCm! / scale.ceilingCm).clamp(0.0, 1.0);
      final x = (frac * size.width).clamp(1.0, size.width - 1.0);
      final markerPaint = Paint()
        ..color = consensusColor!
        ..strokeWidth = 1.6;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), markerPaint);
      canvas.drawCircle(
        Offset(x, 1.5),
        2.5,
        Paint()..color = consensusColor!,
      );
    }
  }

  @override
  bool shouldRepaint(covariant DashedScaleGridPainter oldDelegate) {
    return oldDelegate.scale.ceilingCm != scale.ceilingCm ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.consensusCm != consensusCm ||
        oldDelegate.consensusColor != consensusColor;
  }
}

/// Clean bottom tick axis (`0 cm`, `5 cm`, `10 cm`, `15 cm`) aligned to [SnowScaleSpec].
class ScaleTickAxisRow extends StatelessWidget {
  const ScaleTickAxisRow({
    super.key,
    required this.scale,
  });

  final SnowScaleSpec scale;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: scale.ticksCm.map((tick) {
        return Text(
          '$tick cm',
          style: AppTheme.telemetryStyle(
            fontSize: 9.0,
            fontWeight: FontWeight.w600,
            color: color.withValues(alpha: 0.78),
          ),
        );
      }).toList(),
    );
  }
}

/// Trackless rounded bar aligned to a scaled dashed grid (or optional soft frost race track).
class TracklessSnowBar extends StatelessWidget {
  const TracklessSnowBar({
    super.key,
    required this.valueCm,
    required this.ceilingCm,
    required this.color,
    this.height = 5.0,
    this.trackColor,
  });

  final double valueCm;
  final double ceilingCm;
  final Color color;
  final double height;
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    final frac = (valueCm <= 0.0 || ceilingCm <= 0.0)
        ? 0.0
        : (valueCm / ceilingCm).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          height: height,
          width: constraints.maxWidth,
          decoration: trackColor != null
              ? BoxDecoration(
                  color: trackColor,
                  borderRadius: BorderRadius.circular(4),
                )
              : null,
          child: Align(
            alignment: Alignment.centerLeft,
            child: frac <= 0.0
                ? const SizedBox.shrink()
                : Container(
                    height: height,
                    width: math.max(3.0, constraints.maxWidth * frac),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
          ),
        );
      },
    );
  }
}
