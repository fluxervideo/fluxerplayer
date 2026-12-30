// FluxerPlayer: Pantalla «Sagas» («Ver todo» de la fila del inicio): todas
// las sagas de las que ve 2 películas o más, cada una con la película por la
// que se entra (al abrirla, su pestaña «Saga»).

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../posters/fluxer_poster_info.dart';
import '../../data/models/aggregated_item.dart';
import '../../data/services/media_server_client_factory.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/focus/focusable_toolbar_button.dart';
import '../../ui/widgets/focus/request_initial_focus.dart';
import '../../ui/widgets/media_card.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../ui/widgets/poster_size_settings_dialog.dart';
import '../../ui/widgets/skeleton/skeleton_library_grid.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../home/fluxer_home_layout.dart';
import '../widgets/fluxer_reveal_cell.dart';
import '../widgets/fluxer_browser_menu_off.dart';
import '../widgets/fluxer_first_screen.dart';
import 'fluxer_saga_list.dart';
import 'fluxer_saga_progress.dart';
import 'fluxer_saga_watched.dart';
import 'fluxer_sagas.dart';

class FluxerSagasScreen extends StatefulWidget {
  const FluxerSagasScreen({super.key});

  static const route = FluxerHomeLayout.sagasRoute;

  /// Tamaño de los carteles (rueda de ajustes de la pantalla).
  static const posterSize = EnumPreference(
    key: 'fluxer_sagas_poster_size',
    defaultValue: PosterSize.large,
    values: PosterSize.gridValues,
  );

  /// Adónde se va al abrir una saga de [FluxerHomeLayout.allSagas].
  static String routeOf(MediaServerClient client, Map<String, dynamic> item) {
    final serverId = GetIt.instance<MediaServerClientFactory>().serverIdOf(client);
    final saga = AggregatedItem(id: item['Id'] as String, serverId: serverId, rawData: item);
    final page = FluxerSagaList.locationOf(saga);
    // Sin SagaList, la ficha de su película se abre enseñando esta saga.
    if (page == null) FluxerSagas.noteOpening(saga);
    return page ?? Destinations.item(saga.id, serverId: serverId);
  }

  @override
  State<FluxerSagasScreen> createState() => _FluxerSagasScreenState();
}

class _FluxerSagasScreenState extends State<FluxerSagasScreen> {
  final _prefs = GetIt.instance<UserPreferences>();

