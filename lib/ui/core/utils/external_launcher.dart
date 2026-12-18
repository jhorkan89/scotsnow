import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens external links using Android/iOS Custom Tabs where available,
/// falling back cleanly to the system browser.
class ExternalLauncher {
  const ExternalLauncher._();

  static Future<void> openUrl(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;

    try {
      final launchedInApp = await launchUrl(
        uri,
        mode: LaunchMode.inAppBrowserView,
      );
      if (launchedInApp) return;
    } catch (_) {
      // Fall through to external application mode.
    }

    try {
      final launchedExternal = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (launchedExternal) return;
    } catch (_) {
      // Fall through to SnackBar.
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open $rawUrl')),
      );
    }
  }
}
