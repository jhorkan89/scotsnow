import 'dart:io' show Platform;

bool get isFlutterTestEnv {
  try {
    return Platform.environment.containsKey('FLUTTER_TEST');
  } catch (_) {
    return false;
  }
}

bool get isNativeMobileWebViewSupported {
  try {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    return Platform.isAndroid || Platform.isIOS;
  } catch (_) {
    return false;
  }
}
