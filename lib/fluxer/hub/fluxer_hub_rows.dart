// FluxerPlayer: las filas del inicio salen del Hub (api/app/player-home): el
// inicio de esta cuenta en este tipo de aparato, con lo que el cliente ha
// cambiado ya encima. Aquí se traduce a lo que entiende Moonfin (la lista de
// secciones y el estilo de cada fila) y lo que el cliente cambia en Ajustes
// vuelve al Hub. Solo se ofrecen las filas del catálogo del Hub, con sus
// candados (quitar, mover, estilo).

import 'dart:convert';

import 'package:get_it/get_it.dart';
import 'package:server_core/server_core.dart';

import '../../preference/home_rows.dart';
import '../../preference/home_section_config.dart';
import '../../preference/preference_constants.dart';
import '../home/fluxer_detail_style.dart';
import '../theme/fluxer_themes.dart';
import 'fluxer_hub_client.dart';
import 'fluxer_hub_home.dart';
import 'fluxer_servers.dart';

class FluxerHubRows {
  FluxerHubRows._();

  /// Prefijo de las filas de FluxerPlayer (listas, plataformas, sagas).
  static const sectionPrefix = 'fluxer:';

  static const _sectionsKey = 'home_sections_config';
  static const _rowsKey = 'pref_home_rows';

  /// Lo que el cliente acaba de cambiar, mientras el Hub contesta.
  static String? _pendingSections;
  static String? _pendingRows;

  static Map<String, dynamic>? _builtFrom;
  static String? _builtServer;
  static _Built? _built;

  /// ¿El inicio lo manda el Hub ahora mismo?
  static bool get active => FluxerServers.activeIsFluxer && _current != null;

  static _Built? get _current {
    final data = FluxerHubHome.data;
    if (data == null || data['rows'] is! List) return null;
    final server = _serverId;
    if (server == null) return null;
    if (!identical(data, _builtFrom) || server != _builtServer) {
      _built = _Built.from(data, server);
      _builtFrom = data;
      _builtServer = server;
    }
    return _built;
  }

  /// Las filas de FluxerPlayer van a nombre del servidor de la app.
  static String? get _serverId =>
      GetIt.instance.isRegistered<MediaServerClient>() ? GetIt.instance<MediaServerClient>().baseUrl : null;

  /// El valor que manda el Hub para [key] (secciones o estilos), o null.
  static String? lockedValue(String key) {
    if (key != _sectionsKey && key != _rowsKey) return null;
    final built = active ? _current : null;
    if (built == null) return null;
    return key == _sectionsKey ? (_pendingSections ?? built.sectionsJson) : (_pendingRows ?? FluxerThemes.rowsJson(() => built.rowsSettings) ?? built.rowsJson);
  }

  // ── Lo que se puede hacer con cada fila ─────────────────────────────────────

  static _Row? _rowOf(HomeSectionConfig section) => _current?.byStableId[section.stableId];

  /// La clave en el Hub de la fila de [section], o null si no es suya.
  static String? keyOf(HomeSectionConfig? section) => section == null || !active ? null : _rowOf(section)?.key;

  /// Filas que no son del Hub (las demás de Moonfin): no salen en Ajustes.
  static bool hides(HomeSectionConfig section) => active && _rowOf(section) == null;

  static bool cantRemove(HomeSectionConfig section) => active && (_rowOf(section)?.lockRemove ?? false);

  static bool cantMove(HomeSectionConfig section) => active && (_rowOf(section)?.lockMove ?? false);

  /// El estilo de la página de detalles que fija la fila, o null.
  static DetailScreenStyle? detailStyle(HomeSectionConfig? section) =>
      section == null || !active ? null : FluxerDetailStyle.parse(_rowOf(section)?.detailStyle);

  static bool cantStyle(HomeSectionConfig section) => active && (_rowOf(section)?.lockStyle ?? false);

  /// ¿Tiene algo suyo esta fila (estilo propio o añadida por él)?
  static bool isCustomized(HomeSectionConfig section) => active && (_rowOf(section)?.customized ?? false);

  /// ¿Ha cambiado algo del inicio por defecto?
  static bool get homeCustomized => active && FluxerHubHome.data?['customized'] == true;

  // ── Guardar en el Hub ───────────────────────────────────────────────────────

  /// La app guarda la lista de secciones: va al Hub. True si se ha quedado
  /// con ella (entonces no se guarda en el aparato).
  static bool interceptSections(String json) {
    final built = active ? _current : null;
    if (built == null) return false;
    _pendingSections = json;
    _save(built, sections: HomeSectionConfig.fromJsonString(json), rows: built.rowsSettings);
    return true;
  }

