import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/widgets/instrument_panel.dart';

enum WebcamCompareMode {
  sideBySide('Side-by-Side'),
  yesterday('Yesterday'),
  today('Today');

  const WebcamCompareMode(this.label);
  final String label;
}

/// Clean non-slider comparison view for Yesterday vs. Today webcam frames.
/// Supports Side-by-Side 2-up cards and full-width tap-to-swap single frames
/// with crisp dark-glass corner badges and zero draggable split overlays.
class WebcamCompareView extends StatefulWidget {
  WebcamCompareView({
    super.key,
    required Uint8List yesterdayBytes,
    required Uint8List todayBytes,
    required this.yesterdayLabel,
    required this.todayLabel,
    this.onTapImage,
  })  : yesterdayImage = MemoryImage(yesterdayBytes),
        todayImage = MemoryImage(todayBytes);

  const WebcamCompareView.providers({
    super.key,
    required this.yesterdayImage,
    required this.todayImage,
    required this.yesterdayLabel,
    required this.todayLabel,
    this.onTapImage,
  });

  final ImageProvider yesterdayImage;
  final ImageProvider todayImage;
  final String yesterdayLabel;
  final String todayLabel;
  final VoidCallback? onTapImage;

  @override
  State<WebcamCompareView> createState() => _WebcamCompareViewState();
}

class _WebcamCompareViewState extends State<WebcamCompareView> {
  WebcamCompareMode _mode = WebcamCompareMode.sideBySide;

  Widget _buildLabeledFrame({
    required ImageProvider image,
    required String title,
    required String dateLabel,
    required double aspectRatio,
    VoidCallback? onTap,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.controlRadius),
      child: GestureDetector(
        onTap: onTap,
        child: AspectRatio(
          aspectRatio: aspectRatio,
          child: ColoredBox(
            color: AppTheme.abyssBg,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image(
                  image: image,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => Container(
                    color: AppTheme.abyssBg,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white54,
                      size: 24,
                    ),
                  ),
                ),
                Positioned(
                  left: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.abyssBg.withValues(alpha: 0.82),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Text(
                      '$title • $dateLabel',
                      style: AppTheme.telemetryStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InstrumentSegmentedBar<WebcamCompareMode>(
            dense: true,
            segments: WebcamCompareMode.values
                .map((m) => InstrumentSegment(value: m, label: m.label))
                .toList(),
            selected: _mode,
            onSelected: (m) => setState(() => _mode = m),
          ),
          const SizedBox(height: 8),
          if (_mode == WebcamCompareMode.sideBySide)
            Row(
              children: [
                Expanded(
                  child: _buildLabeledFrame(
                    image: widget.yesterdayImage,
                    title: 'Yesterday',
                    dateLabel: widget.yesterdayLabel,
                    aspectRatio: 16 / 9,
                    onTap: () =>
                        setState(() => _mode = WebcamCompareMode.yesterday),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildLabeledFrame(
                    image: widget.todayImage,
                    title: 'Today',
                    dateLabel: widget.todayLabel,
                    aspectRatio: 16 / 9,
                    onTap: () =>
                        setState(() => _mode = WebcamCompareMode.today),
                  ),
                ),
              ],
            )
          else ...[
            _buildLabeledFrame(
              image: _mode == WebcamCompareMode.yesterday
                  ? widget.yesterdayImage
                  : widget.todayImage,
              title: _mode == WebcamCompareMode.yesterday
                  ? 'Yesterday'
                  : 'Today',
              dateLabel: _mode == WebcamCompareMode.yesterday
                  ? widget.yesterdayLabel
                  : widget.todayLabel,
              aspectRatio: 16 / 9,
              onTap: () {
                setState(() {
                  _mode = _mode == WebcamCompareMode.yesterday
                      ? WebcamCompareMode.today
                      : WebcamCompareMode.yesterday;
                });
                widget.onTapImage?.call();
              },
            ),
            const SizedBox(height: 4),
            Text(
              'Tap photo to swap Yesterday / Today',
              textAlign: TextAlign.center,
              style: AppTheme.bodyStyle(
                fontSize: 10.5,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
