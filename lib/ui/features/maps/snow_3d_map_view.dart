import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/core/platform/platform_env.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/features/maps/snow_3d_web_frame.dart';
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

  /// Groups hourly [times] by local calendar day (supporting 7–8+ calendar days
  /// when a 168h window rolls across 8 dates) and selects each day's midday
  /// (`12:00`, or closest-to-12:00, breaking ties toward peak snow) index.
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
        dayOrder.add(iso);
        byDay[iso] = [];
      }
      byDay[iso]!.add(i);
    }

    final rawTargets =
        <({String baseLabel, int dayNum, String dateIso, int frameIndex})>[];
    final weekdayCounts = <String, int>{};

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
      final baseLabel = DateFormat('EEE').format(dt);
      weekdayCounts[baseLabel] = (weekdayCounts[baseLabel] ?? 0) + 1;
      rawTargets.add((
        baseLabel: baseLabel,
        dayNum: dt.day,
        dateIso: iso,
        frameIndex: bestIdx,
      ));
    }

    return rawTargets
        .map(
          (t) => (
            label: (weekdayCounts[t.baseLabel] ?? 0) > 1
                ? '${t.baseLabel} ${t.dayNum}'
                : t.baseLabel,
            dateIso: t.dateIso,
            frameIndex: t.frameIndex,
          ),
        )
        .toList();
  }

  /// Resolves the exact day-jump pill index for [frameIdx] by matching its local
  /// calendar date against [targets], ensuring Day 8 highlights pill index 7.
  static int activeDayJumpIndex(
    List<DateTime> times,
    int frameIdx,
    List<({String label, String dateIso, int frameIndex})> targets,
  ) {
    if (times.isEmpty || targets.isEmpty) return 0;
    final safeIdx = frameIdx.clamp(0, times.length - 1);
    final local = times[safeIdx].toLocal();
    final iso =
        '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
    final exact = targets.indexWhere((t) => t.dateIso == iso);
    if (exact >= 0) return exact;
    var bestIdx = 0;
    var bestDist = 1 << 30;
    for (var i = 0; i < targets.length; i++) {
      final d = (targets[i].frameIndex - safeIdx).abs();
      if (d < bestDist) {
        bestDist = d;
        bestIdx = i;
      }
    }
    return bestIdx;
  }
}

enum PointInspectorCondition {
  leeLoading('AMBER: Lee-Loading', true),
  windScouredRidge('Wind-Scoured Ridge', false),
  dryPowder('Dry Powder', false),
  wetThawZone('Wet / Thaw Zone', false),
  coldDry('Cold & Dry', false);

  const PointInspectorCondition(this.label, this.isAmberHighlight);
  final String label;
  final bool isAmberHighlight;
}

/// Pure terrain-point math mirrored 1:1 in `assets/maps/snow_3d_viewer.html`.
class Snow3DPointInspectorMath {
  const Snow3DPointInspectorMath._();

  static const double minVisualDepthCm = 2.5;

  /// Environmental lapse rate (`0.65°C / 100 m`) anchored to actual 0°C
  /// [freezingLevelM] (or `snowLineM + 200` if only snow line is provided).
  static double localTempC({
    required double elevationM,
    double? freezingLevelM,
    double? snowLineM,
  }) {
    final effectiveFreezeM = freezingLevelM ?? ((snowLineM ?? 900.0) + 200.0);
    return (effectiveFreezeM - elevationM) * 0.0065;
  }

  /// Orographic snow scaling anchored at `1.0×` at [slopesElevM] and capped
  /// at `1.10×` at [summitElevM], keeping valley floors (`0.15–0.55×`) lighter.
  static double orographicMultiplier({
    required double elevationM,
    required int baseElevM,
    required int slopesElevM,
    required int summitElevM,
  }) {
    final base = math.max(150, baseElevM).toDouble();
    final slopes = math.max(base + 80.0, slopesElevM.toDouble());
    final summit = math.max(slopes + 80.0, summitElevM.toDouble());
    if (elevationM <= base) {
      final frac = (elevationM / base).clamp(0.0, 1.0);
      return 0.15 + 0.40 * frac;
    }
    if (elevationM <= slopes) {
      final frac = ((elevationM - base) / (slopes - base)).clamp(0.0, 1.0);
      return 0.55 + 0.45 * frac;
    }
    final frac = ((elevationM - slopes) / (summit - slopes)).clamp(0.0, 1.0);
    return 1.00 + 0.10 * frac;
  }

