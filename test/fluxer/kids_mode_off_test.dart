import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/fluxer/fluxer_features.dart';
import 'package:moonfin/fluxer/kids/fluxer_kids.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/util/pin_code_util.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<PreferenceStore> _store(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  final store = PreferenceStore();
  await store.init();
  return store;
}

void main() {
  test('sin modo infantil a mano: quien lo tenía puesto vuelve a la app normal', () async {
    final store = await _store({'pref_kids_mode': true, 'pref_kids_mode_srv_u1': true});
    final prefs = UserPreferences(store);
    expect(FluxerFeatures.kidsMode, isFalse);
    expect(prefs.get(UserPreferences.kidsModeEnabled), isFalse);
    expect(store.containsKey('pref_kids_mode_srv_u1'), isFalse);
  });

  test('una cuenta Fluxer Kids conserva el modo niños al abrir la app', () async {
    final store = await _store({
      'pref_kids_mode_srv_kid': true,
      'fluxer_kids_account_srv_kid': true,
      'pref_kids_mode_srv_mama': true,
    });
    UserPreferences(store);
    expect(FluxerKids.isKidsScope(store, 'srv_kid'), isTrue);
    expect(store.getBool('pref_kids_mode_srv_kid'), isTrue);
    expect(store.containsKey('pref_kids_mode_srv_mama'), isFalse);
  });

  test('el PIN de adulto llega del Hub ya cifrado y vale para comprobarlo', () async {
    final store = await _store({});
    final pin = PinCodeUtil.kidsMode(store, 'kid');
    await pin.setPinHash(PinCodeUtil.hashPin('4321'));
    expect(pin.isPinEnabled, isTrue);
    expect(pin.verifyPin('4321'), isTrue);
    expect(pin.verifyPin('1234'), isFalse);
  });
}
