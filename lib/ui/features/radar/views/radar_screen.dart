import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/offline_map_pack_service.dart';
import 'package:scotsnow/data/services/radar_tile_client.dart';
import 'package:scotsnow/domain/models/radar_and_news.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';

enum RadarLayerMode {
  liveRadar('Live Radar'),
  snow72h('72h Snow'),
  windGusts('Wind Gusts');

  const RadarLayerMode(this.label);
  final String label;
}

/// Tab 3: Interactive Scotland & Northern England Radar + Windy Forecast Map.
class RadarScreen extends StatefulWidget {
  const RadarScreen({
    super.key,
    required this.viewModel,
    required this.radarRepository,
  });

  final AppStateViewModel viewModel;
  final RadarRepository radarRepository;

  @override
  State<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends State<RadarScreen> {
  RadarLayerMode _layerMode = RadarLayerMode.liveRadar;
  bool _showPistes = false;
  bool _isPlaying = false;
  bool _isLoadingRadar = true;
  String _host = 'https://tilecache.rainviewer.com';
  List<RadarFrame> _frames = const [];
  int _frameIndex = 0;
  int? _previousFrameIndex;
  String? _radarError;
  Timer? _animTimer;
  late final TileProvider _cachedTileProvider;
  late final RadarTileHttpClient _radarHttpClient;
  late final TileProvider _liveRadarTileProvider;

  @override
  void initState() {
    super.initState();
    _cachedTileProvider = OfflineMapPackService.createCachedTileProvider();
    _radarHttpClient = RadarTileHttpClient(
      onTileIssue: (message) {
        if (!mounted || _radarError != null) return;
        setState(() => _radarError = message);
      },
    );
    _liveRadarTileProvider = NetworkTileProvider(
      httpClient: _radarHttpClient,
      cachingProvider: DisabledMapCachingProvider(),
      silenceExceptions: true,
    );
    _loadRadar();
  }

  @override
  void dispose() {
    _animTimer?.cancel();
    _liveRadarTileProvider.dispose();
    _radarHttpClient.close();
    super.dispose();
  }

  Future<void> _loadRadar() async {
    setState(() {
      _isLoadingRadar = true;
    });
    try {
      final result = await widget.radarRepository.loadRadar();
      if (!mounted) return;
      setState(() {
        _isLoadingRadar = false;
        _host = result.host;
        _frames = result.frames;
        _previousFrameIndex = null;
        _frameIndex = result.frames.isEmpty ? 0 : result.frames.length - 1;
        _radarError = result.frames.isEmpty
            ? 'No recent radar frames available — hill pins active.'
            : null;
      });
      if (result.frames.isNotEmpty) {
        unawaited(
          _radarHttpClient.prefetchOverviewFrames(result.host, result.frames),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingRadar = false;
        _frames = const [];
        _previousFrameIndex = null;
        _isPlaying = false;
        _animTimer?.cancel();
        _radarError =
            'Live radar offline or cache expired (>2h) — base map & hill pins active.';
      });
    }
  }

  void _togglePlay() {
    if (_frames.isEmpty) return;
    setState(() => _isPlaying = !_isPlaying);
    _animTimer?.cancel();
    if (_isPlaying) {
      _animTimer = Timer.periodic(const Duration(milliseconds: 1100), (_) {
        if (!mounted || _frames.isEmpty) return;
        setState(() {
          _previousFrameIndex = _frameIndex;
          _frameIndex = (_frameIndex + 1) % _frames.length;
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final items = widget.viewModel.allHills
            .map((h) => widget.viewModel.getHillSummary(h.id))
            .whereType<HillSummaryItem>()
            .toList();

        final activeFrame = _frames.isNotEmpty
            ? _frames[_frameIndex.clamp(0, _frames.length - 1)]
            : null;
        final previousFrame = (_previousFrameIndex != null &&
                _previousFrameIndex != _frameIndex &&
                _previousFrameIndex! >= 0 &&
                _previousFrameIndex! < _frames.length)
            ? _frames[_previousFrameIndex!]
            : null;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Weather Radar'),
            actions: [
              IconButton(
                tooltip: 'Save Offline Map Tiles',
                icon: Icon(
                  widget.viewModel.offlinePackSavedAt != null
                      ? Icons.offline_pin
                      : Icons.download_for_offline_outlined,
                  color: widget.viewModel.offlinePackSavedAt != null
                      ? AppTheme.emeraldOpen
                      : null,
                ),
                onPressed: widget.viewModel.isDownloadingPack
                    ? null
                    : () async {
                        final res =
                            await widget.viewModel.downloadOfflinePack();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              res.success
                                  ? 'Offline map pack cached (${res.tileCount} tiles + forecasts).'
                                  : 'Offline — using previously cached map tiles.',
                            ),
                          ),
                        );
                      },
              ),
              IconButton(
                tooltip: 'Toggle OpenSnowMap Pistes',
                icon: Icon(
                  Icons.downhill_skiing,
                  color: _showPistes ? AppTheme.iceCyan : null,
                ),
                onPressed: () => setState(() => _showPistes = !_showPistes),
              ),
              IconButton(
                tooltip: 'Refresh Radar',
                icon: const Icon(Icons.refresh),
                onPressed: _loadRadar,
              ),
            ],
          ),
          body: Stack(
            children: [
              FlutterMap(
                options: const MapOptions(
                  initialCenter: LatLng(56.15, -3.5),
                  initialZoom: 6.2,
                  minZoom: 5.0,
                  maxZoom: 13.0,
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'uk.co.scotsnow.app',
                    tileProvider: _cachedTileProvider,
                  ),
                  if (_layerMode == RadarLayerMode.liveRadar &&
                      previousFrame != null)
                    TileLayer(
                      key: ValueKey('prev_${previousFrame.path}'),
                      urlTemplate: previousFrame.tileUrlTemplate(_host),
                      userAgentPackageName: 'uk.co.scotsnow.app',
                      tileProvider: _liveRadarTileProvider,
                      maxNativeZoom: 7,
                      maxZoom: 13,
                      tileDisplay: const TileDisplay.instantaneous(),
                    ),
                  if (_layerMode == RadarLayerMode.liveRadar &&
                      activeFrame != null)
                    TileLayer(
                      key: ValueKey(activeFrame.path),
                      urlTemplate: activeFrame.tileUrlTemplate(_host),
                      userAgentPackageName: 'uk.co.scotsnow.app',
                      tileProvider: _liveRadarTileProvider,
                      maxNativeZoom: 7,
                      maxZoom: 13,
                      tileDisplay: const TileDisplay.fadeIn(
                        duration: Duration(milliseconds: 220),
                      ),
                    ),
                  if (_showPistes)
                    TileLayer(
                      urlTemplate:
                          'https://tiles.opensnowmap.org/pistes/{z}/{x}/{y}.png',
                      userAgentPackageName: 'uk.co.scotsnow.app',
                      tileProvider: _cachedTileProvider,
                    ),
                  MarkerLayer(
                    markers: items.map((item) {
                      final color = _markerColor(item);
                      final badgeText = _markerBadge(item);
                      return Marker(
                        point: LatLng(item.hill.latitude, item.hill.longitude),
                        width: 82,
                        height: 44,
                        child: GestureDetector(
                          onTap: () => _showHillSheet(context, item),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: color,
                                  borderRadius: BorderRadius.circular(8),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black38,
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                                child: Text(
                                  badgeText,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Icon(Icons.arrow_drop_down, color: color, size: 18),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
              Positioned(
                top: 10,
                left: 12,
                right: 12,
                child: Column(
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: SegmentedButton<RadarLayerMode>(
                          segments: RadarLayerMode.values
                              .map(
                                (m) => ButtonSegment(
                                  value: m,
                                  label: Text(
                                    m.label,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              )
                              .toList(),
                          selected: {_layerMode},
                          onSelectionChanged: (s) =>
                              setState(() => _layerMode = s.first),
                        ),
                      ),
                    ),
                    if (_layerMode == RadarLayerMode.liveRadar &&
                        (widget.viewModel.isOffline ||
                            (_radarError != null && _frames.isEmpty)))
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: FrostedGlassBar(
                          borderRadius: 14,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.signal_wifi_off_rounded,
                                size: 15,
                                color: AppTheme.stormSlate,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Requires signal — base map & pins active',
                                  style: AppTheme.bodyStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              TextButton(
                                onPressed: _loadRadar,
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  minimumSize: const Size(0, 28),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (_layerMode == RadarLayerMode.liveRadar &&
                        _radarError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: FrostedGlassBar(
                          borderRadius: 14,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.warning_amber_rounded,
                                size: 15,
                                color: AppTheme.amberWarn,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _radarError!,
                                  style: AppTheme.bodyStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.amberWarn,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              TextButton(
                                onPressed: _loadRadar,
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  minimumSize: const Size(0, 28),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (_layerMode == RadarLayerMode.liveRadar &&
                        _isLoadingRadar &&
                        _frames.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: StatusPill(
                          label: 'Loading live radar...',
                          color: AppTheme.iceCyan,
                        ),
                      ),
                  ],
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: MediaQuery.paddingOf(context).bottom + 10,
                child: FrostedGlassBar(
                  borderRadius: 20,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                        if (_layerMode == RadarLayerMode.liveRadar &&
                            _frames.isNotEmpty) ...[
                          Row(
                            children: [
                              IconButton.filledTonal(
                                onPressed: _togglePlay,
                                icon: Icon(
                                  _isPlaying ? Icons.pause : Icons.play_arrow,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Slider(
                                  value: _frameIndex.toDouble(),
                                  min: 0,
                                  max: (_frames.length - 1).toDouble(),
                                  divisions: _frames.length > 1
                                      ? _frames.length - 1
                                      : null,
                                  onChanged: (v) {
                                    setState(() {
                                      _isPlaying = false;
                                      _animTimer?.cancel();
                                      _previousFrameIndex = _frameIndex;
                                      _frameIndex = v.round();
                                    });
                                  },
                                ),
                              ),
                              Text(
                                activeFrame != null
                                    ? DateFormat('HH:mm')
                                        .format(activeFrame.timestamp)
                                    : '--:--',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.tonalIcon(
                            onPressed: widget.viewModel.isOffline
                                ? null
                                : () => ExternalLauncher.openUrl(
                                      context,
                                      'https://www.windy.com/56.887/-3.415?snowAccu,56.2,-3.5,7',
                                    ),
                            icon: Icon(
                              widget.viewModel.isOffline
                                  ? Icons.signal_wifi_off_rounded
                                  : Icons.layers,
                              size: 18,
                            ),
                            label: Text(
                              widget.viewModel.isOffline
                                  ? 'Windy Map • Requires signal'
                                  : 'Open Windy Interactive Snow & Wind Map',
                            ),
                          ),
                        ),
                      ],
                    ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Color _markerColor(HillSummaryItem item) {
    switch (_layerMode) {
      case RadarLayerMode.liveRadar:
        return StatusPill.forVerdict(item.assessment.verdictLabel);
      case RadarLayerMode.snow72h:
        final snow = item.forecast?.consensus72hSnowCm ?? 0;
        if (snow >= 10) return AppTheme.powderViolet;
        if (snow >= 3) return AppTheme.iceCyan;
        return AppTheme.stormSlate;
      case RadarLayerMode.windGusts:
        return StatusPill.forWindRisk(item.assessment.windRisk);
    }
  }

  String _markerBadge(HillSummaryItem item) {
    final shortName = item.hill.name.split(' ').first;
    switch (_layerMode) {
      case RadarLayerMode.liveRadar:
        return shortName;
      case RadarLayerMode.snow72h:
        final snow = item.forecast?.consensus72hSnowCm ?? 0;
        return '$shortName ${snow.toStringAsFixed(0)}cm';
      case RadarLayerMode.windGusts:
        final gust = item.forecast?.summitCurrent.gustMph;
        return gust != null ? '$shortName ${gust.round()}mph' : shortName;
    }
  }

  void _showHillSheet(BuildContext context, HillSummaryItem item) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) {
        final fc = item.forecast;
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.hill.name,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                item.assessment.distanceMiles != null &&
                        widget.viewModel.origin != null
                    ? '${item.hill.region} • ${item.assessment.distanceMiles} mi from ${widget.viewModel.origin!.postcode}'
                    : item.hill.region,
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  StatusPill(
                    label: item.assessment.verdictLabel,
                    color: StatusPill.forVerdict(item.assessment.verdictLabel),
                  ),
                  if (fc != null)
                    StatusPill(
                      label:
                          '72h Snow: ${fc.consensus72hSnowCm.toStringAsFixed(1)}cm',
                      color: AppTheme.iceCyan,
                    ),
                  if (fc != null)
                    StatusPill(
                      label: fc.summitCurrent.gustMph != null
                          ? 'Summit Gust: ${fc.summitCurrent.gustMph!.round()}mph'
                          : 'Summit Gust: --',
                      color: StatusPill.forWindRisk(item.assessment.windRisk),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Navigator.pop(sheetCtx);
                    context.push('/hills/${item.hill.id}');
                  },
                  child: const Text('View Full Hill Report'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
