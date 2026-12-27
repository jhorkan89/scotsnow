import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/core/platform/platform_env.dart';
import 'package:scotsnow/data/services/offline_map_pack_service.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/instrument_panel.dart';
import 'package:scotsnow/ui/core/widgets/wind_direction_badge.dart';
import 'package:scotsnow/ui/features/snow_tracker/widgets/windy_web_frame.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

enum SnowMapLayer {
  pins('Pins'),
  contours('Contours'),
  wind('Wind');

  const SnowMapLayer(this.label);
  final String label;
}

/// Hybrid Scotland Snow Map supporting:
/// - `Pins`: offline-ready native [FlutterMap] with mid-mountain consensus snow & [WindDirectionBadge]s
/// - `Contours` / `Wind`: embedded Windy.com WebView locked over the Scottish Highlands
class ScotlandSnowMap extends StatefulWidget {
  const ScotlandSnowMap({
    super.key,
    required this.hills,
    required this.selectedCategory,
    required this.snowForHill,
    required this.windowLabel,
    this.onLayerChanged,
    this.onLaunch3D,
  });

  final List<HillSummaryItem> hills;
  final HillCategory selectedCategory;
  final double Function(HillSummaryItem item) snowForHill;
  final String windowLabel;
  final ValueChanged<SnowMapLayer>? onLayerChanged;
  final VoidCallback? onLaunch3D;

  static const String windyLiveUrl =
      'https://www.windy.com/56.85/-4.15?56.85,-4.15,7';

  static String windyEmbedUrl(SnowMapLayer layer) {
    final overlay = layer == SnowMapLayer.wind ? 'wind' : 'snowAccu';
    return 'https://embed.windy.com/embed.html'
        '?type=map&location=coordinates'
        '&metricRain=mm&metricTemp=%C2%B0C&metricWind=mph'
        '&zoom=7&overlay=$overlay&product=ecmwf&level=surface'
        '&lat=56.85&lon=-4.15';
  }

  static String windyWrapperHtml(SnowMapLayer layer) {
    final src = windyEmbedUrl(layer);
    return '<!doctype html><html><head>'
        '<meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">'
        '<style>html, body, iframe { width: 100%; height: 100%; margin: 0; padding: 0; border: 0; overflow: hidden; background: #070C12; }</style>'
        '</head><body><iframe src="$src" frameborder="0" allowfullscreen></iframe></body></html>';
  }

  /// Permits only Windy embed origins & local wrapper resources inside the
  /// embedded WebView; external links (e.g. OpenStreetMap attribution) open externally.
  static bool shouldAllowWindyNavigation(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'about' || scheme == 'data') return true;
    if (scheme != 'http' && scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    if (host == 'scotsnow.app' || host == 'embed.windy.com') return true;
    const allowedWindySubdomains = {
      'tiles.windy.com',
      'ims.windy.com',
      'node.windy.com',
      'static.windy.com',
      'assets.windy.com',
      'content.windy.com',
    };
    if (allowedWindySubdomains.contains(host)) return true;
    if (host == 'windy.com' && uri.path.startsWith('/embed')) return true;
    return false;
  }

  @override
  State<ScotlandSnowMap> createState() => _ScotlandSnowMapState();
}

class _ScotlandSnowMapState extends State<ScotlandSnowMap> {
  SnowMapLayer _layer = SnowMapLayer.pins;
  WebViewController? _webController;
  SnowMapLayer? _loadedWebLayer;

  bool get _supportsEmbeddedWebView =>
      !kIsWeb && isNativeMobileWebViewSupported;

