// FluxerPlayer: la flecha del tema en la web, en el CSS de la página. Flutter
// pone la suya en cada vista; aquí se pisa con la del tema.

import 'dart:js_interop';

import 'package:web/web.dart' as web;

String? _css;

void setCursor(String dataUrl) {
  _css = 'url("$dataUrl") 0 0, auto';
  _apply(_css!);
}

void clearCursor() {
  if (_css == null) return;
  _css = null;
  _apply('');
}

void _apply(String value) {
  web.document.body?.style.cursor = value;
  final views = web.document.querySelectorAll('flutter-view, flt-glass-pane');
  for (var i = 0; i < views.length; i++) {
    final node = views.item(i);
    if (node != null && node.isA<web.HTMLElement>()) (node as web.HTMLElement).style.cursor = value;
  }
}
