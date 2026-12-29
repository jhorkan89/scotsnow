import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/widgets/wind_direction_badge.dart';

/// Minimal 3-band technical Elevation Profile plotting Base, Slopes (midElevation),
/// and Top nodes alongside collision-free Freezing Level & Snow Line markers.
class MountainElevationProfile extends StatelessWidget {
  const MountainElevationProfile({
    super.key,
    required this.hill,
    required this.baseSnap,
    this.midSnap,
    required this.summitSnap,
    required this.freezingLevelM,
    required this.snowLine,
  });

  final SkiHill hill;
  final ElevationWeatherSnapshot baseSnap;
  final ElevationWeatherSnapshot? midSnap;
  final ElevationWeatherSnapshot summitSnap;
  final double? freezingLevelM;
  final SnowLineAssessment? snowLine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final slopesSnap = midSnap ?? summitSnap;

    final snowLineColor = snowLine != null
        ? _snowLineColor(snowLine!.band, isDark)
        : AppTheme.heavySnowColor(isDark);
    final freezeColor = AppTheme.amberSemantic(isDark);

    final bool freezeAboveTop =
        freezingLevelM != null && freezingLevelM! > hill.summitElevationM;
    final bool freezeBelowBase =
        freezingLevelM != null && freezingLevelM! < hill.baseElevationM;
    final int? estSnowM = snowLine?.estSnowLineM;
    final bool snowAboveTop =
        estSnowM != null && estSnowM > hill.summitElevationM;
    final bool snowBelowBase =
        estSnowM != null && estSnowM < hill.baseElevationM;

    final bool combineTop = freezeAboveTop && snowAboveTop;
    final bool combineBottom = freezeBelowBase && snowBelowBase;

