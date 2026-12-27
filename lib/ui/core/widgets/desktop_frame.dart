import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Centers the ScotSnow app shell inside a refined alpine container on wide
/// desktop web viewports (`>= 640px`), while keeping full-bleed mobile layout
/// below `640px` and on native Android/iOS devices.
class DesktopResponsiveFrame extends StatelessWidget {
  const DesktopResponsiveFrame({
    super.key,
    required this.child,
    this.fullWidth = false,
    this.forceDesktopFrame = false,
  });

  static const double desktopBreakpoint = 640.0;
  static const double standardMaxWidth = 600.0;

  @visibleForTesting
  static bool debugForceDesktopFrame = false;

  static BoxConstraints? get modalSheetConstraints =>
      (kIsWeb || debugForceDesktopFrame)
          ? const BoxConstraints(maxWidth: standardMaxWidth)
          : null;

  final Widget child;
  final bool fullWidth;
  final bool forceDesktopFrame;

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb && !forceDesktopFrame && !debugForceDesktopFrame) {
      return child;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final outerBg = isDark ? AppTheme.abyssBg : AppTheme.glacialBg;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;

    return LayoutBuilder(
      builder: (context, constraints) {
        final constrain =
            !fullWidth && constraints.maxWidth >= desktopBreakpoint;

        return ColoredBox(
          color: outerBg,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: constrain ? standardMaxWidth : double.infinity,
              ),
              child: DecoratedBox(
                decoration: constrain
                    ? BoxDecoration(
                        border: Border.symmetric(
                          vertical: BorderSide(color: border, width: 1),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.35 : 0.08,
                            ),
                            blurRadius: 24,
                            spreadRadius: 2,
                          ),
                        ],
                      )
                    : const BoxDecoration(),
                child: ClipRect(child: child),
              ),
            ),
          ),
        );
      },
    );
  }
}