  void _ensureWebViewFor(SnowMapLayer layer) {
    if (!_supportsEmbeddedWebView || layer == SnowMapLayer.pins) return;
    final html = ScotlandSnowMap.windyWrapperHtml(layer);
    if (_webController == null) {
      _webController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(AppTheme.abyssBg)
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (request) {
              final uri = Uri.tryParse(request.url);
              if (uri != null && ScotlandSnowMap.shouldAllowWindyNavigation(uri)) {
                return NavigationDecision.navigate;
              }
              if (uri != null) {
                launchUrl(uri, mode: LaunchMode.externalApplication).ignore();
              }
              return NavigationDecision.prevent;
            },
          ),
        )
        ..loadHtmlString(html, baseUrl: 'https://scotsnow.app/');
      _loadedWebLayer = layer;
    } else if (_loadedWebLayer != layer) {
      _webController!.loadHtmlString(html, baseUrl: 'https://scotsnow.app/');
      _loadedWebLayer = layer;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;

    final mapCenter = widget.selectedCategory == HillCategory.scottishBig5
        ? const LatLng(56.92, -4.15)
        : const LatLng(55.45, -3.15);
    final mapZoom = widget.selectedCategory == HillCategory.scottishBig5
        ? 7.3
        : 6.2;

    if (_layer != SnowMapLayer.pins) {
      _ensureWebViewFor(_layer);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          border: Border.all(color: border, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            // Strict top bar above WebView so it never covers Windy's layer drawer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? AppTheme.alpineSurface : AppTheme.glacialSurface,
                border: Border(bottom: BorderSide(color: border, width: 1)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InstrumentSegmentedBar<SnowMapLayer>(
                      dense: true,
                      segments: SnowMapLayer.values
                          .map(
                            (l) => InstrumentSegment(value: l, label: l.label),
                          )
                          .toList(),
                      selected: _layer,
                      onSelected: (l) {
                        setState(() => _layer = l);
                        widget.onLayerChanged?.call(l);
                      },
                    ),
                  ),
                  if (widget.onLaunch3D != null) ...[
                    const SizedBox(width: 8),
                    Material(
                      color: colors.primary.withValues(alpha: 0.14),
                      borderRadius:
                          BorderRadius.circular(AppTheme.controlRadius),
                      child: InkWell(
                        onTap: widget.onLaunch3D,
                        borderRadius:
                            BorderRadius.circular(AppTheme.controlRadius),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            borderRadius:
                                BorderRadius.circular(AppTheme.controlRadius),
                            border: Border.all(
                              color: colors.primary.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            '3D Snow',
                            style: AppTheme.bodyStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: colors.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // Unobstructed middle map / WebView
            Expanded(
              child: _layer == SnowMapLayer.pins
                  ? FlutterMap(
                      key: ValueKey('snow_pins_${widget.selectedCategory.name}'),
                      options: MapOptions(
                        initialCenter: mapCenter,
                        initialZoom: mapZoom,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'uk.co.scotsnow.app',
                          tileProvider:
                              OfflineMapPackService.createCachedTileProvider(),
                        ),
                        MarkerLayer(
                          markers: widget.hills.map((item) {
                            final snowCm = widget.snowForHill(item);
                            final slopes = item.forecast?.slopesCurrent;
                            final gust = slopes?.gustMph ?? slopes?.windMph;
                            final dir = slopes?.windDirectionDeg;
                            final shortName = item.hill.id == 'lecht'
                                ? 'Lecht'
                                : item.hill.name.split(' ').first;
                            // De-overlap Cairngorm & The Lecht on 360px screens
                            final Alignment pinAlign =
                                switch (item.hill.id) {
                              'cairngorm' => Alignment.centerRight,
                              'lecht' => Alignment.centerLeft,
                              _ => Alignment.center,
                            };
                            return Marker(
                              point: LatLng(
                                item.hill.latitude,
                                item.hill.longitude,
                              ),
                              width: 108,
                              height: 58,
                              alignment: pinAlign,
                              child: GestureDetector(
                                onTap: () =>
                                    context.push('/hills/${item.hill.id}'),
                                child: _SnowMapPin(
                                  name: shortName,
                                  snowCm: snowCm,
                                  gustMph: gust,
                                  windDirDeg: dir,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    )
                  : (kIsWeb
                      ? WindyWebFrame(
                          embedUrl: ScotlandSnowMap.windyEmbedUrl(_layer),
                        )
                      : (_supportsEmbeddedWebView && _webController != null
                          ? WebViewWidget(
                              controller: _webController!,
                              gestureRecognizers: <Factory<
                                  OneSequenceGestureRecognizer>>{
                                Factory<OneSequenceGestureRecognizer>(
                                  () => EagerGestureRecognizer(),
                                ),
                              },
                            )
                          : _WindyFallbackView(
                              layer: _layer,
                              onOpenWindy: () => ExternalLauncher.openUrl(
                                context,
                                ScotlandSnowMap.windyLiveUrl,
                              ),
                            ))),
            ),
            // Strict bottom footer strip below WebView so it never slices Windy controls
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? AppTheme.alpineSurface : AppTheme.glacialSurface,
                border: Border(top: BorderSide(color: border, width: 1)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _layer == SnowMapLayer.pins
                          ? 'UKMO / ECMWF / GFS Consensus • Tap pin for detail'
                          : 'Windy ECMWF ${_layer.label} • Scottish Highlands',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.bodyStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => ExternalLauncher.openUrl(
                      context,
                      ScotlandSnowMap.windyLiveUrl,
                    ),
                    child: Text(
                      'Windy Live ↗',
                      style: AppTheme.bodyStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: colors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SnowMapPin extends StatelessWidget {
  const _SnowMapPin({
    required this.name,
    required this.snowCm,
    required this.gustMph,
    required this.windDirDeg,
  });

  final String name;
  final double snowCm;
  final double? gustMph;
  final double? windDirDeg;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppTheme.abyssBg : AppTheme.glacialSurface;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;
    final snowColor = snowCm >= 5.0
        ? AppTheme.heavySnowColor(isDark)
        : Theme.of(context).colorScheme.onSurface;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.displayStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${snowCm.toStringAsFixed(1)} cm',
                  style: AppTheme.telemetryStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: snowColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          WindDirectionBadge(
            speedMph: gustMph,
            windDirectionDeg: windDirDeg,
            size: 20,
          ),
        ],
      ),
    );
  }
}

class _WindyFallbackView extends StatelessWidget {
  const _WindyFallbackView({
    required this.layer,
    required this.onOpenWindy,
  });

  final SnowMapLayer layer;
  final VoidCallback onOpenWindy;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.map_outlined, size: 36, color: colors.primary),
            const SizedBox(height: 8),
            Text(
              'Windy ${layer.label} Overlay',
              style: AppTheme.displayStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Interactive Windy ${layer.label.toLowerCase()} overlay runs on Android & iOS devices.',
              textAlign: TextAlign.center,
              style: AppTheme.bodyStyle(
                fontSize: 12.5,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            InstrumentActionButton(
              label: 'Open Windy Live ↗',
              primary: true,
              onPressed: onOpenWindy,
            ),
          ],
        ),
      ),
    );
  }
}
