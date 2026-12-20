// FluxerPlayer: «Ver todas las bibliotecas» del submenú Bibliotecas: las
// mismas que el menú, en tarjetas grandes con su imagen.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart';

import '../../data/models/aggregated_item.dart';
import '../../data/models/aggregated_library.dart';
import '../../data/repositories/multi_server_repository.dart';
import '../../data/repositories/user_views_repository.dart';
import '../../data/services/library_scope_service.dart';
import '../../data/services/media_server_client_factory.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/screens/home/home_row_card_image.dart';
import '../../ui/widgets/focus/focusable_toolbar_button.dart';
import '../../ui/widgets/focus/request_initial_focus.dart';
import '../../ui/widgets/library_card_art.dart';
import '../../ui/widgets/media_card.dart';
import '../../ui/widgets/skeleton/skeleton_library_grid.dart';
import '../../util/game_library.dart';
import '../../util/live_tv_library.dart';
import '../../util/platform_detection.dart';
import '../widgets/fluxer_reveal_cell.dart';
import '../widgets/fluxer_first_screen.dart';

class FluxerLibrariesScreen extends StatefulWidget {
  const FluxerLibrariesScreen({super.key});

  static const route = '/fluxer/libraries';

  @override
  State<FluxerLibrariesScreen> createState() => _FluxerLibrariesScreenState();
}

class _FluxerLibrariesScreenState extends State<FluxerLibrariesScreen> {
  final _prefs = GetIt.instance<UserPreferences>();

  bool _loading = true;
  List<AggregatedLibrary> _libraries = const [];

  static const double _aspectRatio = 16 / 9;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Como la barra lateral: con varios servidores, las juntas y sin las ocultas.
  Future<void> _load() async {
    try {
      final multi = _prefs.get(UserPreferences.enableMultiServerLibraries);
      final libs = multi
          ? await GetIt.instance<MultiServerRepository>().getAggregatedLibraries()
          : await GetIt.instance<UserViewsRepository>().getUserViews();
      final visible = multi ? await GetIt.instance<LibraryScopeService>().withoutHiddenLibraries(libs) : libs;
      final kids = _prefs.get(UserPreferences.kidsModeEnabled);
      final liveTvButton = !kids && _prefs.get(UserPreferences.showLiveTvButton) && visible.any(isLiveTvLibrary);
      _libraries = librariesForNav(visible, liveTvButton, hideLiveTv: kids);
    } catch (_) {
      // Sin conexión: sale el aviso de que no hay bibliotecas.
    }
    if (mounted) setState(() => _loading = false);
  }

  bool get _compact =>
      !PlatformDetection.isTV && (PlatformDetection.useMobileUi || MediaQuery.sizeOf(context).width < 600);

  double get _scale => _prefs.get(UserPreferences.desktopUiScale).scaleFactor;

  /// Para la imagen: una biblioteca junta usa la de [AggregatedLibrary.imageItemId].
  AggregatedItem _item(AggregatedLibrary lib) => AggregatedItem(
        id: lib.imageItemId ?? lib.id,
        serverId: lib.serverId,
        rawData: {
          'Name': lib.name,
          'Type': 'CollectionFolder',
          'CollectionType': lib.collectionType,
          if (lib.imageTags != null) 'ImageTags': lib.imageTags,
          if (lib.backdropImageTags != null) 'BackdropImageTags': lib.backdropImageTags,
        },
      );

  /// La miniatura apaisada si la tiene, que es la que encaja en la tarjeta;
  /// si no, la principal.
  String? _imageUrl(AggregatedLibrary lib, AggregatedItem item, ImageApi imageApi, int width) {
    final thumb = lib.imageTags?['Thumb'];
    if (thumb is String) return imageApi.getThumbImageUrl(item.id, maxWidth: width, tag: thumb);
    return resolvePrimaryImageUrl(item, imageApi, maxWidth: width);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final compact = _compact;
    final hPad = compact ? 16.0 : 60.0 * _scale;
    return RequestInitialFocus(
      child: Scaffold(
        backgroundColor: AppColorScheme.background,
        body: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, compact ? MediaQuery.paddingOf(context).top + 8 : 20.0, hPad, 8),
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
                  SizedBox(width: 12 * _scale),
                  Flexible(
                    child: Text(
                      l10n.libraries,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 26 * _scale, fontWeight: FontWeight.w300, color: AppColorScheme.onSurface),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _body(compact, hPad)),
          ],
        ),
      ),
    );
  }

  Widget _body(bool compact, double hPad) {
    if (_loading) return const SkeletonLibraryGrid(aspectRatio: _aspectRatio);
    if (_libraries.isEmpty) {
      return Center(
        child: Text(
          AppLocalizations.of(context).noLibrariesFound,
          style: TextStyle(color: AppColorScheme.onSurface.withValues(alpha: 0.7)),
        ),
      );
    }
    final expansion = _prefs.get(UserPreferences.cardFocusExpansion);
    final factory = GetIt.instance<MediaServerClientFactory>();
    return LayoutBuilder(
      builder: (context, constraints) {
        final targetWidth = 320 * _scale;
        final spacing = MediaCard.focusGap(targetWidth, minimum: compact ? 12 : 20 * _scale);
        final columns =
            ((constraints.maxWidth - hPad * 2 + spacing) / (targetWidth + spacing)).floor().clamp(1, 1000);
        final cardWidth = (constraints.maxWidth - hPad * 2 - spacing * (columns - 1)) / columns;
        final cardHeight = MediaCard.layoutHeight(context, width: cardWidth, aspectRatio: _aspectRatio);
        final headroom =
            MediaCard.focusHeadroom(cardWidth / _aspectRatio, expansion: expansion) + MediaCard.focusRingOutset;
        final imageWidth = (cardWidth * MediaQuery.devicePixelRatioOf(context)).round().clamp(200, 1400);
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(hPad, 16 + headroom, hPad, 40),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing + headroom,
            childAspectRatio: cardWidth / cardHeight,
          ),
          itemCount: _libraries.length,
          itemBuilder: (context, index) {
            final lib = _libraries[index];
            final item = _item(lib);
            final imageApi = factory.clientForServerOrActive(lib.serverId).imageApi;
            return FluxerRevealCell(
              growth: headroom,
              child: MediaCard(
                title: lib.name,
                art: LibraryCardArt(item: item, imageUrl: _imageUrl(lib, item, imageApi, imageWidth)),
                width: double.infinity,
                aspectRatio: _aspectRatio,
                itemType: 'CollectionFolder',
                cardFocusExpansion: expansion,
                autofocus: index == 0,
                onTap: () => context.push(libraryRoute(lib.id, lib.collectionType, lib.name, serverId: lib.serverId)),
              ),
            );
          },
        );
      },
    );
  }
}
