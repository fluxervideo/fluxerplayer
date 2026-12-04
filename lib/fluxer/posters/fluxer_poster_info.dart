// FluxerPlayer: Tira bajo el póster de las películas y las series con la
// calidad y el tipo (sustituye a lo que pone Cover Art en Emby, que en
// Jellyfin no existe y apenas se ve).
//
// - Tipo: película, serie o TV (una serie de la carpeta `tv`).
// - Calidad: 4K si está en una carpeta `4k`. En las películas, además, por el
//   tamaño del archivo con los mismos cortes que el catálogo del Hub
//   (VideoResolution): 4K = 3200 de ancho o 1800 de alto; HD = 720p o más
//   (1100 / 650); SD = menos. Una serie no lleva calidad (sus capítulos
//   mezclan), solo «4K» si está en la carpeta 4k.
//
// La ruta y el tamaño se piden al servidor en lotes (las filas no los traen),
// primero al activo y lo que no esté, a los acompañantes. Se guardan para
// toda la sesión.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:server_core/server_core.dart';

import '../../data/repositories/multi_server_repository.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_companions.dart';
import '../hub/fluxer_servers.dart';

enum FluxerPosterKind { movie, series, tv }

enum FluxerPosterQuality { uhd, hd, sd }

class FluxerPosterInfo {
  const FluxerPosterInfo(this.kind, this.quality);

  final FluxerPosterKind kind;
  final FluxerPosterQuality? quality;

  /// Alto que ocupa la tira bajo el póster (con su separación).
  static const double extent = 28;
  static const double _gap = 4;

  /// Solo con una cuenta de Fluxer.
  static bool get enabled => FluxerServers.activeIsFluxer;

  static bool appliesToType(String? type) => type == 'Movie' || type == 'Series';

  /// Clasifica un ítem de Emby/Jellyfin con Path, Width y Height.
  static FluxerPosterInfo? fromRaw(Map raw) {
    final type = raw['Type'] as String?;
    if (!appliesToType(type)) return null;
    final segments = (raw['Path'] as String? ?? '').toLowerCase().split(RegExp(r'[\\/]'));
    final in4k = segments.contains('4k');
    if (type == 'Series') {
      return FluxerPosterInfo(
        segments.contains('tv') ? FluxerPosterKind.tv : FluxerPosterKind.series,
        in4k ? FluxerPosterQuality.uhd : null,
      );
    }
    final w = (raw['Width'] as num?)?.toInt() ?? 0;
    final h = (raw['Height'] as num?)?.toInt() ?? 0;
    final FluxerPosterQuality? quality;
    if (in4k || w >= 3200 || h >= 1800) {
      quality = FluxerPosterQuality.uhd;
    } else if (w >= 1100 || h >= 650) {
      quality = FluxerPosterQuality.hd;
    } else if (w > 0 || h > 0) {
      quality = FluxerPosterQuality.sd;
    } else {
      quality = null;
    }
    return FluxerPosterInfo(FluxerPosterKind.movie, quality);
  }
}

/// Lee la ruta y el tamaño de los ítems en lotes y los guarda.
class FluxerPosterInfoRepository {
  FluxerPosterInfoRepository._();

  static final instance = FluxerPosterInfoRepository._();

  final Map<String, FluxerPosterInfo?> _done = {};
  final Map<String, Completer<FluxerPosterInfo?>> _waiting = {};
  final Set<String> _queue = {};
  Timer? _timer;

  FluxerPosterInfo? cached(String id) => _done[id];
  bool isDone(String id) => _done.containsKey(id);

  Future<FluxerPosterInfo?> get(String id) {
    if (_done.containsKey(id)) return Future.value(_done[id]);
    final pending = _waiting[id];
    if (pending != null) return pending.future;
    final completer = _waiting[id] = Completer<FluxerPosterInfo?>();
    _queue.add(id);
    _timer ??= Timer(const Duration(milliseconds: 60), _flush);
    return completer.future;
  }

