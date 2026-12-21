import 'dart:convert';
import 'dart:io';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/services/offline_map_pack_service.dart';

class _RealHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context);
  }
}

void main() {
  testWidgets(
    'TileLayer disposal keeps the shared HTTP client usable and User-Agent',
    (tester) async {
      final previousDiskCacheEnabled = OfflineMapPackService.diskCacheEnabled;
      OfflineMapPackService.diskCacheEnabled = false;
      addTearDown(() {
        OfflineMapPackService.diskCacheEnabled = previousDiskCacheEnabled;
      });

      final requests = <HttpRequest>[];
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() async {
        await server.close(force: true);
      });
      server.listen((request) async {
        requests.add(request);
        request.response.headers.contentType = ContentType('image', 'png');
        request.response.add(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/p8sAAAAASUVORK5CYII=',
          ),
        );
        await request.response.close();
      });

      Widget map(String layerName) {
        return MaterialApp(
          home: SizedBox(
            width: 256,
            height: 256,
            child: FlutterMap(
              options: const MapOptions(
                initialCenter: LatLng(0, 0),
                initialZoom: 0,
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'http://127.0.0.1:${server.port}/{z}/{x}/{y}.png?layer=$layerName',
                  userAgentPackageName: 'uk.co.scotsnow.app',
                  tileProvider: OfflineMapPackService.createCachedTileProvider(),
                ),
              ],
            ),
          ),
        );
      }

      await HttpOverrides.runZoned(
        () async {
          final provider = OfflineMapPackService.createCachedTileProvider();
          expect(
            provider.headers['User-Agent'],
            'ScotSnow/1.2 (uk.co.scotsnow.app)',
          );

          await tester.pumpWidget(map('first'));
          await tester.pumpAndSettle();
          expect(requests, isNotEmpty);
          expect(
            requests.first.headers.value(HttpHeaders.userAgentHeader),
            'ScotSnow/1.2 (uk.co.scotsnow.app)',
          );

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();

          await tester.pumpWidget(map('after-dispose'));
          await tester.pumpAndSettle();
          expect(requests.length, greaterThan(1));
          expect(
            requests.last.headers.value(HttpHeaders.userAgentHeader),
            'ScotSnow/1.2 (uk.co.scotsnow.app)',
          );
        },
        createHttpClient: (context) =>
            _RealHttpOverrides().createHttpClient(context),
      );
    },
  );
}
