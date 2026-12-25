// FluxerPlayer: en cuentas de Fluxer los ajustes no van al plugin de Moonfin
// (se mezclaban con el Moonfin oficial del mismo usuario): se guardan en el
// Hub, por perfil y tipo de aparato (mobile, desktop, tv), con el mismo
// mecanismo de Moonfin. Solo lo que el usuario ha cambiado: lo demás sigue
// con los valores por defecto de Fluxer.

import 'dart:async';
import 'dart:convert';

import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../data/services/synced_fields.dart';
import '../preference/user_preferences.dart';
import 'favorites/fluxer_favorites_reset.dart';
import 'gaming/fluxer_gaming.dart';
import 'home_new/fluxer_home_arrange.dart';
import 'hub/fluxer_hub_client.dart';
import 'hub/fluxer_hub_rows.dart';
import 'hub/fluxer_servers.dart';
import 'posters/fluxer_poster_info.dart';
import 'theme/fluxer_themes.dart';

/// ¿Cuenta de Fluxer? Entonces los ajustes van al Hub, no al plugin.
bool get fluxerAppearanceOnlySync => FluxerServers.activeIsFluxer;

/// Claves de Moonfin para leer lo que la app tiene: sin cambios.
Map<String, dynamic> fluxerFilterProfile(Map<String, dynamic> profile) => profile;

const _fromHubKey = '__fluxerHub';
const _bandKey = 'fluxerPosterBand';

/// Nunca al Hub: claves de API (son del plugin del servidor) ni las filas del
/// inicio (las fija Fluxer) ni lo de Seerr.
const _never = {'mdblistApiKey', 'tmdbApiKey', 'homeSections', 'homeRowOrder', 'seerrRows', 'seerrHideNsfw'};

final Map<String, String> _lastSent = {};

UserPreferences get _prefs => GetIt.instance<UserPreferences>();

/// Las claves que no están en la tabla de Moonfin, con el ajuste del que salen.
Map<String, Preference<dynamic>> get _bespoke => {
      'sinceYouWatchedNumRows': UserPreferences.sinceYouWatchedNumRows,
      'mediaBarEnabled': UserPreferences.mediaBarMode,
      'mediaBarMode': UserPreferences.mediaBarMode,
      'mediaBarContentType': UserPreferences.mediaBarContentType,
      'mdblistRatingSources': UserPreferences.enabledRatings,
      'homeRowsMdblistRatingSources': UserPreferences.homeRowsEnabledRatings,
      'mediaBarMdblistRatingSources': UserPreferences.mediaBarEnabledRatings,
    };

/// Sube al Hub los ajustes que el usuario ha cambiado en este aparato. Cierto
/// si el Hub ya los tiene.
Future<bool> fluxerPushToHub(Map<String, dynamic> local, String profile) async {
  final prefs = _prefs;
  final chosen = <String, dynamic>{};
  final tableKeys = <String>{};
  for (final field in syncedFields) {
    tableKeys.add(field.serverKey);
    if (local.containsKey(field.serverKey) && prefs.containsPreference(field.pref)) {
      chosen[field.serverKey] = local[field.serverKey];
    }
  }
  _bespoke.forEach((key, pref) {
    if (local.containsKey(key) && prefs.containsPreference(pref)) {
      chosen[key] = local[key];
    }
  });
  // Lo demás que trae el perfil de Moonfin (tipos de imagen de las filas…).
  for (final entry in local.entries) {
    if (!tableKeys.contains(entry.key) && !_bespoke.containsKey(entry.key) && !chosen.containsKey(entry.key)) {
      chosen[entry.key] = entry.value;
    }
  }
  // Los destacados del inicio nuevo van en su fila: se sube el del de siempre.
  if (chosen.containsKey('mediaBarMode')) chosen['mediaBarMode'] = FluxerHomeArrange.usual(() => prefs.get(UserPreferences.mediaBarMode));
  // El menú va siempre a la izquierda: se sube el que tenía elegido.
  if (chosen.containsKey('navbarPosition')) chosen['navbarPosition'] = FluxerGaming.classicNavbar.name;
  chosen.removeWhere((key, value) => _never.contains(key) || value == null);
  if (prefs.containsPreference(FluxerPosterInfo.showPreference)) {
    chosen[_bandKey] = prefs.get(FluxerPosterInfo.showPreference);
  }

  final hub = FluxerHubClient.instance;
  final key = '${FluxerHubClient.activeOwner}:$profile';
  final json = jsonEncode(chosen);
  if (_lastSent[key] == json) return true;
  if (!await hub.savePlayerSettings(profile, chosen)) return false;
  _lastSent[key] = json;
  return true;
}

/// Los ajustes guardados en el Hub para este tipo de aparato, marcados como
/// del Hub. Si aún no hay nada, [seed] sube los de este aparato.
Future<Map<String, dynamic>?> fluxerFetchFromHub(String profile, {required void Function() seed}) async {
  final settings = await FluxerHubClient.instance.playerSettings(profile);
  if (settings == null) return null;
  if (settings.isEmpty) {
    seed();
    return null;
  }
  return {...settings, _fromHubKey: true};
}

/// ¿Vienen del Hub? Lo que llegue del plugin de Moonfin no se aplica.
bool fluxerIsFromHub(Map<String, dynamic> resolved) => resolved[_fromHubKey] == true;

/// Lo propio de Fluxer de los ajustes del Hub. Con el inicio del Hub, las
/// filas y su estilo salen de él (fluxer_hub_rows.dart): lo que traigan los
/// ajustes guardados no se aplica, que se guardaría como cambio del cliente.
void fluxerApplyFromHub(Map<String, dynamic> resolved) {
  fluxerResetFavoritesViewFromHub(resolved, GetIt.instance<PreferenceStore>());
  final band = resolved[_bandKey];
  if (band is bool) unawaited(_prefs.set(FluxerPosterInfo.showPreference, band));
  final theme = resolved['fluxerTheme'];
  if (theme is String && theme != _prefs.get(FluxerThemes.choicePreference)) unawaited(FluxerThemes.choose(theme).then((_) => FluxerThemes.refresh()));
  if (FluxerHubRows.active) {
    for (final key in const [
      'homeSections',
      'homeRowOrder',
      'homeRowTypes',
      'homeRowsStyle',
      'homeRowInfoOverlay',
      'modernCardsOnMyMediaRow',
      'homeRowImageTypes',
      'homeRowsImageTypeOverride',
      'homeRowsImageType',
    ]) {
      resolved.remove(key);
    }
  }
}
