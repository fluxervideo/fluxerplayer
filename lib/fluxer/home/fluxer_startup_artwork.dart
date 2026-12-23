// FluxerPlayer: en la pantalla de carga, las imágenes que se ven nada más
// entrar en Inicio (las primeras tarjetas de las primeras filas, el fondo y
// el logo de los primeros destacados y las del tema puesto), bajadas y listas
// en memoria con el mismo tamaño que pinta Inicio, para que al abrirse no
// aparezcan de golpe.

import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';

import '../../data/models/aggregated_item.dart';
import '../../data/models/home_row.dart';
import '../../data/models/media_bar_state.dart';
import '../../data/services/connectivity_service.dart';
import '../../data/viewmodels/media_bar_view_model.dart';
import '../../preference/media_bar_style.dart';
import '../../preference/user_preferences.dart';
import '../../ui/screens/home/home_row_card_image.dart';
import '../../ui/screens/home/home_view_model.dart';
import '../../ui/widgets/image_source.dart';
import '../../ui/widgets/media_bar.dart';
import '../../ui/widgets/media_card.dart';
import '../../ui/widgets/mediabar/gallery_layout.dart';
import '../../ui/widgets/mediabar/media_bar_layout.dart';
import '../../util/artwork_request_size.dart';
import '../../util/device_performance.dart';
import '../../util/game_library.dart';
import '../theme/fluxer_decoration.dart';

typedef FluxerStartupImage = Future<void> Function(BuildContext context);

abstract final class FluxerStartupArtwork {
  /// Separación entre tarjetas, la misma que usa Inicio al precargar filas.
  static const _cardSpacing = 16.0;
  static const _maxPerRow = 10;
  static const _inFlight = 6;

  /// Lo que se va a precargar, sin bajar nada todavía.
  static List<FluxerStartupImage> plan(BuildContext context, HomeViewModel home, MediaBarViewModel bar) {
    final prefs = GetIt.instance<UserPreferences>();
    final connectivity = GetIt.instance.isRegistered<ConnectivityService>() ? GetIt.instance<ConnectivityService>() : null;
    // Con poca memoria o datos móviles, menos filas.
    final rowsWanted = prefs.resolveDevicePerformanceTier() == DevicePerformanceTier.reduced
        ? 1
        : (connectivity?.isCellularOnly ?? false)
            ? 2
            : 3;
    return [
      ..._theme(),
      ..._featured(context, bar, prefs),
      ..._cards(context, home, prefs, rowsWanted),
    ];
  }

  /// Baja [jobs] de pocos en pocos; [onProgress] con cada una que termina,
  /// haya ido bien o no.
  static Future<void> run(BuildContext context, List<FluxerStartupImage> jobs, void Function(int done) onProgress) async {
    var next = 0;
    var done = 0;
    Future<void> worker() async {
      while (next < jobs.length) {
        final job = jobs[next++];
        if (!context.mounted) return;
        try {
          await job(context);
        } catch (_) {}
        onProgress(++done);
      }
    }

    await Future.wait([for (var i = 0; i < math.min(_inFlight, jobs.length); i++) worker()]);
  }

  // Las imágenes del tema. Los iconos del menú y las piezas de las carátulas
  // se pintan a su tamaño, así que quedan listos en memoria; el resto (sus
  // tamaños dependen de dónde salgan) queda bajado al aparato.
  static List<FluxerStartupImage> _theme() {
    final decoration = FluxerDecoration.active;
    if (decoration == null) return const [];
    final whole = {?decoration.menuIcons, ?decoration.cards};
    return [
      for (final url in whole) (c) => precacheImage(offlineAwareImageProvider(url), c),
      if (!kIsWeb)
        for (final url in decoration.urls.where((u) => !whole.contains(u))) (_) => _toDisk(url),
    ];
  }

  static Future<void> _toDisk(String url) async {
    final manager = CachedNetworkImageProvider.defaultCacheManager;
    final key = CachedNetworkImageProvider.cacheKeyFor?.call(url) ?? url;
    if (await manager.getFileFromCache(key) != null) return;
    await manager.downloadFile(url, key: key);
  }

