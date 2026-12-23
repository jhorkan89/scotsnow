import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Theme-aware ScotSnow brand emblem swapping cleanly between
/// `scotsnow_dark.png` and `scotsnow_light.png`.
class ScotSnowBrandLogo extends StatelessWidget {
  const ScotSnowBrandLogo({
    super.key,
    this.size = 34,
    this.borderRadius = 10,
  });

  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final assetPath = isDark
        ? 'assets/icons/scotsnow_dark.png'
        : 'assets/icons/scotsnow_light.png';

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isDark ? AppTheme.abyssBg : Colors.white,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.42),
          width: 1,
        ),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: colors.primary.withValues(alpha: 0.16),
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
        errorBuilder: (_, _, _) => Icon(
          Icons.downhill_skiing,
          size: size * 0.56,
          color: colors.primary,
        ),
      ),
    );
  }
}
