// FluxerPlayer: los temas Fluxer (2.0): un tema completo (colores, bordes y
// letra) con sus opciones de aspecto (efecto, adornos, sonidos, salvapantallas,
// carga…). Nada de distribución: ni menú, ni filas, ni ficha.
//
// Encima del tema va lo que el usuario ha cambiado en él y lo que tiene
// bloqueado (fluxer_theme_mine.dart), que está en su cuenta. Todo junto va por
// encima de los ajustes del aparato, sin tocarlos: user_preferences.dart
// pregunta aquí.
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
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/theme/app_theme_controller.dart';
import '../../util/platform_detection.dart';
import '../fluxer_build_info.dart';
import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_servers.dart';
import '../kids/fluxer_kids.dart';
import '../player/fluxer_season_logo.dart';
import '../server_message/fluxer_server_message.dart';
import '../sound/fluxer_sounds.dart';
import 'fluxer_decoration.dart';
import 'fluxer_theme_colors.dart';
import 'fluxer_theme_mine.dart';
import 'fluxer_theme_options.dart';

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

  /// Lo que trae para este aparato.
  Map<String, dynamic> get options => {
        for (final scope in ['global', GetIt.instance<PluginSyncService>().currentDeviceProfile])
          if (_options[scope] case final Map block) ...block.cast<String, dynamic>(),
      };
}

/// Un tema con lo que el usuario le ha cambiado y lo que tiene bloqueado.
class FluxerThemeLook {
  FluxerThemeLook._(this.theme, this.scope, this.over) : options = {...theme.options, ...over};

  final FluxerTheme theme;

  /// Dónde se guardan sus cambios: el tema, o tema@día si lo ha puesto el calendario.
  final String scope;

  /// Lo mismo con [changes] encima (null quita la opción), para verlo antes
  /// de elegirlo.
  FluxerThemeLook withChanges(Map<String, Object?> changes) =>
      FluxerThemeLook._(theme, scope, {...over, ...changes}..removeWhere((_, value) => value == null));

  /// Lo del usuario.
  final Map<String, dynamic> over;
  final Map<String, dynamic> options;

  late final ThemeSpec spec = FluxerThemeColors.build(theme.spec, options, (id) => ThemeRegistry.availableThemes[id]);

  /// Los ajustes de la app que pone en este aparato. Lo que esta versión no
  /// conozca se ignora.
  late final Map<Preference<dynamic>, Object> settings = {
    UserPreferences.focusColor: AppTheme.themeDefault,
    ...FluxerThemeOptions.settings(options),
    // Con su color de selección, o el de otra combinación, el del tema no pinta nada.
    if ((over.containsKey('selection') || over.containsKey('palette')) && !over.containsKey('focusColor'))
      UserPreferences.focusColor: AppTheme.themeDefault,
  };

  late final FluxerDecoration? decoration = FluxerDecoration.parse(options);

  static String? _url(Object? value) => value is String && value.startsWith('https://') ? value : null;

  /// El sonido subido desde el Hub. Un sonido de la app elegido por el usuario lo quita.
  late final String? menuSoundFile = _url(over['menuSound']) ?? (over.containsKey('menuSound') ? null : _url(options['menuSoundFile']));
  late final FluxerMenuSound menuSound = FluxerMenuSound.named(options['menuSound']);

  /// Lo mismo con el logo de carga. Null: el normal.
  late final String? loadingLogoImage = _url(over['loadingLogo']) ?? (over.containsKey('loadingLogo') ? null : _url(options['loadingLogoImage']));
  late final FluxerSeasonLogo? loadingLogo = FluxerSeasonLogo.named(options['loadingLogo']);

  /// Todo lo que hay que bajarse.
  Set<String> get files => {...?decoration?.urls, ?menuSoundFile, ?loadingLogoImage};
}

abstract final class FluxerThemes {
  static const format = 2;

  /// Lo elegido cuando es el tema dinámico.
  static const dynamicId = '@dynamic';

