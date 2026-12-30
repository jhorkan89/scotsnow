import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

/// Web `HtmlElementView` iframe host for `assets/maps/trail_3d_viewer.html`.
class Trail3DWebFrame extends StatefulWidget {
  const Trail3DWebFrame({
    super.key,
    required this.payloadJson,
    required this.scrubJson,
  });

  final String payloadJson;
  final String scrubJson;

  @override
  State<Trail3DWebFrame> createState() => _Trail3DWebFrameState();
}

class _Trail3DWebFrameState extends State<Trail3DWebFrame> {
  static int _nextId = 0;

  late final String _viewType;
  late final web.HTMLIFrameElement _iframe;
  late final JSFunction _onMessageJs;
  StreamSubscription<web.Event>? _loadSub;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _viewType = 'scotsnow-trail-3d-${++_nextId}';
    final viewerUrl = Uri.parse(web.document.baseURI)
        .resolve('assets/assets/maps/trail_3d_viewer.html')
        .toString();

    _iframe = web.HTMLIFrameElement()
      ..src = viewerUrl
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.display = 'block'
      ..style.backgroundColor = '#080E14'
      ..allow = 'fullscreen';

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int _) => _iframe,
    );

    _onMessageJs = _handleWindowMessage.toJS;
    web.window.addEventListener('message', _onMessageJs);
    _loadSub = _iframe.onLoad.listen((_) {
      _ready = true;
      _postPayload();
    });
  }

  void _handleWindowMessage(web.Event event) {
    final msgEvent = event as web.MessageEvent;
    if (msgEvent.origin != web.window.location.origin) return;
    if (msgEvent.source != _iframe.contentWindow) return;
    final raw = msgEvent.data?.dartify();
    if (raw is! Map || raw['source'] != 'scotsnow-trail-3d') return;
    if (raw['type'] == 'ready') {
      _ready = true;
      _postPayload();
    }
  }

  void _postPayload() {
    if (!_ready) return;
    final win = _iframe.contentWindow;
    if (win == null) return;
    try {
      final msg = <String, Object?>{
        'source': 'scotsnow-trail-3d',
        'type': 'setPayload',
        'payload': jsonDecode(widget.payloadJson),
      }.jsify();
      win.postMessage(msg, web.window.location.origin.toJS);
    } catch (_) {}
  }

  void _postScrub() {
    if (!_ready) return;
    final win = _iframe.contentWindow;
    if (win == null) return;
    try {
      final msg = <String, Object?>{
        'source': 'scotsnow-trail-3d',
        'type': 'setScrub',
        'scrub': jsonDecode(widget.scrubJson),
      }.jsify();
      win.postMessage(msg, web.window.location.origin.toJS);
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant Trail3DWebFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.payloadJson != widget.payloadJson) {
      _postPayload();
    } else if (oldWidget.scrubJson != widget.scrubJson) {
      _postScrub();
    }
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', _onMessageJs);
    _loadSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
