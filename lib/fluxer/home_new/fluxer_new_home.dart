// FluxerPlayer: el inicio nuevo, en paralelo al de siempre. Es el mismo Inicio
// con filas de más (pestañas, botones, tarjetas…); se elige en cada aparato.

import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../data/models/aggregated_item.dart';
import '../../data/models/home_row.dart';
import '../../preference/user_preferences.dart';
import '../../util/platform_detection.dart';
import '../kids/fluxer_kids.dart';

/// Las filas que solo tiene el inicio nuevo y no son de títulos.
enum FluxerNewRow {
  tabs,
  buttons,
  cards,
  genres,
  topics;

  static const _prefix = 'fluxer-new:';

  /// La de «Recomendado para ti», que se dibuja como una fila normal.
  static const recommendedId = '${_prefix}recommended';

  String get id => '$_prefix$name';

  /// Las que llevan su nombre encima.
  bool get titled => this == genres || this == topics;

  static final _byId = {for (final row in values) row.id: row};

  static FluxerNewRow? of(HomeRow row) => _byId[row.id];

  /// Su único elemento hace que Inicio la trate como una fila con contenido.
  HomeRow get homeRow => _rows[this]!;

  static final _rows = {
    for (final row in values)
      row: HomeRow(
        id: row.id,
        title: '',
        rowType: HomeRowType.pluginDynamic,
        items: [AggregatedItem(id: row.id, serverId: '', rawData: const {})],
        totalCount: 1,
      ),
  };

  /// El alto de sus botones, sin el nombre de la fila ni los márgenes.
  double tileHeight(BuildContext context, double scale) {
    final mobile = PlatformDetection.useMobileUi;
    final k = (mobile ? 1.0 : scale) * MediaQuery.textScalerOf(context).scale(14).clamp(14, 20) / 14;
    return switch (this) {
      tabs => 40 * k,
      buttons => mobile ? buttonRows(context) * 82 * k + (buttonRows(context) - 1) * 10 : 104 * k,
      cards => (mobile ? 84 : 112) * k,
      genres => (mobile ? 64 : 76) * k,
      topics => (mobile ? 104 : 132) * k,
    };
  }

  /// En el móvil los botones van en cuadrícula: dos filas de pie, una tumbado.
  static int buttonRows(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return size.width > size.height ? 1 : 2;
  }

  /// El margen de arriba y de abajo.
  static const gap = 10.0;
}

abstract final class FluxerNewHome {
  /// Apagado mientras no se elija: se sigue con el inicio de siempre.
  static final preference = Preference<bool>(key: 'fluxer_new_home', defaultValue: false);

  /// Las cuentas Fluxer Kids tienen su propio inicio.
  static bool get offered => !FluxerKids.isKidsAccount;

  static bool get enabled =>
      offered && GetIt.instance.isRegistered<UserPreferences>() && GetIt.instance<UserPreferences>().get(preference);

  static Future<void> toggle() async {
    final prefs = GetIt.instance<UserPreferences>();
    await prefs.set(preference, !prefs.get(preference));
  }
}
