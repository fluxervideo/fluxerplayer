// FluxerPlayer: el inicio nuevo, en paralelo al de siempre. Es una página
// propia (fluxer_new_home_page.dart); se elige en cada aparato.

import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../preference/user_preferences.dart';
import '../kids/fluxer_kids.dart';

abstract final class FluxerNewHome {
  /// Encendido mientras no se elija el de siempre, que sigue para comparar.
  static final preference = Preference<bool>(key: 'fluxer_new_home', defaultValue: true);

  /// Las cuentas Fluxer Kids tienen su propio inicio.
  static bool get offered => !FluxerKids.isKidsAccount;

  static bool get enabled =>
      offered && GetIt.instance.isRegistered<UserPreferences>() && GetIt.instance<UserPreferences>().get(preference);

  static Future<void> toggle() async {
    final prefs = GetIt.instance<UserPreferences>();
    await prefs.set(preference, !prefs.get(preference));
  }
}
