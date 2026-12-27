import 'package:flutter/foundation.dart';

/// Resolves cross-origin URLs through `/api/proxy?url=...` on deployed web
/// builds (Cloudflare Pages) while keeping Android/iOS and CORS-friendly APIs
/// hitting origin URLs directly.
class WebProxyHelper {
  const WebProxyHelper._();

  static const bool useWebProxyDefine = bool.fromEnvironment(
    'USE_WEB_PROXY',
    defaultValue: false,
  );

  static const Set<String> corsFriendlyHosts = {
    'api.open-meteo.com',
    'api.postcodes.io',
    'router.project-osrm.org',
    'tile.openstreetmap.org',
    'tiles.opensnowmap.org',
    's3.amazonaws.com',
    'server.arcgisonline.com',
  };

  static const Set<String> proxiedHosts = {
    'www.cairngormmountain.co.uk',
    'cairngormmountain.co.uk',
    'www.ski-glenshee.co.uk',
    'ski-glenshee.co.uk',
    'www.glencoemountain.co.uk',
    'glencoemountain.co.uk',
    'www.nevisrange.co.uk',
    'nevisrange.co.uk',
    'www.lecht.co.uk',
    'lecht.co.uk',
    'www.winterhighland.info',
    'winterhighland.info',
    'www.snowgatecameras.co.uk',
    'snowgatecameras.co.uk',
    'app.webcam-hd.com',
    'www.lowtherhills.scot',
    'lowtherhills.scot',
    'www.skiweardale.com',
    'skiweardale.com',
    'www.yadmoss.co.uk',
    'yadmoss.co.uk',
    'www.ski-allenheads.co.uk',
    'ski-allenheads.co.uk',
    'www.ldscsnowski.co.uk',
    'ldscsnowski.co.uk',
    'www.everyoneactive.com',
    'www.sais.gov.uk',
    'sais.gov.uk',
    'www.metoffice.gov.uk',
    'weather.metoffice.gov.uk',
    'www.traffic.gov.scot',
    'traffic.gov.scot',
    'raw.githubusercontent.com',
  };

  static const String _githubAllowedPrefix = '/jhorkan89/scotsnow/';

  static bool isProxyAllowedUri(Uri uri) {
    if (uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.toLowerCase();
    if (!proxiedHosts.contains(host)) return false;
    if (host == 'raw.githubusercontent.com' &&
        !uri.path.startsWith(_githubAllowedPrefix)) {
      return false;
    }
    return true;
  }

  static bool shouldUseProxy({
    bool isWeb = kIsWeb,
    bool? useProxyOverride,
    Uri? baseUriOverride,
  }) {
    if (!isWeb) return false;
    if (useProxyOverride != null) return useProxyOverride;
    if (useWebProxyDefine) return true;
    final base = baseUriOverride ?? Uri.base;
    final host = base.host.toLowerCase();
    final isLocalhost = host == 'localhost' || host == '127.0.0.1';
    return base.scheme.toLowerCase() == 'https' && !isLocalhost;
  }

  static String resolveUrl(
    String url, {
    bool isWeb = kIsWeb,
    bool? useProxyOverride,
    Uri? baseUriOverride,
  }) {
    if (!isWeb) return url;
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return url;
    }
    final host = uri.host.toLowerCase();
    if (corsFriendlyHosts.contains(host)) {
      return url;
    }
    if (!shouldUseProxy(
      isWeb: isWeb,
      useProxyOverride: useProxyOverride,
      baseUriOverride: baseUriOverride,
    )) {
      return url;
    }
    if (!isProxyAllowedUri(uri)) {
      return url;
    }
    return '/api/proxy?url=${Uri.encodeQueryComponent(url)}';
  }
}