  Future<void> _flush() async {
    _timer = null;
    final ids = _queue.toList();
    _queue.clear();
    final found = <String, FluxerPosterInfo?>{};
    try {
      final clients = await _clients();
      var missing = ids;
      for (final client in clients) {
        if (missing.isEmpty) break;
        for (var i = 0; i < missing.length; i += 100) {
          final chunk = missing.sublist(i, (i + 100).clamp(0, missing.length));
          try {
            final res = await client.itemsApi
                .getItems(ids: chunk, fields: 'Path,Width,Height', enableTotalRecordCount: false)
                .timeout(const Duration(seconds: 15));
            for (final it in ((res['Items'] as List?) ?? const []).whereType<Map>()) {
              final id = it['Id']?.toString();
              if (id != null) found[id] = FluxerPosterInfo.fromRaw(it);
            }
          } catch (_) {}
        }
        missing = missing.where((id) => !found.containsKey(id)).toList();
      }
    } catch (_) {}
    for (final id in ids) {
      final info = found[id];
      // Lo que no ha venido (servidor caído) se volverá a pedir la próxima vez.
      if (found.containsKey(id)) _done[id] = info;
      _waiting.remove(id)?.complete(info);
    }
  }

  static Future<List<MediaServerClient>> _clients() async {
    final getIt = GetIt.instance;
    final result = <MediaServerClient>[];
    if (getIt.isRegistered<MediaServerClient>()) result.add(getIt<MediaServerClient>());
    if (getIt.isRegistered<MultiServerRepository>()) {
      for (final s in await getIt<MultiServerRepository>().getLoggedInServers()) {
        if (FluxerCompanions.isCompanionServer(s.server.id) && !result.contains(s.client)) result.add(s.client);
      }
    }
    return result;
  }
}

/// La tira: calidad a la izquierda y tipo a la derecha. Ocupa siempre
/// [FluxerPosterInfo.extent] de alto (vacía hasta que llega o si no aplica).
class FluxerPosterInfoStrip extends StatefulWidget {
  const FluxerPosterInfoStrip({super.key, required this.itemId, required this.itemType});

  final String itemId;
  final String? itemType;

  @override
  State<FluxerPosterInfoStrip> createState() => _FluxerPosterInfoStripState();
}

class _FluxerPosterInfoStripState extends State<FluxerPosterInfoStrip> {
  FluxerPosterInfo? _info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(FluxerPosterInfoStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemId != widget.itemId) {
      _info = null;
      _load();
    }
  }

  void _load() {
    if (!FluxerPosterInfo.appliesToType(widget.itemType) || widget.itemId.isEmpty) return;
    final repo = FluxerPosterInfoRepository.instance;
    if (repo.isDone(widget.itemId)) {
      _info = repo.cached(widget.itemId);
      return;
    }
    final id = widget.itemId;
    repo.get(id).then((info) {
      if (mounted && widget.itemId == id) setState(() => _info = info);
    });
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    if (info == null) return const SizedBox(height: FluxerPosterInfo.extent);
    final s = FluxerStrings.of(context);
    final kind = switch (info.kind) {
      FluxerPosterKind.movie => s.posterMovie,
      FluxerPosterKind.series => s.posterSeries,
      FluxerPosterKind.tv => s.posterTv,
    };
    final (label, bg, fg) = switch (info.quality) {
      FluxerPosterQuality.uhd => ('4K', const Color(0xFFF5B800), Colors.black),
      FluxerPosterQuality.hd => ('HD', const Color(0xFF1E6FD9), Colors.white),
      FluxerPosterQuality.sd => ('SD', const Color(0xFF6B7280), Colors.white),
      null => (null, Colors.transparent, Colors.white),
    };
    return Padding(
      padding: const EdgeInsets.only(top: FluxerPosterInfo._gap),
      child: Container(
        height: FluxerPosterInfo.extent - FluxerPosterInfo._gap,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            if (label != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(5)),
                child: Text(label, style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w800, height: 1.2)),
              ),
            Expanded(
              child: Text(
                kind,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
