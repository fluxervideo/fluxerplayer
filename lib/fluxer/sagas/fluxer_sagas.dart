// FluxerPlayer: Sagas (de Wikidata o hechas a mano), desde FluxerHub. Llevan
// películas y, añadidas a mano, series.
//
// El Hub dice de qué sagas es una película (puede ser de varias: la más
// pequeña primero) y, para este cliente, el estado de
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
import '../sound/fluxer_sounds.dart';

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
    this.isSeries = false,
    this.seasons,
    this.item,
    this.imageUrl,
    this.backdropUrl,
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

  /// Es una serie: cuenta como vista con todos sus episodios vistos.
  final bool isSeries;
  final int? seasons;

  /// La película en su servidor (solo las disponibles).
  AggregatedItem? item;

  /// Póster de su servidor (solo las disponibles).
  String? imageUrl;

  /// Fondo de su servidor (solo las disponibles).
  String? backdropUrl;

  bool get watched => available && item!.isPlayed;

  /// Cuánto lleva vista (0 a 1), si la tiene a medias.
  double get progress {
    if (!available || item!.isPlayed) return 0;
    if (isSeries) {
      final episodes = (item!.rawData['RecursiveItemCount'] as num?)?.toInt() ?? 0;
      final left = item!.unplayedItemCount;
      return episodes <= 0 || left == null ? 0 : ((episodes - left) / episodes).clamp(0.0, 1.0);
    }
    final percent = item!.playedPercentage ?? 0;
    if (percent > 0) return (percent / 100).clamp(0.0, 1.0);
    final total = item!.runTimeTicks ?? 0;
    return total <= 0 ? 0 : ((item!.playbackPositionTicks ?? 0) / total).clamp(0.0, 1.0);
  }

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
    this.music,
    required FluxerSagaRequests requests,
  }) : _requests = requests;

  final int id;
  final String name;
  final String? overview;
  final int? position;
  final int total;
  final List<FluxerSagaPart> parts;

  /// Lo que suena al entrar.
  final String? music;

  /// Peticiones que le quedan hoy: las mismas en todas las sagas de la película.
  final FluxerSagaRequests _requests;
  int get requestsLeft => _requests.left;
  set requestsLeft(int value) => _requests.left = value;

  /// La portada elegida en el Hub, si tiene.
  String? posterUrl;

  int get movies => parts.where((p) => !p.isSeries).length;
  int get series => parts.length - movies;

  /// Las demás sagas de la película (de la más pequeña a la más grande).
  List<FluxerSaga> others = const [];

  /// El título de la película de la ficha («Sagas de …»).
  String? get movieTitle => parts.where((p) => p.current).firstOrNull?.title;
}

class FluxerSagaRequests {
  FluxerSagaRequests(this.left);

  int left;
}

class FluxerSagas {
  FluxerSagas._();

  static const _fields = 'PrimaryImageAspectRatio,ProviderIds,PremiereDate,ProductionYear,BasicSyncInfo,Overview,CommunityRating,UserData,RecursiveItemCount';

  /// Solo películas de una cuenta de Fluxer con id de TMDb.
  static bool appliesTo(AggregatedItem? item) =>
      item != null && item.type == 'Movie' && (item.tmdbId ?? '').isNotEmpty && FluxerServers.activeIsFluxer;

  static final Map<String, (DateTime, FluxerSaga?)> _cache = {};

  /// La saga más pequeña de [item], con las demás en [FluxerSaga.others], o
  /// null si no es de ninguna (o no se ha podido leer).
  static Future<FluxerSaga?> load(AggregatedItem item, {bool fresh = false}) async {
    if (!appliesTo(item)) return null;
    return loadByTmdb(item.tmdbId!, fresh: fresh);
  }

