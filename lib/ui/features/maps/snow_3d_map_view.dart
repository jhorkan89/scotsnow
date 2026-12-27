import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Pure timeline math shared/mirrored by the 3D Snow Map viewer.
class Snow3DTimelineMath {
  const Snow3DTimelineMath._();

  /// Rolling accumulation over [windowHours] ending at [endIndex] (inclusive).
  /// Preserves accumulated snow across dry (`0.0`) hours between showers.
  static double rollingAccumulation(
    List<double> hourlyValues,
    int endIndex,
    int windowHours,
  ) {
    if (hourlyValues.isEmpty || endIndex < 0 || windowHours <= 0) return 0.0;
    final safeEnd = endIndex.clamp(0, hourlyValues.length - 1);
    final start = math.max(0, safeEnd - windowHours + 1);
    var sum = 0.0;
    for (var i = start; i <= safeEnd; i++) {
      final v = hourlyValues[i];
      if (v > 0) sum += v;
    }
    return sum;
  }

  /// Resolves lying snow depth (cm), falling back gracefully to estimated base
  /// + cumulative snow with [isEstimated] = `true` when `snow_depth` is absent.
  static ({double depthCm, bool isEstimated}) resolveDepthCm({
    double? reportedDepthCm,
    double? fallbackBaseDepthCm,
    double cumulativeSnowCm = 0.0,
  }) {
    if (reportedDepthCm != null && reportedDepthCm >= 0) {
      return (depthCm: reportedDepthCm, isEstimated: false);
    }
    final est = ((fallbackBaseDepthCm ?? 0.0) + cumulativeSnowCm).clamp(
      0.0,
      500.0,
    );
    return (depthCm: est, isEstimated: true);
  }

  /// Groups hourly [times] by local calendar day (max 7) and selects each day's
  /// midday (`12:00`, or closest-to-12:00, breaking ties toward peak snow) index.
  static List<({String label, String dateIso, int frameIndex})>
      buildDayJumpTargets(
    List<DateTime> times, {
    List<double>? hourlySnow,
  }) {
    if (times.isEmpty) return const [];
    final byDay = <String, List<int>>{};
    final dayOrder = <String>[];

    for (var i = 0; i < times.length; i++) {
      final local = times[i].toLocal();
      final iso =
          '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
      if (!byDay.containsKey(iso)) {
        if (dayOrder.length >= 7) continue;
        dayOrder.add(iso);
        byDay[iso] = [];
      }
      byDay[iso]!.add(i);
    }

    final targets = <({String label, String dateIso, int frameIndex})>[];
    for (final iso in dayOrder) {
      final indices = byDay[iso]!;
      var bestIdx = indices.first;
      var bestDist = 999;
      var bestSnow = -1.0;

      for (final idx in indices) {
        final h = times[idx].toLocal().hour;
        final dist = (h - 12).abs();
        final snow = (hourlySnow != null && idx < hourlySnow.length)
            ? hourlySnow[idx]
            : 0.0;
        if (dist < bestDist || (dist == bestDist && snow > bestSnow)) {
          bestDist = dist;
          bestSnow = snow;
          bestIdx = idx;
        }
      }
      final dt = times[bestIdx].toLocal();
      targets.add((
        label: DateFormat('EEE').format(dt),
        dateIso: iso,
        frameIndex: bestIdx,
      ));
    }
    return targets;
  }
}

/// Launches the fullscreen interactive 3D Snow, Piste & Wind-Loading Map.
Future<void> showFullscreenSnow3DMap(
  BuildContext context, {
  required AppStateViewModel viewModel,
  required String initialHillId,
}) {
  return showDialog<void>(
    context: context,
    useSafeArea: false,
    builder: (ctx) => Dialog.fullscreen(
      backgroundColor: AppTheme.abyssBg,
      child: SafeArea(
        child: Snow3DMapView(
          viewModel: viewModel,
          initialHillId: initialHillId,
          isFullscreen: true,
          onClose: () => Navigator.of(ctx).pop(),
        ),
      ),
    ),
  );
}

/// Bundled MapLibre GL JS v6.23.1 3D terrain viewer draped with Open-Meteo
/// snowpack (`New Snow | Depth | Precip`), snow-line contour, lee-slope
/// wind-loading, Play/Pause animation, Day-Jump pills, and OpenSnowMap pistes.
class Snow3DMapView extends StatefulWidget {
  const Snow3DMapView({
    super.key,
    required this.viewModel,
    required this.initialHillId,
    this.isFullscreen = false,
    this.onClose,
  });

