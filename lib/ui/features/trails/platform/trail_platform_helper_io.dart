import 'package:flutter/services.dart';

class TrailGpsFix {
  const TrailGpsFix({
    required this.lat,
    required this.lon,
    this.altM,
    this.accuracyM,
  });

  final double lat;
  final double lon;
  final double? altM;
  final double? accuracyM;
}

class PickedGpxFile {
  const PickedGpxFile({
    required this.name,
    required this.content,
  });

  final String name;
  final String content;
}

class TrailPlatformHelper {
  const TrailPlatformHelper._();

  static const MethodChannel _channel = MethodChannel('uk.co.scotsnow/trails');

  static Future<PickedGpxFile?> pickGpxFileContent() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('pickGpxFile');
      if (res == null) return null;
      final content = res['content'] as String?;
      if (content == null || content.trim().isEmpty) return null;
      return PickedGpxFile(
        name: res['name'] as String? ?? 'route.gpx',
        content: content,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<TrailGpsFix?> fetchCurrentGpsLocation() async {
    try {
      final res =
          await _channel.invokeMapMethod<String, dynamic>('getCurrentLocation');
      if (res == null) return null;
      final lat = (res['lat'] as num?)?.toDouble();
      final lon = (res['lon'] as num?)?.toDouble();
      if (lat == null || lon == null) return null;
      return TrailGpsFix(
        lat: lat,
        lon: lon,
        altM: (res['altM'] as num?)?.toDouble(),
        accuracyM: (res['accuracyM'] as num?)?.toDouble(),
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }
}
