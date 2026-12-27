import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Full-width web layout passthrough and desktop modal bottom-sheet constraints.
class DesktopResponsiveFrame extends StatelessWidget {
  const DesktopResponsiveFrame({
    super.key,
    required this.child,
  });

  static const double modalSheetMaxWidth = 720.0;

  @visibleForTesting
  static bool debugForceDesktopFrame = false;

  static BoxConstraints? get modalSheetConstraints =>
      (kIsWeb || debugForceDesktopFrame)
          ? const BoxConstraints(maxWidth: modalSheetMaxWidth)
          : null;

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