  // Los dos primeros destacados: el que se ve y el siguiente, que pasa solo.
  static List<FluxerStartupImage> _featured(BuildContext context, MediaBarViewModel bar, UserPreferences prefs) {
    if (bar.state is! MediaBarReady) return const [];
    final style = drawnMediaBarStyle(prefs);
    final image = mediaBarArtImage(prefs);
    final jobs = <FluxerStartupImage>[];
    for (final item in bar.items.take(2)) {
      if (style == MediaBarStyle.bookshelf) {
        // El de estantería pinta el póster; su tamaño depende de la barra, así
        // que aquí solo queda bajado.
        final poster = item.posterUrl;
        if (poster != null) jobs.add((c) => _download(c, poster));
        continue;
      }
      final art = item.artUrl(image: image);
      if (art != null) {
        jobs.add((c) => precacheImage(
              ArtworkDecode.provider(
                art,
                width: style == MediaBarStyle.gallery ? GalleryLayout.kBackdropDecodeWidth : MediaBar.backdropDecodeWidth(c),
              ),
              c,
            ));
      }
      final logo = item.logoUrl;
      if (logo != null) {
        jobs.add((c) => precacheImage(ArtworkDecode.provider(logo, width: MediaBar.logoDecodeWidth(c)), c));
      }
    }
    return jobs;
  }

  // Las tarjetas que caben a lo ancho en las primeras filas con imágenes.
  static List<FluxerStartupImage> _cards(BuildContext context, HomeViewModel home, UserPreferences prefs, int rowsWanted) {
    final posterSize = prefs.get(UserPreferences.posterSize);
    final useSeriesThumbs = prefs.get(UserPreferences.seriesThumbnailsEnabled);
    final requestScale = artworkDevicePixelRatio(MediaQuery.devicePixelRatioOf(context));
    final platformScale = homeRowPlatformScale(prefs.get(UserPreferences.desktopUiScale).scaleFactor);
    final viewportWidth = MediaQuery.sizeOf(context).width;

    HomeRowCardImage imageOf(HomeRow row, AggregatedItem item) => homeRowCardImage(
          row,
          item,
          prefs: prefs,
          posterSize: posterSize,
          useSeriesThumbs: useSeriesThumbs,
          requestScale: requestScale,
          platformScale: platformScale,
          imageApi: home.imageApiForServer(item.serverId),
        );

    final jobs = <FluxerStartupImage>[];
    final seen = <String>{};
    var rowsTaken = 0;
    for (final row in home.rows) {
      if (rowsTaken >= rowsWanted) break;
      if (!_hasArtwork(row)) continue;
      rowsTaken++;
      final first = imageOf(row, row.items.first);
      final pitch = first.width + _cardSpacing;
      final fits = pitch <= 0 ? 0 : (viewportWidth / pitch).ceil();
      for (final item in row.items.take(math.min(fits, _maxPerRow))) {
        final image = imageOf(row, item);
        final url = image.url;
        if (url == null || !seen.add(url)) continue;
        jobs.add((c) => ArtworkDecode.precache(
              c,
              url,
              layoutWidth: image.width,
              maxWidth: MediaCard.decodeMaxWidthFor(image.aspectRatio),
              priority: ImageFetchPriority.low,
            ));
      }
    }
    return jobs;
  }

  // Las mismas filas que precarga Inicio: con tarjetas de imagen.
  static bool _hasArtwork(HomeRow row) =>
      !row.isLoading &&
      row.items.isNotEmpty &&
      row.rowType != HomeRowType.liveTv &&
      row.rowType != HomeRowType.watchParties &&
      row.rowType != HomeRowType.libraryTilesSmall &&
      !isGameHomeRow(row);

  /// Solo al disco, sin descodificar, para lo que no se sabe a qué tamaño se pinta.
  static Future<void> _download(BuildContext context, String url) =>
      precacheImage(offlineAwareImageProvider(url), context);
}
