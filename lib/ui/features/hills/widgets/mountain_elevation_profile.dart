import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';

/// Clean mountain slope silhouette plotting Base & Summit elevations alongside
/// Freezing Level and Estimated Snow Line reference lines.
class MountainElevationProfile extends StatelessWidget {
  const MountainElevationProfile({
    super.key,
    required this.hill,
    required this.baseSnap,
    required this.summitSnap,
    required this.freezingLevelM,
    required this.snowLine,
  });

  final SkiHill hill;
  final ElevationWeatherSnapshot baseSnap;
  final ElevationWeatherSnapshot summitSnap;
  final double? freezingLevelM;
  final SnowLineAssessment? snowLine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final baseTemp =
        baseSnap.tempC != null ? '${baseSnap.tempC!.toStringAsFixed(1)}°C' : '--';
    final summitTemp = summitSnap.tempC != null
        ? '${summitSnap.tempC!.toStringAsFixed(1)}°C'
        : '--';
    final freezeText =
        freezingLevelM != null ? 'Freeze ${freezingLevelM!.round()}m' : 'Freeze --';
    final snowLineText = snowLine == null
        ? null
        : (snowLine!.estSnowLineM != null
            ? 'Est. Snow Line ~${snowLine!.estSnowLineM}m'
            : 'Est. Snow Line --');
    final snowLineColor = snowLine != null
        ? StatusPill.forSnowLineBand(snowLine!.band)
        : AppTheme.iceCyan;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 158,
          decoration: BoxDecoration(
            color: isDark
                ? AppTheme.abyssBg.withValues(alpha: 0.45)
                : AppTheme.glacialSurfaceHigh.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.8),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _ElevationSlopePainter(
                    baseElevationM: hill.baseElevationM,
                    summitElevationM: hill.summitElevationM,
                    freezingLevelM: freezingLevelM,
                    estSnowLineM: snowLine?.estSnowLineM?.toDouble(),
                    snowLineColor: snowLineColor,
                    isDark: isDark,
                  ),
                ),
              ),
              // Off-scale freezing level indicator when above summit
              if (freezingLevelM != null &&
                  freezingLevelM! > hill.summitElevationM)
                Positioned(
                  top: 10,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.amberWarn.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppTheme.amberWarn.withValues(alpha: 0.55),
                      ),
                    ),
                    child: Text(
                      'Freeze ${freezingLevelM!.round()}m ↑',
                      style: AppTheme.telemetryStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.amberWarn,
                      ),
                    ),
                  ),
                ),
              // Summit badge (top-right)
              Positioned(
                top: 10,
                right: 12,
                child: _EndpointChip(
                  title: 'Summit ${hill.summitElevationM}m',
                  temp: summitTemp,
                  gust: summitSnap.gustMph,
                  alignRight: true,
                ),
              ),
              // Base badge (bottom-left)
              Positioned(
                bottom: 10,
                left: 12,
                child: _EndpointChip(
                  title: 'Base ${hill.baseElevationM}m',
                  temp: baseTemp,
                  gust: baseSnap.gustMph,
                  alignRight: false,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            StatusPill(
              icon: Icons.thermostat_rounded,
              label: freezeText,
              color: (freezingLevelM != null &&
                      freezingLevelM! <= hill.baseElevationM)
                  ? AppTheme.iceCyan
                  : AppTheme.amberWarn,
            ),
            if (hill.category.isRealSnow && snowLineText != null)
              StatusPill(
                icon: Icons.ac_unit_rounded,
                label: '$snowLineText • ${snowLine!.band.shortLabel}',
                color: snowLineColor,
              ),
          ],
        ),
      ],
    );
  }
}

class _EndpointChip extends StatelessWidget {
  const _EndpointChip({
    required this.title,
    required this.temp,
    required this.gust,
    required this.alignRight,
  });

  final String title;
  final String temp;
  final double? gust;
  final bool alignRight;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: (isDark ? AppTheme.alpineSurface : AppTheme.glacialSurface)
            .withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment:
            alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTheme.telemetryStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            gust != null ? '$temp • ${gust!.round()} mph' : temp,
            style: AppTheme.telemetryStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _ElevationSlopePainter extends CustomPainter {
  const _ElevationSlopePainter({
    required this.baseElevationM,
    required this.summitElevationM,
    required this.freezingLevelM,
    required this.estSnowLineM,
    required this.snowLineColor,
    required this.isDark,
  });

  final int baseElevationM;
  final int summitElevationM;
  final double? freezingLevelM;
  final double? estSnowLineM;
  final Color snowLineColor;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final span = (summitElevationM - baseElevationM).clamp(50, 2000).toDouble();
    final minElev = baseElevationM - span * 0.18;
    final maxElev = summitElevationM + span * 0.18;

    double yForElev(double elev) {
      final t = ((elev - minElev) / (maxElev - minElev)).clamp(0.05, 0.95);
      return size.height * (1.0 - t);
    }

    final baseY = yForElev(baseElevationM.toDouble());
    final summitY = yForElev(summitElevationM.toDouble());

    final slopePath = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, baseY)
      ..cubicTo(
        size.width * 0.34,
        baseY - (baseY - summitY) * 0.18,
        size.width * 0.56,
        summitY + (baseY - summitY) * 0.35,
        size.width * 0.84,
        summitY,
      )
      ..lineTo(size.width, summitY + 8)
      ..lineTo(size.width, size.height)
      ..close();

    final slopePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppTheme.iceCyan.withValues(alpha: isDark ? 0.24 : 0.22),
          AppTheme.iceCyan.withValues(alpha: isDark ? 0.05 : 0.04),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawPath(slopePath, slopePaint);

    final ridgePath = Path()
      ..moveTo(0, baseY)
      ..cubicTo(
        size.width * 0.34,
        baseY - (baseY - summitY) * 0.18,
        size.width * 0.56,
        summitY + (baseY - summitY) * 0.35,
        size.width * 0.84,
        summitY,
      )
      ..lineTo(size.width, summitY + 8);
    canvas.drawPath(
      ridgePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = AppTheme.iceCyan.withValues(alpha: isDark ? 0.85 : 0.90),
    );

    if (freezingLevelM != null && freezingLevelM! <= summitElevationM) {
      final fy = yForElev(freezingLevelM!);
      _drawDashedLine(
        canvas,
        size,
        fy,
        AppTheme.amberWarn.withValues(alpha: 0.78),
      );
      final tp = TextPainter(
        text: TextSpan(
          text: 'Freeze ${freezingLevelM!.round()}m',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: AppTheme.amberWarn.withValues(alpha: 0.95),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(10, (fy - 13).clamp(4.0, size.height - 14)));
    }
    if (estSnowLineM != null) {
      _drawDashedLine(
        canvas,
        size,
        yForElev(estSnowLineM!),
        snowLineColor.withValues(alpha: 0.85),
      );
    }
  }

  void _drawDashedLine(Canvas canvas, Size size, double y, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.3;
    const dash = 6.0;
    const gap = 4.0;
    var x = 8.0;
    while (x < size.width - 8) {
      canvas.drawLine(
        Offset(x, y),
        Offset((x + dash).clamp(0, size.width - 8), y),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _ElevationSlopePainter oldDelegate) {
    return oldDelegate.baseElevationM != baseElevationM ||
        oldDelegate.summitElevationM != summitElevationM ||
        oldDelegate.freezingLevelM != freezingLevelM ||
        oldDelegate.estSnowLineM != estSnowLineM ||
        oldDelegate.snowLineColor != snowLineColor ||
        oldDelegate.isDark != isDark;
  }
}
