// FluxerPlayer: cuentas Fluxer Kids. El Hub dice si la cuenta es Kids, con su
// PIN de adulto; la app entra en modo niños sin forma de salir, y el PIN se
// pide para cerrar sesión o cambiar de cuenta.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../auth/repositories/session_repository.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/pin_entry_dialog.dart';
import '../../util/pin_code_util.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_hub_client.dart';

abstract final class FluxerKids {
  static String _flagKey(String scope) => 'fluxer_kids_account_$scope';

  /// Si la cuenta de este perfil (servidor_usuario) es de Fluxer Kids, según lo último que dijo el Hub.
  static bool isKidsScope(PreferenceStore store, String scope) => store.getBool(_flagKey(scope)) ?? false;

  /// Si la cuenta activa es de Fluxer Kids.
  static bool get isKidsAccount {
    final getIt = GetIt.instance;
    if (!getIt.isRegistered<UserPreferences>() || !getIt.isRegistered<PreferenceStore>()) return false;
    final scope = getIt<UserPreferences>().activeProfileScopeSuffix();
    return scope != null && isKidsScope(getIt<PreferenceStore>(), scope);
  }

  static PinCodeUtil? _pin() {
    final userId = GetIt.instance<SessionRepository>().activeUserId;
    if (userId == null) return null;
    return PinCodeUtil.kidsMode(GetIt.instance<PreferenceStore>(), userId);
  }

  /// Pregunta al Hub y aplica lo que diga. Sin respuesta, se queda como estaba.
  static Future<void> refresh() async {
    try {
      final me = await FluxerHubClient.instance.me(fresh: true);
      if (me != null) await apply(me);
    } catch (_) {}
  }

  /// Con la respuesta de /app/me: modo niños y PIN si es Kids; si ya no lo es, vuelta a la app normal.
  static Future<void> apply(Map<String, dynamic> me) async {
    final getIt = GetIt.instance;
    final prefs = getIt<UserPreferences>();
    final store = getIt<PreferenceStore>();
    final scope = prefs.activeProfileScopeSuffix();
    final pin = _pin();
    if (scope == null || pin == null) return;

    final kids = (me['kids'] as Map?)?.cast<String, dynamic>();
    if (kids != null) {
      await store.setBool(_flagKey(scope), true);
      if (!prefs.get(UserPreferences.kidsModeEnabled)) await prefs.set(UserPreferences.kidsModeEnabled, true);
      final hash = kids['pin_hash'] as String?;
      if (hash != null && hash.isNotEmpty) {
        await pin.setPinHash(hash);
      } else if (pin.hasLocalVerifier) {
        await pin.removePin();
      }
    } else if (isKidsScope(store, scope)) {
      await store.remove(_flagKey(scope));
      await prefs.set(UserPreferences.kidsModeEnabled, false);
      await pin.removePin();
    }
  }

  /// Antes de cerrar sesión o cambiar de cuenta. Cuenta normal: sí. Kids: el
  /// PIN de adulto; sin PIN, el aviso de que falta y sí.
  static Future<bool> confirmAdult(BuildContext context) async {
    if (!isKidsAccount) return true;
    final pin = _pin();
    if (pin == null) return true;
    if (!pin.hasLocalVerifier) {
      final s = FluxerStrings.of(context);
      await showDialog<void>(
        context: context,
        useRootNavigator: true,
        builder: (dialogContext) => AlertDialog(
          title: Text(s.kidsNoPinTitle),
          content: Text(s.kidsNoPin),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(s.kidsContinue),
            ),
          ],
        ),
      );
      return true;
    }
    return PinEntryDialog.show(
      context,
      mode: PinEntryMode.verify,
      onVerify: pin.verifyPin,
      onFailedAttempt: pin.registerFailedAttempt,
      lockoutRemaining: () => pin.lockoutRemaining,
    );
  }
}