  /// Lo mismo, por el id de TMDb de la película.
  static Future<FluxerSaga?> loadByTmdb(String tmdbId, {bool fresh = false}) async {
    final cached = _cache[tmdbId];
    if (!fresh && cached != null && DateTime.now().difference(cached.$1) < const Duration(minutes: 2)) {
      return cached.$2;
    }
    try {
      final data = await FluxerHubClient.instance.sagaForMovie(tmdbId).timeout(const Duration(seconds: 10));
      final list = data?['sagas'] is List
          ? (data!['sagas'] as List).whereType<Map>().map((m) => m.cast<String, dynamic>()).toList()
          : [if (data?['saga'] is Map) (data!['saga'] as Map).cast<String, dynamic>()];
      final sagas = list.isEmpty ? const <FluxerSaga>[] : await _build(list, (data?['requests_left_today'] as num?)?.toInt() ?? 0);
      final saga = sagas.isEmpty ? null : (sagas.first..others = sagas.sublist(1));
      _cache[tmdbId] = (DateTime.now(), saga);
      return saga;
    } catch (_) {
      return null;
    }
  }

  /// Una saga por su id, la entre donde la entre (dentro de un universo). Null
  /// si no se ha podido leer.
  static Future<FluxerSaga?> loadById(int id) async {
    try {
      final data = await FluxerHubClient.instance.saga(id).timeout(const Duration(seconds: 10));
      final raw = data?['saga'];
      if (raw is! Map) return null;
      final sagas = await _build([raw.cast<String, dynamic>()], (data!['requests_left_today'] as num?)?.toInt() ?? 0);
      final poster = raw['poster_url'];
      return sagas.first..posterUrl = poster is String && poster.isNotEmpty ? poster : null;
    } catch (_) {
      return null;
    }
  }

  /// Olvida lo guardado (tras pedir una película).
  static void forget() => _cache.clear();

  /// La saga pulsada en el inicio o en «Ver todo», por el id de TMDb de su
  /// película de entrada: su ficha se abre enseñando esa saga.
  static ({String tmdbId, int sagaId})? _opening;

  /// Antes de abrir un ítem: si es una saga, apunta cuál.
  static void noteOpening(AggregatedItem item) {
    final sagaId = item.rawData['FluxerSagaId'];
    final tmdbId = item.tmdbId;
    _opening = item.rawData['FluxerSaga'] == true && sagaId is num && (tmdbId ?? '').isNotEmpty
        ? (tmdbId: tmdbId!, sagaId: sagaId.toInt())
        : null;
  }

  /// La saga pulsada para abrir [item] (una vez), o null.
  static int? takeOpening(AggregatedItem item) {
    final opening = _opening;
    if (opening == null || opening.tmdbId != item.tmdbId) return null;
    _opening = null;
    return opening.sagaId;
  }

  /// [saga] con la de [sagaId] como principal y las demás debajo.
  static FluxerSaga focus(FluxerSaga saga, int sagaId) {
    if (saga.id == sagaId) return saga;
    final all = [saga, ...saga.others];
    final target = all.where((s) => s.id == sagaId).firstOrNull;
    if (target == null) return saga;
    target.others = [for (final s in all) if (!identical(s, target)) s];
    return target;
  }