  /// El de todo el año, para quien venía de no tener ninguno.
  static const _baseId = 'tema-fluxer';

  static final _data = Preference<String>(key: 'fluxer_themes_data', defaultValue: '');

  /// Lo de la cuenta según el Hub, y lo que falta por mandarle.
  static final _mineSaved = Preference<String>(key: 'fluxer_theme_mine', defaultValue: '');
  static final _pending = Preference<String>(key: 'fluxer_theme_pending', defaultValue: '');

  /// Los archivos que hay bajados, para borrar los de un tema que ya no está.
  static final _files = Preference<String>(key: 'fluxer_theme_files', defaultValue: '');

  // Los temas 1.0: lo elegido y lo cambiado a mano, y si ya se ha pasado a esto.
  static final _oldChoice = Preference<String>(key: 'fluxer_theme', defaultValue: '');
  static final _oldChanges = Preference<String>(key: 'fluxer_theme_changes', defaultValue: '');
  static final _moved = Preference<bool>(key: 'fluxer_theme_v2', defaultValue: false);
  static final _pinned = Preference<bool>(key: 'fluxer_theme_v2_layout', defaultValue: false);

  /// Solo en las betas: qué día es hoy para el tema (AAAA-MM-DD).
  static final _testDay = Preference<String>(key: 'fluxer_theme_test_day', defaultValue: '');

  static bool get canTest => fluxerVersion.contains('-');

  static List<FluxerTheme> _themes = const [];
  static String? _todayId;
  static String _season = '';
  static String? _nextId;
  static bool _old = false;
  static DateTime? _birthday;
  static FluxerThemeMine _mine = FluxerThemeMine.read('', const []);
  static FluxerThemeLook? _look;

  /// Lo que se está viendo sin haberlo elegido.
  static FluxerThemeLook? _trying;
  static FluxerThemeLook? get _shown => _trying ?? _look;
  static Map<String, Object> _values = const {};
  static Object? _loadedFrom;
  static String _loadedData = '';
  static bool _own = false;
  static bool _listening = false;
  static bool _pinning = false;
  static Future<bool>? _refreshing;
  static Future<void>? _sending;
  static Future<void> _downloading = Future.value();

  /// El día (AAAA-MM-DD) por el que se preguntó la última vez.
  static String? _askedDay;
  static Timer? _midnight;
  static AppLifecycleListener? _lifecycle;

  static UserPreferences get _prefs => GetIt.instance<UserPreferences>();

  static List<FluxerTheme> get selectable => _themes.where((t) => t.selectable || t.id == choice).toList();

  /// El que toca hoy en el tema dinámico.
  static FluxerTheme? get today => _themes.where((t) => t.id == _todayId).firstOrNull;

  /// El puesto ahora mismo, o null, y con lo del usuario.
  static FluxerTheme? get active => _look?.theme;
  static FluxerThemeLook? get look => _look;

  static List<FluxerTheme> get all => _themes;

  static FluxerSeasonLogo? get loadingLogo => _shown?.loadingLogo;
  static String? get loadingLogoImage => _shown?.loadingLogoImage;
  static FluxerMenuSound get menuSound => _shown?.menuSound ?? FluxerMenuSound.normal;
  static String? get menuSoundFile => _shown?.menuSoundFile;
  static FluxerDecoration? get decoration => _shown?.decoration;

  /// Lo que se ve ahora mismo: lo puesto o lo que se está probando.
  static FluxerThemeLook? get shown => _shown;

  static bool get isDynamic => choice == dynamicId;

  /// Lo elegido: [dynamicId], el id de un tema o '' (ninguno: solo en Kids o
  /// sin haber recibido nada). Quien no ha elegido lleva el dinámico.
  static String get choice => _mine.choice ?? (FluxerKids.isKidsAccount ? '' : dynamicId);

  /// Los ids de los temas Fluxer (y del mezclado), para no enseñarlos como
  /// combinaciones de colores.
  static bool owns(String themeId) => themeId == FluxerThemeColors.mixedId || _themes.any((t) => t.spec.id == themeId);

