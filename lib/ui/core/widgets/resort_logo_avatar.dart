import 'package:material_ui/material_ui.dart';

import '../../../data/services/web_proxy_helper.dart';
import '../../../domain/models/ski_hill.dart';
import '../theme/app_theme.dart';

/// Displays a resort's official website icon/logo inside a crisp rounded frame,
/// falling back gracefully to an Alpine monogram crest when offline.
class ResortLogoAvatar extends StatelessWidget {
  const ResortLogoAvatar({
    super.key,
    required this.hill,
    this.size = 40,
  });

  final SkiHill hill;
  final double size;

  Widget _buildMonogramFallback(Color brandColor, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            brandColor.withValues(alpha: isDark ? 0.28 : 0.20),
            brandColor.withValues(alpha: isDark ? 0.14 : 0.10),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        hill.monogram,
        style: AppTheme.displayStyle(
          color: isDark ? Colors.white : brandColor,
          fontSize: size * 0.34,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final brandColor = Color(hill.brandColorValue);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isDark ? AppTheme.alpineSurfaceHigh : Colors.white,
        borderRadius: BorderRadius.circular(size * 0.30),
        border: Border.all(
          color: brandColor.withValues(alpha: isDark ? 0.55 : 0.40),
          width: 1.4,
        ),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: brandColor.withValues(alpha: 0.18),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Container(
        color: Colors.white,
        child: Image.network(
          WebProxyHelper.resolveUrl(hill.logoUrl),
          width: size,
          height: size,
          fit: BoxFit.contain,
          loadingBuilder: (context, child, loadingProgress) =>
              loadingProgress == null
                  ? child
                  : _buildMonogramFallback(brandColor, isDark),
          errorBuilder: (_, _, _) => _buildMonogramFallback(brandColor, isDark),
        ),
      ),
    );
  }
}
