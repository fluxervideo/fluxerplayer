// FluxerPlayer: para la pantalla de carga, cuándo están las primeras filas de
// Inicio (las que se ven al entrar), sin esperar a las de más abajo.

import 'dart:async';

class FluxerFirstRows {
  FluxerFirstRows({this.wanted = 3});

  /// Cuántas filas con algo dentro tienen que estar.
  final int wanted;

  final _done = Completer<void>();
  final _loaded = <String, int>{};
  List<String>? _order;
  Future<void>? _also;
  bool _completing = false;

  Future<void> get ready => _done.future;

  /// Las secciones que se cargan, en el orden en que salen.
  void expect(List<String> ids) {
    _order = ids;
    _check();
  }

  /// Otra carga de la parte de arriba que va por su lado («Seguir viendo»).
  void alsoWaitFor(Future<void> other) => _also = other;

  /// La sección [id] ha terminado y ha dado [rows] filas con contenido.
  void loaded(String id, int rows) {
    _loaded[id] = rows;
    _check();
  }

  /// La carga entera ha acabado (bien o mal).
  void finish() => _complete();

  // Cuentan las de arriba seguidas: con un hueco en medio, aún no.
  void _check() {
    final order = _order;
    if (order == null) return;
    var rows = 0;
    for (final id in order) {
      final count = _loaded[id];
      if (count == null) return;
      rows += count;
      if (rows >= wanted) break;
    }
    _complete();
  }

  void _complete() {
    if (_completing) return;
    _completing = true;
    (_also ?? Future<void>.value()).catchError((_) {}).whenComplete(_done.complete);
  }
}
