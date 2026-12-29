// FluxerPlayer: Tamaño de la ventana la primera vez que se abre en el ordenador.

import 'dart:math';
import 'dart:ui';

/// 1440 × 900, o casi toda la pantalla si es más pequeña. [areas]: lo que deja
/// libre la barra de tareas en cada pantalla (se cuenta la menor, que no se
/// sabe en cuál se abre).
Size fluxerFirstWindowSize(List<Rect> areas) {
  var width = 1440.0, height = 900.0;
  for (final area in areas) {
    if (area.width < 800 || area.height < 500) continue;
    width = min(width, area.width * 0.96);
    height = min(height, area.height * 0.96);
  }
  return Size(max(width, 800), max(height, 500));
}
