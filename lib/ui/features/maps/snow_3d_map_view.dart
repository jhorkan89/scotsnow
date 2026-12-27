import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:webview_flutter/webview_flutter.dart';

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
/// snowpack, snow-line contour, lee-slope wind-loading, and OpenSnowMap pistes.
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

  /// Builds the compact JSON bridge payload for all Big 5 resorts using
  /// already-fetched Open-Meteo forecasts (zero extra network API calls).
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
      final frames = <Map<String, dynamic>>[];

      if (fc != null && fc.next7dHourly.isNotEmpty) {
        for (var i = 0; i < fc.next7dHourly.length && frames.length < 28; i += 6) {
          final slice = fc.next7dHourly.sublist(
            i,
            (i + 6).clamp(0, fc.next7dHourly.length),
          );
          final first = slice.first;
          double sumUkmo = 0, sumEcmwf = 0, sumGfs = 0, sumRain = 0;
          for (final pt in slice) {
            sumUkmo += pt.ukmoSnowCm ?? pt.snowfallCm;
            sumEcmwf += pt.ecmwfSnowCm ?? pt.snowfallCm;
            sumGfs += pt.gfsSnowCm ?? pt.snowfallCm;
            sumRain += pt.rainMm ?? 0.0;
          }
          frames.add({
            'label': i == 0
                ? 'Now'
                : DateFormat('EEE HH:mm').format(first.time.toLocal()),
            'snowLineM':
                first.freezingLevelM ?? fc.currentFreezingLevelM ?? 900.0,
            'windMph':
                first.midGustMph ?? first.summitGustMph ?? fc.slopesCurrent.gustMph ?? 15.0,
            'windOriginDeg':
                first.midWindDirectionDeg ?? first.windDirectionDeg ?? fc.slopesCurrent.windDirectionDeg ?? 240.0,
            'models': {
              'ukmo': {'summitSnowCm': sumUkmo, 'baseRainMm': sumRain},
              'ecmwf': {'summitSnowCm': sumEcmwf, 'baseRainMm': sumRain},
              'gfs': {'summitSnowCm': sumGfs, 'baseRainMm': sumRain},
            },
          });
        }
      } else {
        frames.add({
          'label': 'Now',
          'snowLineM': fc?.currentFreezingLevelM ?? 900.0,
          'windMph': fc?.slopesCurrent.gustMph ?? 15.0,
          'windOriginDeg': fc?.slopesCurrent.windDirectionDeg ?? 240.0,
          'models': {
            'ukmo': {'summitSnowCm': 0.0, 'baseRainMm': 0.0},
            'ecmwf': {'summitSnowCm': 0.0, 'baseRainMm': 0.0},
            'gfs': {'summitSnowCm': 0.0, 'baseRainMm': 0.0},
          },
        });
      }

      resortsJson.add({
        'id': hill.id,
        'name': hill.name.replaceAll(' Mountain Resort', '').replaceAll(' Ski Centre', '').replaceAll(' Mountain', ''),
        'lat': hill.mapCenterLat,
        'lon': hill.mapCenterLon,
        'summitLat': meta?.summitLat ?? hill.latitude,
        'summitLon': meta?.summitLon ?? hill.longitude,
        'zoom': hill.mapPreviewZoom,
        'pitch': 58,
        'bearing': meta?.bearing ?? 165.0,
        'baseElevM': hill.baseElevationM,
        'summitElevM': hill.summitElevationM,
        'baseSnowDepthCm': fc?.modelSnowDepthCm ?? 0.0,
        'frames': frames,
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

class _Snow3DMapViewState extends State<Snow3DMapView> {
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
    if (_supportsWebView) {
      _initWebView();
    }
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
