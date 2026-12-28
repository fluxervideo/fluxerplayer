// FluxerPlayer: Banda al pie del póster de las películas y las series con el
// tipo y la calidad, dentro del mismo redondeado que la imagen (como la banda
// de arriba de Cover Art).
//
// - Tipo: película, serie, episodio o programa de TV (lo de la carpeta `tv`,
//   también sus capítulos). Un episodio lleva la calidad de su archivo.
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
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:server_core/server_core.dart';

import '../../data/repositories/multi_server_repository.dart';
import '../../preference/user_preferences.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_companions.dart';
import '../hub/fluxer_servers.dart';
import 'fluxer_catalan_tag.dart';

enum FluxerPosterKind { movie, series, episode, tv, saga }

enum FluxerPosterQuality { uhd, hd, sd }

class FluxerPosterInfo {
  const FluxerPosterInfo(this.kind, this.quality, {this.catalan = false});

  final FluxerPosterKind kind;
  final FluxerPosterQuality? quality;

  /// Está en una biblioteca en catalán: lleva la etiqueta «CAT».
  final bool catalan;

  /// Ajustes → Pantalla de inicio: mostrar la banda (activada por defecto).
  static final showPreference = Preference(key: 'fluxer_poster_band', defaultValue: true);

  /// Solo con una cuenta de Fluxer y con la banda activada.
  static bool get enabled =>
      FluxerServers.activeIsFluxer &&
      (!GetIt.instance.isRegistered<UserPreferences>() || GetIt.instance<UserPreferences>().get(showPreference));

  /// Las sagas del inicio son la película por la que se entra: su banda dice
  /// «Saga», sin calidad.
  static const _sagaPrefix = 'saga:';

  /// El id que se pasa a la banda: marcado si el ítem es una saga.
  static String bandIdFor(String itemId, Map rawData) =>
      rawData['FluxerSaga'] == true ? '$_sagaPrefix$itemId' : itemId;

  static bool appliesToType(String? type) => type == 'Movie' || type == 'Series' || type == 'Episode';

  /// Si un ítem lleva la banda: película, serie o episodio de un servidor (no
  /// de Seerr), con la banda activada.
  static bool showsFor({required String id, String? serverId, String? type}) =>
      enabled && serverId != 'seerr' && !id.startsWith('tmdb:') && appliesToType(type);

  /// Clasifica un ítem de Emby/Jellyfin con Path, Width y Height.
  static FluxerPosterInfo? fromRaw(Map raw) {
    final type = raw['Type'] as String?;
    if (!appliesToType(type)) return null;
    final segments = (raw['Path'] as String? ?? '').toLowerCase().split(RegExp(r'[\\/]'));
    final catalan = FluxerCatalanTag.isCatalan(raw['Path']);
    final in4k = segments.contains('4k');
    if (type == 'Series') {
      return FluxerPosterInfo(
        segments.contains('tv') ? FluxerPosterKind.tv : FluxerPosterKind.series,
        in4k ? FluxerPosterQuality.uhd : null,
        catalan: catalan,
      );
    }
    final kind = type == 'Episode'
        ? (segments.contains('tv') ? FluxerPosterKind.tv : FluxerPosterKind.episode)
        : FluxerPosterKind.movie;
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
    return FluxerPosterInfo(kind, quality, catalan: catalan);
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

/// La banda: ocupa todo el ancho al pie del póster, con el color de la calidad
/// y el texto «Película HD», «Episodio 4K», «Programa TV»... No pinta nada hasta que llega
/// la información o si no aplica.
class FluxerPosterBand extends StatefulWidget {
  const FluxerPosterBand({super.key, required this.itemId, required this.itemType});

  final String itemId;
  final String? itemType;

  /// Alto de la banda para un póster de [width] de ancho.
  static double heightFor(double width) => (width * 0.13).clamp(16.0, 26.0);

  /// Alto de la banda bajo una imagen de [imageHeight] de alto: el de un
  /// póster vertical de ese alto, también si la tarjeta es apaisada (la que
  /// se agranda), para que no cambie al agrandarse.
  static double heightForImage(double imageHeight) => heightFor(imageHeight * 2 / 3);

  @override
  State<FluxerPosterBand> createState() => _FluxerPosterBandState();
}

class _FluxerPosterBandState extends State<FluxerPosterBand> {
  FluxerPosterInfo? _info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(FluxerPosterBand oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemId != widget.itemId) {
      _info = null;
      _load();
    }
  }

  void _load() {
    if (widget.itemId.startsWith(FluxerPosterInfo._sagaPrefix)) {
      _info = const FluxerPosterInfo(FluxerPosterKind.saga, null);
      return;
    }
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
    if (info == null) return const SizedBox.shrink();
    return FluxerPosterBandView(info: info);
  }
}

/// El dibujo de la banda, sin carga (también para las pruebas).
class FluxerPosterBandView extends StatelessWidget {
  const FluxerPosterBandView({super.key, required this.info});

  final FluxerPosterInfo info;

  Widget _withCatalan(double h, Widget text) => !info.catalan
      ? text
      : Row(
          mainAxisSize: MainAxisSize.min,
          spacing: h * 0.3,
          children: [text, FluxerCatalanTag(height: h * 0.72, outlined: info.quality == FluxerPosterQuality.uhd)],
        );

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final kind = switch (info.kind) {
      FluxerPosterKind.movie => s.posterMovie,
      FluxerPosterKind.series => s.posterSeries,
      FluxerPosterKind.episode => s.posterEpisode,
      FluxerPosterKind.tv => s.posterTv,
      FluxerPosterKind.saga => s.posterSaga,
    };
    final (quality, bg, fg) = switch (info.quality) {
      FluxerPosterQuality.uhd => ('4K', const Color(0xFFF5B800), Colors.black),
      FluxerPosterQuality.hd => ('HD', const Color(0xFF1E6FD9), Colors.white),
      FluxerPosterQuality.sd => ('SD', const Color(0xFF5B6270), Colors.white),
      null => (null, const Color(0xFF262B36), Colors.white),
    };
    return LayoutBuilder(
      builder: (context, c) {
        final h = c.hasBoundedHeight ? c.maxHeight : FluxerPosterBand.heightFor(c.maxWidth);
        return Container(
          height: h,
          width: double.infinity,
          color: bg,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: _withCatalan(
              h,
              Text.rich(
              TextSpan(children: [
                TextSpan(text: kind, style: const TextStyle(fontWeight: FontWeight.w600)),
                if (quality != null) ...[
                  const TextSpan(text: '  '),
                  TextSpan(text: quality, style: const TextStyle(fontWeight: FontWeight.w900)),
                ],
              ]),
              maxLines: 1,
              textScaler: TextScaler.noScaling,
              style: TextStyle(color: fg, fontSize: h * 0.68, height: 1.0, letterSpacing: 0.2),
            )),
          ),
        );
      },
    );
  }
}
