import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

/// Web `HtmlElementView` iframe host for `assets/maps/snow_3d_viewer.html`
/// with a bidirectional `window.postMessage` bridge.
class Snow3DWebFrame extends StatefulWidget {
  const Snow3DWebFrame({
    super.key,
    required this.payloadJson,
    this.onClose,
    this.pauseNotifier,
  });

  final String payloadJson;
  final VoidCallback? onClose;
  final ValueNotifier<int>? pauseNotifier;

  @override
  State<Snow3DWebFrame> createState() => _Snow3DWebFrameState();
}

class _Snow3DWebFrameState extends State<Snow3DWebFrame> {
  static int _nextId = 0;

  late final String _viewType;
  late final web.HTMLIFrameElement _iframe;
  late final JSFunction _onMessageJs;
  StreamSubscription<web.Event>? _loadSub;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _viewType = 'scotsnow-3d-map-${++_nextId}';
    final viewerUrl = Uri.parse(web.document.baseURI)
        .resolve('assets/assets/maps/snow_3d_viewer.html')
        .toString();

    _iframe = web.HTMLIFrameElement()
      ..src = viewerUrl
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.display = 'block'
      ..style.backgroundColor = '#0B131C'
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

    widget.pauseNotifier?.addListener(_postPause);
  }

  void _handleWindowMessage(web.Event event) {
    final msgEvent = event as web.MessageEvent;
    if (msgEvent.origin != web.window.location.origin) return;
    if (msgEvent.source != _iframe.contentWindow) return;

    final raw = msgEvent.data?.dartify();
    if (raw is! Map) return;
    if (raw['source'] != 'scotsnow-3d') return;

    final type = raw['type'];
    if (type == 'ready') {
      _ready = true;
      _postPayload();
    } else if (type == 'close') {
      _postPause();
      widget.onClose?.call();
    }
  }

  void _postPayload() {
    if (!_ready) return;
    final targetWindow = _iframe.contentWindow;
    if (targetWindow == null) return;
    try {
      final message = <String, Object?>{
        'source': 'scotsnow-3d',
        'type': 'setPayload',
        'payload': jsonDecode(widget.payloadJson),
      }.jsify();
      targetWindow.postMessage(message, web.window.location.origin.toJS);
    } catch (_) {}
  }

  void _postPause() {
    final targetWindow = _iframe.contentWindow;
    if (targetWindow == null) return;
    try {
      final message = <String, Object?>{
        'source': 'scotsnow-3d',
        'type': 'pause',
      }.jsify();
      targetWindow.postMessage(message, web.window.location.origin.toJS);
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant Snow3DWebFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pauseNotifier != widget.pauseNotifier) {
      oldWidget.pauseNotifier?.removeListener(_postPause);
      widget.pauseNotifier?.addListener(_postPause);
    }
    if (oldWidget.payloadJson != widget.payloadJson) {
      _postPayload();
    }
  }

  @override
  void dispose() {
    _postPause();
    widget.pauseNotifier?.removeListener(_postPause);
    web.window.removeEventListener('message', _onMessageJs);
    _loadSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
