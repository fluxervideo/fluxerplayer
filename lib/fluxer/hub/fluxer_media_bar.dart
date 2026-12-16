// FluxerPlayer: Barra de inicio con «Tendencias de hoy».

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:server_core/server_core.dart';

import '../../data/repositories/multi_server_repository.dart';
import '../../preference/user_preferences.dart';
import '../../util/server_url.dart';

import '../sagas/fluxer_sagas.dart';
import 'fluxer_hub_client.dart';
import 'fluxer_servers.dart';

/// Fuente de la barra de inicio «Tendencias de Fluxer» (la de por defecto en
/// cuentas de Fluxer; las de Moonfin se pueden elegir en Ajustes).
const fluxerTrendingSource = 'fluxerTrending';

/// ¿La barra saca sus títulos de «Tendencias de Fluxer»?
bool get fluxerTrendingSelected =>
    FluxerServers.activeIsFluxer &&
    GetIt.instance.isRegistered<UserPreferences>() &&
    GetIt.instance<UserPreferences>().get(UserPreferences.mediaBarSourceType) == fluxerTrendingSource;

/// Tope de seguridad: la colección suele tener 10-30 títulos.
const _maxTrending = 40;

/// De qué servidor es cada título de la barra, para pedirle sus imágenes.
final _owners = Expando<MediaServerClient>();

/// El servidor de [item] si la barra lo ha sacado de «Tendencias de hoy».
MediaServerClient? fluxerMediaBarOwner(Map<String, dynamic> item) => _owners[item];

/// Los títulos del Hub, en orden, con el servidor del que se abre cada uno:
/// la primera copia de un servidor con sesión. Sin `items` (o vacío), los ids
/// del servidor de la app.
@visibleForTesting
List<(MediaServerClient, String)> fluxerTrendingRefs(
  Map<String, dynamic> data,
  MediaServerClient client,
  MediaServerClient? Function(String url) clientFor,
) {
  final refs = <(MediaServerClient, String)>[];
  for (final title in (data['items'] as List? ?? const []).whereType<Map>()) {
    for (final copy in (title['items'] as List? ?? const []).whereType<Map>()) {
      final url = copy['server_url']?.toString() ?? '';
      final id = copy['item_id']?.toString() ?? '';
      final owner = normalizeServerBaseUrl(url) == normalizeServerBaseUrl(client.baseUrl) ? client : clientFor(url);
      if (owner == null || id.isEmpty) continue;
      refs.add((owner, id));
      break;
    }
  }
  if (refs.isNotEmpty) return refs;
  return [for (final id in (data['ids'] as List? ?? const []).whereType<String>()) (client, id)];
}

Future<List<Map<String, dynamic>>> fluxerTrendingMediaBarItems(
  MediaServerClient client, {
  required String fields,
  required int maxItems,
}) async {
  if (!fluxerTrendingSelected) return const [];
  try {
    final data = await FluxerHubClient.instance.trending().timeout(const Duration(seconds: 6));
    // Al abrir la app, los acompañantes aún pueden no tener su cliente.
    if (GetIt.instance.isRegistered<MultiServerRepository>()) {
      try {
        await GetIt.instance<MultiServerRepository>().getLoggedInServers().timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
    return await fluxerTrendingItemsOf(
      fluxerTrendingRefs(data, client, FluxerSagas.clientFor),
      client,
      fields: fields,
      // Toda la lista de «Tendencias de hoy» (no el número de la barra de Moonfin).
      maxItems: maxItems > _maxTrending ? maxItems : _maxTrending,
    );
  } catch (_) {
    return const [];
  }
}

/// Los títulos de [refs] en su orden, pedidos a la vez a cada servidor. Un
/// acompañante que falla o tarda no deja la barra sin los demás; si falla el
/// de la app ([client]), no hay barra nueva.
@visibleForTesting
Future<List<Map<String, dynamic>>> fluxerTrendingItemsOf(
  List<(MediaServerClient, String)> refs,
  MediaServerClient client, {
  required String fields,
  required int maxItems,
}) async {
  final ids = <MediaServerClient, List<String>>{};
  for (final (owner, id) in refs) {
    (ids[owner] ??= []).add(id);
  }
  final found = <(MediaServerClient, String), Map<String, dynamic>>{};
  await Future.wait([
    for (final MapEntry(key: owner, value: wanted) in ids.entries)
      () async {
        try {
          final response = await owner.itemsApi
              .getItems(
                ids: wanted,
                fields: fields,
                enableTotalRecordCount: false,
                enableImageTypes: 'Backdrop,Logo,Banner',
              )
              .timeout(Duration(seconds: owner == client ? 10 : 5));
          for (final item in (response['Items'] as List? ?? const []).cast<Map<String, dynamic>>()) {
            _owners[item] = owner;
            found[(owner, item['Id'].toString())] = item;
          }
        } catch (_) {
          if (owner == client) rethrow;
        }
      }(),
  ]);
  // Lo que el usuario no puede ver no viene, y sin fondo no luce en la barra.
  return [
    for (final ref in refs)
      if (found[ref] case final item? when (item['BackdropImageTags'] as List?)?.isNotEmpty ?? false) item,
  ].take(maxItems).toList();
}
