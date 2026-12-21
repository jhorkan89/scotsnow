import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';

/// Scottish Alpine topographic contour & condition-reactive ambient glow
/// rendered behind each resort card's content.
///
/// Memoises generated contour [Path] geometry by `(seedKey, width, height)` so
/// scrolling 60/120fps feeds never re-evaluate trigonometry during paint.
class AlpineCardBackdrop extends StatelessWidget {
  const AlpineCardBackdrop({
    super.key,
    required this.seedKey,
    required this.tintColor,
    required this.child,
    this.borderRadius = 21,
  });

  final String seedKey;
  final Color tintColor;
  final Widget child;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _TopoContourPainter(
            seedKey: seedKey,
            tintColor: tintColor,
            isDark: isDark,
          ),
          child: child,
        ),
      ),
    );
  }
}

class _CachedContourGeometry {
  const _CachedContourGeometry({
    required this.focalX,
    required this.focalY,
    required this.rings,
  });

  final double focalX;
  final double focalY;
  final List<Path> rings;
}

class _TopoContourPainter extends CustomPainter {
  const _TopoContourPainter({
    required this.seedKey,
    required this.tintColor,
    required this.isDark,
  });

  final String seedKey;
  final Color tintColor;
  final bool isDark;

  static final Map<String, _CachedContourGeometry> _geometryCache = {};

  static _CachedContourGeometry _resolveGeometry(String seedKey, Size size) {
    final cacheKey = '$seedKey:${size.width.round()}x${size.height.round()}';
    final existing = _geometryCache[cacheKey];
    if (existing != null) return existing;

    if (_geometryCache.length >= 64) {
      _geometryCache.remove(_geometryCache.keys.first);
    }

    final seed = _hashSeed(seedKey);
    final rng = math.Random(seed);

    final focalX = size.width * (0.72 + rng.nextDouble() * 0.16);
    final focalY = size.height * (0.28 + rng.nextDouble() * 0.24);
    final phaseA = rng.nextDouble() * math.pi * 2;
    final phaseB = rng.nextDouble() * math.pi * 2;
    final aspectX = 1.24 + rng.nextDouble() * 0.34;
    final aspectY = 0.72 + rng.nextDouble() * 0.22;

    const ringCount = 7;
    const steps = 36;
    final rings = <Path>[];
    for (var ring = 1; ring <= ringCount; ring++) {
      final baseRadius = 22.0 + ring * 27.0;
      final path = Path();
      for (var s = 0; s <= steps; s++) {
        final theta = (s / steps) * math.pi * 2;
        final wobble = 1.0 +
            0.12 * math.sin(theta * 2 + phaseA + ring * 0.35) +
            0.07 * math.cos(theta * 3 + phaseB - ring * 0.2);
        final r = baseRadius * wobble;
        final x = focalX + math.cos(theta) * r * aspectX;
        final y = focalY + math.sin(theta) * r * aspectY;
        if (s == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      path.close();
      rings.add(path);
    }

    final built = _CachedContourGeometry(
      focalX: focalX,
      focalY: focalY,
      rings: rings,
    );
    _geometryCache[cacheKey] = built;
    return built;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final geom = _resolveGeometry(seedKey, size);
    final rect = Offset.zero & size;

    // 1. Ambient condition-tinted radial glow anchored in the upper-right quadrant.
    final primaryAlpha = isDark ? 0.14 : 0.09;
    final glowPaint = Paint()
      ..shader = RadialGradient(
        center: Alignment(
          (geom.focalX / size.width) * 2 - 1,
          (geom.focalY / size.height) * 2 - 1,
        ),
        radius: 1.05,
        colors: [
          tintColor.withValues(alpha: primaryAlpha),
          tintColor.withValues(alpha: primaryAlpha * 0.32),
          tintColor.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.48, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, glowPaint);

    // 2. Soft top-left atmospheric glass sheen.
    final sheenAlpha = isDark ? 0.05 : 0.35;
    final sheenPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.center,
        colors: [
          Colors.white.withValues(alpha: sheenAlpha),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, sheenPaint);

    // 3. Crisp, low-opacity topographic contour loops seeded per resort.
    final lineAlpha = isDark ? 0.065 : 0.075;
    final contourBase =
        isDark ? AppTheme.darkPrimaryText : AppTheme.alpineSurface;
    final contourColor = Color.lerp(contourBase, tintColor, 0.42)!;
    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = contourColor.withValues(alpha: lineAlpha);

    for (final path in geom.rings) {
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
        oldDelegate.isDark != isDark;
  }
}
