// FluxerPlayer: los temas Fluxer (formato 1.0): un tema completo (colores,
// bordes y letra) con sus opciones de la app (menú, destacados, filas, ficha,
// efecto, salvapantallas…). Se piden a la cuenta y se guardan en el aparato.
//
// Lo que pone el tema va por encima de los ajustes del usuario, sin tocarlos
// (user_preferences.dart pregunta aquí): al quitarlo, vuelven los suyos. Lo
// que cambie a mano con el tema puesto vale hasta que entre otro.
//
// El tema dinámico es el que toque cada día; no cambia en mitad de un vídeo.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/services/plugin_sync_service.dart';
import '../../preference/home_rows.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/home_refresh_bus.dart';
import '../../ui/widgets/navigation_layout.dart';
import '../fluxer_build_info.dart';
import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_servers.dart';
import '../player/fluxer_season_logo.dart';
import '../screensaver/fluxer_screensaver.dart';
import '../screensaver/fluxer_screensaver_videos.dart';
import '../seasonal/fluxer_sakura.dart';
import '../server_message/fluxer_server_message.dart';
import '../sound/fluxer_sounds.dart';
import 'fluxer_decoration.dart';
import 'fluxer_page_transition.dart';

class FluxerTheme {
  FluxerTheme._(this.id, this.name, this.description, this.selectable, this.spec, this._options);

  final String id;
  final String name;
  final String description;
  final bool selectable;
  final ThemeSpec spec;
  final Map<String, dynamic> _options;

