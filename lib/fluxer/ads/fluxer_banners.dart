// FluxerPlayer: «Mostrar banners de Fluxer» (Ajustes → FluxerPlayer).

import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../preference/user_preferences.dart';

abstract final class FluxerBanners {
  static final preference = Preference<bool>(key: 'fluxer_banners', defaultValue: true);

  static bool get enabled =>
      !GetIt.instance.isRegistered<UserPreferences>() || GetIt.instance<UserPreferences>().get(preference);
}