  final AppStateViewModel viewModel;
  final String initialHillId;
  final bool isFullscreen;
  final VoidCallback? onClose;

  static const Map<String, ({double summitLat, double summitLon, double bearing})>
      _summitCoords = {
    'cairngorm': (summitLat: 57.1168, summitLon: -3.6435, bearing: 165.0),
    'glencoe': (summitLat: 56.6152, summitLon: -4.8355, bearing: 195.0),
    'nevis_range': (summitLat: 56.8170, summitLon: -4.9600, bearing: 170.0),
    'glenshee': (summitLat: 56.8850, summitLon: -3.3760, bearing: 155.0),
    'lecht': (summitLat: 57.2030, summitLon: -3.2610, bearing: 210.0),
  };

  static double _round1(double v) => (v * 10.0).round() / 10.0;

  /// Builds the compact JSON bridge payload for all Big 5 resorts using
  /// already-fetched Open-Meteo hourly forecasts (zero extra network API calls).
  static Map<String, dynamic> buildBridgePayload(
    AppStateViewModel vm,
    String initialHillId, {
    required bool isDark,
    required bool isInline,
  }) {
    final big5 = vm.allHills
        .where((h) => h.category == HillCategory.scottishBig5)
        .toList();
    final resortsJson = <Map<String, dynamic>>[];

    for (final hill in big5) {
      final summary = vm.getHillSummary(hill.id);
      final fc = summary?.forecast;
      final meta = _summitCoords[hill.id];

      final labels = <String>[];
      final snowLineM = <int>[];
      final windMph = <int>[];
      final windDir = <int>[];
      final baseRainMm = <double>[];
      final snowUkmo = <double>[];
      final snowEcmwf = <double>[];
      final snowGfs = <double>[];
      final depthUkmo = <double?>[];
      final depthEcmwf = <double?>[];
      final depthGfs = <double?>[];
      final times = <DateTime>[];
      final consensusSnow = <double>[];

      if (fc != null && fc.next7dHourly.isNotEmpty) {
        final limit = math.min(168, fc.next7dHourly.length);
        for (var i = 0; i < limit; i++) {
          final pt = fc.next7dHourly[i];
          times.add(pt.time);
          labels.add(
            i == 0 ? 'Now' : DateFormat('EEE HH:mm').format(pt.time.toLocal()),
          );
          snowLineM.add(
            (pt.freezingLevelM ?? fc.currentFreezingLevelM ?? 900.0).round(),
          );
          windMph.add(
            (pt.midGustMph ?? pt.summitGustMph ?? fc.slopesCurrent.gustMph ?? 15.0)
                .round(),
          );
          windDir.add(
            (pt.midWindDirectionDeg ??
                    pt.windDirectionDeg ??
                    fc.slopesCurrent.windDirectionDeg ??
                    240.0)
                .round(),
          );
          baseRainMm.add(_round1(pt.baseRainMm ?? pt.rainMm ?? 0.0));

          final u = pt.ukmoSnowCm ?? pt.snowfallCm;
          final e = pt.ecmwfSnowCm ?? pt.snowfallCm;
          final g = pt.gfsSnowCm ?? pt.snowfallCm;
          snowUkmo.add(_round1(u));
          snowEcmwf.add(_round1(e));
          snowGfs.add(_round1(g));
          consensusSnow.add(pt.snowfallCm);

          depthUkmo.add(pt.ukmoSnowDepthCm != null ? _round1(pt.ukmoSnowDepthCm!) : null);
          depthEcmwf.add(pt.ecmwfSnowDepthCm != null ? _round1(pt.ecmwfSnowDepthCm!) : null);
          depthGfs.add(pt.gfsSnowDepthCm != null ? _round1(pt.gfsSnowDepthCm!) : null);
        }
      } else {
        labels.add('Now');
        snowLineM.add((fc?.currentFreezingLevelM ?? 900.0).round());
        windMph.add((fc?.slopesCurrent.gustMph ?? 15.0).round());
        windDir.add((fc?.slopesCurrent.windDirectionDeg ?? 240.0).round());
        baseRainMm.add(0.0);
        snowUkmo.add(0.0);
        snowEcmwf.add(0.0);
        snowGfs.add(0.0);
        depthUkmo.add(fc?.modelSnowDepthCm);
        depthEcmwf.add(fc?.modelSnowDepthCm);
        depthGfs.add(fc?.modelSnowDepthCm);
      }

      final dayJumps = Snow3DTimelineMath.buildDayJumpTargets(
        times,
        hourlySnow: consensusSnow,
      )
          .map((d) => {'label': d.label, 'idx': d.frameIndex})
          .toList();

      resortsJson.add({
        'id': hill.id,
        'name': hill.name
            .replaceAll(' Mountain Resort', '')
            .replaceAll(' Ski Centre', '')
            .replaceAll(' Mountain', ''),
        'lat': hill.mapCenterLat,
        'lon': hill.mapCenterLon,
        'summitLat': meta?.summitLat ?? hill.latitude,
        'summitLon': meta?.summitLon ?? hill.longitude,
        'zoom': hill.mapPreviewZoom,
        'pitch': 58,
        'bearing': meta?.bearing ?? 165.0,
        'baseElevM': hill.baseElevationM,
        'summitElevM': hill.summitElevationM,
        'baseSnowDepthCm': _round1(fc?.modelSnowDepthCm ?? 0.0),
        'labels': labels,
        'dayJumps': dayJumps,
        'snowLineM': snowLineM,
        'windMph': windMph,
        'windDir': windDir,
        'baseRainMm': baseRainMm,
        'snowUkmo': snowUkmo,
        'snowEcmwf': snowEcmwf,
        'snowGfs': snowGfs,
        'depthUkmo': depthUkmo,
        'depthEcmwf': depthEcmwf,
        'depthGfs': depthGfs,
      });
    }

    final resolvedInitial = resortsJson.any((r) => r['id'] == initialHillId)
        ? initialHillId
        : (resortsJson.isNotEmpty ? resortsJson.first['id'] : 'cairngorm');

    return {
      'isDark': isDark,
      'isInline': isInline,
      'initialHillId': resolvedInitial,
      'resorts': resortsJson,
    };
  }

