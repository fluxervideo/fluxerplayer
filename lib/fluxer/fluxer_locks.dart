// FluxerPlayer: Opciones fijadas en cuentas de Fluxer.

import 'package:flutter/widgets.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart' show PreferenceStore;

import '../preference/home_rows.dart';
import '../preference/preference_constants.dart';
import '../preference/user_preferences.dart';
import '../util/platform_detection.dart';
import 'hub/fluxer_hub_home.dart';
import 'hub/fluxer_hub_rows.dart';
import 'hub/fluxer_media_bar.dart' show fluxerTrendingSource;
import 'fluxer_features.dart';
import 'gaming/fluxer_gaming.dart';
import 'home_new/fluxer_home_arrange.dart';
import 'home_new/fluxer_new_home.dart';
import 'home_new/fluxer_page_menu.dart';
import 'kids/fluxer_kids.dart';
import 'fluxer_strings.dart';
import 'hub/fluxer_servers.dart';
import 'hub/fluxer_settings_pane.dart';
import 'theme/fluxer_themes.dart';

/// clave de la preferencia de Moonfin → valor que fija Fluxer.
final Map<String, Object> _locked = {
  // Calidad: tasa de bits máxima siempre la más alta (Moonfin trae 120 Mbps
  // por defecto). La opción no sale en Ajustes.
  'pref_max_bitrate': '200',
  // Resolución máxima: automática (en Fluxer no se transcodifica). La opción
  // no sale en Ajustes.
  'pref_max_video_resolution': MaxVideoResolution.auto,
  // TV en vivo: reproducción directa desactivada (lo de Moonfin por defecto).
  // La opción no sale en Ajustes.
  'pref_live_direct': false,
  // Plugin de Moonfin siempre activo (valoraciones, temas…), pero sin
  // sincronizar ajustes (fluxer_sync.dart): todo se queda en el aparato y no
  // se mezcla con el Moonfin oficial del mismo usuario.
  'pref_plugin_sync_enabled': true,
  // Filas de inicio: sin unir las de «Lo último en…» por tipo (cambiaría las
  // filas que manda el Hub). Las opciones que añaden filas no salen en Ajustes.
  'pref_merge_recent_rows_by_type': false,
  // Valoraciones adicionales (MDBList) en la barra y las filas de inicio: apagadas y sin
  // opción, para no gastar el cupo diario (en la ficha sí, ver _defaults).
  'mediaBarEnableAdditionalRatings': false,
  'homeRowsEnableAdditionalRatings': false,
  // Varios servidores: el contenido está repartido entre el principal y sus
  // acompañantes (fluxer_companions.dart). Se ven siempre juntos.
  'enable_multi_server_libraries': true,
};

/// En el móvil, estas sustituyen o se suman a las de [_locked].
final Map<String, Object> _lockedMobile = {};

/// Valores por defecto de Fluxer: los de siempre, pero el usuario los puede
/// cambiar en Ajustes (se guardan en el aparato). Lo de Fluxer (Plataformas,
/// la cuenta, la versión) sale en todas las barras.
final Map<String, Object> _defaults = {
  // Barra lateral izquierda, la clásica (con la tarjeta de la cuenta).
  'pref_navbar_position': NavbarPosition.left,
  'pref_sidebar_style': SidebarStyle.classic,
  // Filas de inicio en carrusel (con panel de detalles).
  'pref_home_rows_style': HomeRowsStyle.carousel,
  // Barra de inicio encendida, con la imagen grande y «Tendencias de Fluxer»
  // (en el móvil Moonfin pone por defecto «galería»). En Ajustes se puede
  // apagar o elegir otro estilo y otra fuente.
  'mediaBarEnabled': true,
  'mediaBarMode': UserPreferences.mediaBarModeMoonfin,
  'mediaBarSourceType': fluxerTrendingSource,
  // Valoraciones adicionales (IMDb, TMDb… vía MDBList, clave en el plugin) en
  // la ficha. Solo ahí, para no gastar el cupo diario.
  'enableAdditionalRatings': true,
  // Puntuación personal en estrellas, en cuartos.
  'pref_personal_rating_style': PersonalRatingStyle.stars,
  'pref_personal_rating_intervals': 21,
  // Tema Fluxer, con el color de enfoque del propio tema. Quien ya eligió
  // otro tema lo tiene guardado y se queda con el suyo.
  'pref_custom_theme_id': 'fluxer',
  'focus_color': AppTheme.themeDefault,
};

