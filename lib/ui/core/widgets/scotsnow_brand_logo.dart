import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';

/// Theme-aware ScotSnow brand emblem.
///
/// Defaults to [markOnly] = `false` so AppBar, Drawer, About, and Onboarding
/// display the full mountain + `ScotSnow` wordmark lockup, while
/// `markOnly: true` remains available for compact icon-only slots.
class ScotSnowBrandLogo extends StatelessWidget {
  const ScotSnowBrandLogo({
    super.key,
    this.size = 34,
    this.borderRadius = 10,
    this.markOnly = false,
  });

  final double size;
  final double borderRadius;
  final bool markOnly;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final assetPath = markOnly
        ? 'assets/icons/scotsnow_mark.png'
        : (isDark
            ? 'assets/icons/scotsnow_dark.png'
            : 'assets/icons/scotsnow_light.png');

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.abyssBg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: isDark
              ? AppTheme.darkBorderSubtle
              : AppTheme.deepGlacialCyan.withValues(alpha: 0.25),
          width: 1,
        ),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: AppTheme.iceCyan.withValues(alpha: 0.14),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        assetPath,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Icon(
          Icons.downhill_skiing,
          size: size * 0.56,
          color: colors.primary,
        ),
      ),
    );
  }
}
