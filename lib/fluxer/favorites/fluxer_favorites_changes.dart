// FluxerPlayer: aviso de «han cambiado los favoritos».
//
// userDataSync solo repinta lo que una lista ya tiene: quitar un favorito lo
// saca de la lista, pero uno nuevo no entra en ninguna hasta que se vuelve a
// pedir. Con esto, las filas de favoritos del inicio y la pantalla de
// Favoritos se vuelven a pedir cada vez que se añade o se quita uno, en
// cualquier servidor.
//
// Lo lanzan UserDataSync.confirmFavorite (el servidor ya tiene el cambio
// hecho desde esta app) y el socket del servidor activo (cambio hecho desde
// otra app). Varios seguidos se juntan en uno.

import 'dart:async';

import 'package:flutter/foundation.dart';

class FluxerFavoritesChanges {
  FluxerFavoritesChanges._();

  /// Sube en uno cada vez que cambian los favoritos (ya juntados).
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static const _settle = Duration(milliseconds: 800);
  static Timer? _timer;

  static void changed() {
    _timer?.cancel();
    _timer = Timer(_settle, () => revision.value++);
  }

  /// ¿El mensaje del socket cambia el favorito? [known] es lo que la app
  /// sabía antes (null si no sabía nada). Un título desconocido que llega
  /// como no favorito no cambia nada: el socket manda eso al reproducir
  /// cualquier cosa.
  static bool socketChanges(bool? known, Object? incoming) {
    if (incoming is! bool) return false;
    if (known == null) return incoming;
    return known != incoming;
  }
}
