import 'package:material_ui/material_ui.dart';

import '../../../domain/models/hill_coverage.dart';
import '../../../domain/models/hill_forecast.dart';
import '../../../domain/use_cases/send_it_calculator.dart';
import '../theme/app_theme.dart';

class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.prominent = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveColor = (!isDark && color == AppTheme.iceCyan)
        ? AppTheme.deepGlacialCyan
        : color;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: prominent ? 11 : 9,
        vertical: prominent ? 6 : 4,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            effectiveColor.withValues(alpha: prominent ? 0.24 : 0.16),
            effectiveColor.withValues(alpha: prominent ? 0.12 : 0.09),
          ],
        ),
        borderRadius: BorderRadius.circular(prominent ? 10 : 8),
        border: Border.all(
          color: effectiveColor.withValues(alpha: prominent ? 0.55 : 0.42),
          width: 1,
        ),
        boxShadow: prominent && isDark
            ? [
                BoxShadow(
                  color: effectiveColor.withValues(alpha: 0.18),
                  blurRadius: 12,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: prominent ? 14 : 13, color: effectiveColor),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: prominent
                  ? AppTheme.displayStyle(
                      color: effectiveColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.45,
                    )
                  : AppTheme.bodyStyle(
                      color: effectiveColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  static Color forLiftStatus(LiftOperationStatus status) {
    switch (status) {
      case LiftOperationStatus.open:
        return AppTheme.emeraldOpen;
      case LiftOperationStatus.partial:
        return AppTheme.iceCyan;
      case LiftOperationStatus.windHold:
      case LiftOperationStatus.standby:
        return AppTheme.amberWarn;
      case LiftOperationStatus.unverified:
        return AppTheme.frostSlate;
      case LiftOperationStatus.unknown:
        return AppTheme.stormSlate;
      case LiftOperationStatus.closed:
        return AppTheme.crimsonAlert;
    }
  }

  static Color forRoadStatus(RoadGateStatus status) {
    switch (status) {
      case RoadGateStatus.open:
        return AppTheme.emeraldOpen;
      case RoadGateStatus.caution:
        return AppTheme.amberWarn;
      case RoadGateStatus.closed:
        return AppTheme.crimsonAlert;
      case RoadGateStatus.unknown:
        return AppTheme.stormSlate;
    }
  }

  static Color forVerdict(String verdict) {
    switch (verdict) {
      case 'SEND IT':
      case 'GOOD WEATHER WINDOW':
        return AppTheme.emeraldOpen;
      case 'WORTH A LOOK':
      case 'DRY SLOPE SESSION':
      case 'DRY SLOPE':
        return AppTheme.iceCyan;
      case 'WATCH THE DUMP':
      case 'SNOW DUMP':
      case 'POWDER WATCH':
        return AppTheme.iceCyan;
      case 'CHECK LIVE REPORT':
      case 'CHECK REPORT':
        return AppTheme.frostSlate;
      case 'WIND-HOLD RISK':
      case 'HIGH WIND':
      case 'MILD / CHECK REPORT':
      case 'MARGINAL':
        return AppTheme.amberWarn;
      case 'ROAD CLOSED':
      case 'NO COVER':
      default:
        return AppTheme.crimsonAlert;
    }
  }

  static IconData iconForWmoCondition(WmoWeatherCondition condition) {
    switch (condition) {
      case WmoWeatherCondition.snow:
        return Icons.ac_unit_rounded;
      case WmoWeatherCondition.sleet:
        return Icons.grain_rounded;
      case WmoWeatherCondition.rain:
        return Icons.water_drop_outlined;
      case WmoWeatherCondition.fog:
        return Icons.dehaze_rounded;
      case WmoWeatherCondition.clear:
        return Icons.wb_sunny_rounded;
      case WmoWeatherCondition.partlyCloudy:
        return Icons.wb_cloudy_outlined;
      case WmoWeatherCondition.overcast:
        return Icons.cloud_rounded;
      case WmoWeatherCondition.unknown:
        return Icons.cloud_outlined;
    }
  }

  static Color forWindRisk(WindHoldRisk risk) {
    switch (risk) {
      case WindHoldRisk.low:
        return AppTheme.emeraldOpen;
      case WindHoldRisk.moderate:
        return AppTheme.amberWarn;
      case WindHoldRisk.high:
        return AppTheme.crimsonAlert;
      case WindHoldRisk.unknown:
        return AppTheme.stormSlate;
    }
  }

  static Color forSnowAgreement(SnowModelAgreement agreement) {
    switch (agreement) {
      case SnowModelAgreement.trace:
        return AppTheme.stormSlate;
      case SnowModelAgreement.agree:
        return AppTheme.emeraldOpen;
      case SnowModelAgreement.spread:
        return AppTheme.powderViolet;
    }
  }

  static Color forSnowLineBand(SnowLineBand band) {
    switch (band) {
      case SnowLineBand.snowToBase:
        return AppTheme.iceCyan;
      case SnowLineBand.mixedLowerSnowUpper:
      case SnowLineBand.rainLowerSnowTop:
        return AppTheme.amberWarn;
      case SnowLineBand.rainToSummit:
        return AppTheme.crimsonAlert;
      case SnowLineBand.unknown:
      case SnowLineBand.notApplicable:
        return AppTheme.stormSlate;
    }
  }

  static Color forSurfaceHint(SnowSurfaceHint hint) {
    switch (hint) {
      case SnowSurfaceHint.freshBuild:
        return AppTheme.emeraldOpen;
      case SnowSurfaceHint.freezeThawRisk:
        return AppTheme.amberWarn;
      case SnowSurfaceHint.thawCycle:
        return AppTheme.crimsonAlert;
      case SnowSurfaceHint.coldDry:
        return AppTheme.iceCyan;
      case SnowSurfaceHint.unknown:
        return AppTheme.stormSlate;
    }
  }
}