  /// La app guarda el estilo de las filas: va al Hub.
  static bool interceptStyles(HomeRowsSettings settings) {
    final built = active ? _current : null;
    if (built == null) return false;
    if (FluxerThemes.interceptRows(settings)) return true;
    _pendingRows = settings.encode();
    final sections = HomeSectionConfig.fromJsonString(_pendingSections ?? built.sectionsJson);
    _save(built, sections: sections, rows: settings);
    return true;
  }

  static Future<void> _save(_Built built, {required List<HomeSectionConfig> sections, required HomeRowsSettings rows}) async {
    final profile = FluxerHubHome.profile;
    if (profile == null) return;
    final enabled = sections.where((s) => s.enabled).toList()..sort((a, b) => a.order.compareTo(b.order));
    final body = <Map<String, dynamic>>[];
    for (final section in enabled) {
      final row = built.byStableId[section.stableId];
      if (row == null) continue;
      body.add({'key': row.key, 'style': _withHero(row.key, _styleJson(rows.rows[section.stableId]))});
    }
    _addUnknown(body);
    final all = _allJson(rows);
    // Nada distinto de lo que ya tiene el Hub (Ajustes guarda al abrirse).
    if (jsonEncode({'rows': body, 'all': all}) == built.signature()) {
      _pendingSections = null;
      _pendingRows = null;
      return;
    }
    Map<String, dynamic>? result;
    try {
      result = await FluxerHubClient.instance.savePlayerHome(
        profile,
        body,
        all,
        // A lo que guardó una versión anterior le faltan filas: se manda como tal,
        // o el Hub las daría por quitadas.
        home: FluxerHubHome.complete ? FluxerHubClient.homeVersion : 1,
      );
    } catch (_) {}
    _pendingSections = null;
    _pendingRows = null;
    await FluxerHubHome.replace(result);
  }

  static List<Map<String, dynamic>> get _raw =>
      [for (final row in (FluxerHubHome.data?['rows'] as List?) ?? const []) if (row is Map) row.cast<String, dynamic>()];

  /// El estilo de los destacados del inicio nuevo no lo sabe Moonfin: se conserva.
  static Map<String, dynamic>? _withHero(String key, Map<String, dynamic>? style) {
    final hero = (_raw.where((row) => row['key'] == key).firstOrNull?['style'] as Map?)?['hero'];
    return hero == null ? style : {...?style, 'hero': hero};
  }

  /// Las que aquí no salen (las propias del inicio nuevo y las que traiga una
  /// versión futura del Hub) siguen, detrás de la que las precede.
  static void _addUnknown(List<Map<String, dynamic>> body) {
    final known = {for (final row in _current?.byStableId.values ?? const <_Row>[]) row.key};
    String? previous;
    for (final row in _raw) {
      final key = row['key'];
      if (key is! String) continue;
      if (!known.contains(key)) {
        final style = (row['style'] as Map?)?.cast<String, dynamic>();
        body.insert(
          previous == null ? 0 : body.indexWhere((r) => r['key'] == previous) + 1,
          {'key': key, 'style': style == null || style.isEmpty ? null : style},
        );
      } else if (!body.any((r) => r['key'] == key)) {
        continue;
      }
      previous = key;
    }
  }

  /// Vuelve una fila (o, sin [section], el inicio entero) a lo de por defecto.
  static Future<void> restore([HomeSectionConfig? section]) async {
    final profile = FluxerHubHome.profile;
    if (!active || profile == null) return;
    final key = section == null ? null : _rowOf(section)?.key;
    if (section != null && key == null) return;
    Map<String, dynamic>? result;
    try {
      result = await FluxerHubClient.instance.restorePlayerHome(profile, row: key);
    } catch (_) {}
    await FluxerHubHome.replace(result);
  }

  static Map<String, dynamic> _allJson(HomeRowsSettings rows) => {
        'type': rows.allType.name,
        'details': rows.allDetails,
        'imageType': ?rows.allImageType?.name,
      };

  static Map<String, dynamic>? _styleJson(HomeRowEntry? entry) {
    if (entry == null || entry.isEmpty) return null;
    return {
      'type': ?entry.type?.name,
      'details': ?entry.details,
      'imageType': ?entry.imageType?.name,
    };
  }

  // ── Contenido ───────────────────────────────────────────────────────────────

  /// Las colecciones que son plataformas, según el Hub (en minúsculas).
  static Set<String> get platformNames => {
        for (final name in (FluxerHubHome.data?['platforms'] as List?) ?? const [])
          if (name is String) name.trim().toLowerCase(),
      };