    return Container(
      height: 184,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C161F) : AppTheme.glacialSurfaceHigh,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(
          color: isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final h = constraints.maxHeight;
          final span = (hill.summitElevationM - hill.baseElevationM)
              .clamp(50, 2000)
              .toDouble();
          final minElev = hill.baseElevationM - span * 0.25;
          final maxElev = hill.summitElevationM + span * 0.30;

          double yForElev(double elev) {
            final t = ((elev - minElev) / (maxElev - minElev)).clamp(0.14, 0.84);
            return h * (1.0 - t);
          }

          double? freezeY = (freezingLevelM != null &&
                  !freezeAboveTop &&
                  !freezeBelowBase)
              ? yForElev(freezingLevelM!)
              : null;
          double? snowY =
              (estSnowM != null && !snowAboveTop && !snowBelowBase)
                  ? yForElev(estSnowM.toDouble())
                  : null;

          // Enforce >= 22px vertical separation between Freeze & Snow Line labels
          double? freezeLabelTop = freezeY != null
              ? (freezeY - 15).clamp(6.0, h - 22)
              : null;
          double? snowLabelTop = snowY != null
              ? (snowY + 3).clamp(6.0, h - 20)
              : null;
          if (freezeLabelTop != null &&
              snowLabelTop != null &&
              (snowLabelTop - freezeLabelTop).abs() < 22.0) {
            freezeLabelTop = (freezeLabelTop - 10).clamp(6.0, h - 42);
            snowLabelTop = (freezeLabelTop + 22).clamp(28.0, h - 20);
          }
          final slopesY = yForElev(hill.slopesElevationM.toDouble());

          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _ElevationSlopePainter(
                    baseElevationM: hill.baseElevationM,
                    slopesElevationM: hill.slopesElevationM,
                    summitElevationM: hill.summitElevationM,
                    freezingLevelM: freezeY != null ? freezingLevelM : null,
                    estSnowLineM: snowY != null ? estSnowM?.toDouble() : null,
                    freezeColor: freezeColor,
                    snowLineColor: snowLineColor,
                    isDark: isDark,
                    gridColor: colors.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
              ),
              if (combineTop)
                Positioned(
                  top: 8,
                  left: 10,
                  right: 120,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: _MarkerPill(
                        label:
                            'Freeze ${freezingLevelM!.round()}m • ~Snow Line ${estSnowM}m ↑',
                        color: freezeColor,
                        isDark: isDark,
                      ),
                    ),
                  ),
                )
              else if (freezeAboveTop)
                Positioned(
                  top: 8,
                  left: 10,
                  child: _MarkerPill(
                    label: 'Freeze ${freezingLevelM!.round()}m ↑',
                    color: freezeColor,
                    isDark: isDark,
                  ),
                )
              else if (snowAboveTop)
                Positioned(
                  top: 8,
                  left: 10,
                  child: _MarkerPill(
                    label: '~Snow Line ${estSnowM}m ↑',
                    color: snowLineColor,
                    isDark: isDark,
                  ),
                ),
              if (combineBottom)
                Positioned(
                  bottom: 8,
                  right: 10,
                  left: 120,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: _MarkerPill(
                        label:
                            'Freeze ${freezingLevelM!.round()}m • ~Snow Line ${estSnowM}m ↓',
                        color: snowLineColor,
                        isDark: isDark,
                      ),
                    ),
                  ),
                )
              else if (freezeBelowBase)
                Positioned(
                  bottom: 8,
                  right: 10,
                  child: _MarkerPill(
                    label: 'Freeze ${freezingLevelM!.round()}m ↓',
                    color: freezeColor,
                    isDark: isDark,
                  ),
                )
              else if (snowBelowBase)
                Positioned(
                  bottom: 8,
                  right: 10,
                  child: _MarkerPill(
                    label: '~Snow Line ${estSnowM}m ↓',
                    color: snowLineColor,
                    isDark: isDark,
                  ),
                ),
              if (freezeLabelTop != null)
                Positioned(
                  left: 10,
                  top: freezeLabelTop,
                  child: Text(
                    'Freeze ${freezingLevelM!.round()}m',
                    style: AppTheme.telemetryStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: freezeColor,
                    ),
                  ),
                ),
              if (snowLabelTop != null)
                Positioned(
                  left: 10,
                  top: snowLabelTop,
                  child: Text(
                    '~Snow Line ${estSnowM}m',
                    style: AppTheme.telemetryStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: snowLineColor,
                    ),
                  ),
                ),
              // Top node (offset above/left of summit node so polyline never crosses text)
              Positioned(
                top: 6,
                right: 10,
                child: _NodeFloatingLabel(
                  title: 'Top ${hill.summitElevationM}m',
                  snap: summitSnap,
                  alignRight: true,
                ),
              ),
              // Slopes node (offset cleanly above-left of midpoint)
              Positioned(
                top: (slopesY - 46).clamp(38.0, h - 66),
                left: (constraints.maxWidth * 0.25).clamp(70.0, 150.0),
                child: _NodeFloatingLabel(
                  title: 'Slopes ${hill.slopesElevationM}m',
                  snap: slopesSnap,
                  alignRight: false,
                  highlight: true,
                ),
              ),
              // Base node (offset cleanly below base node)
              Positioned(
                bottom: 6,
                left: 10,
                child: _NodeFloatingLabel(
                  title: 'Base ${hill.baseElevationM}m',
                  snap: baseSnap,
                  alignRight: false,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static Color _snowLineColor(SnowLineBand band, bool isDark) {
    return switch (band) {
      SnowLineBand.snowToBase => AppTheme.heavySnowColor(isDark),
      SnowLineBand.mixedLowerSnowUpper ||
      SnowLineBand.rainLowerSnowTop =>
        AppTheme.amberSemantic(isDark),
      SnowLineBand.rainToSummit => AppTheme.crimsonSemantic(isDark),
      SnowLineBand.unknown ||
      SnowLineBand.notApplicable =>
        AppTheme.neutralStatusColor(isDark),
    };
  }
}

class _MarkerPill extends StatelessWidget {
  const _MarkerPill({
    required this.label,
    required this.color,
    required this.isDark,
  });

  final String label;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.12),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: AppTheme.telemetryStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _NodeFloatingLabel extends StatelessWidget {
  const _NodeFloatingLabel({
    required this.title,
    required this.snap,
    required this.alignRight,
    this.highlight = false,
  });

  final String title;
  final ElevationWeatherSnapshot snap;
  final bool alignRight;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tempStr =
        snap.tempC != null ? '${snap.tempC!.toStringAsFixed(1)}°C' : '--';
    final wind = snap.gustMph ?? snap.windMph;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (alignRight) ...[
          WindDirectionBadge(
            speedMph: wind,
            windDirectionDeg: snap.windDirectionDeg,
            size: 20,
          ),
          const SizedBox(width: 6),
        ],
        Column(
          crossAxisAlignment:
              alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: AppTheme.telemetryStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: highlight ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
            Text(
              tempStr,
              style: AppTheme.telemetryStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
                color: colors.onSurface,
              ),
            ),
          ],
        ),
        if (!alignRight) ...[
          const SizedBox(width: 6),
          WindDirectionBadge(
            speedMph: wind,
            windDirectionDeg: snap.windDirectionDeg,
            size: 20,
          ),
        ],
      ],
    );
  }
}

