import 'package:material_ui/material_ui.dart';

import '../../../data/services/web_proxy_helper.dart';
import '../../../domain/models/ski_hill.dart';
import '../theme/app_theme.dart';

/// Displays a resort's official website icon/logo inside a crisp rounded frame,
/// preferring bundled local assets for Scottish Big 5 resorts and falling back
/// gracefully to an Alpine monogram crest when offline.
class ResortLogoAvatar extends StatelessWidget {
  const ResortLogoAvatar({
    super.key,
    required this.hill,
    this.size = 40,
  });

  final SkiHill hill;
  final double size;

  static const Map<String, String> bundledLogoAssets = {
    'cairngorm': 'assets/images/logos/cairngorm.png',
    'glenshee': 'assets/images/logos/glenshee.png',
    'glencoe': 'assets/images/logos/glencoe.png',
    'nevis_range': 'assets/images/logos/nevis_range.png',
    'lecht': 'assets/images/logos/lecht.png',
  };

  static const Set<String> _darkBackgroundLogoIds = {'cairngorm'};

  static String? assetPathForHill(String hillId) =>
      bundledLogoAssets[hillId.trim().toLowerCase()];

  Widget _buildMonogramFallback(Color brandColor, bool isDark) {
    final baseColor = isDark ? AppTheme.alpineSurface : Colors.white;
    return Container(
      color: baseColor,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              brandColor.withValues(alpha: isDark ? 0.36 : 0.18),
              brandColor.withValues(alpha: isDark ? 0.18 : 0.08),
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
      ),
    );
  }

  Widget _buildImagePlate(Widget image, {required bool isDarkBacking}) {
    return Container(
      color: isDarkBacking ? const Color(0xFF0F1B4C) : Colors.white,
      alignment: Alignment.center,
      child: image,
    );
  }

  Widget _buildNetworkImage(
    Color brandColor,
    bool isDark,
    bool isDarkBacking,
  ) {
    return Image.network(
      WebProxyHelper.resolveUrl(hill.logoUrl),
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      loadingBuilder: (context, child, loadingProgress) =>
          loadingProgress == null
              ? _buildImagePlate(child, isDarkBacking: isDarkBacking)
              : _buildMonogramFallback(brandColor, isDark),
      errorBuilder: (_, _, _) => _buildMonogramFallback(brandColor, isDark),
    );
  }

  @override
  Widget build(BuildContext context) {
    final brandColor = Color(hill.brandColorValue);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bundledAsset = assetPathForHill(hill.id);
    final isDarkBacking =
        _darkBackgroundLogoIds.contains(hill.id.trim().toLowerCase());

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
      child: bundledAsset != null
          ? Image.asset(
              bundledAsset,
              width: size,
              height: size,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                return _buildImagePlate(child, isDarkBacking: isDarkBacking);
              },
              errorBuilder: (_, _, _) =>
                  _buildNetworkImage(brandColor, isDark, isDarkBacking),
            )
          : _buildNetworkImage(brandColor, isDark, isDarkBacking),
    );
  }
}
