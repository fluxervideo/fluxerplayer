// FluxerPlayer: los logros, los avatares y el menú de Inicio siempre a la
// izquierda (fluxer_page_menu.dart). Los tienen todas las cuentas menos las Fluxer Kids.

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/navigation_layout.dart';
import '../fluxer_features.dart';
import '../kids/fluxer_kids.dart';

abstract final class FluxerGaming {
  /// Con un vídeo puesto, el aviso de recompensas espera a que se cierre.
  static final quietInVideo = Preference<bool>(key: 'fluxer_rewards_quiet_in_video', defaultValue: false);

  @visibleForTesting
  static bool available = FluxerFeatures.gaming;

  static bool _readingClassic = false;

  static bool get enabled => available && GetIt.instance.isRegistered<UserPreferences>() && !FluxerKids.isKidsAccount;

  /// Mientras se lee lo guardado, sin lo que fija Fluxer.
  static bool get readingClassic => _readingClassic;

  /// La posición del menú guardada, aunque ahora no se use.
  static NavbarPosition get classicNavbar => classic(
        () => NavigationLayout.sanitizeNavbarPosition(GetIt.instance<UserPreferences>().get(UserPreferences.navbarPosition)),
      );

  /// [read], como si el menú no estuviera fijo.
  static T classic<T>(T Function() read) {
    _readingClassic = true;
    try {
      return read();
    } finally {
      _readingClassic = false;
    }
  }
}
