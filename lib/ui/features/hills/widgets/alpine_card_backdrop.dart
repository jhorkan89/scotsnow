import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Subtle Scottish Alpine topographic contour & weather-reactive tonal wash
/// rendered behind each resort card's content.
class AlpineCardBackdrop extends StatelessWidget {
  const AlpineCardBackdrop({
    super.key,
    required this.seedKey,
    required this.tintColor,
    required this.child,
  });

  final String seedKey;
  final Color tintColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(15),
      child: CustomPaint(
        painter: _TopoContourPainter(
          seedKey: seedKey,
          tintColor: tintColor,
          isDark: theme.brightness == Brightness.dark,
          contourBaseColor: theme.colorScheme.onSurface,
        ),
        child: child,
      ),
    );
  }
}

class _TopoContourPainter extends CustomPainter {
  const _TopoContourPainter({
    required this.seedKey,
    required this.tintColor,
    required this.isDark,
    required this.contourBaseColor,
  });

  final String seedKey;
  final Color tintColor;
  final bool isDark;
  final Color contourBaseColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final seed = _hashSeed(seedKey);
    final rng = math.Random(seed);

    final focalX = size.width * (0.74 + rng.nextDouble() * 0.14);
    final focalY = size.height * (0.36 + rng.nextDouble() * 0.24);
    final focal = Offset(focalX, focalY);

    // Subtle weather-reactive tonal wash (~6–10% opacity) anchored off-centre right.
    final washAlpha = isDark ? 0.085 : 0.075;
    final washPaint = Paint()
      ..shader = RadialGradient(
        center: Alignment(
          (focalX / size.width) * 2 - 1,
          (focalY / size.height) * 2 - 1,
        ),
        radius: 0.95,
        colors: [
          tintColor.withValues(alpha: washAlpha),
          tintColor.withValues(alpha: 0.0),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, washPaint);

    // Crisp, low-opacity topographic contour loops seeded per resort.
    final lineAlpha = isDark ? 0.055 : 0.068;
    final contourColor = Color.lerp(contourBaseColor, tintColor, 0.35)!;
    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = contourColor.withValues(alpha: lineAlpha);

    final phaseA = rng.nextDouble() * math.pi * 2;
    final phaseB = rng.nextDouble() * math.pi * 2;
    final aspectX = 1.25 + rng.nextDouble() * 0.35;
    final aspectY = 0.72 + rng.nextDouble() * 0.22;

    const ringCount = 6;
    const steps = 36;
    for (var ring = 1; ring <= ringCount; ring++) {
      final baseRadius = 22.0 + ring * 26.0;
      final path = Path();
      for (var s = 0; s <= steps; s++) {
        final theta = (s / steps) * math.pi * 2;
        final wobble = 1.0 +
            0.12 * math.sin(theta * 2 + phaseA + ring * 0.35) +
            0.07 * math.cos(theta * 3 + phaseB - ring * 0.2);
        final r = baseRadius * wobble;
        final x = focal.dx + math.cos(theta) * r * aspectX;
        final y = focal.dy + math.sin(theta) * r * aspectY;
        if (s == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      path.close();
      canvas.drawPath(path, linePaint);
    }
  }

  static int _hashSeed(String value) {
    var hash = 2166136261;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7fffffff;
    }
    return hash;
  }

  @override
  bool shouldRepaint(covariant _TopoContourPainter oldDelegate) {
    return oldDelegate.seedKey != seedKey ||
        oldDelegate.tintColor != tintColor ||
        oldDelegate.isDark != isDark ||
        oldDelegate.contourBaseColor != contourBaseColor;
  }
}