  /// Las combinaciones de colores: las de la app y las de la tienda.
  static List<ThemeSpec> get palettes => ThemeRegistry.availableThemes.values.where((t) => !owns(t.id)).toList();

  /// Hay un tema Fluxer puesto: su aspecto se cambia en Ajustes › Tema.
  static bool get inUse => _look != null;

  /// Con los temas Fluxer, el «Fluxer» que lleva la app se llama de otra forma.
  static bool get hasAny => _themes.isNotEmpty;

  static DateTime? get birthday => _birthday;

  /// El tema que pone [choice] ([dynamicId] o un id).
  static FluxerTheme? byChoice(String choice) =>
      choice == dynamicId ? today : _themes.where((t) => t.id == choice).firstOrNull;

  /// Cómo queda con [choice]. Si ese tema ya no está, el de hoy.
  static FluxerThemeLook? lookOf(String choice) {
    if (choice.isEmpty) return null;
    final chosen = choice == dynamicId ? null : byChoice(choice);
    final theme = chosen ?? today;
    if (theme == null) return null;
    final scope = chosen == null && _season.isNotEmpty ? '${theme.id}@$_season' : theme.id;
    return FluxerThemeLook._(theme, scope, _mine.over(scope, theme.id));
  }

  /// Enseña en toda la app el tema [choice] (null: el puesto) con [changes]
  /// encima, sin guardar nada, hasta [endTry].
  static void tryOut({String? choice, Map<String, Object?> changes = const {}}) {
    final from = choice == null ? _look : lookOf(choice);
    if (from == null) return;
    _trying = from.withChanges(_withFocus(changes));
    _show();
  }

  static void endTry() {
    if (_trying == null) return;
    _trying = null;
    _show();
  }

  /// El color de enfoque suelto taparía el nuevo.
  static Map<String, Object?> _withFocus(Map<String, Object?> changes) =>
      {if (changes.containsKey('selection') || changes.containsKey('palette')) 'focusColor': null, ...changes};

  // ── Lo que pone el tema ─────────────────────────────────────────────────────

  /// El valor del tema para [pref], o null si no lo pone él.
  static Object? valueFor(Preference<dynamic> pref) => _shown == null || _own ? null : _values[pref.key];

  /// ¿Es de aspecto, o lo pone el tema? Entonces los cambios van por [interceptSet].
  static bool controls(Preference<dynamic> pref) =>
      _look != null && !_own && (_values.containsKey(pref.key) || FluxerThemeOptions.isLook(pref.key));

  /// El usuario cambia [pref] con el tema puesto: se guarda como cambio del
  /// tema (true). Un tema de los de Moonfin es una combinación de colores.
  static Future<bool> interceptSet(Preference<dynamic> pref, Object? value) async {
    if (pref.key == UserPreferences.customThemeId.key) {
      if (value != FluxerThemeColors.mixedId) await setOption('palette', value == '' || value == _look!.theme.spec.id ? null : value);
      return true;
    }
    final option = FluxerThemeOptions.ofPref(pref.key);
    if (option == null || value == null) return false;
    if (value == _prefs.get<dynamic>(pref)) return true;
    if (!FluxerThemeOptions.isScreensaver(pref.key)) {
      await setOption(option, FluxerThemeOptions.encode(option, value));
      return true;
    }
    final style = FluxerThemeOptions.screensaverPrefs[1].key;
    if (pref.key != style && pref.key != UserPreferences.screensaverEnabled.key && !'${_look!.options[option]}'.startsWith('video')) return false;
    T read<T>(Preference<T> p) => p.key == pref.key ? value as T : _prefs.get(p);
    await setOption(option, FluxerThemeOptions.encodeScreensaver(read));
    return true;
  }

