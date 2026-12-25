// FluxerPlayer: Inicio es una página propia (fluxer_new_home_page.dart).

import 'package:get_it/get_it.dart';

import '../../preference/user_preferences.dart';
import '../kids/fluxer_kids.dart';

abstract final class FluxerNewHome {
  /// Las cuentas Fluxer Kids tienen su propio inicio.
  static bool get enabled => GetIt.instance.isRegistered<UserPreferences>() && !FluxerKids.isKidsAccount;
}