  static double estimatePointSnowCm({
    required double resortSnowCm,
    required double elevationM,
    required double snowLineM,
    required int baseElevM,
    required int slopesElevM,
    required int summitElevM,
    required bool isDepthMode,
  }) {
    if (resortSnowCm <= 0) return 0.0;
    final oro = orographicMultiplier(
      elevationM: elevationM,
      baseElevM: baseElevM,
      slopesElevM: slopesElevM,
      summitElevM: summitElevM,
    );
    if (isDepthMode) {
      final slFade = elevationM >= snowLineM
          ? 1.0
          : math.max(0.0, 1.0 - (snowLineM - elevationM) / 250.0);
      return resortSnowCm * oro * slFade;
    }
    if (elevationM < snowLineM) return 0.0;
    final slRamp = ((elevationM - snowLineM) / 80.0).clamp(0.35, 1.0);
    return resortSnowCm * oro * slRamp;
  }

  static bool isDepthVisible(double effectiveDepthCm) =>
      effectiveDepthCm >= minVisualDepthCm;

  static bool isGridEstimatedDepth({
    required bool isFallbackEstimated,
    required double rawDepthCm,
  }) =>
      isFallbackEstimated || rawDepthCm <= 5.0;

  static double angularDiffDeg(double a, double b) =>
      (((a - b) % 360.0 + 540.0) % 360.0 - 180.0).abs();

  static String aspectToCompass8(double aspectDeg) {
    const dirs = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final idx = (((aspectDeg % 360.0) + 360.0) % 360.0 / 45.0).round() % 8;
    return dirs[idx];
  }

  static double estimatePointWindMph({
    required double resortWindMph,
    required double elevationM,
    required double aspectDeg,
    required double windOriginDeg,
    required int baseElevM,
    required int summitElevM,
  }) {
    final span = math.max(100, summitElevM - baseElevM).toDouble();
    final t = ((elevationM - baseElevM) / span).clamp(-0.2, 1.15);
    var mult = (0.55 + 0.70 * t).clamp(0.45, 1.35);
    if (angularDiffDeg(aspectDeg, windOriginDeg) <= 65.0 && t >= 0.5) {
      mult = math.min(1.40, mult * 1.10);
    }
    return resortWindMph * mult;
  }

