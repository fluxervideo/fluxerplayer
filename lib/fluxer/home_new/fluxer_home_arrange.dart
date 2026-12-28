// FluxerPlayer: el orden del inicio nuevo. Las filas, su orden, las ocultas y
// su estilo salen del Hub (api/app/player-home); aquí se leen y se
// prepara lo que cambia el cliente para guardarlo allí.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../data/models/home_row.dart';
import '../../preference/home_rows.dart';
import '../../ui/navigation/destinations.dart';
import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_hub_home.dart';
import '../hub/fluxer_hub_rows.dart';
import '../hub/fluxer_servers.dart';
import 'fluxer_new_home.dart';

/// Una fila del Hub. «Lo último en…» es una, aunque dibuje varias.
@immutable
class FluxerHomeUnit {
  const FluxerHomeUnit({
    required this.key,
    required this.kind,
    required this.name,
    this.moonfinType,
    this.style = const {},
    this.lockRemove = false,
    this.lockMove = false,
    this.lockStyle = false,
  });

  final String key;
  final String kind;
  final String? moonfinType;
  final String name;
  final Map<String, dynamic> style;
  final bool lockRemove;
  final bool lockMove;
  final bool lockStyle;

  bool get isHero => moonfinType == 'mediaBar';

  /// Lo que se dibuja con carátulas y admite otra forma.
  bool get hasRowStyle => !lockStyle && !isHero && const {'moonfin', 'list', 'platforms', 'sagas', 'recommended'}.contains(kind);

  /// Lo que se está viendo y lo recomendado van apaisados si no se elige otra.
  bool get startsWide => kind == 'recommended' || const {'resume', 'nextUp'}.contains(moonfinType);

  bool get hasOwnType => HomeRowEntry.fromJson(style).type != null;

  bool get canStyle => hasRowStyle || (isHero && !lockStyle);

  FluxerHomeUnit withStyle(Map<String, dynamic> style) => FluxerHomeUnit(
        key: key,
        kind: kind,
        name: name,
        moonfinType: moonfinType,
        style: style,
        lockRemove: lockRemove,
        lockMove: lockMove,
        lockStyle: lockStyle,
      );

  @override
  bool operator ==(Object other) =>
      other is FluxerHomeUnit && other.key == key && other.name == name && mapEquals(other.style, style) && other.lockMove == lockMove && other.lockRemove == lockRemove;

  @override
  int get hashCode => Object.hash(key, name);
}

typedef FluxerHomeOrder = ({List<FluxerHomeUnit> shown, List<FluxerHomeUnit> hidden});

abstract final class FluxerHomeArrange {
  static const showcase = 'showcase';
  static const heroModes = [showcase, 'kayrousel', 'fluxer', 'moonfin', 'makd', 'bookshelf', 'gallery', 'banner', 'aya'];

  @visibleForTesting
  static Map<String, dynamic>? debugData;

  /// Lo que manda el Hub, o null si no hay nada.
  static Map<String, dynamic>? get data => debugData ?? (FluxerHubRows.active ? FluxerHubHome.data : null);

  /// Solo con lo que se ha pedido con esta versión: a lo guardado por una
  /// anterior le faltan filas.
  static bool get available => data != null && (debugData != null || FluxerHubHome.complete);

  /// Las tiene que mandar el Hub y aún no han llegado: la primera vez que se
  /// abre una versión que las pide de otra forma.
  static bool get missing => !available && FluxerNewHome.enabled && FluxerServers.activeIsFluxer;

  static const _maxWait = Duration(seconds: 10);

  /// Espera a que lleguen, todas de una vez; si el Hub no contesta, sigue.
  static Future<void> waitForRows({bool Function()? wanted}) async {
    const step = Duration(milliseconds: 200);
    for (var waited = Duration.zero; missing && (wanted?.call() ?? true) && waited < _maxWait; waited += step) {
      if (waited.inMilliseconds % 2000 == 0) unawaited(FluxerHubHome.refresh());
      await Future<void>.delayed(step);
    }
  }

  /// Lo que se está cambiando ahora, para verlo antes de guardarlo.
  static FluxerHomeDraft? draft;