  @override
  State<Snow3DMapView> createState() => _Snow3DMapViewState();
}

class _Snow3DMapViewState extends State<Snow3DMapView>
    with WidgetsBindingObserver {
  WebViewController? _controller;
  bool _pageReady = false;

  bool get _supportsWebView {
    if (kIsWeb) return false;
    try {
      if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
      return Platform.isAndroid || Platform.isIOS;
    } catch (_) {
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_supportsWebView) {
      _initWebView();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pausePlayback();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pausePlayback();
    }
  }

  void _pausePlayback() {
    if (!_pageReady || _controller == null) return;
    _controller!.runJavaScript(
      'window.ScotSnow3D && window.ScotSnow3D.pause && window.ScotSnow3D.pause();',
    );
  }

  Future<void> _initWebView() async {
    final html = await rootBundle.loadString('assets/maps/snow_3d_viewer.html');
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0B131C))
      ..addJavaScriptChannel(
        'ScotSnowBridge',
        onMessageReceived: (msg) {
          if (msg.message == 'close') {
            _pausePlayback();
            widget.onClose?.call();
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _pageReady = true;
            _pushPayload();
          },
        ),
      );
    await controller.loadHtmlString(html, baseUrl: 'https://scotsnow.app/');
    if (mounted) {
      setState(() => _controller = controller);
    }
  }

  void _pushPayload() {
    if (!_pageReady || _controller == null || !mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final payload = Snow3DMapView.buildBridgePayload(
      widget.viewModel,
      widget.initialHillId,
      isDark: isDark,
      isInline: !widget.isFullscreen,
    );
    _controller!.runJavaScript(
      'window.ScotSnow3D && window.ScotSnow3D.setPayload(${jsonEncode(payload)});',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_supportsWebView) {
      final colors = Theme.of(context).colorScheme;
      return Container(
        color: colors.surfaceContainerHighest,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.landscape_rounded, size: 34, color: colors.primary),
            const SizedBox(height: 8),
            Text(
              '3D Snow, Piste & Wind-Loading Map',
              style: AppTheme.displayStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              'Interactive MapLibre 3D terrain runs on Android & iOS devices.',
              style: AppTheme.bodyStyle(
                fontSize: 12,
                color: colors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    if (_controller == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return WebViewWidget(
      controller: _controller!,
      gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
        Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
      },
    );
  }
}
