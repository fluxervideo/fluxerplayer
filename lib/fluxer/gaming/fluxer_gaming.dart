// FluxerPlayer: el modo Gaming. Con él se ven los logros y los avatares, y el
// menú va siempre a la izquierda (fluxer_locks.dart). Sin él, la app de
// siempre; lo que se gana se sigue contando.

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../fluxer_features.dart';
import '../kids/fluxer_kids.dart';

abstract final class FluxerGaming {
  /// Se elige al empezar y en Ajustes → FluxerPlayer.
  static final preference = Preference<bool>(key: 'fluxer_gaming_mode', defaultValue: false);

  @visibleForTesting
  static bool available = FluxerFeatures.gaming;

  static bool _readingClassic = false;

  /// Las cuentas Fluxer Kids no lo tienen.
  static bool get offered => available && !FluxerKids.isKidsAccount;

  static bool get enabled =>
      offered && GetIt.instance.isRegistered<UserPreferences>() && GetIt.instance<UserPreferences>().get(preference);

  /// ¿Fija ahora mismo el menú a la izquierda?
  static bool get locksNavbar => !_readingClassic && enabled;

  /// La posición del menú elegida para el modo clásico.
  static NavbarPosition get classicNavbar => _classic(() => GetIt.instance<UserPreferences>().get(UserPreferences.navbarPosition));

  static T _classic<T>(T Function() read) {
    _readingClassic = true;
    try {
      return read();
    } finally {
      _readingClassic = false;
    }
  }
}