  static List<Map<String, dynamic>> _list(Object? value) =>
      [if (value is List) for (final row in value) if (row is Map && row['key'] is String) row.cast<String, dynamic>()];

  // ── Destacados ─────────────────────────────────────────────────────────────

  static String heroModeOf(Map<String, dynamic>? style) {
    final mode = style?['hero'];
    return heroModes.contains(mode) ? mode as String : showcase;
  }

  static String get heroMode {
    if (draft case final draft?) return heroModeOf(draft.hero?.style);
    for (final row in _list(data?['rows'])) {
      if (row['moonfin_type'] == 'mediaBar') return heroModeOf((row['style'] as Map?)?.cast<String, dynamic>());
    }
    return showcase;
  }

  static bool _usual = false;

  /// [read], como en el inicio de siempre.
  static T usual<T>(T Function() read) {
    _usual = true;
    try {
      return read();
    } finally {
      _usual = false;
    }
  }

  /// El estilo de la barra de Moonfin que toca en el inicio nuevo, o null si
  /// vale el elegido para el de siempre.
  static String? get barMode {
    if (_usual || data == null || !FluxerNewHome.enabled) return null;
    final mode = heroMode;
    return mode == showcase ? null : mode;
  }

  // ── El orden ───────────────────────────────────────────────────────────────

  /// Las filas del Hub en el orden del cliente, y las que puede añadir.
  static FluxerHomeOrder order(Map<String, dynamic> data) {
    FluxerHomeUnit unit(Map<String, dynamic> row) {
      final locks = (row['locks'] as Map?) ?? const {};
      return FluxerHomeUnit(
        key: row['key'] as String,
        kind: '${row['kind']}',
        moonfinType: row['moonfin_type'] as String?,
        name: '${row['name'] ?? row['key']}',
        style: ((row['style'] as Map?) ?? const {}).cast<String, dynamic>(),
        lockRemove: locks['remove'] == true,
        lockMove: locks['move'] == true,
        lockStyle: locks['style'] == true,
      );
    }

    return (shown: _list(data['rows']).map(unit).toList(), hidden: _list(data['catalog']).map(unit).toList());
  }

  /// La clave del Hub de cada fila cargada.
  static Map<String, List<HomeRow>> group(Iterable<HomeRow> rows, String? Function(HomeRow row) keyOf) {
    final result = <String, List<HomeRow>>{};
    for (final row in rows) {
      if (keyOf(row) case final key?) (result[key] ??= []).add(row);
    }
    return result;
  }

  // ── Guardar ────────────────────────────────────────────────────────────────

  @visibleForTesting
  static Future<Map<String, dynamic>?> Function(Map<String, dynamic> body)? debugSave;

