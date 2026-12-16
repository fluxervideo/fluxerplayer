// FluxerPlayer: el modo Gaming. Con él se ven los logros y los avatares, y el
// menú va siempre a la izquierda (fluxer_locks.dart). Sin él, la app de
// siempre; lo que se gana se sigue contando.

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/navigation_layout.dart';
import '../fluxer_features.dart';
import '../kids/fluxer_kids.dart';

abstract final class FluxerGaming {
  /// Encendido mientras no se elija otra cosa (también si se salta el
  /// asistente). Se cambia al empezar y en Ajustes → FluxerPlayer.
  static final preference = Preference<bool>(key: 'fluxer_gaming_mode', defaultValue: true);

  /// Con un vídeo puesto, el aviso de recompensas espera a que se cierre.
  static final quietInVideo = Preference<bool>(key: 'fluxer_rewards_quiet_in_video', defaultValue: false);

  @visibleForTesting
  static bool available = FluxerFeatures.gaming;

  static bool _readingClassic = false;

  /// Las cuentas Fluxer Kids no lo tienen.
  static bool get offered => available && !FluxerKids.isKidsAccount;

  static bool get enabled =>
      available && GetIt.instance.isRegistered<UserPreferences>() && GetIt.instance<UserPreferences>().get(preference) && !FluxerKids.isKidsAccount;

  /// ¿Fija ahora mismo el menú a la izquierda?
  static bool get locksNavbar => !_readingClassic && enabled;

  /// La posición del menú elegida para el modo clásico.
  static NavbarPosition get classicNavbar => classic(
        () => NavigationLayout.sanitizeNavbarPosition(GetIt.instance<UserPreferences>().get(UserPreferences.navbarPosition)),
      );

  /// [read], como si el modo Gaming no fijara el menú.
  static T classic<T>(T Function() read) {
    _readingClassic = true;
    try {
      return read();
    } finally {
      _readingClassic = false;
    }
  }
}
