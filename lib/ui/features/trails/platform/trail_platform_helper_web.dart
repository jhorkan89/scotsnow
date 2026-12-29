import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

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

  static Future<PickedGpxFile?> pickGpxFileContent() {
    final completer = Completer<PickedGpxFile?>();
    final input = web.document.createElement('input') as web.HTMLInputElement;
    input.type = 'file';
    input.accept = '.gpx,application/gpx+xml,text/xml,application/xml';

    void finish(PickedGpxFile? result) {
      if (!completer.isCompleted) {
        completer.complete(result);
      }
      input.remove();
    }

    input.onChange.listen((_) {
      final files = input.files;
      if (files == null || files.length == 0) {
        finish(null);
        return;
      }
      final file = files.item(0);
      if (file == null) {
        finish(null);
        return;
      }
      final reader = web.FileReader();
      reader.onLoadEnd.listen((_) {
        final raw = reader.result;
        final text = raw?.isA<JSString>() == true
            ? (raw as JSString).toDart
            : raw?.toString();
        if (text == null || text.trim().isEmpty) {
          finish(null);
        } else {
          finish(PickedGpxFile(name: file.name, content: text));
        }
      });
      reader.readAsText(file);
    });

    input.click();

    // Safety timeout in case browser cancels dialog silently.
    Future<void>.delayed(const Duration(minutes: 2), () => finish(null));
    return completer.future;
  }

  static Future<TrailGpsFix?> fetchCurrentGpsLocation() {
    final completer = Completer<TrailGpsFix?>();
    try {
      web.window.navigator.geolocation.getCurrentPosition(
        ((web.GeolocationPosition pos) {
          if (!completer.isCompleted) {
            final c = pos.coords;
            completer.complete(
              TrailGpsFix(
                lat: c.latitude,
                lon: c.longitude,
                altM: c.altitude,
                accuracyM: c.accuracy,
              ),
            );
          }
        }).toJS,
        ((web.GeolocationPositionError _) {
          if (!completer.isCompleted) {
            completer.complete(null);
          }
        }).toJS,
      );
    } catch (_) {
      if (!completer.isCompleted) completer.complete(null);
    }
    Future<void>.delayed(const Duration(seconds: 8), () {
      if (!completer.isCompleted) completer.complete(null);
    });
    return completer.future;
  }
}