/// En el móvil, estos sustituyen o se suman a los de [_defaults].
final Map<String, Object> _defaultsMobile = {
  // Barra de navegación abajo, de ancho completo.
  'pref_navbar_position': NavbarPosition.bottom,
  'pref_bottom_navbar_style': BottomNavbarStyle.strip,
  // Filas de inicio clásicas (V1) y ficha moderna.
  'pref_home_rows_style': HomeRowsStyle.v1,
  'pref_detail_screen_style': DetailScreenStyle.modern,
};

/// Con un tema Fluxer puesto, en la tele y el ordenador.
final Map<String, Object> _defaultsThemed = {
  'pref_detail_screen_style': DetailScreenStyle.frost,
  'pref_navbar_always_expanded': true,
};

/// Y en la tele, estos.
final Map<String, Object> _defaultsTv = {
  // Carátulas guardadas: un Fire TV tiene poco sitio (Moonfin, 350 MB).
  'image_cache_limit_mb': 150,
};

bool get _mobileValues => PlatformDetection.useMobileUi && !PlatformDetection.isWeb;

/// Opciones que antes estaban fijadas y ahora se pueden cambiar: lo guardado
/// de antes no lo eligió el usuario (venía del servidor o de otra versión), así
/// que se olvida una vez y vale el valor por defecto de Fluxer. El estilo de la
/// ficha solo en el móvil (en el ordenador ya se podía elegir).
const _formerlyLocked = [
  'pref_navbar_position',
  'pref_sidebar_style',
  'pref_bottom_navbar_style',
  'pref_top_navbar_style',
  'pref_home_rows_style',
  'mediaBarEnabled',
  'mediaBarMode',
  'mediaBarSourceType',
  'enableAdditionalRatings',
  'pref_personal_rating_style',
  'pref_personal_rating_intervals',
];
const _formerlyLockedMobile = ['pref_detail_screen_style'];
const _forgetDoneKey = 'fluxer_unlocked_v1';

void fluxerForgetOldLockedValues(PreferenceStore store) {
  _forgetSyncedMoonfinTheme(store);
  // Sin modo infantil a mano: quien lo tuviera puesto vuelve a la app
  // normal, salvo en las cuentas Fluxer Kids.
  if (!FluxerFeatures.kidsMode) {
    const prefix = 'pref_kids_mode_';
    for (final key in store.keys.toList()) {
      if (key == 'pref_kids_mode') store.remove(key);
      if (key.startsWith(prefix) && !FluxerKids.isKidsScope(store, key.substring(prefix.length))) store.remove(key);
    }
  }
  if (store.getBool(_forgetDoneKey) == true) return;
  final keys = [..._formerlyLocked, if (_mobileValues) ..._formerlyLockedMobile];
  for (final stored in store.keys.toList()) {
    if (keys.any((k) => stored == k || stored.startsWith('${k}_'))) store.remove(stored);
  }
  store.setBool(_forgetDoneKey, true);
}

const _themeResetDoneKey = 'fluxer_theme_reset_v1';

/// Hasta la 1.3.1-beta.5 el tema venía del servidor (plugin de Moonfin), así
/// que casi todos tienen guardado el de Moonfin sin haberlo elegido. Una vez:
/// quien tenga el tema Moonfin con el color de enfoque de siempre pasa al tema
/// Fluxer (se olvida lo guardado). Otro tema o color cambiado, se queda.
void _forgetSyncedMoonfinTheme(PreferenceStore store) {
  if (store.getBool(_themeResetDoneKey) == true) return;
  const custom = 'pref_custom_theme_id';
  final suffixes = {
    for (final key in store.keys)
      if (key == custom || key.startsWith('${custom}_')) key.substring(custom.length),
  };
  for (final suffix in suffixes) {
    final customId = store.getString('$custom$suffix') ?? '';
    final builtIn = store.getString('app_theme_id$suffix');
    final focus = store.getString('focus_color$suffix');
    final moonfin = customId == 'moonfin' || (customId.isEmpty && (builtIn == null || builtIn == 'moonfin'));
    final usualFocus = focus == null || focus == 'white' || focus == 'moonfinCyan';
    if (!moonfin || !usualFocus) continue;
    for (final key in ['$custom$suffix', 'app_theme_id$suffix', 'focus_color$suffix']) {
      store.remove(key);
    }
  }
  // Otro tema de los de la app guardado solo en el campo antiguo: se apunta
  // también en el nuevo, que si no el tema Fluxer por defecto lo taparía.
  const builtInIds = {'neonPulse': 'neon_pulse', 'glass': 'glass', 'eightbitHero': '8bit_hero'};
  for (final key in store.keys.toList()) {
    if (key != 'app_theme_id' && !key.startsWith('app_theme_id_')) continue;
    final suffix = key.substring('app_theme_id'.length);
    final id = builtInIds[store.getString(key)];
    if (id != null && !store.keys.contains('$custom$suffix')) store.setString('$custom$suffix', id);
  }
  store.setBool(_themeResetDoneKey, true);
}

