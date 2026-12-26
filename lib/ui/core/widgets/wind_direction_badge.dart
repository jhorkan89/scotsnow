import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:scotsnow/domain/use_cases/wind_direction_helper.dart';
import '../theme/app_theme.dart';

/// Sleek circular wind-speed badge with a speed-coded ring and an outer
/// arrowhead rotated to the wind's travel direction `(origin + 180) % 360`.
class WindDirectionBadge extends StatelessWidget {
  const WindDirectionBadge({
    super.key,
    required this.speedMph,
    required this.windDirectionDeg,
    this.size = 20.0,
  });

  final double? speedMph;
  final double? windDirectionDeg;
  final double size;

  static Color ringColorForSpeed(double? mph, {required bool isDark}) {
    if (mph == null) return AppTheme.neutralStatusColor(isDark);
    if (mph > 40.0) return AppTheme.crimsonSemantic(isDark);
    if (mph >= 25.0) return AppTheme.amberSemantic(isDark);
    return AppTheme.emeraldSemantic(isDark);
  }

  /// Shared canvas painter so `HourlyTrendChartCard` and widget badges render identically.
  static void paintOnCanvas(
    Canvas canvas,
    Offset center, {
    required double? speedMph,
    required double? windDirectionDeg,
    required double diameter,
    required bool isDark,
  }) {
    final radius = diameter / 2.0;
    final ringColor = ringColorForSpeed(speedMph, isDark: isDark);
    final fillColor =
        isDark ? const Color(0xFF162230) : AppTheme.glacialSurfaceHigh;
    final textColor = isDark ? AppTheme.darkPrimaryText : AppTheme.lightInkPrimary;

    canvas.drawCircle(center, radius, Paint()..color = fillColor);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = diameter >= 24 ? 1.8 : 1.5,
    );

    if (windDirectionDeg != null) {
      final angleRad = WindDirectionHelper.travelRadiansFromOrigin(
        windDirectionDeg,
      );
      final arrowHeight = diameter >= 24 ? 5.0 : 4.2;
      final arrowHalfW = diameter >= 24 ? 3.2 : 2.7;
      final tipDist = radius + arrowHeight + 1.2;
      final baseDist = radius + 0.8;

      final dx = math.sin(angleRad);
      final dy = -math.cos(angleRad);
      final px = math.cos(angleRad);
      final py = math.sin(angleRad);

      final tip = Offset(center.dx + dx * tipDist, center.dy + dy * tipDist);
      final left = Offset(
        center.dx + dx * baseDist - px * arrowHalfW,
        center.dy + dy * baseDist - py * arrowHalfW,
      );
      final right = Offset(
        center.dx + dx * baseDist + px * arrowHalfW,
        center.dy + dy * baseDist + py * arrowHalfW,
      );

      final arrowPath = Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(left.dx, left.dy)
        ..lineTo(right.dx, right.dy)
        ..close();

      canvas.drawPath(arrowPath, Paint()..color = ringColor);
    }

    final label = speedMph != null ? '${speedMph.round()}' : '--';
    final fontSize = diameter >= 26 ? 10.0 : (diameter >= 22 ? 9.0 : 8.5);
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          color: textColor,
          height: 1.0,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout();
    tp.paint(
      canvas,
      Offset(center.dx - tp.width / 2.0, center.dy - tp.height / 2.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final boxSize = size + 10.0;
    return Semantics(
      label: WindDirectionHelper.formatInlineWind(speedMph, windDirectionDeg),
      child: SizedBox(
        width: boxSize,
        height: boxSize,
        child: CustomPaint(
          painter: _WindDirectionBadgePainter(
            speedMph: speedMph,
            windDirectionDeg: windDirectionDeg,
            diameter: size,
            isDark: isDark,
          ),
        ),
      ),
    );
  }
}

class _WindDirectionBadgePainter extends CustomPainter {
  const _WindDirectionBadgePainter({
    required this.speedMph,
    required this.windDirectionDeg,
    required this.diameter,
    required this.isDark,
  });

  final double? speedMph;
  final double? windDirectionDeg;
  final double diameter;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    WindDirectionBadge.paintOnCanvas(
      canvas,
      Offset(size.width / 2.0, size.height / 2.0),
      speedMph: speedMph,
      windDirectionDeg: windDirectionDeg,
      diameter: diameter,
      isDark: isDark,
    );
  }

  @override
  bool shouldRepaint(covariant _WindDirectionBadgePainter oldDelegate) {
    return oldDelegate.speedMph != speedMph ||
        oldDelegate.windDirectionDeg != windDirectionDeg ||
        oldDelegate.diameter != diameter ||
        oldDelegate.isDark != isDark;
  }
}
