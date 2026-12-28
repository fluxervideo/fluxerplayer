// FluxerPlayer: qué ajuste de la app es cada opción de un tema Fluxer, y cómo
// se escribe. Las opciones viajan a la cuenta con el mismo nombre y los mismos
// valores que usa el Hub.

import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../data/services/synced_fields.dart';
import '../../preference/user_preferences.dart';
import '../screensaver/fluxer_screensaver.dart';
import '../screensaver/fluxer_screensaver_videos.dart';
import '../seasonal/fluxer_sakura.dart';
import 'fluxer_decoration.dart';
import 'fluxer_page_transition.dart';

abstract final class FluxerThemeOptions {
  /// Las que son de aspecto: con un tema puesto, cambiarlas es siempre cambiar
  /// el tema. Las demás ([_also]) solo si el tema las trae.
  static const _look = [
    'navbarColor', 'navbarOpacity', 'browsingBlur', 'detailsScreenBlur', 'oledMode', 'cardFocusExpansion', //
    'seasonalSurprise', 'seasonalDensity', 'seasonalFollower', 'focusColor',
    'loadingAnimationSize', 'loadingAnimationPosition', 'loadingAnimationSpeed',
  ];
  static const _also = ['homeBackdropStyle', 'detailsBackdropEnabled', 'use24HourClock', 'clockBehavior'];

  /// Opción → ajuste.
  static final Map<String, Preference<dynamic>> prefs = {
    for (final field in syncedFields)
      if (_look.contains(field.serverKey) || _also.contains(field.serverKey)) field.serverKey: field.pref,
    'sakuraSize': FluxerSakura.sizePreference,
    'pageTransition': FluxerPageTransition.preference,
    'pageTransitionSpeed': UserPreferences.pageTransitionSpeed,
    'decoration': FluxerDecoration.enabledPreference,
  };

  static final Map<String, String> _byPref = {for (final e in prefs.entries) e.value.key: e.key};
  static final _alsoKeys = {for (final key in _also) prefs[key]!.key};

  static final screensaverPrefs = <Preference<dynamic>>[
    UserPreferences.screensaverEnabled,
    FluxerScreensaver.preference,
    FluxerScreensaverVideos.categoryPreference,
    FluxerScreensaverVideos.videoPreference,
  ];
  static final _screensaverKeys = {for (final pref in screensaverPrefs) pref.key};

  static bool isScreensaver(String prefKey) => _screensaverKeys.contains(prefKey);

  /// La opción de un ajuste, o null si no es de los temas.
  static String? ofPref(String prefKey) => isScreensaver(prefKey) ? 'screensaver' : _byPref[prefKey];

  static bool isLook(String prefKey) => ofPref(prefKey) != null && !_alsoKeys.contains(prefKey);

  /// El valor de un ajuste, como viaja.
  static Object encode(String option, Object value) => switch (option) {
        'browsingBlur' || 'detailsScreenBlur' => '$value',
        _ => value is Enum ? value.name : value,
      };

  /// Y al revés. Null si esta versión no lo conoce.
  static Object? decode(String option, Object? wire) {
    final pref = prefs[option];
    if (pref == null || wire == null) return null;
    if (pref is EnumPreference) return pref.values.where((v) => (v as Enum).name == wire).firstOrNull;
    return switch (pref.defaultValue) {
      final bool _ => wire is bool ? wire : null,
      final int _ => wire is num ? wire.round() : num.tryParse('$wire')?.round(),
      _ => switch ((option, wire)) {
          ('seasonalSurprise', final String text) => UserPreferences.parseSeasonalSurprise(text),
          ('seasonalDensity', final String text) => UserPreferences.parseSeasonalDensity(text),
          (_, final String text) => text,
          _ => null,
        },
    };
  }

  /// Los cuatro ajustes del salvapantallas van en una sola opción: off,
  /// moonfin, clock, videos, videos:<categoría> o video:<id de YouTube>.
  static Map<Preference<dynamic>, Object> decodeScreensaver(Object? wire) {
    if (wire is! String) return const {};
    if (wire == 'off') return {UserPreferences.screensaverEnabled: false};
    Map<Preference<dynamic>, Object> on(FluxerScreensaver style, [String category = '', String video = '']) => {
          UserPreferences.screensaverEnabled: true,
          FluxerScreensaver.preference: style,
          if (style == FluxerScreensaver.videos) ...{
            FluxerScreensaverVideos.categoryPreference: category,
            FluxerScreensaverVideos.videoPreference: video,
          },
        };
    if (wire == 'moonfin') return on(FluxerScreensaver.moonfin);
    if (wire == 'clock') return on(FluxerScreensaver.digitalClock);
    if (wire == 'videos') return on(FluxerScreensaver.videos);
    if (wire.startsWith('videos:')) return on(FluxerScreensaver.videos, wire.substring(7));
    if (wire.startsWith('video:')) {
      final id = wire.substring(6);
      final category = FluxerScreensaverVideos.categories.where((c) => c.videos.any((v) => v.youtubeId == id)).firstOrNull;
      // Aún sin los vídeos, o ya quitado: se queda el del usuario.
      if (category != null) return on(FluxerScreensaver.videos, category.id, id);
    }
    return const {};
  }

  /// Con los ajustes que dé [get].
  static String encodeScreensaver(T Function<T>(Preference<T>) get) {
    if (!get(UserPreferences.screensaverEnabled)) return 'off';
    switch (get(FluxerScreensaver.preference)) {
      case FluxerScreensaver.moonfin:
        return 'moonfin';
      case FluxerScreensaver.digitalClock:
        return 'clock';
      case FluxerScreensaver.videos:
        final category = get(FluxerScreensaverVideos.categoryPreference);
        final video = get(FluxerScreensaverVideos.videoPreference);
        final found = FluxerScreensaverVideos.categories.where((c) => c.id == category).firstOrNull;
        if (found != null && found.videos.any((v) => v.youtubeId == video)) return 'video:$video';
        return found == null ? 'videos' : 'videos:$category';
    }
  }

  /// Los ajustes que ponen [options].
  static Map<Preference<dynamic>, Object> settings(Map<String, dynamic> options) => {
        for (final e in prefs.entries)
          if (decode(e.key, options[e.key]) case final Object value) e.value: value,
        ...decodeScreensaver(options['screensaver']),
      };
}
