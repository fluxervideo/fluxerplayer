// FluxerPlayer: Sagas de películas (colecciones de TMDb), desde FluxerHub.
//
// El Hub dice de qué saga es una película y, para este cliente, el estado de
// cada parte: la tiene (y en qué servidor: el principal o un acompañante),
// está en un paquete que no tiene, no se ha estrenado, ya la pidió o falta.
// En Emby y Jellyfin las colecciones son las de plataformas: las sagas solo
// existen aquí. Lo que el Hub da como disponible se vuelve a pedir a cada
// servidor con la sesión del usuario (lo que no puede ver no viene).

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:server_core/server_core.dart';

import '../../data/models/aggregated_item.dart';
import '../../data/services/media_server_client_factory.dart';
import '../../util/server_url.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_hub_client.dart';
import '../hub/fluxer_servers.dart';

enum FluxerSagaStatus { available, package, unavailable, upcoming, requested, missing }

class FluxerSagaPart {
  FluxerSagaPart({
    required this.tmdbId,
    required this.title,
    required this.year,
    required this.overview,
    required this.posterUrl,
    required this.status,
    required this.package,
    required this.current,
    this.item,
    this.imageUrl,
  });

  final int tmdbId;
  final String title;
  final int? year;
  final String? overview;

  /// Póster de TMDb (para las que no tenemos).
  final String? posterUrl;
  FluxerSagaStatus status;
  final String? package;
  final bool current;

  /// La película en su servidor (solo las disponibles).
  AggregatedItem? item;

  /// Póster de su servidor (solo las disponibles).
  String? imageUrl;

  bool get available => status == FluxerSagaStatus.available && item != null;

  /// Póster a enseñar: el del servidor si la tiene, si no el de TMDb.
  String? get poster => imageUrl ?? posterUrl;

  /// Texto bajo el título, o null si se puede ver.
  String? note(FluxerStrings s) => switch (status) {
        FluxerSagaStatus.available => null,
        FluxerSagaStatus.package => s.sagaInPackage(package ?? ''),
        FluxerSagaStatus.upcoming => s.sagaComingSoon(year),
        FluxerSagaStatus.requested => s.sagaRequested,
        FluxerSagaStatus.missing => s.sagaNotAvailable,
        FluxerSagaStatus.unavailable => s.sagaNotAvailable,
      };
}

class FluxerSaga {
  FluxerSaga({
    required this.id,
    required this.name,
    required this.overview,
    required this.position,
    required this.total,
    required this.parts,
    required this.requestsLeft,
  });

  final int id;
  final String name;
  final String? overview;
  final int? position;
  final int total;
  final List<FluxerSagaPart> parts;
  int requestsLeft;
}

class FluxerSagas {
  FluxerSagas._();

  static const _fields = 'PrimaryImageAspectRatio,ProviderIds,PremiereDate,ProductionYear,BasicSyncInfo';

  /// Solo películas de una cuenta de Fluxer con id de TMDb.
  static bool appliesTo(AggregatedItem? item) =>
      item != null && item.type == 'Movie' && (item.tmdbId ?? '').isNotEmpty && FluxerServers.activeIsFluxer;

  static final Map<String, (DateTime, FluxerSaga?)> _cache = {};

  /// La saga de [item], o null si no es de ninguna (o no se ha podido leer).
  static Future<FluxerSaga?> load(AggregatedItem item, {bool fresh = false}) async {
    if (!appliesTo(item)) return null;
    final tmdbId = item.tmdbId!;
    final cached = _cache[tmdbId];
    if (!fresh && cached != null && DateTime.now().difference(cached.$1) < const Duration(minutes: 2)) {
      return cached.$2;
    }
    try {
      final data = await FluxerHubClient.instance.sagaForMovie(tmdbId).timeout(const Duration(seconds: 10));
      final raw = (data?['saga'] as Map?)?.cast<String, dynamic>();
      final saga = raw == null ? null : await _build(raw, (data?['requests_left_today'] as num?)?.toInt() ?? 0);
      _cache[tmdbId] = (DateTime.now(), saga);
      return saga;
    } catch (_) {
      return null;
    }
  }

  /// Olvida lo guardado (tras pedir una película).
  static void forget() => _cache.clear();

