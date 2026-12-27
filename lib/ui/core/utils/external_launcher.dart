import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens external links using Android/iOS Custom Tabs where available,
/// falling back cleanly to the system browser.
class ExternalLauncher {
  const ExternalLauncher._();

  static Future<void> openUrl(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;

    if (kIsWeb) {
      try {
        final launched = await launchUrl(
          uri,
          webOnlyWindowName: '_blank',
        );
        if (launched) return;
      } catch (_) {}
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open $rawUrl')),
        );
      }
      return;
    }

    try {
      final launchedExternal = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (launchedExternal) return;
    } catch (_) {
      // Fall through to in-app browser view.
    }

    try {
      final launchedInApp = await launchUrl(
        uri,
        mode: LaunchMode.inAppBrowserView,
      );
      if (launchedInApp) return;
    } catch (_) {
      // Fall through to SnackBar.
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open $rawUrl')),
      );
    }
  }

  static Uri googleMapsNavigationUri(double lat, double lng) {
    return Uri.parse('google.navigation:q=$lat,$lng');
  }

  static Uri googleMapsWebFallbackUri(double lat, double lng) {
    return Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
    );
  }

  static Uri wazeNavigationUri(double lat, double lng) {
    return Uri.parse('waze://?ll=$lat,$lng&navigate=yes');
  }

  static Uri wazeWebFallbackUri(double lat, double lng) {
    return Uri.parse('https://waze.com/ul?ll=$lat,$lng&navigate=yes');
  }

  static Future<void> openGoogleMapsNavigation(
    BuildContext context,
    double lat,
    double lng,
  ) {
    return _launchWithFallback(
      context,
      primary: googleMapsNavigationUri(lat, lng),
      fallback: googleMapsWebFallbackUri(lat, lng),
      label: 'Google Maps',
    );
  }

  static Future<void> openWazeNavigation(
    BuildContext context,
    double lat,
    double lng,
  ) {
    return _launchWithFallback(
      context,
      primary: wazeNavigationUri(lat, lng),
      fallback: wazeWebFallbackUri(lat, lng),
      label: 'Waze',
    );
  }

  static Future<void> _launchWithFallback(
    BuildContext context, {
    required Uri primary,
    required Uri fallback,
    required String label,
  }) async {
    if (kIsWeb) {
      try {
        final launched = await launchUrl(
          fallback,
          webOnlyWindowName: '_blank',
        );
        if (launched) return;
      } catch (_) {}
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open $label')),
        );
      }
      return;
    }

    try {
      final launched = await launchUrl(
        primary,
        mode: LaunchMode.externalApplication,
      );
      if (launched) return;
    } catch (_) {
      // Fall through to HTTPS fallback.
    }

    try {
      final launchedFallback = await launchUrl(
        fallback,
        mode: LaunchMode.externalApplication,
      );
      if (launchedFallback) return;
    } catch (_) {
      // Fall through to SnackBar.
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open $label')),
      );
    }
  }
}