  /// Olvida lo cambiado a mano en [pref]: vuelve a lo del tema.
  static Future<bool> interceptRemove(Preference<dynamic> pref) async {
    final option = pref.key == UserPreferences.customThemeId.key ? 'palette' : FluxerThemeOptions.ofPref(pref.key);
    if (option == null) return false;
    await setOption(option, null);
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

  // ── Elegir, cambiar y bloquear ──────────────────────────────────────────────

  /// Pone un tema ([dynamicId] o su id). Con '', ninguno.
  static Future<void> choose(String id) => _do([
        {'op': 'choice', 'value': id},
      ]);

  /// ¿Lo ha cambiado el usuario en este tema?
  static bool isChanged(String key) => _mine.changes[_look?.scope]?.containsKey(key) ?? false;
  static bool get hasChanges => _mine.changes[_look?.scope]?.isNotEmpty ?? false;

  static FluxerThemeLock? lockOf(String key) => _look == null ? null : _mine.lockOf(key, _look!.theme.id);
  static List<FluxerThemeLock> get locks => List.unmodifiable(_mine.locks);

  /// Cambia opciones del tema puesto. Null: como viene. Si una está
  /// bloqueada, sigue bloqueada con lo nuevo.
  static Future<void> setOptions(Map<String, Object?> changes) async {
    final look = _look;
    if (look == null) return;
    await _do([
      for (final e in _withFocus(changes).entries)
        if (lockOf(e.key) case final lock? when e.value != null)
          {'op': 'lock', 'key': e.key, 'theme': lock.theme, 'here': lock.here, 'value': e.value}
        else if (e.value != null || isChanged(e.key))
          {'op': 'set', 'scope': look.scope, 'key': e.key, 'value': _asTheme(look, e.key, e.value) ? null : e.value},
    ]);
  }

  /// ¿Es lo mismo que trae el tema?
  static bool _asTheme(FluxerThemeLook look, String key, Object? value) =>
      value == look.theme.options[key] || (key == 'palette' && value == look.theme.spec.id);

  static Future<void> setOption(String key, Object? value) => setOptions({key: value});

  /// Bloquea [values]: aunque cambie el tema, se quedan.
  static Future<void> lock(Map<String, Object> values, {required bool allThemes, required bool here}) => _do([
        for (final e in values.entries) {'op': 'lock', 'key': e.key, 'theme': allThemes ? '' : _look!.theme.id, 'here': here, 'value': e.value},
      ]);

  static Future<void> unlock(FluxerThemeLock lock) => _do([
        {'op': 'unlock', 'key': lock.key, 'theme': lock.theme, 'here': lock.here},
      ]);

  /// El tema, como viene. Lo bloqueado se queda.
  static Future<void> reset() async {
    final look = _look;
    if (look != null) {
      await _do([
        {'op': 'reset', 'scope': look.scope},
      ]);
    }
  }

  static List<Map<String, dynamic>> _readPending() {
    final raw = _prefs.get(_pending);
    if (raw.isEmpty) return [];
    try {
      return [for (final op in jsonDecode(raw) as List) (op as Map).cast<String, dynamic>()];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _savePending(List<Map<String, dynamic>> ops) => _set(_pending, ops.isEmpty ? '' : jsonEncode(ops));

  /// Se ve al momento y sale hacia el Hub; sin conexión, cuando vuelva.
  static Future<void> _do(List<Map<String, dynamic>> ops) async {
    if (ops.isEmpty) return;
    _trying = null;
    await _savePending([..._readPending(), ...ops]);
    unawaited(_send());
  }

  static Future<void> _send() => _sending ??= _sendAll().whenComplete(() => _sending = null);

  static Future<void> _sendAll() async {
    // Antes de traer los 2.0 aún no se sabe qué tiene la cuenta.
    if (!FluxerServers.activeIsFluxer || !_prefs.get(_moved)) return;
    final owner = FluxerHubClient.activeOwner;
    while (true) {
      final ops = _readPending().take(300).toList();
      if (ops.isEmpty) return;
      final mine = await FluxerHubClient.instance.fluxerThemesMine(ops);
      if (mine == null || owner != FluxerHubClient.activeOwner) return;
      await _set(_mineSaved, jsonEncode(mine));
      await _savePending(_readPending().skip(ops.length).toList());
    }
  }

  static Future<void> _set<T>(Preference<T> pref, T value) async {
    await _prefs.set(pref, value);
    _sync();
  }

  // ── De los temas 1.0 a estos ────────────────────────────────────────────────

  /// Lo que traían los temas 1.0 de distribución (menos el sitio del menú, las
  /// filas y los destacados, que ya van por el inicio): se queda como ajuste
  /// del aparato, para que al actualizar no cambie nada de sitio.
  static const _layout = {
    'sidebarStyle', 'topNavbarStyle', 'bottomNavbarStyle', 'navbarAlwaysExpanded', 'posterSize', 'detailScreenStyle', 'detailExpandedTabs', //
    'libraryStyle', 'libraryPosterSize', 'favoritesViewStyle', 'musicLibraryStyle', 'bookLibraryStyle', 'calendarStyle',
  };

  static Map<String, dynamic> _changesBefore(String themeId) {
    try {
      final saved = jsonDecode(_prefs.get(_oldChanges));
      if (saved is Map && saved['theme'] == themeId) return (saved['values'] as Map).cast<String, dynamic>();
    } catch (_) {}
    return const {};
  }

  static Future<void> _pinLayout(FluxerTheme? theme) async {
    final pins = <Preference<dynamic>, Object>{};
    if (theme == null) {
      // Lo que ahora viene distinto por defecto con un tema puesto.
      for (final pref in <Preference<dynamic>>[UserPreferences.detailScreenStyle, UserPreferences.navbarAlwaysExpanded]) {
        pins[pref] = own(() => _prefs.get<dynamic>(pref)) as Object;
      }
    } else {
      final changed = _changesBefore(theme.id);
      final sync = GetIt.instance<PluginSyncService>();
      final options = {...sync.themeLayoutValues(theme.spec.layout), for (final e in theme.options.entries) if (e.value != null) e.key: e.value as Object};
      for (final e in sync.fluxerReadTheme(null, {for (final e in options.entries) if (_layout.contains(e.key)) e.key: e.value}).entries) {
        final pref = e.key;
        final mine = changed[pref.key];
        final Object? saved = pref is EnumPreference ? pref.values.where((v) => (v as Enum).name == mine).firstOrNull : mine;
        pins[pref] = saved ?? e.value;
      }
    }
    await _set(_pinned, true);
    await _prefs.batchNotifications(() async {
      for (final e in pins.entries) {
        if (theme == null || own(() => _prefs.get<dynamic>(e.key)) != e.value) await _prefs.set<dynamic>(e.key, e.value);
      }
    });
  }

  /// Los pasos que dejan la cuenta como estaba con los temas 1.0.
  static List<Map<String, dynamic>> _fromBefore() {
    final chosen = _prefs.get(_oldChoice);
    Map<String, dynamic> choose(String id) => {'op': 'choice', 'value': id};
    if (chosen.isNotEmpty) {
      final theme = byChoice(chosen);
      if (theme == null) return [choose(chosen)];
      final scope = chosen == dynamicId && _season.isNotEmpty ? '${theme.id}@$_season' : theme.id;
      final changed = _changesBefore(theme.id);
      final saver = changed.keys.any(FluxerThemeOptions.isScreensaver);
      final saverNow = {for (final e in FluxerThemeOptions.decodeScreensaver(theme.options['screensaver']).entries) e.key.key: e.value};
      T before<T>(Preference<T> pref) {
        final value = changed[pref.key];
        if (value == null) return (saverNow[pref.key] ?? own(() => _prefs.get(pref))) as T;
        return pref is EnumPreference ? ((pref as EnumPreference).values.where((v) => (v as Enum).name == value).firstOrNull ?? pref.defaultValue) as T : value as T;
      }

      return [
        choose(chosen),
        for (final e in changed.entries)
          if (FluxerThemeOptions.ofPref(e.key) case final key? when key != 'screensaver' && e.value != null)
            {'op': 'set', 'scope': scope, 'key': key, 'value': FluxerThemeOptions.encode(key, e.value as Object)},
        if (saver) {'op': 'set', 'scope': scope, 'key': 'screensaver', 'value': FluxerThemeOptions.encodeScreensaver(before)},
      ];
    }
    // Sin tema Fluxer: el de todo el año, con sus colores y sus ajustes.
    final theme = byChoice(_baseId) ?? _themes.where((t) => t.selectable).firstOrNull;
    if (!_old || theme == null || FluxerKids.isKidsAccount) return const [];
    final options = theme.options;
    return own(() {
      final custom = _prefs.get(UserPreferences.customThemeId);
      return [
        choose(theme.id),
        {'op': 'set', 'scope': theme.id, 'key': 'palette', 'value': custom.isEmpty ? AppThemeController.builtInThemeIdFor(_prefs.get(UserPreferences.visualTheme)) : custom},
        for (final e in FluxerThemeOptions.prefs.entries)
          if (e.key == 'focusColor' || options.containsKey(e.key))
            if (FluxerThemeOptions.encode(e.key, _prefs.get<dynamic>(e.value) as Object) case final mine when e.key == 'focusColor' || mine != options[e.key])
              {'op': 'set', 'scope': theme.id, 'key': e.key, 'value': mine},
        // Solo se ve en las teles.
        if (options.containsKey('screensaver') && PlatformDetection.isTV)
          {'op': 'set', 'scope': theme.id, 'key': 'screensaver', 'value': FluxerThemeOptions.encodeScreensaver(_prefs.get)},
      ];
    });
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
    final data = prefs.get(_data);
    final from = (
      prefs.activeProfileScopeSuffix(),
      data,
      prefs.get(_mineSaved),
      prefs.get(_pending),
      (prefs.get(_moved), prefs.get(_oldChoice), prefs.get(_oldChanges)),
      FluxerServers.activeIsFluxer,
      FluxerKids.isKidsAccount,
    );
    if (!force && from == _loadedFrom) return;
    final first = _loadedFrom == null;
    _loadedFrom = from;
    if (force || data != _loadedData) _read(data);

    final here = FluxerServers.activeIsFluxer;
    if (here && _old && !_pinning && !prefs.get(_pinned)) {
      _pinning = true;
      _look = null;
      unawaited(_pinLayout(byChoice(prefs.get(_oldChoice))).whenComplete(() => _pinning = false));
    }
    _mine = FluxerThemeMine.read(prefs.get(_mineSaved), [if (!prefs.get(_moved)) ..._fromBefore(), ..._readPending()]);
    _use(here ? lookOf(choice) : null, force: force || first);
  }

  static void _use(FluxerThemeLook? look, {bool force = false}) {
    final before = _look;
    final same = before?.theme == look?.theme && before?.scope == look?.scope && mapEquals(before?.options, look?.options) && mapEquals(before?.over, look?.over);
    if (same && !force) return;
    _look = look;
    _downloading = _keepFiles();
    _show(notify: !same);
  }

  static void _show({bool notify = true}) {
    final look = _shown;
    if (look == null) {
      _values = const {};
    } else {
      if (look.spec.id == FluxerThemeColors.mixedId) ThemeRegistry.registerStoreTheme(look.spec);
      _values = {
        for (final e in look.settings.entries) e.key.key: e.value,
        UserPreferences.customThemeId.key: look.spec.id,
      };
    }
    if (notify) scheduleMicrotask(_prefs.notifyPreferenceChanged);
  }

  static void _read(String raw) {
    _loadedData = raw;
    _themes = const [];
    _todayId = null;
    _season = '';
    _nextId = null;
    _old = false;
    _birthday = null;
    if (raw.isEmpty) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      _old = data['format'] != format;
      _themes = [for (final t in data['themes'] as List) ?FluxerTheme.parse(t)];
      final today = data['today'] as Map?;
      _todayId = today?['id'] as String?;
      _season = '${today?['season'] ?? ''}';
      _nextId = (data['next'] as Map?)?['id'] as String?;
      _birthday = DateTime.tryParse('${data['birthday']}');
      for (final palette in data['palettes'] as List? ?? const []) {
        try {
          final spec = ThemeSpec.fromJson((palette as Map).cast<String, dynamic>());
          if (!ThemeRegistry.builtInIds.contains(spec.id)) ThemeRegistry.registerStoreTheme(spec);
        } catch (_) {}
      }
      for (final theme in _themes) {
        if (!ThemeRegistry.builtInIds.contains(theme.spec.id)) ThemeRegistry.registerStoreTheme(theme.spec);
      }
    } catch (_) {}
  }

  /// Las imágenes y el sonido del tema puesto y del que viene, para que salgan
  /// al momento. Los de otros temas se borran.
  static Future<void> _keepFiles() async {
    if (kIsWeb) return;
    final next = isDynamic ? _themes.where((t) => t.id == _nextId).firstOrNull : null;
    final wanted = {
      ...?_look?.files,
      if (next != null) ...FluxerThemeLook._(next, next.id, _mine.over('', next.id)).files,
    };
    for (final url in wanted) {
      try {
        await DefaultCacheManager().getSingleFile(url);
      } catch (_) {}
    }
    if (_look == null) return;
    final before = _prefs.get(_files).split('\n').where((url) => url.isNotEmpty).toSet();
    if (setEquals(before, wanted)) return;
    for (final url in before.difference(wanted)) {
      try {
        await DefaultCacheManager().removeFile(url);
      } catch (_) {}
    }
    await _prefs.set(_files, wanted.join('\n'));
  }

  /// Cuando ya está bajado todo lo del tema puesto (o se ha intentado).
  static Future<void> get filesReady => _downloading;

  /// Pregunta qué temas hay, cuál toca hoy y qué tiene la cuenta, y manda lo
  /// pendiente. Sin conexión se sigue con lo de antes. Si cambia el puesto,
  /// espera a que no haya un vídeo. Cierto si ha contestado.
  static Future<bool> refresh() => _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  static Future<bool> _refresh() async {
    _sync();
    if (!FluxerServers.activeIsFluxer) return false;
    final owner = FluxerHubClient.activeOwner;
    await _send();
    final asked = _iso(day);
    final data = await FluxerHubClient.instance.fluxerThemes(format: format, day: asked, theme: isDynamic ? '' : choice, beta: canTest);
    if (data == null || data['themes'] is! List || owner != FluxerHubClient.activeOwner) return false;
    if (_look != null) await fluxerWaitForNoPlayer();
    if (owner != FluxerHubClient.activeOwner) return false;
    _askedDay = asked;
    await receive(data);
    await _send();
    return true;
  }

  @visibleForTesting
  static Future<void> receive(Map<String, dynamic> data) async {
    final mine = data['mine'];
    if (!_prefs.get(_moved)) {
      // La cuenta aún no tiene nada: se sube lo de este aparato.
      if (mine == null) {
        final today = data['today'];
        if (today is Map) _season = '${today['season'] ?? ''}';
        await _savePending([..._fromBefore(), ..._readPending()]);
      }
      await _set(_moved, true);
    }
    final raw = jsonEncode({...data}..remove('mine'));
    // Con lo pendiente aún por mandar, el Hub contesta sin ello: va encima.
    await _set(_mineSaved, mine == null ? '' : jsonEncode(mine));
    if (raw == _prefs.get(_data)) {
      // Puede que ahora ya estén los vídeos del salvapantallas.
      _use(lookOf(choice), force: true);
    } else {
      await _set(_data, raw);
    }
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
    _loadedData = '';
    _look = null;
    _trying = null;
    _values = const {};
    _mine = FluxerThemeMine.read('', const []);
    _themes = const [];
    _todayId = null;
    _season = '';
    _old = false;
    _pinning = false;
    _refreshing = null;
    _sending = null;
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