  static Future<FluxerSaga> _build(Map<String, dynamic> raw, int requestsLeft) async {
    final parts = <FluxerSagaPart>[];
    final wanted = <String, List<String>>{}; // dirección del servidor → ids
    for (final p in (raw['parts'] as List? ?? const []).whereType<Map>()) {
      final part = p.cast<String, dynamic>();
      final status = FluxerSagaStatus.values.firstWhere(
        (v) => v.name == part['status'],
        orElse: () => FluxerSagaStatus.unavailable,
      );
      parts.add(FluxerSagaPart(
        tmdbId: (part['tmdb_id'] as num).toInt(),
        title: part['title'] as String? ?? '',
        year: (part['year'] as num?)?.toInt(),
        overview: part['overview'] as String?,
        posterUrl: part['poster_url'] as String?,
        status: status,
        package: part['package'] as String?,
        current: part['current'] == true,
      ));
      for (final i in (part['items'] as List? ?? const []).whereType<Map>()) {
        final url = i['server_url'] as String?;
        final id = i['item_id'] as String?;
        if (url != null && id != null) (wanted[url] ??= []).add(id);
      }
    }

    // Cada película disponible, pedida a su servidor (en orden: el principal primero).
    final found = <String, (MediaServerClient, Map<String, dynamic>)>{};
    for (final entry in wanted.entries) {
      final client = clientFor(entry.key);
      if (client == null) continue;
      try {
        final response = await client.itemsApi
            .getItems(ids: entry.value, fields: _fields, enableTotalRecordCount: false)
            .timeout(const Duration(seconds: 10));
        for (final item in (response['Items'] as List? ?? const []).whereType<Map>()) {
          final map = item.cast<String, dynamic>();
          final id = map['Id']?.toString();
          if (id != null) found.putIfAbsent(id, () => (client, map));
        }
      } catch (_) {}
    }

    final factory = GetIt.instance<MediaServerClientFactory>();
    var i = 0;
    for (final p in (raw['parts'] as List? ?? const []).whereType<Map>()) {
      final part = parts[i++];
      if (part.status != FluxerSagaStatus.available) continue;
      for (final ref in (p['items'] as List? ?? const []).whereType<Map>()) {
        final hit = found[ref['item_id']];
        if (hit == null) continue;
        final (client, map) = hit;
        final item = AggregatedItem(id: map['Id'].toString(), serverId: factory.serverIdOf(client), rawData: map);
        part.item = item;
        part.imageUrl = item.primaryImageTag == null
            ? null
            : client.imageApi.getPrimaryImageUrl(item.id, maxHeight: 360, tag: item.primaryImageTag);
        break;
      }
      // El Hub la daba por buena pero su servidor no la devuelve: no se puede abrir.
      if (part.item == null) part.status = FluxerSagaStatus.unavailable;
    }

    return FluxerSaga(
      id: (raw['id'] as num).toInt(),
      name: raw['name'] as String? ?? '',
      overview: raw['overview'] as String?,
      position: (raw['position'] as num?)?.toInt(),
      total: (raw['total'] as num?)?.toInt() ?? parts.length,
      parts: parts,
      requestsLeft: requestsLeft,
    );
  }

  /// El cliente del servidor con esa dirección (el activo o un acompañante).
  static MediaServerClient? clientFor(String url) {
    final getIt = GetIt.instance;
    final want = normalizeServerBaseUrl(url);
    if (getIt.isRegistered<MediaServerClient>()) {
      final active = getIt<MediaServerClient>();
      if (normalizeServerBaseUrl(active.baseUrl) == want) return active;
    }
    return getIt<MediaServerClientFactory>().getClientIfExists(url);
  }
}

/// Ventana de una película de la saga que no se puede ver: qué le pasa y,
/// si falta, «Pedir película». Devuelve true si se ha pedido.
Future<bool> showFluxerSagaPartDialog(BuildContext context, FluxerSaga saga, FluxerSagaPart part) async {
  final asked = await showDialog<bool>(
    context: context,
    builder: (_) => _SagaPartDialog(saga: saga, part: part),
  );
  return asked == true;
}

class _SagaPartDialog extends StatefulWidget {
  const _SagaPartDialog({required this.saga, required this.part});

  final FluxerSaga saga;
  final FluxerSagaPart part;

  @override
  State<_SagaPartDialog> createState() => _SagaPartDialogState();
}

class _SagaPartDialogState extends State<_SagaPartDialog> {
  bool _sending = false;
  String? _error;

  Future<void> _request() async {
    final s = FluxerStrings.of(context);
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final left = await FluxerHubClient.instance.requestSagaPart(widget.part.tmdbId);
      widget.part.status = FluxerSagaStatus.requested;
      if (left != null) widget.saga.requestsLeft = left;
      FluxerSagas.forget();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.pop(context, true);
      messenger?.showSnackBar(SnackBar(
        content: Text([s.sagaRequestSent, if (left != null) s.sagaRequestsLeft(left)].join(' ')),
      ));
    } on FluxerHubMessage catch (e) {
      if (mounted) setState(() => _error = e.message ?? s.sagaRequestFailed);
    } catch (_) {
      if (mounted) setState(() => _error = s.sagaRequestFailed);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final part = widget.part;
    final theme = Theme.of(context);
    final canRequest = part.status == FluxerSagaStatus.missing && widget.saga.requestsLeft > 0;
    final message = switch (part.status) {
      FluxerSagaStatus.missing => widget.saga.requestsLeft > 0 ? s.sagaNotYet : s.sagaNoRequestsLeft,
      FluxerSagaStatus.requested => s.sagaAlreadyRequested,
      FluxerSagaStatus.upcoming => s.sagaComingSoon(part.year),
      FluxerSagaStatus.package => s.sagaInPackageLong(part.package ?? ''),
      _ => s.sagaHidden,
    };

    return AlertDialog(
      title: Text(part.year == null ? part.title : '${part.title} (${part.year})'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (part.poster != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  part.poster!,
                  width: 120,
                  height: 180,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox(width: 120, height: 180),
                ),
              ),
            if (part.poster != null) const SizedBox(width: 18),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.sagaTitle(widget.saga.name), style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Text(message, style: theme.textTheme.titleMedium),
                  if ((part.overview ?? '').isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(part.overview!, maxLines: 6, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          autofocus: !canRequest,
          onPressed: () => Navigator.pop(context, false),
          child: Text(s.back),
        ),
        if (canRequest)
          FilledButton(
            autofocus: true,
            onPressed: _sending ? null : _request,
            child: Text(s.sagaRequest),
          ),
      ],
    );
  }
}