  /// Null si esta versión no lo entiende.
  static FluxerTheme? parse(Object? raw) {
    if (raw is! Map) return null;
    try {
      final options = raw['options'];
      return FluxerTheme._(
        raw['id'] as String,
        raw['name'] as String,
        (raw['description'] ?? '') as String,
        raw['selectable'] == true,
        ThemeSpec.fromJson((raw['spec'] as Map).cast<String, dynamic>()),
        options is Map ? options.cast<String, dynamic>() : const {},
      );
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> get _merged => {
        for (final scope in ['global', GetIt.instance<PluginSyncService>().currentDeviceProfile])
          if (_options[scope] case final Map block) ...block.cast<String, dynamic>(),
      };

  /// El logo de carga del tema. Null: el normal.
  FluxerSeasonLogo? get loadingLogo => FluxerSeasonLogo.named(_merged['loadingLogo']);

  /// Lo que suena al moverse por los menús.
  late final FluxerMenuSound menuSound = FluxerMenuSound.named(_merged['menuSound']);

  late final FluxerDecoration? decoration = FluxerDecoration.parse(_merged);

  /// Los ajustes conocidos de la app que pone en este aparato.
  Map<Preference<dynamic>, Object> settings(PluginSyncService sync) => sync.fluxerReadTheme(spec.layout, {
        for (final o in _merged.entries)
          if (_known.contains(o.key) && o.value != null) o.key: o.value as Object,
      });

  /// Lo que pone en este aparato, por la clave de cada ajuste. Lo que esta
  /// versión no conozca se ignora.
  Map<String, Object> _values() {
    final sync = GetIt.instance<PluginSyncService>();
    final options = _merged;
    final values = <String, Object>{
      UserPreferences.focusColor.key: AppTheme.themeDefault,
      for (final e in settings(sync).entries) e.key.key: e.value,
      if (spec.screens != null) ...{
        UserPreferences.themeScreenLayouts.key: true,
        UserPreferences.themeMediaBarLayout.key: true,
      },
      UserPreferences.customThemeId.key: spec.id,
    };
    T? named<T extends Enum>(List<T> all, String key) => all.asNameMap()[options[key]];
    if (options['sakuraSize'] case final String size) values[FluxerSakura.sizePreference.key] = size;
    if (named(FluxerPageTransition.values, 'pageTransition') case final t?) values[FluxerPageTransition.preference.key] = t;
    if (named(PageTransitionSpeed.values, 'pageTransitionSpeed') case final t?) {
      values[UserPreferences.pageTransitionSpeed.key] = t;
    }
    if (options['screensaver'] case final String saver) _screensaver(values, saver);
    return values;
  }

  static void _screensaver(Map<String, Object> values, String saver) {
    final FluxerScreensaver style;
    if (saver == 'moonfin') {
      style = FluxerScreensaver.moonfin;
    } else if (saver == 'clock') {
      style = FluxerScreensaver.digitalClock;
    } else if (saver.startsWith('video:')) {
      final id = saver.substring(6);
      final category = FluxerScreensaverVideos.categories.where((c) => c.videos.any((v) => v.youtubeId == id)).firstOrNull;
      // Aún sin los vídeos, o ya quitado: se queda el del usuario.
      if (category == null) return;
      style = FluxerScreensaver.videos;
      values[FluxerScreensaverVideos.categoryPreference.key] = category.id;
      values[FluxerScreensaverVideos.videoPreference.key] = id;
    } else {
      return;
    }
    values[FluxerScreensaver.preference.key] = style;
    values[UserPreferences.screensaverEnabled.key] = true;
  }

  static const _known = {
    'navbarPosition', 'sidebarStyle', 'topNavbarStyle', 'bottomNavbarStyle', 'navbarAlwaysExpanded', 'navbarColor', 'navbarOpacity', //
    'mediaBarMode', 'homeRowsStyle', 'posterSize', 'homeBackdropStyle', 'browsingBlur',
    'detailScreenStyle', 'detailsScreenBlur', 'detailsBackdropEnabled', 'detailExpandedTabs',
    'libraryStyle', 'libraryPosterSize', 'favoritesViewStyle', 'musicLibraryStyle', 'bookLibraryStyle', 'calendarStyle',
    'seasonalSurprise', 'seasonalDensity', 'seasonalFollower', 'focusColor', 'use24HourClock', 'clockBehavior',
    // La imagen de carga y su texto, no: sale el logo con la luz ([loadingLogo]).
    'loadingAnimationSize', 'loadingAnimationPosition', 'loadingAnimationSpeed',
  };
}

abstract final class FluxerThemes {
  static const format = 1;

  /// Lo elegido cuando es el tema dinámico.
  static const dynamicId = '@dynamic';

  /// '' (los ajustes del usuario), [dynamicId] o el id de un tema.
  static final choicePreference = Preference<String>(key: 'fluxer_theme', defaultValue: '');
  static final _data = Preference<String>(key: 'fluxer_themes_data', defaultValue: '');

  /// {"theme": id, "values": {clave: valor}}: lo cambiado a mano con ese tema.
  static final _changes = Preference<String>(key: 'fluxer_theme_changes', defaultValue: '');

  /// Solo en las betas: qué día es hoy para el tema (AAAA-MM-DD).
  static final _testDay = Preference<String>(key: 'fluxer_theme_test_day', defaultValue: '');

  static bool get canTest => fluxerVersion.contains('-');

  static List<FluxerTheme> _themes = const [];
  static String? _todayId;
  static DateTime? _birthday;
  static FluxerTheme? _active;
  static Map<String, Object> _values = const {};
  static Map<String, dynamic> _changed = {};
  static (String?, String, String, String, bool)? _loadedFrom;
  static bool _own = false;
  static bool _listening = false;
  static Future<bool>? _refreshing;

  /// El día (AAAA-MM-DD) por el que se preguntó la última vez.
  static String? _askedDay;
  static Timer? _midnight;
  static AppLifecycleListener? _lifecycle;

  static UserPreferences get _prefs => GetIt.instance<UserPreferences>();

  static List<FluxerTheme> get selectable => _themes.where((t) => t.selectable || t.id == _choice).toList();

  /// El que toca hoy en el tema dinámico.
  static FluxerTheme? get today => _themes.where((t) => t.id == _todayId).firstOrNull;

  /// El puesto ahora mismo, o null.
  static FluxerTheme? get active => _active;

  static FluxerSeasonLogo? get loadingLogo => _active?.loadingLogo;

  static FluxerMenuSound get menuSound => _active?.menuSound ?? FluxerMenuSound.normal;

  static FluxerDecoration? get decoration => _active?.decoration;

  /// Las deja guardadas en el aparato, para que salgan al momento.
  static Future<void> _keepImages() async {
    if (kIsWeb) return;
    for (final url in [...?decoration?.urls]) {
      try {
        await DefaultCacheManager().getSingleFile(url);
      } catch (_) {}
    }
  }

  static bool get isDynamic => _choice == dynamicId;

  static String get _choice => _prefs.get(choicePreference);

  /// Los ids de los temas Fluxer, para no repetirlos con los demás.
  static bool owns(String themeId) => _themes.any((t) => t.spec.id == themeId);

  /// Con los temas Fluxer, el «Fluxer» que lleva la app se llama de otra forma.
  static bool get hasAny => _themes.isNotEmpty;

  static DateTime? get birthday => _birthday;

  /// El tema que pone [choice] ([dynamicId] o un id).
  static FluxerTheme? byChoice(String choice) =>
      choice == dynamicId ? today : _themes.where((t) => t.id == choice).firstOrNull;

  /// Para una vista previa: los ajustes del usuario donde manda el tema puesto.
  static Map<Preference<dynamic>, Object> ownInstead() => {
        for (final pref in _active?.settings(GetIt.instance<PluginSyncService>()).keys ?? const <Preference<dynamic>>[])
          if (own(() => _prefs.get<dynamic>(pref)) case final Object value) pref: value,
      };

  // ── Lo que pone el tema ─────────────────────────────────────────────────────

  static const _rowsStyleKey = 'pref_home_rows_style';
  static const _rowsKey = 'pref_home_rows';

  /// El valor del tema para [pref], o null si no lo pone él.
  static Object? valueFor(Preference<dynamic> pref) {
    if (_active == null || _own) return null;
    final value = _values[pref.key];
    if (value == null) return null;
    final changed = _changed[pref.key];
    if (changed == null) return value;
    if (pref is EnumPreference) return pref.values.where((v) => (v as Enum).name == changed).firstOrNull ?? value;
    return changed;
  }

  /// ¿Pone el tema este ajuste? Entonces los cambios van por [interceptSet].
  static bool controls(Preference<dynamic> pref) => _active != null && _values.containsKey(pref.key);

  /// El usuario cambia [pref] con el tema puesto: se guarda como cambio del
  /// tema (true). Elegir otro tema de los normales quita el de Fluxer.
  static Future<bool> interceptSet(Preference<dynamic> pref, Object? value) async {
    if (pref.key == UserPreferences.customThemeId.key) {
      await _set(choicePreference, '');
      return false;
    }
    if (pref.key == _rowsStyleKey) _changed.remove(_rowsKey);
    await _change(pref.key, value is Enum ? value.name : value);
    return true;
  }

  /// Olvida lo cambiado a mano en [pref]: vuelve a lo del tema.
  static Future<bool> interceptRemove(Preference<dynamic> pref) async {
    await _change(pref.key, null);
    return true;
  }

  static Future<void> _change(String key, Object? value) async {
    value == null ? _changed.remove(key) : _changed[key] = value;
    await _set(_changes, jsonEncode({'theme': _active!.id, 'values': _changed}));
  }

  /// El estilo de las filas del inicio con el del tema (o lo cambiado a mano).
  static String? rowsJson(HomeRowsSettings Function() own) {
    final style = _active == null || _own ? null : _values[_rowsStyleKey];
    if (style is! HomeRowsStyle) return null;
    if (_changed[_rowsKey] case final String json) return json;
    final chosen = HomeRowsStyle.values.asNameMap()[_changed[_rowsStyleKey]] ?? style;
    return own().withLegacyStyle(chosen, overlay: false).encode();
  }

  /// Cambia el estilo de las filas con el tema puesto: se queda en el tema.
  static bool interceptRows(HomeRowsSettings settings) {
    if (_active == null || !_values.containsKey(_rowsStyleKey)) return false;
    unawaited(_change(_rowsKey, settings.encode()));
    return true;
  }

  /// [read], con los ajustes del usuario: sin lo que pone el tema.
  static T own<T>(T Function() read) {
    final before = _own;
    _own = true;
    try {
      return read();
    } finally {
      _own = before;
    }
  }

  // ── Elegir ──────────────────────────────────────────────────────────────────

  /// Pone un tema ([dynamicId] o su id) o, con '', vuelve a lo del usuario.
  /// Elegirlo otra vez olvida lo cambiado a mano.
  static Future<void> choose(String id) => _prefs.batchNotifications(() async {
        await _set(_changes, '');
        await _set(choicePreference, id);
      });

  static Future<void> _set(Preference<String> pref, String value) async {
    await _prefs.set(pref, value);
    _sync();
  }

  // ── Cargar ──────────────────────────────────────────────────────────────────

  /// Lo guardado en el aparato (al arrancar, antes de pintar).
  static void restore() {
    if (!GetIt.instance.isRegistered<UserPreferences>() || !GetIt.instance.isRegistered<PluginSyncService>()) return;
    if (!_listening) {
      _listening = true;
      // Al cambiar de cuenta, los de la otra.
      _prefs.addListener(_sync);
    }
    _sync();
  }

  static void _sync({bool force = false}) {
    final prefs = _prefs;
    final from = (prefs.activeProfileScopeSuffix(), prefs.get(choicePreference), prefs.get(_data), prefs.get(_changes), FluxerServers.activeIsFluxer);
    if (!force && from == _loadedFrom) return;
    final before = _loadedFrom;
    _loadedFrom = from;
    if (force || before?.$1 != from.$1 || before?.$3 != from.$3) _read(from.$3);

    final id = from.$2 == dynamicId ? _todayId : from.$2;
    final active = from.$5 ? _themes.where((t) => t.id == id).firstOrNull : null;
    final changed = !identical(active, _active);
    _active = active;
    _changed = {};
    if (active == null) {
      _values = const {};
    } else {
      if (changed || force) _values = active._values();
      try {
        final saved = from.$4.isEmpty ? null : jsonDecode(from.$4);
        if (saved is Map && saved['theme'] == active.id) _changed = (saved['values'] as Map).cast<String, dynamic>();
      } catch (_) {}
    }
    if (changed || force) {
      unawaited(_keepImages());
      scheduleMicrotask(() {
        // La barra de navegación sigue a su aviso, no a la opción.
        NavigationLayout.positionNotifier.value =
            NavigationLayout.sanitizeNavbarPosition(prefs.get(UserPreferences.navbarPosition));
        prefs.notifyPreferenceChanged();
        if (before != null) homeRefreshBus.requestNowOrAfterNavigation();
      });
    }
  }

  static void _read(String raw) {
    _themes = const [];
    _todayId = null;
    _birthday = null;
    if (raw.isEmpty) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      _themes = [for (final t in data['themes'] as List) ?FluxerTheme.parse(t)];
      _todayId = (data['today'] as Map?)?['id'] as String?;
      _birthday = DateTime.tryParse('${data['birthday']}');
      for (final theme in _themes) {
        if (!ThemeRegistry.builtInIds.contains(theme.spec.id)) ThemeRegistry.registerStoreTheme(theme.spec);
      }
    } catch (_) {}
  }

  /// Pregunta qué temas hay y cuál toca hoy. Sin conexión se sigue con los de
  /// antes. Si cambia el puesto, espera a que no haya un vídeo. Cierto si ha
  /// contestado.
  static Future<bool> refresh() => _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  static Future<bool> _refresh() async {
    _sync();
    if (!FluxerServers.activeIsFluxer) return false;
    final owner = FluxerHubClient.activeOwner;
    final asked = _iso(day);
    final data = await FluxerHubClient.instance.fluxerThemes(format: format, day: asked, theme: isDynamic ? '' : _choice);
    if (data == null || data['themes'] is! List) return false;
    if (_active != null) await fluxerWaitForNoPlayer();
    if (owner != FluxerHubClient.activeOwner) return false;
    _askedDay = asked;
    final raw = jsonEncode(data);
    if (raw == _prefs.get(_data)) {
      // Puede que ahora ya estén los vídeos del salvapantallas.
      if (_active case final theme?) _values = theme._values();
    } else {
      await _set(_data, raw);
    }
    // Se ha borrado: vuelve lo del usuario.
    if (_choice.isNotEmpty && !isDynamic && !_themes.any((t) => t.id == _choice)) await choose('');
    return true;
  }

  // ── Cambio de día ───────────────────────────────────────────────────────────

  /// Con el tema dinámico, al pasar la medianoche (y al volver a la app, por
  /// si el aparato estaba dormido) vuelve a preguntar qué tema toca. Unos
  /// minutos al azar después de las 0:00, para no preguntar todos a la vez.
  /// Lo arranca FluxerHubWatcher.start, una vez.
  static void watchDay() {
    if (_midnight != null) return;
    _scheduleMidnight();
    try {
      _lifecycle ??= AppLifecycleListener(onResume: _checkDay);
    } catch (_) {}
  }

  static void _scheduleMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day + 1).add(Duration(seconds: 5 + Random().nextInt(240)));
    _midnight = Timer(next.difference(now), () {
      _checkDay();
      _scheduleMidnight();
    });
  }

  static void _checkDay() {
    if (!isDynamic || _askedDay == null || _askedDay == _iso(day)) return;
    unawaited(refresh());
  }

  @visibleForTesting
  static void resetForTest() {
    _midnight?.cancel();
    _midnight = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _askedDay = null;
    _listening = false;
    _loadedFrom = null;
    _active = null;
    _themes = const [];
    _refreshing = null;
  }

  // ── Qué día es hoy y cumpleaños ─────────────────────────────────────────────

  static String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

  static DateTime? get testDay => canTest ? DateTime.tryParse(_prefs.get(_testDay)) : null;

  static DateTime get day => testDay ?? DateTime.now();

  /// Solo en las betas, y solo para el tema. Null: el día de verdad.
  static Future<bool> setTestDay(DateTime? value) async {
    await _prefs.set(_testDay, value == null ? '' : _iso(value));
    return _again();
  }

  static Future<bool> setBirthday(DateTime? value) async {
    if (!await FluxerHubClient.instance.saveBirthday(value == null ? null : _iso(value))) return false;
    await _again();
    return true;
  }

  static Future<bool> _again() async {
    await _refreshing;
    return refresh();
  }
}
