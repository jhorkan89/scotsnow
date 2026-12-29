import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/core/platform/platform_env.dart';
import 'package:scotsnow/data/services/webcam_archive_service.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/widgets/instrument_panel.dart';
import 'package:scotsnow/ui/features/hills/widgets/webcam_compare_view.dart';

enum WebcamArchiveMode {
  live('Live'),
  timelapse48h('48h Timelapse'),
  yesterdayVsToday('Yesterday vs. Today');

  const WebcamArchiveMode(this.label);
  final String label;
}

/// Interactive still-webcam card supporting Live view, 48-hour daylight
/// timelapse scrubbing, Yesterday vs. Today midday comparison, and an
/// after-dark `Last Daylight · HH:00` quick toggle.
class WebcamArchiveCard extends StatefulWidget {
  const WebcamArchiveCard({
    super.key,
    required this.cam,
    required this.liveImageUrl,
    required this.archiveBaseUrl,
    required this.archivedFrames,
    required this.yesterdayMidday,
    required this.latestDaylight,
    required this.isDaylight,
    required this.isOffline,
    required this.onTapLiveLightbox,
    required this.onOpenCamFallback,
    this.webcamHeaders = const {},
    this.refreshNonce = 0,
  });

  final WebcamFeed cam;
  final String liveImageUrl;
  final String archiveBaseUrl;
  final List<WebcamArchiveFrame> archivedFrames;
  final WebcamArchiveFrame? yesterdayMidday;
  final WebcamArchiveFrame? latestDaylight;
  final bool isDaylight;
  final bool isOffline;
  final VoidCallback onTapLiveLightbox;
  final Widget Function(BuildContext context) onOpenCamFallback;
  final Map<String, String> webcamHeaders;
  final int refreshNonce;

  @override
  State<WebcamArchiveCard> createState() => _WebcamArchiveCardState();
}

class _WebcamArchiveCardState extends State<WebcamArchiveCard> {
  WebcamArchiveMode _mode = WebcamArchiveMode.live;
  int _frameIndex = 0;
  bool _isPlaying = false;
  bool _showLastDaylight = false;
  bool _liveLoaded = false;
  bool _liveErrored = false;
  Timer? _playTimer;
  bool _preloadedFrames = false;

  @override
  void initState() {
    super.initState();
    _syncDefaultFrameIndex();
  }