  /// El nombre de la fila «Plataformas» del inicio, si la hay.
  static String? get platformsTitle {
    for (final row in (FluxerHubHome.data?['rows'] as List?) ?? const []) {
      if (row is Map && row['kind'] == 'platforms') return row['name'] as String?;
    }
    return null;
  }
}

class _Row {
  _Row(this.key, this.lockRemove, this.lockMove, this.lockStyle, this.customized, this.detailStyle);

  final String key;
  final bool lockRemove;
  final bool lockMove;
  final bool lockStyle;
  final bool customized;
  final String? detailStyle;
}

/// El inicio del Hub traducido para una dirección de servidor.
class _Built {
  _Built(this.sectionsJson, this.rowsJson, this.rowsSettings, this.byStableId, this._body);

  final String sectionsJson;
  final List<Map<String, dynamic>> _body;

  /// Lo que se mandaría al Hub sin cambiar nada.
  String signature() {
    final body = [for (final row in _body) {'key': row['key'], 'style': FluxerHubRows._withHero(row['key'] as String, row['style'] as Map<String, dynamic>?)}];
    FluxerHubRows._addUnknown(body);
    return jsonEncode({'rows': body, 'all': FluxerHubRows._allJson(rowsSettings)});
  }
  final String rowsJson;
  final HomeRowsSettings rowsSettings;
  final Map<String, _Row> byStableId;

  static _Built from(Map<String, dynamic> data, String serverId) {
    final sections = <HomeSectionConfig>[];
    final styles = <String, HomeRowEntry>{};
    final byStableId = <String, _Row>{};

    void add(Object? raw, {required bool enabled}) {
      if (raw is! Map) return;
      final row = raw.cast<String, dynamic>();
      final config = _configFor(row, serverId, enabled: enabled, order: sections.length);
      if (config == null || byStableId.containsKey(config.stableId)) return;
      sections.add(config);
      final locks = (row['locks'] as Map?) ?? const {};
      byStableId[config.stableId] = _Row(
        row['key'] as String,
        locks['remove'] == true,
        locks['move'] == true,
        locks['style'] == true,
        row['customized'] == true,
        row['detail_style'] as String?,
      );
      if (enabled) {
        final style = HomeRowEntry.fromJson(row['style']);
        if (!style.isEmpty) styles[config.stableId] = style;
      }
    }

    for (final row in (data['rows'] as List?) ?? const []) {
      add(row, enabled: true);
    }
    // Lo que puede añadir, apagado.
    for (final row in (data['catalog'] as List?) ?? const []) {
      add(row, enabled: false);
    }
    // Las demás filas de Moonfin, apagadas (si faltan, Moonfin las añade
    // encendidas al leer la lista). No salen en Ajustes.
    final present = {for (final s in sections) if (s.isBuiltin) s.type};
    for (final def in HomeSectionConfig.defaults()) {
      if (def.isBuiltin && !present.contains(def.type)) {
        sections.add(def.copyWith(enabled: false, order: sections.length));
      }
    }

    final all = HomeRowEntry.fromJson(data['all_style']);
    final settings = HomeRowsSettings(
      allType: all.type ?? HomeRowKind.carousel,
      allDetails: all.details ?? true,
      allImageType: all.imageType,
      rows: styles,
    );
    final body = [
      for (final section in sections)
        if (section.enabled) {'key': byStableId[section.stableId]!.key, 'style': FluxerHubRows._styleJson(styles[section.stableId])},
    ];
    return _Built(HomeSectionConfig.toJsonString(sections), settings.encode(), settings, byStableId, body);
  }

  static HomeSectionConfig? _configFor(Map<String, dynamic> row, String serverId, {required bool enabled, required int order}) {
    final key = row['key'];
    if (key is! String) return null;
    HomeSectionConfig own(Map<String, dynamic> query) => HomeSectionConfig.pluginDynamic(
          serverId: serverId,
          pluginSection: '${FluxerHubRows.sectionPrefix}$key',
          pluginAdditionalData: jsonEncode(query),
          pluginDisplayText: (row['name'] ?? '').toString(),
          pluginSource: HomeSectionPluginSource.server,
          enabled: enabled,
          order: order,
        );
    switch (row['kind']) {
      case 'moonfin':
        final type = HomeSectionType.values.asNameMap()[row['moonfin_type']];
        if (type == null || type == HomeSectionType.none) return null;
        return HomeSectionConfig(type: type, enabled: enabled, order: order);
      case 'list':
        final list = (row['config'] as Map?)?['list'];
        return list is String ? own({'kind': 'list', 'list': list}) : null;
      case 'platforms':
        return own({'kind': 'platforms'});
      case 'sagas':
        return own({'kind': 'sagas'});
      case 'ad':
        return own({'kind': 'ad', 'ad': row['config']});
      default:
        return null;
    }
  }
}

