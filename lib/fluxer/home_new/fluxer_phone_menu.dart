// FluxerPlayer: en el móvil, dónde va el menú con el inicio nuevo: abajo, con
// sus botones, o a la izquierda, desplegable. En ordenador y tele no se elige:
// siempre a la izquierda.

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/navigation_layout.dart';
import '../gaming/fluxer_gaming.dart';
import 'fluxer_new_home.dart';

abstract final class FluxerPhoneMenu {
  static const preference = EnumPreference<NavbarPosition>(
    key: 'fluxer_phone_menu',
    defaultValue: NavbarPosition.bottom,
    values: [NavbarPosition.bottom, NavbarPosition.left],
  );

  static bool get offered => NavigationLayout.allowBottomNavbar && FluxerGaming.enabled && FluxerNewHome.enabled;

  /// En todas las pantallas el mismo.
  static NavbarPosition get position =>
      offered ? GetIt.instance<UserPreferences>().get(preference) : NavbarPosition.left;

  /// Ordenador y tele: la barra de la izquierda, siempre a la vista.
  static bool get rail => !NavigationLayout.allowBottomNavbar;

  /// Con el mando, a la izquierda del todo se entra en ella.
  static VoidCallback? get enterRail => rail ? NavigationLayout.focusNavbar : null;

  /// En el móvil y elegido a la izquierda.
  static bool get left => offered && position == NavbarPosition.left;
}
