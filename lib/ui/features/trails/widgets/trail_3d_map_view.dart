import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/platform/platform_env.dart';
import '../../../../domain/models/trail_models.dart';
import '../../../core/theme/app_theme.dart';
import 'trail_3d_web_frame.dart';
import 'trail_theme.dart';

/// 3D Terrain viewer for Trails Mode mirroring ScotSnow's MapLibre GL JS
/// pattern (`assets/maps/trail_3d_viewer.html`), rendering underfoot-coloured
/// route segments, POI pins, and the live synced scrubber marker.
class Trail3DMapView extends StatefulWidget {
  const Trail3DMapView({
    super.key,
    required this.route,
    required this.points,
    required this.pointUnderfoot,
    required this.scrubLat,
    required this.scrubLon,
  });

  final TrailRoute route;
  final List<TrailTrackPoint> points;
  final List<UnderfootState> pointUnderfoot;
  final double scrubLat;
  final double scrubLon;

  @override
  State<Trail3DMapView> createState() => _Trail3DMapViewState();
}

class _Trail3DMapViewState extends State<Trail3DMapView> {
  WebViewController? _controller;
  bool _pageReady = false;
  String _lastRouteId = '';

  bool get _supportsWebView => !kIsWeb && isNativeMobileWebViewSupported;

  @override
  void initState() {
    super.initState();
    if (_supportsWebView) {
      _initWebView();
    }
  }

  @override
  void didUpdateWidget(covariant Trail3DMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_supportsWebView && _pageReady && _controller != null) {
      if (oldWidget.route.id != widget.route.id ||
          oldWidget.points.length != widget.points.length ||
          _lastRouteId != widget.route.id) {
        _pushPayload();
      } else if (oldWidget.scrubLat != widget.scrubLat ||
          oldWidget.scrubLon != widget.scrubLon) {
        _pushScrub();
      }
    }
  }

  Future<void> _initWebView() async {
    final html = await rootBundle.loadString('assets/maps/trail_3d_viewer.html');
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(TrailColors.abyssBg)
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

  Map<String, dynamic> _buildPayload() {
    final pts = widget.points;
    final uf = widget.pointUnderfoot;
    final segments = <Map<String, dynamic>>[];

    var minLat = 90.0;
    var maxLat = -90.0;
    var minLon = 180.0;
    var maxLon = -180.0;

    for (var i = 0; i < pts.length; i++) {
      final p = pts[i];
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lon < minLon) minLon = p.lon;
      if (p.lon > maxLon) maxLon = p.lon;
      if (i > 0) {
        final prev = pts[i - 1];
        final state = i < uf.length ? uf[i] : UnderfootState.damp;
        segments.add({
          'lat1': prev.lat,
          'lon1': prev.lon,
          'lat2': p.lat,
          'lon2': p.lon,
          'color': TrailColors.hexForUnderfoot(state),
        });
      }
    }

    final centerLat = pts.isNotEmpty
        ? (minLat + maxLat) * 0.5
        : widget.route.startPoint.lat;
    final centerLon = pts.isNotEmpty
        ? (minLon + maxLon) * 0.5
        : widget.route.startPoint.lon;

    return {
      'trailId': widget.route.id,
      'center': {
        'lat': centerLat,
        'lon': centerLon,
        'zoom': widget.route.category == TrailCategory.peak ? 11.4 : 8.5,
      },
      if (pts.length >= 2)
        'fitBounds': {
          'minLat': minLat - 0.02,
          'maxLat': maxLat + 0.02,
          'minLon': minLon - 0.02,
          'maxLon': maxLon + 0.02,
        },
      'segments': segments,
      'pois': widget.route.pois
          .map(
            (p) => {
              'name': p.name,
              'lat': p.lat,
              'lon': p.lon,
              'emoji': TrailColors.emojiForPoi(p.category),
              'bookAhead': p.bookAhead,
            },
          )
          .toList(),
      'scrub': {
        'lat': widget.scrubLat,
        'lon': widget.scrubLon,
      },
    };
  }

  void _pushPayload() {
    if (!_pageReady || _controller == null) return;
    _lastRouteId = widget.route.id;
    final payloadJson = jsonEncode(_buildPayload());
    _controller!.runJavaScript(
      'window.ScotSnowTrail3D && window.ScotSnowTrail3D.setPayload($payloadJson);',
    );
  }

  void _pushScrub() {
    if (!_pageReady || _controller == null) return;
    final scrubJson = jsonEncode({
      'lat': widget.scrubLat,
      'lon': widget.scrubLon,
    });
    _controller!.runJavaScript(
      'window.ScotSnowTrail3D && window.ScotSnowTrail3D.setScrub($scrubJson);',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return Trail3DWebFrame(
        payloadJson: jsonEncode(_buildPayload()),
        scrubJson: jsonEncode({
          'lat': widget.scrubLat,
          'lon': widget.scrubLon,
        }),
      );
    }

    if (!_supportsWebView) {
      return Container(
        color: TrailColors.abyssBg,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.terrain_rounded,
              size: 32,
              color: TrailColors.ukmoCyan,
            ),
            const SizedBox(height: 8),
            Text(
              '3D Underfoot Terrain (${widget.route.name})',
              style: AppTheme.displayStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              'Interactive MapLibre 3D terrain runs in Web & Android/iOS builds.',
              style: AppTheme.bodyStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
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