  /// Las sagas del Hub, con cada película disponible pedida a su servidor
  /// (una tanda por servidor para todas). Una película que está en varias
  /// sagas es el mismo [FluxerSagaPart] en todas.
  static Future<List<FluxerSaga>> _build(List<Map<String, dynamic>> raws, int requestsLeft) async {
    // Por tipo e id: el de una serie puede ser también el de una película.
    final byTmdb = <(bool, int), FluxerSagaPart>{};
    final refs = <(bool, int), List<Map>>{}; // título → dónde abrirla (el servidor de la app primero)
    final wanted = <String, Set<String>>{}; // dirección del servidor → ids
    final sagas = <FluxerSaga>[];
    final requests = FluxerSagaRequests(requestsLeft);
    for (final raw in raws) {
      final parts = <FluxerSagaPart>[];
      for (final p in (raw['parts'] as List? ?? const []).whereType<Map>()) {
        final part = p.cast<String, dynamic>();
        final tmdbId = (part['tmdb_id'] as num).toInt();
        final isSeries = part['media_type'] == 'series';
        final key = (isSeries, tmdbId);
        parts.add(byTmdb.putIfAbsent(key, () {
          final status = FluxerSagaStatus.values.firstWhere(
            (v) => v.name == part['status'],
            orElse: () => FluxerSagaStatus.unavailable,
          );
          final items = (part['items'] as List? ?? const []).whereType<Map>().toList();
          refs[key] = items;
          for (final i in items) {
            final url = i['server_url'] as String?;
            final id = i['item_id'] as String?;
            if (url != null && id != null) (wanted[url] ??= {}).add(id);
          }
          return FluxerSagaPart(
            tmdbId: tmdbId,
            title: part['title'] as String? ?? '',
            year: (part['year'] as num?)?.toInt(),
            overview: part['overview'] as String?,
            posterUrl: part['poster_url'] as String?,
            status: status,
            package: part['package'] as String?,
            current: part['current'] == true,
            isSeries: isSeries,
            seasons: (part['seasons'] as num?)?.toInt(),
          );
        }));
      }
      sagas.add(FluxerSaga(
        id: (raw['id'] as num).toInt(),
        name: raw['name'] as String? ?? '',
        overview: raw['overview'] as String?,
        position: (raw['position'] as num?)?.toInt(),
        total: (raw['total'] as num?)?.toInt() ?? parts.length,
        parts: parts,
        music: raw['music_url'] as String?,
        requests: requests,
      ));
    }

    // Cada película disponible, pedida a su servidor.
    final found = <String, (MediaServerClient, Map<String, dynamic>)>{};
    for (final entry in wanted.entries) {
      final client = clientFor(entry.key);
      if (client == null) continue;
      try {
        final response = await client.itemsApi
            .getItems(ids: entry.value.toList(), fields: _fields, enableTotalRecordCount: false)
            .timeout(const Duration(seconds: 10));
        for (final item in (response['Items'] as List? ?? const []).whereType<Map>()) {
          final map = item.cast<String, dynamic>();
          final id = map['Id']?.toString();
          if (id != null) found.putIfAbsent(id, () => (client, map));
        }
      } catch (_) {}
    }

    final factory = GetIt.instance<MediaServerClientFactory>();
    for (final MapEntry(:key, value: part) in byTmdb.entries) {
      if (part.status != FluxerSagaStatus.available) continue;
      for (final ref in refs[key] ?? const <Map>[]) {
        final hit = found[ref['item_id']];
        if (hit == null) continue;
        final (client, map) = hit;
        final item = AggregatedItem(id: map['Id'].toString(), serverId: factory.serverIdOf(client), rawData: map);
        part.item = item;
        part.imageUrl = item.primaryImageTag == null
            ? null
            : client.imageApi.getPrimaryImageUrl(item.id, maxHeight: 360, tag: item.primaryImageTag);
        part.backdropUrl = item.backdropImageTags.isEmpty
            ? null
            : client.imageApi.getBackdropImageUrl(item.id, maxWidth: 1280, tag: item.backdropImageTags.first);
        break;
      }
      // El Hub la daba por buena pero su servidor no la devuelve: no se puede abrir.
      if (part.item == null) part.status = FluxerSagaStatus.unavailable;
    }

    return sagas;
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
      final left = await FluxerHubClient.instance.requestSagaPart(widget.part.tmdbId, series: widget.part.isSeries);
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
      FluxerSounds.play(FluxerSound.error);
      if (mounted) setState(() => _error = e.message ?? s.sagaRequestFailed);
    } catch (_) {
      FluxerSounds.play(FluxerSound.error);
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
            child: Text(part.isSeries ? s.sagaRequestSeries : s.sagaRequest),
          ),
      ],
    );
  }
}
