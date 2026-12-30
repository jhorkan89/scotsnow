import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/scotsnow_brand_logo.dart';
import 'trail_theme.dart';

/// Clean Trails Mode AppBar (NO SOS button, NO model switcher clutter).
class TrailsAppBar extends StatelessWidget implements PreferredSizeWidget {
  const TrailsAppBar({
    super.key,
    this.titleText,
    this.extraActions = const [],
  });

  final String? titleText;
  final List<Widget> extraActions;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AppBar(
      titleSpacing: 4,
      leading: Builder(
        builder: (ctx) => IconButton(
          tooltip: 'Menu',
          icon: const Icon(Icons.menu_rounded),
          onPressed: () => Scaffold.of(ctx).openDrawer(),
        ),
      ),
      title: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ScotSnowBrandLogo(size: 30, borderRadius: 8),
            const SizedBox(width: 8),
            Text(
              titleText ?? 'ScotSnow',
              maxLines: 1,
              softWrap: false,
              style: TrailTypography.label(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: TrailColors.ukmoCyan.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: TrailColors.ukmoCyan.withValues(alpha: 0.55),
                ),
              ),
              child: Text(
                'TRAILS',
                style: TrailTypography.mono(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: TrailColors.ukmoCyan,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: extraActions,
    );
  }
}

/// Subtle badge shown ONLY when model spread is genuinely high.
class ForecastUncertainBadge extends StatelessWidget {
  const ForecastUncertainBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: TrailColors.amberWarn.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: TrailColors.amberWarn.withValues(alpha: 0.42),
        ),
      ),
      child: Text(
        'Forecast Uncertain',
        style: TrailTypography.mono(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: TrailColors.amberWarn,
        ),
      ),
    );
  }
}
