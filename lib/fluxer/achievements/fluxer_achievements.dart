// FluxerPlayer: si el usuario tiene los logros activados.

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../preference/user_preferences.dart';
import '../fluxer_features.dart';

abstract final class FluxerAchievements {
  /// Ajustes → Logros (activados por defecto).
  static final enabledPreference = Preference(key: 'fluxer_achievements_enabled', defaultValue: true);

  @visibleForTesting
  static bool available = FluxerFeatures.fluxerAchievements;

  static bool get enabled =>
      available &&
      (!GetIt.instance.isRegistered<UserPreferences>() || GetIt.instance<UserPreferences>().get(enabledPreference));
}
