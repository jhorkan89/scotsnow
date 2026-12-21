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
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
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
        return const Color(0xFFA8C4D0);
      case LiftOperationStatus.unknown:
        return const Color(0xFF64748B);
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
        return const Color(0xFF64748B);
    }
  }

  static Color forVerdict(String verdict) {
    switch (verdict) {
      case 'SEND IT':
      case 'GOOD WEATHER WINDOW':
        return AppTheme.emeraldOpen;
      case 'WORTH A LOOK':
      case 'DRY SLOPE SESSION':
        return AppTheme.iceCyan;
      case 'WATCH THE DUMP':
      case 'POWDER WATCH':
        return AppTheme.iceCyan;
      case 'CHECK LIVE REPORT':
        return const Color(0xFFA8C4D0);
      case 'WIND-HOLD RISK':
      case 'MILD / CHECK REPORT':
        return AppTheme.amberWarn;
      case 'ROAD CLOSED':
      default:
        return AppTheme.crimsonAlert;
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
        return const Color(0xFF64748B);
    }
  }

  static Color forSnowAgreement(SnowModelAgreement agreement) {
    switch (agreement) {
      case SnowModelAgreement.trace:
        return const Color(0xFF64748B);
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
        return const Color(0xFF64748B);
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
        return const Color(0xFF64748B);
    }
  }
}