  bool _loading = true;
  List<(MediaServerClient, Map<String, dynamic>)> _items = const [];
  FluxerSagaProgress _progress = FluxerSagaProgress.none;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _items = await FluxerHomeLayout.allSagas();
    } catch (_) {
      // Sin conexión: sale el aviso de que no hay sagas.
    }
    if (!mounted) return;
    setState(() => _loading = false);
    await _loadProgress();
  }

  /// Al entrar, y al volver de una saga o marcarla.
  Future<void> _loadProgress() async {
    final getIt = GetIt.instance;
    final progress = await FluxerSagaProgress.load([
      if (getIt.isRegistered<MediaServerClient>()) getIt<MediaServerClient>(),
      for (final (client, _) in _items) client,
    ]);
    if (mounted && progress != null) setState(() => _progress = progress);
  }

  bool get _compact =>
      !PlatformDetection.isTV &&
      (PlatformDetection.useMobileUi || MediaQuery.sizeOf(context).width < 600);

  double get _scale => _prefs.get(UserPreferences.desktopUiScale).scaleFactor;

  PosterSize get _posterSize => _prefs.resolveScreenPosterSize(FluxerSagasScreen.posterSize);

  static const double _aspectRatio = 2 / 3;

  double get _targetWidth => _scale * _posterSize.portraitHeight * _aspectRatio;

  String? _image(MediaServerClient client, Map<String, dynamic> item, int maxWidth) {
    if (item['FluxerSagaPoster'] case final String poster) return poster;
    final tags = (item['ImageTags'] as Map?) ?? const {};
    final primary = tags['Primary'] as String?;
    if (primary == null) return null;
    return client.imageApi.getPrimaryImageUrl(item['Id'] as String, maxWidth: maxWidth, tag: primary);
  }

  Future<void> _open(MediaServerClient client, Map<String, dynamic> item) async {
    await context.push(FluxerSagasScreen.routeOf(client, item));
    if (mounted) await _loadProgress();
  }

  Future<void> _menu(MediaServerClient client, Map<String, dynamic> item) async {
    if (await showFluxerSagaItemMenu(context, item, onOpen: () => _open(client, item)) && mounted) await _loadProgress();
  }

  Future<void> _showSettings() async {
    await showFocusRestoringDialog(
      context: context,
      builder: (_) => PosterSizeSettingsDialog(
        prefs: _prefs,
        posterSizePreference: FluxerSagasScreen.posterSize,
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final strings = FluxerStrings.of(context);
    final compact = _compact;
    final hPad = compact ? 16.0 : 60.0 * _scale;
    return RequestInitialFocus(
      child: Scaffold(
        backgroundColor: AppColorScheme.background,
        body: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                hPad,
                compact ? MediaQuery.paddingOf(context).top + 8 : 20.0,
                hPad,
                8,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FocusableToolbarButton(
                    icon: fluxerBackIcon(context),
                    size: 42 * _scale,
                    iconSize: 24 * _scale,
                    tooltip: fluxerFirstScreen(context)
                        ? AppLocalizations.of(context).home
                        : MaterialLocalizations.of(context).backButtonTooltip,
                    onTap: () => context.canPop() ? context.pop() : context.go(Destinations.home),
                  ),
                  SizedBox(width: 4 * _scale),
                  FocusableToolbarButton(
                    icon: Icons.settings,
                    size: 42 * _scale,
                    iconSize: 24 * _scale,
                    tooltip: AppLocalizations.of(context).displaySettings,
                    onTap: _showSettings,
                  ),
                  SizedBox(width: 12 * _scale),
                  Flexible(
                    child: Text(
                      strings.sagasRow,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 26 * _scale,
                        fontWeight: FontWeight.w300,
                        color: AppColorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: FluxerBrowserMenuOff(child: _body(strings, compact, hPad))),
          ],
        ),
      ),
    );
  }

  Widget _body(FluxerStrings strings, bool compact, double hPad) {
    if (_loading) return SkeletonLibraryGrid(aspectRatio: _aspectRatio);
    if (_items.isEmpty) {
      return Center(
        child: Text(
          strings.noSagas,
          style: TextStyle(color: AppColorScheme.onSurface.withValues(alpha: 0.7)),
        ),
      );
    }
    final expansion = _prefs.get(UserPreferences.cardFocusExpansion);
    return LayoutBuilder(
      builder: (context, constraints) {
        final targetWidth = _targetWidth;
        final aspect = _aspectRatio;
        final spacing = MediaCard.focusGap(targetWidth, minimum: compact ? 12 : 20 * _scale);
        final columns = ((constraints.maxWidth - hPad * 2 + spacing) / (targetWidth + spacing))
            .floor()
            .clamp(compact ? 1 : 2, 1000);
        final cardWidth = (constraints.maxWidth - hPad * 2 - spacing * (columns - 1)) / columns;
        // FLUXER: más la banda «Saga» bajo el póster, como en el inicio.
        final band = FluxerPosterInfo.enabled;
        final cardHeight = MediaCard.layoutHeight(context, width: cardWidth, aspectRatio: aspect, hasSubtitle: true) +
            (band ? FluxerPosterBand.heightForImage(cardWidth / aspect) : 0.0);
        final headroom = MediaCard.focusHeadroom(cardWidth / aspect, expansion: expansion) + MediaCard.focusRingOutset;
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final imageWidth = (cardWidth * dpr).round().clamp(200, 1400);
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(hPad, 16 + headroom, hPad, 40),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing + headroom,
            childAspectRatio: cardWidth / cardHeight,
          ),
          itemCount: _items.length,
          itemBuilder: (context, index) {
            final (client, item) = _items[index];
            final available = (item['FluxerSagaAvailable'] as num?)?.toInt();
            final total = (item['FluxerSagaTotal'] as num?)?.toInt();
            final percent = _progress.percentOf(item);
            return FluxerRevealCell(
              growth: headroom,
              child: MediaCard(
              fluxerInfoItemId: band ? FluxerPosterInfo.bandIdFor(item['Id'] as String, const {'FluxerSaga': true}) : null,
              title: item['Name'] as String? ?? '',
              subtitle: available != null && total != null ? strings.sagaMoviesCount(available, total) : null,
              imageUrl: _image(client, item, imageWidth),
              width: double.infinity,
              aspectRatio: aspect,
              itemType: 'Movie',
              playedPercentage: percent,
              isPlayed: percent == 100,
              watchedBehavior: _prefs.get(UserPreferences.watchedIndicatorBehavior),
              cardFocusExpansion: expansion,
              autofocus: index == 0,
              onTap: () => _open(client, item),
              onLongPress: () => _menu(client, item),
            ),
            );
          },
        );
      },
    );
  }
}