class _ElevationSlopePainter extends CustomPainter {
  const _ElevationSlopePainter({
    required this.baseElevationM,
    required this.slopesElevationM,
    required this.summitElevationM,
    required this.freezingLevelM,
    required this.estSnowLineM,
    required this.freezeColor,
    required this.snowLineColor,
    required this.isDark,
    required this.gridColor,
  });

  final int baseElevationM;
  final int slopesElevationM;
  final int summitElevationM;
  final double? freezingLevelM;
  final double? estSnowLineM;
  final Color freezeColor;
  final Color snowLineColor;
  final bool isDark;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final span = (summitElevationM - baseElevationM).clamp(50, 2000).toDouble();
    final minElev = baseElevationM - span * 0.25;
    final maxElev = summitElevationM + span * 0.30;

    double yForElev(double elev) {
      final t = ((elev - minElev) / (maxElev - minElev)).clamp(0.14, 0.84);
      return size.height * (1.0 - t);
    }

    // Subtle horizontal technical gridlines
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;
    for (final frac in const [0.25, 0.5, 0.75]) {
      final y = size.height * frac;
      var x = 8.0;
      while (x < size.width - 8) {
        canvas.drawLine(
          Offset(x, y),
          Offset((x + 4).clamp(0, size.width - 8), y),
          gridPaint,
        );
        x += 9.0;
      }
    }

    final baseY = yForElev(baseElevationM.toDouble());
    final slopesY = yForElev(slopesElevationM.toDouble());
    final summitY = yForElev(summitElevationM.toDouble());

    final slopePath = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, baseY)
      ..lineTo(size.width * 0.45, slopesY)
      ..lineTo(size.width * 0.88, summitY)
      ..lineTo(size.width, summitY + 4)
      ..lineTo(size.width, size.height)
      ..close();

    final accent = AppTheme.heavySnowColor(isDark);
    canvas.drawPath(
      slopePath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: isDark ? 0.22 : 0.18),
            accent.withValues(alpha: 0.02),
          ],
        ).createShader(Offset.zero & size),
    );

    final ridgePath = Path()
      ..moveTo(0, baseY)
      ..lineTo(size.width * 0.45, slopesY)
      ..lineTo(size.width * 0.88, summitY)
      ..lineTo(size.width, summitY + 4);
    canvas.drawPath(
      ridgePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round
        ..color = accent.withValues(alpha: 0.9),
    );

    for (final pt in [
      Offset(6, baseY),
      Offset(size.width * 0.45, slopesY),
      Offset(size.width * 0.88, summitY),
    ]) {
      canvas.drawCircle(pt, 4.0, Paint()..color = accent);
      canvas.drawCircle(
        pt,
        1.8,
        Paint()..color = isDark ? const Color(0xFF0C161F) : AppTheme.glacialSurfaceHigh,
      );
    }

    if (freezingLevelM != null) {
      _drawDashedLine(
        canvas,
        size,
        yForElev(freezingLevelM!),
        freezeColor.withValues(alpha: 0.78),
      );
    }
    if (estSnowLineM != null) {
      _drawDashedLine(
        canvas,
        size,
        yForElev(estSnowLineM!),
        snowLineColor.withValues(alpha: 0.82),
      );
    }
  }

  void _drawDashedLine(Canvas canvas, Size size, double y, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    const dash = 6.0;
    const gap = 4.0;
    var x = 8.0;
    while (x < size.width - 8) {
      canvas.drawLine(
        Offset(x, y),
        Offset((x + dash).clamp(0, size.width - 8), y),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _ElevationSlopePainter oldDelegate) {
    return oldDelegate.baseElevationM != baseElevationM ||
        oldDelegate.slopesElevationM != slopesElevationM ||
        oldDelegate.summitElevationM != summitElevationM ||
        oldDelegate.freezingLevelM != freezingLevelM ||
        oldDelegate.estSnowLineM != estSnowLineM ||
        oldDelegate.snowLineColor != snowLineColor ||
        oldDelegate.isDark != isDark;
  }
}
