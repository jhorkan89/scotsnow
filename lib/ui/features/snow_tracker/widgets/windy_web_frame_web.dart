import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

/// Web `HtmlElementView` sandboxed iframe for the Windy.com ECMWF overlay.
class WindyWebFrame extends StatefulWidget {
  const WindyWebFrame({
    super.key,
    required this.embedUrl,
  });

  final String embedUrl;

  @override
  State<WindyWebFrame> createState() => _WindyWebFrameState();
}

class _WindyWebFrameState extends State<WindyWebFrame> {
  static int _nextId = 0;

  late final String _viewType;
  late final web.HTMLIFrameElement _iframe;

  @override
  void initState() {
    super.initState();
    _viewType = 'scotsnow-windy-map-${++_nextId}';
    _iframe = web.HTMLIFrameElement()
      ..src = widget.embedUrl
      ..allowFullscreen = true
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.display = 'block'
      ..style.backgroundColor = '#070C12';
    _iframe.setAttribute(
      'sandbox',
      'allow-scripts allow-same-origin allow-popups',
    );

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int _) => _iframe,
    );
  }

  @override
  void didUpdateWidget(covariant WindyWebFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.embedUrl != widget.embedUrl) {
      _iframe.src = widget.embedUrl;
    }
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
