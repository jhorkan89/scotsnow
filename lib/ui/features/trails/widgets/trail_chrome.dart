import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/trail_models.dart';
import '../../../../domain/use_cases/trail_weather_analytics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/scaled_snow_bars.dart';
import '../../../core/widgets/scotsnow_brand_logo.dart';
import 'trail_sos_sheet.dart';
import 'trail_theme.dart';

/// Shared Trails Mode AppBar with `ScotSnow` + `TRAILS` pill and compact `SOS` trigger.
class TrailsAppBar extends StatelessWidget implements PreferredSizeWidget {
  const TrailsAppBar({
    super.key,
    this.titleText,
    this.sosTrailName,
    this.sosFallbackPoint,
    this.extraActions = const [],
  });

  final String? titleText;
  final String? sosTrailName;
  final TrailTrackPoint? sosFallbackPoint;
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
            const SizedBox(width: 7),
            Text(
              titleText ?? 'ScotSnow',
              maxLines: 1,
              softWrap: false,
              style: AppTheme.displayStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(width: 6),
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
                style: AppTheme.telemetryStyle(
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
      actions: [
        ...extraActions,
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: InkWell(
            key: const ValueKey('trails_sos_button'),
            borderRadius: BorderRadius.circular(7),
            onTap: () => showTrailSosSheet(
              context,
              trailName: sosTrailName,
              fallbackPoint: sosFallbackPoint,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: TrailColors.sosCrimson.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: TrailColors.sosCrimson.withValues(alpha: 0.6),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.sos_rounded,
                    size: 15,
                    color: TrailColors.sosCrimson,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    'SOS',
                    style: AppTheme.telemetryStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: TrailColors.sosCrimson,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Offline briefing cache pill: `Save Offline` / `Cached · HH:MM` / amber `Stale cache · >12h old`.
class TrailOfflineCachePill extends StatelessWidget {
  const TrailOfflineCachePill({
    super.key,
    required this.briefing,
    required this.onSaveOffline,
  });

  final TrailForecastBriefing? briefing;
  final VoidCallback onSaveOffline;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final b = briefing;
    if (b == null) {
      return _PillButton(
        label: 'Save Offline',
        icon: Icons.download_for_offline_outlined,
        color: TrailColors.ukmoCyan,
        onTap: onSaveOffline,
      );
    }

    final isStale = b.isStaleAt(DateTime.now());
    final timeStr = DateFormat('HH:mm').format(b.fetchedAt);
    final label = isStale
        ? 'Stale cache · >12h old'
        : 'Cached · $timeStr';
    final color = isStale
        ? TrailColors.amberWarn
        : (isDark ? TrailColors.gfsGreen : AppTheme.lightEmerald);

    return _PillButton(
      label: label,
      icon: isStale ? Icons.warning_amber_rounded : Icons.offline_pin_outlined,
      color: color,
      onTap: onSaveOffline,
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: AppTheme.telemetryStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 3-Model Rainfall comparison bars (UKMO cyan / ECMWF purple / GFS green)
/// with `Terrain Est.` and `Model Spread` honesty badges.
class TrailModelRainBars extends StatelessWidget {
  const TrailModelRainBars({
    super.key,
    required this.ukmoRainMm,
    required this.ecmwfRainMm,
    required this.gfsRainMm,
    this.dayOffset = 0,
    this.compact = false,
  });

  final double ukmoRainMm;
  final double ecmwfRainMm;
  final double gfsRainMm;
  final int dayOffset;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final maxRain = math.max(
      10.0,
      math.max(ukmoRainMm, math.max(ecmwfRainMm, gfsRainMm)),
    );
    final ceiling = (maxRain / 5.0).ceil() * 5.0;
    final hasSpread = TrailWeatherAnalytics.hasModelSpread(
      ukmoRainMm: ukmoRainMm,
      ecmwfRainMm: ecmwfRainMm,
      gfsRainMm: gfsRainMm,
      dayOffset: dayOffset,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _barRow('UKMO', ukmoRainMm, ceiling, TrailColors.ukmoCyan, colors),
        SizedBox(height: compact ? 4 : 6),
        _barRow('ECMWF', ecmwfRainMm, ceiling, TrailColors.ecmwfPurple, colors),
        SizedBox(height: compact ? 4 : 6),
        _barRow('GFS', gfsRainMm, ceiling, TrailColors.gfsGreen, colors),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            _HonestyTag(
              label: 'Terrain Est.',
              color: colors.onSurfaceVariant,
            ),
            if (hasSpread)
              const _HonestyTag(
                label: 'Model Spread',
                color: TrailColors.amberWarn,
              ),
          ],
        ),
      ],
    );
  }

  Widget _barRow(
    String label,
    double mm,
    double ceiling,
    Color color,
    ColorScheme colors,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 48,
          child: Text(
            label,
            style: AppTheme.telemetryStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
        Expanded(
          child: TracklessSnowBar(
            valueCm: mm,
            ceilingCm: ceiling,
            color: color,
            height: compact ? 5 : 6,
            trackColor: color.withValues(alpha: 0.14),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 48,
          child: Text(
            TrailUnits.formatRainMm(mm, decimals: 0),
            textAlign: TextAlign.right,
            style: AppTheme.telemetryStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: colors.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

class _HonestyTag extends StatelessWidget {
  const _HonestyTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: AppTheme.telemetryStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