/// Los del reproductor y la tele: valen también cuando el Hub ha mandado sus ajustes, si
/// entre ellos no viene la opción.
const _playerDefaults = <String, Object>{
  // Los controles se van a los 3 segundos (Moonfin, 5).
  'controlsHideDelay': 3000,
  // Mientras carga el vídeo, el logo solo, sin texto.
  'show_loading_animation_text': false,
  // En la tele, la app no se cierra sola (Moonfin, a los 60 minutos sin usarla).
  'pref_sleep_after_idle': 0,
};

/// El valor por defecto de Fluxer para [key] (si el usuario no ha guardado
/// nada); si no hay, null. Lo decide el Hub (FluxerHubHome) en cuanto ha
/// mandado algo; hasta entonces, o si la opción no se puede mandar desde el
/// Hub, lo de aquí.
Object? fluxerDefaultValue(String key) {
  final themed = !_mobileValues && FluxerThemes.active != null ? _defaultsThemed[key] : null;
  if (FluxerHubHome.covers(key)) return FluxerHubHome.defaultFor(key) ?? themed ?? _playerDefaults[key];
  if (themed != null) return themed;
  return (PlatformDetection.isTV ? _defaultsTv[key] : null) ?? (_mobileValues ? _defaultsMobile[key] : null) ?? _defaults[key] ?? _playerDefaults[key];
}

/// El valor fijado para [key] si la sesión activa es de Fluxer; si no, null.
Object? fluxerLockedValue(String key) {
  // El menú está solo en Inicio, a la izquierda; en el móvil, donde se elija.
  if (key == 'pref_navbar_position' && !FluxerGaming.readingClassic) {
    if (FluxerPageMenu.locked case final position?) return position;
  }
  // En el inicio nuevo, el estilo de su fila de destacados.
  if (key == UserPreferences.mediaBarMode.key) {
    if (FluxerHomeArrange.barMode case final mode?) return mode;
  }
  // Filas de inicio y su estilo: las del Hub (fluxer_hub_rows.dart).
  if (key == 'home_sections_config' || key == 'pref_home_rows') return FluxerHubRows.lockedValue(key);
  // Ver en grupo: apagado (FluxerFeatures.watchParties), mande lo que mande el Hub.
  if (!FluxerFeatures.watchParties && (key == 'pref_syncplay_enabled' || key == 'pref_watch_party_alerts')) {
    return FluxerServers.activeIsFluxer ? false : null;
  }
  // Fijadas: las del Hub en cuanto ha mandado algo (igual que los valores
  // por defecto); las que no se pueden mandar desde el Hub, las de aquí.
  final value = FluxerHubHome.covers(key)
      ? FluxerHubHome.lockedFor(key)
      : (_mobileValues ? _lockedMobile[key] : null) ?? _locked[key];
  if (value == null) return null;
  return FluxerServers.activeIsFluxer ? value : null;
}

/// Secciones de Ajustes que no salen en FluxerPlayer. Buscador de ajustes:
/// por el prefijo de su id. Las filas de inicio salen cuando las manda el Hub.
bool fluxerHidesSettingsSection(String slug) {
  if (!FluxerServers.activeIsFluxer) return false;
  if (slug == 'home-sections') return !FluxerHubRows.active || FluxerNewHome.enabled;
  return const {'plugin-sync', 'settings-sync', 'row-options-rows', 'external-sources'}.contains(slug);
}

/// Guardar las filas de inicio o su estilo: con el inicio del Hub, va al Hub
/// (true) y no se guarda en el aparato.
bool fluxerInterceptsHomeSections(String json) => FluxerHubRows.interceptSections(json);

bool fluxerInterceptsHomeRows(HomeRowsSettings settings) => FluxerHubRows.interceptStyles(settings);

/// ¿Está fijada esta opción ahora mismo (cuenta de Fluxer)?
bool fluxerIsLocked(String key) => fluxerLockedValue(key) != null;

/// Panel de la derecha de Ajustes en tele y ordenador, en vez de la vista
/// previa: en «Mi cuenta Fluxer», la suscripción. Null: la vista previa.
Widget? fluxerSettingsPane(BuildContext context, String? categoryTitle) =>
    categoryTitle != null && categoryTitle == FluxerStrings.of(context).fluxerAccount
        ? const FluxerSettingsPane()
        : null;