  static PointInspectorCondition classifyCondition({
    required double elevationM,
    required double slopeDeg,
    required double aspectDeg,
    required double windOriginDeg,
    required double estWindMph,
    required double localTempC,
    required double snowLineM,
    required int summitElevM,
    required double estSnowCm,
    required double effectiveDepthCm,
  }) {
    final downwindDeg = (windOriginDeg + 180.0) % 360.0;
    final hasLooseOrFallingSnow = estSnowCm > 0.5 || effectiveDepthCm >= 3.0;
    if (slopeDeg >= 15.0 &&
        slopeDeg <= 40.0 &&
        angularDiffDeg(aspectDeg, downwindDeg) <= 55.0 &&
        estWindMph >= 18.0 &&
        hasLooseOrFallingSnow &&
        elevationM >= snowLineM - 60.0) {
      return PointInspectorCondition.leeLoading;
    }

    final isWindward = angularDiffDeg(aspectDeg, windOriginDeg) <= 65.0;
    final isUpperRidge = elevationM >= summitElevM - 120.0;
    if ((isWindward || isUpperRidge) && estWindMph >= 35.0) {
      return PointInspectorCondition.windScouredRidge;
    }

    if (localTempC > 0.5) {
      return PointInspectorCondition.wetThawZone;
    }

    if (localTempC <= -0.5 &&
        (estSnowCm >= 0.5 || effectiveDepthCm >= minVisualDepthCm)) {
      return PointInspectorCondition.dryPowder;
    }

    return PointInspectorCondition.coldDry;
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

  static const Map<
      String,
      ({
        double summitLat,
        double summitLon,
        double bearing,
        double? cameraLat,
        double? cameraLon,
        double? zoom,
        int? pitch,
      })> _summitCoords = {
    'cairngorm': (
      summitLat: 57.1168,
      summitLon: -3.6435,
      bearing: 165.0,
      cameraLat: null,
      cameraLon: null,
      zoom: null,
      pitch: null,
    ),
    'glencoe': (
      summitLat: 56.6152,
      summitLon: -4.8355,
      bearing: 195.0,
      cameraLat: null,
      cameraLon: null,
      zoom: null,
      pitch: null,
    ),
    'nevis_range': (
      summitLat: 56.8170,
      summitLon: -4.9600,
      bearing: 170.0,
      cameraLat: null,
      cameraLon: null,
      zoom: null,
      pitch: null,
    ),
    'glenshee': (
      summitLat: 56.8850,
      summitLon: -3.3760,
      bearing: 168.0,
      cameraLat: 56.8855,
      cameraLon: -3.4085,
      zoom: 12.8,
      pitch: 62,
    ),
    'lecht': (
      summitLat: 57.2030,
      summitLon: -3.2610,
      bearing: 210.0,
      cameraLat: null,
      cameraLon: null,
      zoom: null,
      pitch: null,
    ),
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
      final freezingLevelM = <int>[];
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
          final freeze =
              (pt.freezingLevelM ?? fc.currentFreezingLevelM ?? 900.0).round();
          freezingLevelM.add(freeze);
          snowLineM.add((freeze - 200).clamp(0, 4000));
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
        final freeze = (fc?.currentFreezingLevelM ?? 900.0).round();
        freezingLevelM.add(freeze);
        snowLineM.add((freeze - 200).clamp(0, 4000));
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

      final dayJumpTargets = Snow3DTimelineMath.buildDayJumpTargets(
        times,
        hourlySnow: consensusSnow,
      );
      final dayJumps = dayJumpTargets
          .map((d) => {'label': d.label, 'idx': d.frameIndex})
          .toList();
      final frameDayIdx = List<int>.generate(
        labels.length,
        (i) => times.isEmpty
            ? 0
            : Snow3DTimelineMath.activeDayJumpIndex(times, i, dayJumpTargets),
      );

      resortsJson.add({
        'id': hill.id,
        'name': hill.name
            .replaceAll(' Mountain Resort', '')
            .replaceAll(' Ski Centre', '')
            .replaceAll(' Mountain', ''),
        'lat': meta?.cameraLat ?? hill.mapCenterLat,
        'lon': meta?.cameraLon ?? hill.mapCenterLon,
        'summitLat': meta?.summitLat ?? hill.latitude,
        'summitLon': meta?.summitLon ?? hill.longitude,
        'zoom': meta?.zoom ?? hill.mapPreviewZoom,
        'pitch': meta?.pitch ?? 58,
        'bearing': meta?.bearing ?? 165.0,
        'baseElevM': hill.baseElevationM,
        'slopesElevM': hill.slopesElevationM,
        'summitElevM': hill.summitElevationM,
        'baseSnowDepthCm': _round1(fc?.modelSnowDepthCm ?? 0.0),
        'labels': labels,
        'dayJumps': dayJumps,
        'frameDayIdx': frameDayIdx,
        'freezingLevelM': freezingLevelM,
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
  final ValueNotifier<int> _webPauseSignal = ValueNotifier<int>(0);

  bool get _supportsWebView => !kIsWeb && isNativeMobileWebViewSupported;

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
    _webPauseSignal.dispose();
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
    if (kIsWeb) {
      _webPauseSignal.value++;
      return;
    }
    if (!_pageReady || _controller == null) return;
    _controller!.runJavaScript(
      'window.ScotSnow3D && window.ScotSnow3D.pause && window.ScotSnow3D.pause();',
    );
  }

  Future<void> _initWebView() async {
    final html = await rootBundle.loadString('assets/maps/snow_3d_viewer.html');
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppTheme.abyssBg)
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
    if (kIsWeb) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final payload = Snow3DMapView.buildBridgePayload(
        widget.viewModel,
        widget.initialHillId,
        isDark: isDark,
        isInline: !widget.isFullscreen,
      );
      return Snow3DWebFrame(
        payloadJson: jsonEncode(payload),
        onClose: widget.onClose,
        pauseNotifier: _webPauseSignal,
      );
    }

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
