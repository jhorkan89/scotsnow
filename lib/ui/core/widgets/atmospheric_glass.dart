import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Performant Atmospheric Glass surface for scrolling cards and detail panels.
///
/// Uses layered translucent slate/glacial gradients, condition-tinted border
/// accents, and a subtle top-edge 1px specular catchlight WITHOUT expensive
/// per-card [BackdropFilter] blurs so feed scrolling stays locked at 60/120fps.
class AtmosphericGlassCard extends StatelessWidget {
  const AtmosphericGlassCard({
    super.key,
    required this.child,
    this.glowColor,
    this.borderRadius = 22,
    this.padding,
    this.onTap,
  });

  final Widget child;
  final Color? glowColor;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = glowColor ?? theme.colorScheme.primary;

    final topSurface = isDark
        ? Color.lerp(AppTheme.alpineSurfaceGlassTop, accent, 0.08)!
        : Color.lerp(AppTheme.glacialSurfaceGlassTop, accent, 0.04)!;
    final bottomSurface =
        isDark ? AppTheme.alpineSurface : AppTheme.glacialSurface;
    final borderColor = isDark
        ? Color.lerp(AppTheme.darkBorderSubtle, accent, 0.28)!
        : Color.lerp(AppTheme.lightBorderSubtle, accent, 0.24)!;
    final specularAlpha = isDark ? 0.16 : 0.85;

    Widget content = padding != null ? Padding(padding: padding!, child: child) : child;

    if (onTap != null) {
      content = Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(borderRadius),
          onTap: onTap,
          splashColor: accent.withValues(alpha: 0.08),
          highlightColor: accent.withValues(alpha: 0.04),
          child: content,
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [topSurface, bottomSurface],
        ),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.34)
                : AppTheme.lightInkPrimary.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
          if (glowColor != null && isDark)
            BoxShadow(
              color: accent.withValues(alpha: 0.07),
              blurRadius: 24,
              spreadRadius: -2,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius - 0.5),
        child: Stack(
          children: [
            content,
            // Top-edge 1px specular catchlight hairline.
            Positioned(
              top: 0,
              left: 14,
              right: 14,
              child: IgnorePointer(
                child: Container(
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0.0),
                        Colors.white.withValues(alpha: specularAlpha),
                        accent.withValues(alpha: isDark ? 0.30 : 0.18),
                        Colors.white.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// True frosted-glass chrome container with [BackdropFilter] blur, reserved
/// strictly for non-scrolling chrome (floating navigation dock & modal sheets).
class FrostedGlassBar extends StatelessWidget {
  const FrostedGlassBar({
    super.key,
    required this.child,
    this.borderRadius = 26,
    this.padding,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = isDark ? AppTheme.darkDockBg : AppTheme.lightDockBg;
    final border = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : AppTheme.lightBorderSubtle.withValues(alpha: 0.9);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.48)
                : AppTheme.lightInkPrimary.withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(color: border, width: 1),
            ),
            child: padding != null
                ? Padding(padding: padding!, child: child)
                : child,
          ),
        ),
      ),
    );
  }
}

/// Tactile press-scale wrapper providing crisp springy touch feedback on cards.
class TactilePressScale extends StatefulWidget {
  const TactilePressScale({
    super.key,
    required this.child,
    this.pressedScale = 0.984,
  });

  final Widget child;
  final double pressedScale;

  @override
  State<TactilePressScale> createState() => _TactilePressScaleState();
}

class _TactilePressScaleState extends State<TactilePressScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: AppTheme.motionFast,
        curve: AppTheme.motionCurve,
        child: widget.child,
      ),
    );
  }
}

/// Timer-free staggered fade-and-slide entrance animation for feed items.
///
/// Uses a single [TweenAnimationBuilder] with an interval offset per index so
/// `flutter test` never encounters lingering pending timers on widget unmount.
class StaggeredEntrance extends StatelessWidget {
  const StaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
  });

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final clampedIndex = index.clamp(0, 6);
    final totalMs = 240 + clampedIndex * 32;
    final delayFraction = (clampedIndex * 32) / totalMs;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: totalMs),
      builder: (context, rawT, movedChild) {
        final t = rawT <= delayFraction
            ? 0.0
            : ((rawT - delayFraction) / (1.0 - delayFraction)).clamp(0.0, 1.0);
        final eased = AppTheme.motionCurve.transform(t);
        return Opacity(
          opacity: eased,
          child: Transform.translate(
            offset: Offset(0, (1.0 - eased) * 12.0),
            child: movedChild,
          ),
        );
      },
      child: child,
    );
  }
}

/// Smoothly animated proportional micro-bar for snow accumulation, wind
/// intensity, freezing ratios, and open-lift fractions.
class AnimatedTelemetryBar extends StatelessWidget {
  const AnimatedTelemetryBar({
    super.key,
    required this.fraction,
    required this.color,
    this.height = 5,
  });

  final double fraction;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final safeFraction = fraction <= 0.0 ? 0.0 : fraction.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: color.withValues(alpha: 0.14),
        alignment: Alignment.centerLeft,
        child: safeFraction == 0.0
            ? const SizedBox.shrink()
            : LayoutBuilder(
                builder: (context, constraints) {
                  return TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.0, end: safeFraction),
                    duration: AppTheme.motionBase,
                    curve: AppTheme.motionCurve,
                    builder: (context, value, _) {
                      if (value <= 0.0) return const SizedBox.shrink();
                      final barWidth = math.max(
                        2.0,
                        constraints.maxWidth * value.clamp(0.0, 1.0),
                      );
                      return Container(
                        width: barWidth,
                        height: height,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(height),
                          gradient: LinearGradient(
                            colors: [
                              color.withValues(alpha: 0.72),
                              color,
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}
