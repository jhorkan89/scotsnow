import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/travel_origin.dart';
import 'package:scotsnow/domain/use_cases/custom_alert_evaluator.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/instrument_panel.dart';
import 'package:scotsnow/ui/core/widgets/scotsnow_brand_logo.dart';

/// Slide-out drawer triggered from the top-left ☰ menu on Resorts.
class ScotSnowDrawer extends StatefulWidget {
  const ScotSnowDrawer({super.key, required this.viewModel});

  final AppStateViewModel viewModel;

  @override
  State<ScotSnowDrawer> createState() => _ScotSnowDrawerState();
}

class _ScotSnowDrawerState extends State<ScotSnowDrawer> {
  late final TextEditingController _postcodeController;
  String? _postcodeError;
  bool _savingPostcode = false;

  @override
  void initState() {
    super.initState();
    _postcodeController = TextEditingController(
      text: widget.viewModel.origin?.postcode ?? '',
    );
  }

  @override
  void dispose() {
    _postcodeController.dispose();
    super.dispose();
  }

  Future<void> _savePostcode() async {
    final raw = _postcodeController.text;
    if (!TravelOrigin.isValidUkPostcode(raw)) {
      setState(() {
        _postcodeError = 'Enter valid UK postcode or outcode (e.g. G1 1, PH1)';
      });
      return;
    }
    setState(() {
      _savingPostcode = true;
      _postcodeError = null;
    });
    final res = await widget.viewModel.lookupPostcode(raw);
    if (!mounted) return;
    if (!res.isSuccess) {
      setState(() {
        _savingPostcode = false;
        _postcodeError = res.errorMessage ?? 'Postcode not found';
      });
      return;
    }
    await widget.viewModel.updateOriginPostcode(res.origin!);
    if (!mounted) return;
    setState(() => _savingPostcode = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Starting location updated to ${res.origin!.postcode}.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Drawer(
      backgroundColor: isDark ? AppTheme.abyssBg : colors.surface,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: widget.viewModel,
          builder: (context, _) {
            final vm = widget.viewModel;
            final updatedStr = vm.lastUpdated != null
                ? DateFormat('HH:mm').format(vm.lastUpdated!)
                : '--:--';

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Row(
                  children: [
                    const ScotSnowBrandLogo(size: 38, borderRadius: 10),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ScotSnow',
                            style: AppTheme.displayStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'v2.0.1 • Scottish Alpine',
                            style: AppTheme.bodyStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const Divider(height: 24),

                // Appearance (Theme Switch)
                Text(
                  'APPEARANCE',
                  style: AppTheme.telemetryStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: colors.primary,
                  ),
                ),
                SwitchListTile(
                  key: const ValueKey('drawer_theme_switch'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(
                    vm.isDarkMode
                        ? Icons.dark_mode_outlined
                        : Icons.light_mode_outlined,
                    size: 20,
                    color: colors.primary,
                  ),
                  title: const Text('Dark Mode'),
                  subtitle: Text(
                    vm.isDarkMode ? 'Dark Alpine' : 'Daylight Snow',
                    style: AppTheme.bodyStyle(
                      fontSize: 11.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  value: vm.isDarkMode,
                  onChanged: (_) => vm.toggleDarkMode(),
                ),
                SwitchListTile(
                  key: const ValueKey('drawer_trails_mode_switch'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(
                    vm.isTrailsMode
                        ? Icons.hiking_rounded
                        : Icons.downhill_skiing_rounded,
                    size: 20,
                    color: colors.primary,
                  ),
                  title: const Text('Trails Mode (Beta)'),
                  subtitle: Text(
                    vm.isTrailsMode
                        ? 'UK Thru-Hikes & Peaks active'
                        : 'Switch to UK hill-walking & trails',
                    style: AppTheme.bodyStyle(
                      fontSize: 11.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  value: vm.isTrailsMode,
                  onChanged: (val) async {
                    await vm.setTrailsMode(val);
                    if (context.mounted) {
                      Navigator.of(context).pop();
                    }
                  },
                ),
                const Divider(height: 20),

                // 1. Starting Location / Postcode
                Text(
                  'STARTING LOCATION',
                  style: AppTheme.telemetryStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('drawer_postcode_field'),
                        controller: _postcodeController,
                        textCapitalization: TextCapitalization.characters,
                        autocorrect: false,
                        style: AppTheme.telemetryStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                        onChanged: (v) {
                          if (_postcodeError != null &&
                              TravelOrigin.isValidUkPostcode(v)) {
                            setState(() => _postcodeError = null);
                          }
                        },
                        onSubmitted: (_) =>
                            _savingPostcode ? null : _savePostcode(),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'G1 1, EH2 2, PH1, AB11',
                          errorText: _postcodeError,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppTheme.controlRadius,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _savingPostcode ? null : _savePostcode,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(62, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: _savingPostcode
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save'),
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                // 2. Travel Preferences
                Text(
                  'TRAVEL PREFERENCE',
                  style: AppTheme.telemetryStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                InstrumentSegmentedBar<TravelModePreference>(
                  dense: true,
                  segments: const [
                    InstrumentSegment(
                      value: TravelModePreference.driving,
                      icon: Icons.directions_car_outlined,
                      label: 'Driving',
                    ),
                    InstrumentSegment(
                      value: TravelModePreference.publicTransit,
                      icon: Icons.directions_bus_outlined,
                      label: 'Transit',
                    ),
                  ],
                  selected: vm.travelMode,
                  onSelected: vm.setTravelMode,
                ),

                const Divider(height: 26),

                // 3. Watched Weekends
                Text(
                  'WATCHED WEEKENDS (${vm.watchedWeekends.length})',
                  style: AppTheme.telemetryStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: 6),
                if (vm.watchedWeekends.isEmpty)
                  Text(
                    'No active weekend watches. Tap any resort in Trip Planner and press Watch Weekend.',
                    style: AppTheme.bodyStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  )
                else
                  ...vm.watchedWeekends.map(
                    (w) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.notifications_active_outlined,
                        size: 18,
                        color: AppTheme.iceCyan,
                      ),
                      title: Text(
                        w.hillName,
                        style: AppTheme.displayStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        '${w.weekendStartIso} • ${w.verdict.label} • ${w.snapshotTotalSnowCm.toStringAsFixed(0)}cm',
                        style: AppTheme.bodyStyle(
                          fontSize: 11.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: 'Unwatch',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => vm.unwatchWeekend(w.key),
                      ),
                    ),
                  ),

                const Divider(height: 26),

                // 4. Alert Settings
                Text(
                  'ALERT SETTINGS',
                  style: AppTheme.telemetryStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: colors.primary,
                  ),
                ),
                if (kIsWeb) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Background push notifications and quiet-hours schedules are available on the Android app.',
                    style: AppTheme.bodyStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ] else ...[
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Push Notifications'),
                    value: vm.globalAlertsEnabled,
                    onChanged: vm.setGlobalAlertsEnabled,
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Quiet Hours (22:00–07:00)'),
                    value: vm.quietHoursEnabled,
                    onChanged: vm.setQuietHoursEnabled,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Default Snow Threshold: >= ${vm.defaultMinSnowCm} cm • Max Gusts: <= ${vm.defaultMaxGustMph} mph',
                    style: AppTheme.bodyStyle(
                      fontSize: 11.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: CustomHillAlertRule.snowThresholdOptions
                        .map(
                          (cm) => ChoiceChip(
                            label: Text('${cm}cm'),
                            selected: vm.defaultMinSnowCm == cm,
                            onSelected: (_) => vm.setDefaultMinSnowCm(cm),
                          ),
                        )
                        .toList(),
                  ),
                ],

                const Divider(height: 26),

                // 5. Version & Dev Info
                Text(
                  'VERSION & DEV INFO',
                  style: AppTheme.telemetryStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  vm.isOffline
                      ? (vm.offlineStatusLabel ?? 'Offline')
                      : 'Cache: ${vm.isFromCache ? 'Cached' : 'Live'} • Updated $updatedStr',
                  style: AppTheme.bodyStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: vm.isLoading
                          ? null
                          : () => vm.refresh(forceRefresh: true),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Refresh'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        context.push('/about');
                      },
                      child: const Text('Credits & Info'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'QA Scenario Simulator',
                  style: AppTheme.bodyStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: QaSimulationPreset.values.map((preset) {
                    return ChoiceChip(
                      label: Text(preset.label),
                      selected: vm.qaPreset == preset,
                      onSelected: (_) => vm.setQaPreset(preset),
                    );
                  }).toList(),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
