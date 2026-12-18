// FluxerPlayer: el botón de inicio, pulsado ya en el inicio, además de
// recargar sube arriba del todo.

import 'package:flutter/foundation.dart';

class FluxerHomeToTop extends ChangeNotifier {
  FluxerHomeToTop._();

  static final instance = FluxerHomeToTop._();

  void request() => notifyListeners();
}
