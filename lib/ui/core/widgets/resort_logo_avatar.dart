import 'package:material_ui/material_ui.dart';

import '../../../domain/models/ski_hill.dart';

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

  Widget _buildMonogramFallback(Color brandColor) {
    return Container(
      color: brandColor.withValues(alpha: 0.16),
      alignment: Alignment.center,
      child: Text(
        hill.monogram,
        style: TextStyle(
          color: brandColor,
          fontSize: size * 0.34,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final brandColor = Color(hill.brandColorValue);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: brandColor.withValues(alpha: 0.45), width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.network(
        hill.logoUrl,
        width: size,
        height: size,
        fit: BoxFit.contain,
        loadingBuilder: (context, child, loadingProgress) =>
            loadingProgress == null ? child : _buildMonogramFallback(brandColor),
        errorBuilder: (_, _, _) => _buildMonogramFallback(brandColor),
      ),
    );
  }
}
