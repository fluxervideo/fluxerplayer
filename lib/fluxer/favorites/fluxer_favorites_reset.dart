// FluxerPlayer: la vista de Favoritos de Fluxer sale para todos una vez,
// aunque antes se hubiera elegido otra. Luego se puede volver a cambiar.
//
// La elección vive en el aparato y en los ajustes del Hub; si solo se olvidara
// aquí, el Hub la traería de vuelta. Por eso se olvida en los dos sitios hasta
// que llegan los ajustes del Hub una vez.

import 'package:jellyfin_preference/jellyfin_preference.dart' show PreferenceStore;

const _doneKey = 'fluxer_favorites_view_reset_v1';
const _prefKey = 'pref_favorites_view_style';
const _hubKey = 'favoritesViewStyle';

/// Al arrancar: olvida la vista guardada mientras no se haya hecho del todo.
void fluxerResetFavoritesViewLocally(PreferenceStore store) {
  if (store.getBool(_doneKey) == true) return;
  for (final key in store.keys.toList()) {
    if (key == _prefKey || key.startsWith('${_prefKey}_')) store.remove(key);
  }
}

/// Al llegar los ajustes del Hub: la vista que traigan no se aplica esta vez.
/// Al subirlos de nuevo ya no van, y el Hub la olvida.
void fluxerResetFavoritesViewFromHub(Map<String, dynamic> resolved, PreferenceStore store) {
  if (store.getBool(_doneKey) == true) return;
  resolved.remove(_hubKey);
  fluxerResetFavoritesViewLocally(store);
  store.setBool(_doneKey, true);
}