  @override
  void didUpdateWidget(covariant WebcamArchiveCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshNonce != widget.refreshNonce) {
      _liveLoaded = false;
      _liveErrored = false;
    }
    if (oldWidget.archivedFrames.length != widget.archivedFrames.length) {
      _preloadedFrames = false;
      _syncDefaultFrameIndex();
    }
  }

  void _syncDefaultFrameIndex() {
    if (widget.archivedFrames.isNotEmpty) {
      _frameIndex = widget.archivedFrames.length - 1;
    } else {
      _frameIndex = 0;
    }
  }

  @override
  void dispose() {
    _stopPlayback(notify: false);
    super.dispose();
  }

  void _stopPlayback({bool notify = true}) {
    _playTimer?.cancel();
    _playTimer = null;
    if (_isPlaying) {
      if (notify && mounted) {
        setState(() => _isPlaying = false);
      } else {
        _isPlaying = false;
      }
    }
  }

  void _togglePlayback() {
    if (_isPlaying) {
      _stopPlayback();
      return;
    }
    if (widget.archivedFrames.length <= 1) return;
    _preloadArchiveFrames();
    setState(() {
      if (_frameIndex >= widget.archivedFrames.length - 1) {
        _frameIndex = 0;
      }
      _isPlaying = true;
    });
    _playTimer = Timer.periodic(const Duration(milliseconds: 650), (_) {
      if (!mounted) {
        _stopPlayback(notify: false);
        return;
      }
      if (_frameIndex >= widget.archivedFrames.length - 1) {
        _stopPlayback();
        return;
      }
      setState(() {
        _frameIndex += 1;
      });
    });
  }

  void _preloadArchiveFrames() {
    if (_preloadedFrames || widget.archivedFrames.isEmpty || isFlutterTestEnv) {
      return;
    }
    _preloadedFrames = true;
    for (final frame in widget.archivedFrames) {
      final img = NetworkImage(frame.resolveUrl(widget.archiveBaseUrl));
      try {
        precacheImage(
          img,
          context,
          onError: (_, _) {},
        ).catchError((_) {});
      } catch (_) {}
    }
  }

  void _selectMode(WebcamArchiveMode mode) {
    if (_mode == mode) return;
    _stopPlayback(notify: false);
    if (mode == WebcamArchiveMode.timelapse48h) {
      _preloadArchiveFrames();
    }
    setState(() {
      _mode = mode;
    });
  }

  Widget _buildLiveContent(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    if (widget.isOffline && widget.latestDaylight == null) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Text(
          'Requires signal to load live webcam.',
          style: AppTheme.bodyStyle(
            fontSize: 12,
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }

    final showArchiveInsteadOfLive =
        (_showLastDaylight || widget.isOffline) && widget.latestDaylight != null;

    if (showArchiveInsteadOfLive) {
      final frame = widget.latestDaylight!;
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(
          color: AppTheme.abyssBg,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.network(
                frame.resolveUrl(widget.archiveBaseUrl),
                fit: BoxFit.contain,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => Container(
                  color: colors.surfaceContainerHighest,
                  alignment: Alignment.center,
                  child: widget.onOpenCamFallback(context),
                ),
              ),
              Positioned(
                left: 8,
                top: 8,
                child: _DarkPillButton(
                  icon: Icons.wb_sunny_outlined,
                  label: widget.isOffline
                      ? 'Last Daylight · ${frame.hourLabel()}'
                      : 'Back to Live',
                  onTap: widget.isOffline
                      ? null
                      : () => setState(() => _showLastDaylight = false),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: widget.onTapLiveLightbox,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(
          color: AppTheme.abyssBg,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.network(
                widget.liveImageUrl,
                key: ValueKey('${widget.liveImageUrl}_${widget.refreshNonce}'),
                headers: kIsWeb || widget.webcamHeaders.isEmpty
                    ? null
                    : widget.webcamHeaders,
                fit: BoxFit.contain,
              frameBuilder: (
                context,
                child,
                frame,
                wasSynchronouslyLoaded,
              ) {
                if (wasSynchronouslyLoaded || frame != null) {
                  if (!_liveLoaded) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) {
                        setState(() {
                          _liveLoaded = true;
                          _liveErrored = false;
                        });
                      }
                    });
                  }
                  return child;
                }
                return Container(
                  color: colors.surfaceContainerHighest,
                  alignment: Alignment.center,
                  child: const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              },
              errorBuilder: (context, _, _) {
                if (!_liveErrored) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      setState(() {
                        _liveErrored = true;
                        _liveLoaded = false;
                      });
                    }
                  });
                }
                return Container(
                  color: colors.surfaceContainerHighest,
                  alignment: Alignment.center,
                  child: widget.onOpenCamFallback(context),
                );
              },
            ),
            if (!widget.isDaylight && widget.latestDaylight != null)
              Positioned(
                left: 8,
                top: 8,
                child: _DarkPillButton(
                  key: ValueKey('last_daylight_pill_${widget.cam.title}'),
                  icon: Icons.wb_sunny_outlined,
                  label:
                      'Last Daylight · ${widget.latestDaylight!.hourLabel()}',
                  onTap: () => setState(() => _showLastDaylight = true),
                ),
              ),
            Positioned(
              right: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: AppTheme.abyssBg.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                ),
                child: const Icon(
                  Icons.zoom_out_map_rounded,
                  size: 15,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildTimelapseContent(BuildContext context) {
    final frames = widget.archivedFrames;
    final colors = Theme.of(context).colorScheme;
    final safeIndex = _frameIndex.clamp(0, frames.length - 1);
    final current = frames[safeIndex];
    final firstLabel = frames.first.shortTimestampLabel();
    final lastLabel = frames.last.shortTimestampLabel();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ColoredBox(
            color: AppTheme.abyssBg,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  current.resolveUrl(widget.archiveBaseUrl),
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => Container(
                    color: colors.surfaceContainerHighest,
                    alignment: Alignment.center,
                    child: const Icon(Icons.broken_image_outlined),
                  ),
                ),
                Positioned(
                  left: 8,
                  top: 8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.abyssBg.withValues(alpha: 0.84),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Text(
                      current.shortTimestampLabel(),
                      style: AppTheme.telemetryStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 12, 8),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    key: ValueKey('timelapse_play_${widget.cam.title}'),
                    tooltip: _isPlaying ? 'Pause' : 'Play 48h timelapse',
                    onPressed: frames.length > 1 ? _togglePlayback : null,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      _isPlaying
                          ? Icons.pause_circle_filled_rounded
                          : Icons.play_circle_filled_rounded,
                      color: colors.primary,
                      size: 26,
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      key: ValueKey('timelapse_slider_${widget.cam.title}'),
                      value: safeIndex.toDouble(),
                      min: 0,
                      max: (frames.length - 1).clamp(1, 1000).toDouble(),
                      divisions: frames.length > 1 ? frames.length - 1 : 1,
                      onChanged: frames.length > 1
                          ? (val) {
                              _stopPlayback(notify: false);
                              setState(() {
                                _frameIndex =
                                    val.round().clamp(0, frames.length - 1);
                              });
                            }
                          : null,
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$firstLabel → $lastLabel',
                      style: AppTheme.telemetryStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '${safeIndex + 1}/${frames.length} daylight frames',
                      style: AppTheme.telemetryStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildYesterdayVsTodayContent(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final yesterday = widget.yesterdayMidday;
    if (yesterday == null) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Text(
          'Yesterday\'s midday daylight frame will appear here once 2 days of daylight archive frames are available.',
          style: AppTheme.bodyStyle(
            fontSize: 12,
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }

    final useLiveToday =
        widget.isDaylight && !widget.isOffline && widget.liveImageUrl.isNotEmpty;
    final todayFrame = widget.latestDaylight;
    final ImageProvider todayProvider;
    final String todayLabel;
    if (useLiveToday) {
      todayProvider = NetworkImage(
        widget.liveImageUrl,
        headers: kIsWeb || widget.webcamHeaders.isEmpty
            ? null
            : widget.webcamHeaders,
      );
      todayLabel = 'Live';
    } else if (todayFrame != null) {
      todayProvider = NetworkImage(todayFrame.resolveUrl(widget.archiveBaseUrl));
      todayLabel = todayFrame.shortTimestampLabel();
    } else {
      todayProvider = NetworkImage(
        widget.liveImageUrl,
        headers: kIsWeb || widget.webcamHeaders.isEmpty
            ? null
            : widget.webcamHeaders,
      );
      todayLabel = 'Today';
    }

    return WebcamCompareView.providers(
      key: ValueKey('webcam_compare_view_${widget.cam.title}'),
      yesterdayImage: NetworkImage(yesterday.resolveUrl(widget.archiveBaseUrl)),
      todayImage: todayProvider,
      yesterdayLabel: yesterday.shortTimestampLabel(),
      todayLabel: todayLabel,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;
    final hasArchive = widget.archivedFrames.isNotEmpty;

    final Widget mediaBody = switch (_mode) {
      WebcamArchiveMode.live => _buildLiveContent(context),
      WebcamArchiveMode.timelapse48h => hasArchive
          ? _buildTimelapseContent(context)
          : _buildLiveContent(context),
      WebcamArchiveMode.yesterdayVsToday => hasArchive
          ? _buildYesterdayVsTodayContent(context)
          : _buildLiveContent(context),
    };

    final String statusText;
    final Color statusColor;
    if (_mode == WebcamArchiveMode.timelapse48h && hasArchive) {
      statusText = '● 48h Daylight';
      statusColor = AppTheme.iceCyan;
    } else if (_mode == WebcamArchiveMode.yesterdayVsToday && hasArchive) {
      statusText = '● Compare';
      statusColor = AppTheme.iceCyan;
    } else if (_showLastDaylight && widget.latestDaylight != null) {
      statusText = '● Daylight ${widget.latestDaylight!.hourLabel()}';
      statusColor = AppTheme.iceCyan;
    } else if (widget.isOffline) {
      statusText =
          widget.latestDaylight != null ? '● Archived' : '● Offline';
      statusColor = AppTheme.amberWarn;
    } else if (_liveLoaded) {
      statusText = '● Live';
      statusColor = AppTheme.emeraldOpen;
    } else if (_liveErrored) {
      statusText = '● Link';
      statusColor = AppTheme.amberWarn;
    } else {
      statusText = '● Loading';
      statusColor = Colors.white54;
    }

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasArchive)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
              child: InstrumentSegmentedBar<WebcamArchiveMode>(
                dense: true,
                segments: WebcamArchiveMode.values
                    .map((m) => InstrumentSegment(value: m, label: m.label))
                    .toList(),
                selected: _mode,
                onSelected: _selectMode,
              ),
            ),
          mediaBody,
          Container(
            width: double.infinity,
            color: AppTheme.abyssBg,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.cam.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.displayStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  statusText,
                  style: AppTheme.telemetryStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DarkPillButton extends StatelessWidget {
  const _DarkPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.abyssBg.withValues(alpha: 0.84),
      borderRadius: BorderRadius.circular(AppTheme.controlRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.controlRadius),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: AppTheme.vividGlacialCyan),
              const SizedBox(width: 5),
              Text(
                label,
                style: AppTheme.telemetryStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
