// FluxerPlayer: el menú de la izquierda está solo en Inicio. Las demás
// pantallas ocupan todo el ancho y llevan arriba a la izquierda la flecha y la
// casita (fluxer_page_buttons.dart). En el móvil, los botones de abajo siguen
// en todas.

import '../../preference/preference_constants.dart';
import '../gaming/fluxer_gaming.dart';
import '../kids/fluxer_kids.dart';
import 'fluxer_phone_menu.dart';

abstract final class FluxerPageMenu {
  /// Dónde está el menú de Inicio, si lo decide Fluxer; si no, null.
  static NavbarPosition? get home {
    if (FluxerGaming.enabled) return FluxerPhoneMenu.position;
    if (!FluxerKids.isKidsAccount) return null;
    // Las cuentas Kids que lo tienen arriba lo siguen viendo en todas.
    return FluxerGaming.classicNavbar == NavbarPosition.left ? NavbarPosition.left : null;
  }

  /// Fuera de Inicio no hay menú, sino los botones de arriba.
  static bool get buttons => home == NavbarPosition.left;

  /// Lo que ven las pantallas en la preferencia: sin menú al lado, se colocan
  /// como si estuviera arriba, donde van los botones.
  static NavbarPosition? get locked => switch (home) {
        NavbarPosition.left => NavbarPosition.top,
        final other => other,
      };

  /// La de Inicio, para lo que solo sale ahí. [stored] es la de la preferencia.
  static NavbarPosition homeOr(NavbarPosition stored) => home ?? stored;
}
