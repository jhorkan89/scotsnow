import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/trail_models.dart';
import '../../../../domain/use_cases/os_grid_ref.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/widgets/desktop_frame.dart';
import '../platform/trail_platform_helper.dart';
import 'trail_theme.dart';

/// Opens the 100% offline Emergency SOS & Location Share sheet.
Future<void> showTrailSosSheet(
  BuildContext context, {
  String? trailName,
  TrailTrackPoint? fallbackPoint,
  TrailGpsFix? initialGpsFix,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: DesktopResponsiveFrame.modalSheetConstraints,
    builder: (ctx) => TrailSosSheet(
      trailName: trailName,
      fallbackPoint: fallbackPoint,
      initialGpsFix: initialGpsFix,
    ),
  );
}

class TrailSosSheet extends StatefulWidget {
  const TrailSosSheet({
    super.key,
    this.trailName,
    this.fallbackPoint,
    this.initialGpsFix,
  });

  final String? trailName;
  final TrailTrackPoint? fallbackPoint;
  final TrailGpsFix? initialGpsFix;

  @override
  State<TrailSosSheet> createState() => _TrailSosSheetState();
}

class _TrailSosSheetState extends State<TrailSosSheet> {
  TrailGpsFix? _gpsFix;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _gpsFix = widget.initialGpsFix;
    if (_gpsFix == null) {
      _refreshGps();
    }
  }

  Future<void> _refreshGps() async {
    if (_locating) return;
    setState(() => _locating = true);
    final fix = await TrailPlatformHelper.fetchCurrentGpsLocation();
    if (!mounted) return;
    setState(() {
      _gpsFix = fix ?? _gpsFix;
      _locating = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasLiveGps = _gpsFix != null;

    final double lat = _gpsFix?.lat ?? widget.fallbackPoint?.lat ?? 56.7969;
    final double lon = _gpsFix?.lon ?? widget.fallbackPoint?.lon ?? -5.0036;
    final int? altM =
        (_gpsFix?.altM ?? widget.fallbackPoint?.eleM)?.round();
    final int? accuracyM = _gpsFix?.accuracyM?.round();

    final osGrid = OsGridRef.toSixFigure(lat, lon);
    final latLonText =
        '${lat.toStringAsFixed(5)}, ${lon.toStringAsFixed(5)}';
    final nearLabel = widget.trailName ?? 'UK Hills';
    final rescueSmsText = 'Police / Mountain Rescue — '
        'OS Grid: $osGrid | '
        'Lat/Lon: $latLonText | '
        'Alt: ${altM ?? '--'}m | '
        'Near: $nearLabel';
    final mapsPinUrl = 'https://maps.google.com/?q=$lat,$lon';

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: TrailColors.sosCrimson.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: TrailColors.sosCrimson.withValues(alpha: 0.65),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.sos_rounded,
                              size: 16,
                              color: TrailColors.sosCrimson,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'EMERGENCY SOS',
                              style: AppTheme.displayStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: TrailColors.sosCrimson,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: (hasLiveGps
                                  ? TrailColors.gfsGreen
                                  : TrailColors.amberWarn)
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: (hasLiveGps
                                    ? TrailColors.gfsGreen
                                    : TrailColors.amberWarn)
                                .withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          hasLiveGps ? 'Live GPS' : 'Trail Point',
                          style: AppTheme.telemetryStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: hasLiveGps
                                ? TrailColors.gfsGreen
                                : TrailColors.amberWarn,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh GPS',
                  onPressed: _locating ? null : _refreshGps,
                  icon: _locating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location_rounded, size: 20),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // High-contrast, screenshot-ready Rescue Block
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? TrailColors.abyssBg : Colors.white,
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                border: Border.all(
                  color: TrailColors.sosCrimson.withValues(alpha: 0.55),
                  width: 1.2,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'UK OS NATIONAL GRID REFERENCE',
                    style: AppTheme.telemetryStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      osGrid,
                      key: const ValueKey('sos_os_grid_readout'),
                      style: AppTheme.telemetryStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                        color: TrailColors.ukmoCyan,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      _MetricPair(
                        label: 'WGS84 LAT / LON',
                        value: latLonText,
                      ),
                      _MetricPair(
                        label: 'ALTITUDE',
                        value: altM != null
                            ? TrailUnits.formatElevationM(altM)
                            : '-- m',
                      ),
                      _MetricPair(
                        label: 'GPS ACCURACY',
                        value: accuracyM != null ? '±${accuracyM}m' : 'Trail est.',
                      ),
                    ],
                  ),
                  if (widget.trailName != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Route: ${widget.trailName}',
                      style: AppTheme.bodyStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Explicit UK Mountain Rescue Procedure (never invent regional numbers)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: TrailColors.amberWarn.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                border: Border.all(
                  color: TrailColors.amberWarn.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Call 999 or 112 → Ask for Police → Ask for Mountain Rescue.',
                    style: AppTheme.displayStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Weak signal? Text 999 (requires prior UK emergencySMS registration).',
                    style: AppTheme.bodyStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => ExternalLauncher.openUrl(context, 'tel:999'),
                  style: FilledButton.styleFrom(
                    backgroundColor: TrailColors.sosCrimson,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.call_rounded, size: 17),
                  label: const Text('Call 999'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: rescueSmsText));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Rescue SMS location copied to clipboard.'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.sms_outlined, size: 17),
                  label: const Text('Copy Rescue SMS'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: mapsPinUrl));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Google Maps pin copied to clipboard.'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.share_location_rounded, size: 17),
                  label: const Text('Share Maps Pin'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricPair extends StatelessWidget {
  const _MetricPair({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: AppTheme.telemetryStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTheme.telemetryStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: colors.onSurface,
          ),
        ),
      ],
    );
  }
}