  static Future<bool> save(FluxerHomeDraft draft) async {
    final body = draft.body();
    if (debugSave case final save?) return await save(body) != null;
    final profile = FluxerHubHome.profile;
    if (profile == null) return false;
    try {
      final result = await FluxerHubClient.instance.savePlayerHome(
        profile,
        body['rows'] as List<Map<String, dynamic>>,
        body['all_style'] as Map<String, dynamic>,
      );
      if (result == null) return false;
      await FluxerHubHome.replace(result);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Como viene por defecto.
  static Future<bool> restore() async {
    final profile = FluxerHubHome.profile;
    if (profile == null) return false;
    try {
      final result = await FluxerHubClient.instance.restorePlayerHome(profile);
      if (result == null) return false;
      await FluxerHubHome.replace(result);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── Abrirlo desde otra pantalla ────────────────────────────────────────────

  /// Alguien ha pedido ordenar: lo abre la página de Inicio.
  static final asked = ValueNotifier<bool>(false);

  static void openFrom(BuildContext context) {
    asked.value = true;
    context.navigateTopLevel(Destinations.home);
  }
}

/// Lo que se va cambiando, con deshacer. Las ocultas siguen en la lista, en su
/// sitio, para poder volver a mostrarlas.
class FluxerHomeDraft extends ChangeNotifier {
  FluxerHomeDraft(this.data, FluxerHomeOrder order)
      : rows = [...order.shown, ...order.hidden],
        off = {for (final unit in order.hidden) unit.key} {
    _start = _snapshot();
  }

  final Map<String, dynamic> data;

  /// Todas, también las ocultas.
  List<FluxerHomeUnit> rows;

  /// Las claves de las ocultas.
  Set<String> off;

  late final ({List<FluxerHomeUnit> rows, Set<String> off}) _start;
  final _history = <({List<FluxerHomeUnit> rows, Set<String> off})>[];
  ({List<FluxerHomeUnit> rows, Set<String> off})? _moving;

  /// La última que se ha tocado: la vista previa la enseña.
  String? touched;

  List<FluxerHomeUnit> get shown => [for (final unit in rows) if (!off.contains(unit.key)) unit];

  bool isHidden(String key) => off.contains(key);

  ({List<FluxerHomeUnit> rows, Set<String> off}) _snapshot() => (rows: [...rows], off: {...off});

  static bool _same(({List<FluxerHomeUnit> rows, Set<String> off}) a, ({List<FluxerHomeUnit> rows, Set<String> off}) b) =>
      listEquals(a.rows, b.rows) && setEquals(a.off, b.off);

  bool get changed => !_same(_start, _snapshot());
  bool get canUndo => _history.isNotEmpty;

  FluxerHomeUnit? get hero => shown.where((unit) => unit.isHero).firstOrNull;

  FluxerHomeUnit? unit(String key) => rows.where((unit) => unit.key == key).firstOrNull;

  void _change(String key, void Function() change) {
    final before = _snapshot();
    change();
    touched = key;
    if (_moving == null && !_same(before, _snapshot())) _history.add(before);
    notifyListeners();
  }

  /// La vista previa enseña la de [key].
  void point(String key) {
    if (touched == key) return;
    touched = key;
    notifyListeners();
  }

  /// Todo lo que se mueva hasta [endMove] se deshace de una vez.
  void beginMove() => _moving ??= _snapshot();

  void endMove({bool cancel = false}) {
    final before = _moving;
    _moving = null;
    if (before == null) return;
    if (cancel) {
      rows = before.rows;
      off = before.off;
    } else if (!_same(before, _snapshot())) {
      _history.add(before);
    }
    notifyListeners();
  }

  /// Lleva la de [key] al puesto [to] de [rows]; las fijas no se mueven.
  void move(String key, int to) {
    final from = rows.indexWhere((unit) => unit.key == key);
    if (from < 0 || rows[from].lockMove) return;
    final free = [for (final (i, unit) in rows.indexed) if (!unit.lockMove) i];
    final at = free.indexOf(from);
    var goal = to > from ? free.lastIndexWhere((i) => i <= to) : free.indexWhere((i) => i >= to);
    // Si solo hay fijas por medio, a la siguiente que se pueda.
    if (goal == at && to != from) goal += to > from ? 1 : -1;
    if (goal < 0 || goal >= free.length || goal == at) return;
    _change(key, () {
      final units = [for (final i in free) rows[i]];
      units.insert(goal, units.removeAt(at));
      final next = [...rows];
      for (final (n, i) in free.indexed) {
        next[i] = units[n];
      }
      rows = next;
    });
  }

  void hide(String key) {
    if (off.contains(key) || (unit(key)?.lockRemove ?? true)) return;
    _change(key, () => off = {...off, key});
  }

  void show(String key) {
    if (off.contains(key)) _change(key, () => off = {...off}..remove(key));
  }

  void setStyle(String key, Map<String, dynamic> style) =>
      _change(key, () => rows = [for (final unit in rows) unit.key == key ? unit.withStyle(style) : unit]);

  void undo() {
    if (_history.isEmpty) return;
    final last = _history.removeLast();
    rows = last.rows;
    off = last.off;
    touched = null;
    notifyListeners();
  }

  /// Todo como estaba al empezar.
  void revert() {
    while (canUndo) {
      undo();
    }
  }

  /// Lo que se manda al Hub.
  Map<String, dynamic> body() => {
        'rows': [
          for (final unit in shown) {'key': unit.key, 'style': unit.style.isEmpty ? null : unit.style},
        ],
        'all_style': ((data['all_style'] as Map?) ?? const {}).cast<String, dynamic>(),
      };
}
