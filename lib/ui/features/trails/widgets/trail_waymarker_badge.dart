import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/trail_models.dart';
import 'trail_theme.dart';

/// Crisp vector CustomPainter trail waymarker badge (thistle, loch/ridge, acorn,
/// cross, wall turret, mountain pin, or custom GPX).
class TrailWaymarkerBadge extends StatelessWidget {
  const TrailWaymarkerBadge({
    super.key,
    required this.type,
    this.size = 34,
    this.accentColor,
  });

  final TrailWaymarkerType type;
  final double size;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final color = accentColor ?? TrailColors.ukmoCyan;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isDark
            ? TrailColors.abyssBg.withValues(alpha: 0.88)
            : Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.55), width: 1.2),
      ),
      padding: EdgeInsets.all(size * 0.18),
      child: CustomPaint(
        painter: _WaymarkerPainter(type: type, color: color),
      ),
    );
  }
}

class _WaymarkerPainter extends CustomPainter {
  const _WaymarkerPainter({required this.type, required this.color});

  final TrailWaymarkerType type;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fill = Paint()
      ..color = color.withValues(alpha: 0.22)
      ..style = PaintingStyle.fill;

    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;

    switch (type) {
      case TrailWaymarkerType.thistle:
        // Hexagonal WHW-style frame + stylised thistle crown
        final cup = Path()
          ..moveTo(cx, h * 0.9)
          ..lineTo(cx, h * 0.52)
          ..moveTo(w * 0.28, h * 0.42)
          ..quadraticBezierTo(cx, h * 0.72, w * 0.72, h * 0.42)
          ..lineTo(w * 0.62, h * 0.22)
          ..lineTo(cx, h * 0.12)
          ..lineTo(w * 0.38, h * 0.22)
          ..close();
        canvas.drawPath(cup, fill);
        canvas.drawPath(cup, stroke);
        canvas.drawLine(Offset(w * 0.34, h * 0.74), Offset(w * 0.66, h * 0.66), stroke);
        break;

      case TrailWaymarkerType.lochRidge:
        // Twin ridge peaks above loch wave
        final ridge = Path()
          ..moveTo(w * 0.08, h * 0.62)
          ..lineTo(w * 0.34, h * 0.22)
          ..lineTo(w * 0.52, h * 0.46)
          ..lineTo(w * 0.72, h * 0.18)
          ..lineTo(w * 0.92, h * 0.62);
        canvas.drawPath(ridge, stroke);
        final wave = Path()
          ..moveTo(w * 0.12, h * 0.78)
          ..quadraticBezierTo(w * 0.32, h * 0.70, cx, h * 0.78)
          ..quadraticBezierTo(w * 0.68, h * 0.86, w * 0.88, h * 0.78);
        canvas.drawPath(wave, stroke);
        break;

      case TrailWaymarkerType.acorn:
        // National Trail Acorn
        final body = Rect.fromCenter(
          center: Offset(cx, h * 0.58),
          width: w * 0.46,
          height: h * 0.52,
        );
        canvas.drawOval(body, fill);
        canvas.drawOval(body, stroke);
        final cap = Path()
          ..moveTo(w * 0.20, h * 0.42)
          ..quadraticBezierTo(cx, h * 0.18, w * 0.80, h * 0.42)
          ..close();
        canvas.drawPath(cap, stroke);
        canvas.drawLine(Offset(cx, h * 0.24), Offset(cx, h * 0.10), stroke);
        break;

      case TrailWaymarkerType.cross:
        // St Cuthbert's Cross
        final cross = Path()
          ..moveTo(w * 0.38, h * 0.12)
          ..lineTo(w * 0.62, h * 0.12)
          ..lineTo(w * 0.56, h * 0.42)
          ..lineTo(w * 0.88, h * 0.38)
          ..lineTo(w * 0.88, h * 0.62)
          ..lineTo(w * 0.56, h * 0.58)
          ..lineTo(w * 0.62, h * 0.88)
          ..lineTo(w * 0.38, h * 0.88)
          ..lineTo(w * 0.44, h * 0.58)
          ..lineTo(w * 0.12, h * 0.62)
          ..lineTo(w * 0.12, h * 0.38)
          ..lineTo(w * 0.44, h * 0.42)
          ..close();
        canvas.drawPath(cross, fill);
        canvas.drawPath(cross, stroke);
        break;

      case TrailWaymarkerType.wallTurret:
        // Roman Wall Milecastle Turret
        final wall = Path()
          ..moveTo(w * 0.14, h * 0.82)
          ..lineTo(w * 0.14, h * 0.30)
          ..lineTo(w * 0.30, h * 0.30)
          ..lineTo(w * 0.30, h * 0.44)
          ..lineTo(w * 0.44, h * 0.44)
          ..lineTo(w * 0.44, h * 0.30)
          ..lineTo(w * 0.58, h * 0.30)
          ..lineTo(w * 0.58, h * 0.44)
          ..lineTo(w * 0.72, h * 0.44)
          ..lineTo(w * 0.72, h * 0.30)
          ..lineTo(w * 0.86, h * 0.30)
          ..lineTo(w * 0.86, h * 0.82)
          ..close();
        canvas.drawPath(wall, fill);
        canvas.drawPath(wall, stroke);
        break;

      case TrailWaymarkerType.mountainPin:
        // Sharp peak summit triangle + contour dot
        final peak = Path()
          ..moveTo(w * 0.10, h * 0.82)
          ..lineTo(cx, h * 0.16)
          ..lineTo(w * 0.90, h * 0.82)
          ..close();
        canvas.drawPath(peak, fill);
        canvas.drawPath(peak, stroke);
        canvas.drawCircle(Offset(cx, h * 0.58), math.min(w, h) * 0.08, stroke);
        break;

      case TrailWaymarkerType.customGpx:
        // Route nodes + polyline
        final route = Path()
          ..moveTo(w * 0.18, h * 0.76)
          ..lineTo(w * 0.44, h * 0.32)
          ..lineTo(w * 0.64, h * 0.58)
          ..lineTo(w * 0.84, h * 0.22);
        canvas.drawPath(route, stroke);
        canvas.drawCircle(Offset(w * 0.18, h * 0.76), 2.5, fill..style = PaintingStyle.fill);
        canvas.drawCircle(Offset(w * 0.84, h * 0.22), 2.5, stroke);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _WaymarkerPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.color != color;
}
