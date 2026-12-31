// FluxerPlayer: vista de Favoritos propia de Fluxer (la que sale por defecto).
//
// Arriba lo enfocado (logo, datos, siguiente episodio) sobre su fondo; debajo
// las pestañas Todo / Películas / Series y el filtro Todos / Pendientes /
// Vistas. «Todo» va en filas por tipo; Películas y Series, en cuadrícula.
// Las vistas de Moonfin siguen como opciones en los ajustes de la pantalla.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../../data/models/aggregated_item.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/screens/browse/favorites_screen.dart';
import '../../ui/screens/detail/playlist_sort_filter_bar.dart';
import '../../ui/util/error_message.dart';
import '../../ui/widgets/focus/context_menu_sheet.dart';
import '../../ui/widgets/focus/focusable_toolbar_button.dart';
import '../../ui/widgets/focus/request_initial_focus.dart';
import '../../ui/widgets/fullscreen_backdrop_switcher.dart';
import '../../ui/widgets/image_source.dart';
import '../../ui/widgets/media_card.dart';
import '../../ui/widgets/navigation_layout.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../ui/widgets/simple_info_row.dart';
import '../../ui/widgets/skeleton/skeleton_library_grid.dart';
import '../../ui/widgets/sliding_pill_tabs.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../posters/fluxer_poster_info.dart';
import '../widgets/fluxer_first_screen.dart';
import '../widgets/fluxer_reveal_cell.dart';
import 'fluxer_favorites_view_model.dart';

/// Abre la vista de Favoritos elegida en sus ajustes: la de Fluxer o una de
/// las dos de Moonfin.
class FluxerFavoritesGate extends StatelessWidget {
  const FluxerFavoritesGate({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = GetIt.instance<UserPreferences>();
    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => prefs.get(UserPreferences.favoritesViewStyle) == FavoritesViewStyle.fluxer
          ? const FluxerFavoritesScreen()
          : const FavoritesScreen(),
    );
  }
}

/// La opción «Vista Fluxer» en los ajustes de las vistas de Moonfin. Cierra
/// el diálogo antes de cambiar, que la pantalla de debajo se sustituye.
Widget fluxerFavoritesViewOption(BuildContext context) => _RadioTile(
      label: FluxerStrings.of(context).favViewFluxer,
      selected: false,
      onTap: () {
        Navigator.of(context).pop();
        GetIt.instance<UserPreferences>().set(UserPreferences.favoritesViewStyle, FavoritesViewStyle.fluxer);
      },
    );

const _kCompactBreakpoint = 600.0;

/// El color de foco de las tarjetas, el mismo en toda la app.
Color get _focusColor => Color(GetIt.instance<UserPreferences>().get(UserPreferences.focusColor).colorValue);

bool _isCompact(BuildContext context) =>
    !PlatformDetection.isTV &&
    (PlatformDetection.useMobileUi || MediaQuery.sizeOf(context).width < _kCompactBreakpoint);

class FluxerFavoritesScreen extends StatefulWidget {
  const FluxerFavoritesScreen({super.key});

  @override
  State<FluxerFavoritesScreen> createState() => _FluxerFavoritesScreenState();
}

class _FluxerFavoritesScreenState extends State<FluxerFavoritesScreen> {
  late final FluxerFavoritesViewModel _vm;
  final _prefs = GetIt.instance<UserPreferences>();
  final _tabsNode = FocusNode(debugLabel: 'fluxer_favorites_tabs');
  final _firstChipNode = FocusNode(debugLabel: 'fluxer_favorites_status');
  final _navNode = FocusNode(debugLabel: 'fluxer_favorites_nav');
  final _firstCardNode = FocusNode(debugLabel: 'fluxer_favorites_first');
  final _gridScroll = ScrollController();
  bool _focusFirstWhenReady = false;

  bool get _usesDpad => PlatformDetection.isTV || PlatformDetection.useDesktopUi;
  double get _scale => _prefs.get(UserPreferences.desktopUiScale).scaleFactor;

  @override
  void initState() {
    super.initState();
    _vm = FluxerFavoritesViewModel(client: GetIt.instance<MediaServerClient>(), prefs: _prefs);
    _vm.addListener(_onChanged);
    _prefs.addListener(_onPrefs);
    _gridScroll.addListener(_onGridScroll);
    _focusFirstWhenReady = _usesDpad;
    _vm.load();
  }

  @override
  void dispose() {
    _vm.removeListener(_onChanged);
    _prefs.removeListener(_onPrefs);
    _vm.dispose();
    _gridScroll.dispose();
    _tabsNode.dispose();
    _firstChipNode.dispose();
    _navNode.dispose();
    _firstCardNode.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {});
    if (_focusFirstWhenReady && _vm.state == FluxerFavoritesState.ready) {
      _focusFirstWhenReady = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _usesDpad && _firstCardNode.context != null) _firstCardNode.requestFocus();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _onGridScroll());
  }

  void _onPrefs() {
    if (mounted) setState(() {});
  }

  void _onGridScroll() {
    if (!mounted || !_gridScroll.hasClients) return;
    final pos = _gridScroll.position;
    if (pos.pixels >= pos.maxScrollExtent - 400) _vm.loadMore();
  }

  void _openGroup(FavoriteTypeFilter type) {
    _focusFirstWhenReady = true;
    _vm.setFocusedItem(null);
    _vm.openGroup(type);
  }

  // Vuelve a la pantalla de debajo; si es el inicio, al inicio.
  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Destinations.home);
    }
  }

  bool _focusNavbar() {
    final focus = NavigationLayout.focusNavbarNotifier.value;
    if (focus == null) return false;
    focus();
    return true;
  }

  void _openItem(AggregatedItem item) => context.push(
        Destinations.itemOrPhoto(item.id, serverId: item.serverId, type: item.type, channelId: item.channelId),
        extra: item,
      );

  // --- Medidas ---------------------------------------------------------

  PosterSize get _posterSize => _prefs.resolveScreenPosterSize(UserPreferences.favoritesPosterSize);

  /// Ancho de una tarjeta según su forma, con el tamaño de portada elegido.
  double _cardWidth(double aspect) {
    final size = _posterSize;
    final base = aspect > 1.2
        ? size.landscapeHeight * aspect
        : aspect > 0.9
            ? size.portraitHeight * 0.85
            : size.portraitHeight * aspect;
    return base * _scale;
  }

  double _aspectOf(FavoriteTypeFilter type) => MediaCard.aspectRatioForType(type.itemTypes?.first);

  // --- Pantalla -----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final compact = _isCompact(context);
    final hideBackdrops = _prefs.get(UserPreferences.hideBackdropsInLibraries);
    final backdrop = compact || hideBackdrops ? null : _backdropUrl(_vm.focusedItem);
    return PopScope(
      canPop: _vm.openedGroup == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _focusFirstWhenReady = true;
          _vm.closeGroup();
        }
      },
      child: RequestInitialFocus(
        targetNode: _usesDpad ? _firstCardNode : null,
        child: Scaffold(
          backgroundColor: AppColorScheme.background,
          body: Stack(
            children: [
              if (!compact && !hideBackdrops) _Backdrop(url: backdrop),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(compact),
                  Expanded(child: _buildBody(compact)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _backdropUrl(AggregatedItem? item) {
    if (item == null) return null;
    final api = _vm.imageApiFor(item);
    if (item.backdropImageTags.isNotEmpty) {
      return api.getBackdropImageUrl(item.id, maxWidth: 1280, tag: item.backdropImageTags.first);
    }
    final parentId = item.parentBackdropItemId;
    if (parentId != null && item.parentBackdropImageTags.isNotEmpty) {
      return api.getBackdropImageUrl(parentId, maxWidth: 1280, tag: item.parentBackdropImageTags.first);
    }
    return null;
  }

  Widget _buildHeader(bool compact) {
    final s = FluxerStrings.of(context);
    final l10n = AppLocalizations.of(context);
    final scale = _scale;
    final hPad = compact ? 16.0 : 48.0 * scale;
    final topPad = compact ? MediaQuery.paddingOf(context).top + 8 : 16.0 * scale;
    final open = _vm.openedGroup;

    final title = Row(
      children: [
        FocusableToolbarButton(
          focusNode: _navNode,
          icon: open != null ? Icons.arrow_back : fluxerBackIcon(context),
          size: 34 * scale,
          iconSize: 22 * scale,
          unfocusedIconAlpha: 160,
          onTap: open != null ? () => _vm.closeGroup() : _goBack,
        ),
        SizedBox(width: 10 * scale),
        Icon(Icons.favorite, color: Colors.white, size: 20 * scale),
        SizedBox(width: 8 * scale),
        Flexible(
          child: Text(
            open == null ? l10n.favorites : '${l10n.favorites} · ${s.favGroup(open)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 21 * scale, fontWeight: FontWeight.w700, color: Colors.white),
          ),
        ),
        if (_vm.total > 0) ...[
          SizedBox(width: 12 * scale),
          Text(
            s.favoritesCount(open != null ? _vm.totalOf(open) : _vm.total),
            style: TextStyle(fontSize: 14 * scale, color: Colors.white.withValues(alpha: 0.6)),
          ),
        ],
      ],
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, topPad, hPad, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          title,
          if (!compact) _Hero(item: _vm.focusedItem, nextUp: _vm.nextUp, imageApi: _vm.imageApiFor(_vm.focusedItem), scale: scale),
          SizedBox(height: (compact ? 12 : 10) * scale),
          if (open == null) ..._buildBar(compact),
        ],
      ),
    );
  }

  List<Widget> _buildBar(bool compact) {
    final s = FluxerStrings.of(context);
    final scale = _scale;
    String withCount(String label, int n) => n > 0 ? '$label $n' : label;
    final tabs = SlidingPillTabs(
      labels: [
        withCount(s.favTabAll, _vm.allTabTotal),
        withCount(s.favTabMovies, _vm.totalOf(FavoriteTypeFilter.movie)),
        withCount(s.favTabSeries, _vm.totalOf(FavoriteTypeFilter.series)),
      ],
      selectedIndex: _vm.tab.index,
      onChanged: (i) => _vm.setTab(FluxerFavoritesTab.values[i]),
      focusNode: _tabsNode,
      onExitLeft: _focusNavbar,
      onExitRight: () => _firstChipNode.requestFocus(),
      onVerticalNavigation: (isUp) {
        if (isUp) {
          _navNode.requestFocus();
          return true;
        }
        if (_firstCardNode.context != null) {
          _firstCardNode.requestFocus();
          return true;
        }
        return false;
      },
    );
    String? countOf(FluxerFavoritesStatus status) {
      final n = switch (status) {
        FluxerFavoritesStatus.all => null,
        FluxerFavoritesStatus.pending => _vm.pendingCount,
        FluxerFavoritesStatus.watched => _vm.watchedCount,
      };
      return n == null ? null : '$n';
    }

    final chips = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final status in FluxerFavoritesStatus.values) ...[
          _Chip(
            focusNode: status == FluxerFavoritesStatus.all ? _firstChipNode : null,
            label: [
              switch (status) {
                FluxerFavoritesStatus.all => s.favStatusAll,
                FluxerFavoritesStatus.pending => s.favStatusPending,
                FluxerFavoritesStatus.watched => s.favStatusWatched,
              },
              ?countOf(status),
            ].join(' '),
            selected: _vm.status == status,
            scale: scale,
            onLeftEdge: status == FluxerFavoritesStatus.all ? () => _tabsNode.requestFocus() : null,
            onTap: () => _vm.setStatus(status),
          ),
          SizedBox(width: 8 * scale),
        ],
      ],
    );
    final sort = _Chip(
      label: compact
          ? AppLocalizations.of(context).sortBy
          : s.favSort(librarySortLabel(_vm.sortBy, AppLocalizations.of(context))),
      trailing: Icons.arrow_drop_down,
      selected: false,
      outlined: false,
      scale: scale,
      onTap: () => _showDialog(sortOnly: true),
    );
    final gear = FocusableToolbarButton(
      icon: Icons.settings,
      size: 34 * scale,
      iconSize: 20 * scale,
      unfocusedIconAlpha: 160,
      onTap: () => _showDialog(sortOnly: false),
    );

    if (compact) {
      return [
        tabs,
        SizedBox(height: 10 * scale),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [chips, sort, SizedBox(width: 4 * scale), gear]),
        ),
      ];
    }
    return [
      Row(
        children: [
          tabs,
          Container(
            width: 1,
            height: 26 * scale,
            margin: EdgeInsets.symmetric(horizontal: 18 * scale),
            color: Colors.white.withValues(alpha: 0.2),
          ),
          chips,
          const Spacer(),
          sort,
          SizedBox(width: 8 * scale),
          gear,
        ],
      ),
    ];
  }

  Widget _buildBody(bool compact) {
    final s = FluxerStrings.of(context);
    final l10n = AppLocalizations.of(context);
    switch (_vm.state) {
      case FluxerFavoritesState.loading:
        final aspect = _vm.openedGroup != null ? _aspectOf(_vm.openedGroup!) : 2 / 3;
        return SkeletonLibraryGrid(cardWidth: _cardWidth(aspect), aspectRatio: aspect);
      case FluxerFavoritesState.error:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _vm.isNetworkError ? l10n.unableToConnectToServer : describeError(_vm.error!, l10n),
                style: const TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _vm.load, child: Text(l10n.retry)),
            ],
          ),
        );
      case FluxerFavoritesState.ready:
        final empty = _vm.showsGrid ? _vm.gridItems.isEmpty : _vm.groups.isEmpty;
        if (empty) {
          return Center(
            child: Text(
              switch (_vm.status) {
                FluxerFavoritesStatus.all => l10n.noFavoritesYet,
                FluxerFavoritesStatus.pending => s.favNothingPending,
                FluxerFavoritesStatus.watched => s.favNothingWatched,
              },
              style: const TextStyle(color: Colors.white70),
            ),
          );
        }
        return _vm.showsGrid ? _buildGrid(compact) : _buildGroups(compact);
    }
  }

  /// La banda de tipo y calidad bajo el póster, como en el resto de la app.
  bool _hasBand(String? type) => FluxerPosterInfo.enabled && FluxerPosterInfo.appliesToType(type);

  /// Lo que crece la tarjeta con la banda en un grupo (la lista de pendientes
  /// mezcla películas y series: también la lleva).
  double _bandExtent(FavoriteTypeFilter type, double width, double aspect) {
    final types = type.itemTypes;
    final has = FluxerPosterInfo.enabled &&
        (types == null ? type == FavoriteTypeFilter.watchlist : types.any(FluxerPosterInfo.appliesToType));
    return has ? FluxerPosterBand.heightForImage(width / aspect) : 0.0;
  }

  Widget _buildGroups(bool compact) {
    final scale = _scale;
    final hPad = compact ? 16.0 : 48.0 * scale;
    final groups = _vm.groups;
    return ListView.builder(
      padding: EdgeInsets.only(top: 8 * scale, bottom: 32 * scale),
      itemCount: groups.length,
      itemBuilder: (context, index) {
        final group = groups[index];
        final aspect = _aspectOf(group.type);
        final width = _cardWidth(aspect);
        final growth = _focusGrowth(width / aspect, compact);
        final rowHeight = growth + 6 * scale + width / aspect + _labelHeight(group.type) + _bandExtent(group.type, width, aspect);
        final showMore = group.total > group.items.length;
        return Padding(
          padding: EdgeInsets.only(bottom: 14 * scale),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: hPad),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: FluxerStrings.of(context).favGroup(group.type)),
                    TextSpan(
                      text: '  ${group.total}',
                      style: TextStyle(fontSize: 13 * scale, color: Colors.white54, fontWeight: FontWeight.w400),
                    ),
                  ]),
                  style: TextStyle(fontSize: 17 * scale, fontWeight: FontWeight.w600, color: Colors.white),
                ),
              ),
              SizedBox(
                height: rowHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.fromLTRB(hPad, growth, hPad, 6 * scale),
                  clipBehavior: Clip.none,
                  itemCount: group.items.length + (showMore ? 1 : 0),
                  separatorBuilder: (_, _) => SizedBox(width: 14 * scale),
                  itemBuilder: (context, i) {
                    if (i == group.items.length) {
                      return _SeeAllCard(
                        width: width,
                        height: width / aspect,
                        total: group.total,
                        scale: scale,
                        onTap: () => _openGroup(group.type),
                      );
                    }
                    return _card(
                      group.items[i],
                      width: width,
                      aspect: aspect,
                      compact: compact,
                      focusNode: index == 0 && i == 0 ? _firstCardNode : null,
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildGrid(bool compact) {
    final scale = _scale;
    final type = _vm.openedGroup ?? (_vm.tab == FluxerFavoritesTab.movies ? FavoriteTypeFilter.movie : FavoriteTypeFilter.series);
    final aspect = _aspectOf(type);
    final items = _vm.gridItems;
    return LayoutBuilder(
      builder: (context, constraints) {
        final hPad = compact ? 16.0 : 48.0 * scale;
        final spacing = 14.0 * scale;
        final available = constraints.maxWidth - hPad * 2;
        final columns = ((available + spacing) / (_cardWidth(aspect) + spacing)).floor().clamp(2, 20);
        final cellWidth = (available - (columns - 1) * spacing) / columns;
        final imageHeight = cellWidth / aspect;
        final growth = _focusGrowth(imageHeight, compact);
        return GridView.builder(
          controller: _gridScroll,
          padding: EdgeInsets.fromLTRB(hPad, 8 * scale + growth, hPad, 32 * scale),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: spacing,
            mainAxisSpacing: 14 * scale + growth,
            childAspectRatio: cellWidth / (imageHeight + _labelHeight(type) + _bandExtent(type, cellWidth, aspect)),
          ),
          itemCount: items.length,
          itemBuilder: (context, i) => _card(
            items[i],
            width: cellWidth,
            aspect: aspect,
            compact: compact,
            focusNode: i == 0 ? _firstCardNode : null,
            onKeyEvent: (_, event) {
              // Al bajar desde la última fila cargada, se pide la siguiente.
              if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.arrowDown) {
                return KeyEventResult.ignored;
              }
              if (i + columns >= items.length && _vm.hasMore) {
                _vm.loadMore();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
          ),
        );
      },
    );
  }

  /// Lo que crece hacia arriba una tarjeta enfocada, para que no se corte.
  double _focusGrowth(double imageHeight, bool compact) =>
      _prefs.get(UserPreferences.cardFocusExpansion) && !compact ? imageHeight * (MediaCard.focusScale - 1) + 6 : 6;

  double _labelHeight(FavoriteTypeFilter type) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    return (6 + 2 * 16.5) * _scale * textScale;
  }

  String _labelOf(AggregatedItem item) {
    if (item.type == 'Episode') {
      final series = item.seriesName;
      final s = item.parentIndexNumber;
      final e = item.indexNumber;
      final code = s != null && e != null ? 'T$s E$e' : null;
      return [?series, code ?? item.name].join(' · ');
    }
    return item.name;
  }

  String? _imageUrl(AggregatedItem item, double width, double aspect) {
    final api = _vm.imageApiFor(item);
    final maxWidth = (width * 2).round();
    final tag = item.primaryImageTag;
    if (tag != null) {
      return api.getPrimaryImageUrl(item.id, maxWidth: maxWidth, maxHeight: (maxWidth / aspect).round(), tag: tag);
    }
    if (item.type == 'Episode') {
      final thumbId = item.rawData['ParentThumbItemId']?.toString();
      final thumbTag = item.rawData['ParentThumbImageTag'] as String?;
      if (thumbId != null && thumbTag != null) return api.getThumbImageUrl(thumbId, maxWidth: maxWidth, tag: thumbTag);
    }
    return null;
  }

  Widget _card(
    AggregatedItem item, {
    required double width,
    required double aspect,
    required bool compact,
    FocusNode? focusNode,
    KeyEventResult Function(FocusNode, KeyEvent)? onKeyEvent,
  }) {
    final scale = _scale;
    final isPerson = item.type == 'Person';
    return FluxerRevealCell(
      growth: _focusGrowth(width / aspect, compact),
      child: SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: isPerson ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          MediaCard(
            title: item.name,
            showLabel: false,
            playItem: item,
            imageUrl: _imageUrl(item, width, aspect),
            width: width,
            aspectRatio: aspect,
            itemType: item.type,
            posterBadgeItemId: item.id,
            fluxerInfoItemId: _hasBand(item.type) ? item.id : null,
            animeMarkerItemId: item.id,
            focusColor: _focusColor,
            focusNode: focusNode,
            cardFocusExpansion: _prefs.get(UserPreferences.cardFocusExpansion),
            isPlayed: item.isPlayed,
            unplayedCount: item.unplayedItemCount,
            playedPercentage: item.playedPercentage,
            watchedBehavior: _prefs.get(UserPreferences.watchedIndicatorBehavior),
            onFocus: compact ? null : () => _vm.setFocusedItem(item),
            onHoverStart: compact ? null : () => _vm.setFocusedItem(item),
            onKeyEvent: onKeyEvent,
            onLongPress: () => showContextMenu(context, item, onChanged: () => setState(() {})),
            onTap: () => _openItem(item),
          ),
          SizedBox(height: 6 * scale),
          Text(
            _labelOf(item),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: isPerson ? TextAlign.center : TextAlign.start,
            style: TextStyle(fontSize: 13 * scale, height: 1.25, color: Colors.white.withValues(alpha: 0.92)),
          ),
        ],
      ),
      ),
    );
  }

  void _showDialog({required bool sortOnly}) {
    showFocusRestoringDialog(
      context: context,
      builder: (_) => _OptionsDialog(vm: _vm, sortOnly: sortOnly),
    );
  }
}

/// Fondo de lo enfocado en la mitad derecha, nítido, fundido hacia la
/// izquierda y hacia abajo.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.url});
  final String? url;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final bg = AppColorScheme.background;
    return Positioned(
      top: 0,
      right: 0,
      width: size.width * 0.7,
      height: size.height * 0.62,
      child: IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedOpacity(
              opacity: url == null ? 0 : 1,
              duration: const Duration(milliseconds: 300),
              child: FullscreenBackdropSwitcher(
                imageUrl: url,
                duration: const Duration(milliseconds: 400),
                alignment: Alignment.topCenter,
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [bg, bg.withValues(alpha: 0.85), bg.withValues(alpha: 0.35), bg.withValues(alpha: 0)],
                  stops: const [0, 0.22, 0.5, 0.75],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [bg, bg.withValues(alpha: 0.6), bg.withValues(alpha: 0)],
                  stops: const [0, 0.3, 0.65],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lo enfocado: logo (o el nombre), datos, siguiente episodio y resumen. Alto
/// fijo, para que nada se mueva al pasar de un título a otro.
class _Hero extends StatelessWidget {
  const _Hero({required this.item, required this.nextUp, required this.imageApi, required this.scale});
  final AggregatedItem? item;
  final String? nextUp;
  final ImageApi imageApi;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final item = this.item;
    final logoHeight = 58.0 * scale;
    final height = logoHeight + 112 * scale;
    return SizedBox(
      height: height,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: item == null
            ? const SizedBox.shrink(key: ValueKey('empty'))
            : Padding(
                key: ValueKey(item.id),
                padding: EdgeInsets.only(top: 12 * scale),
                child: SizedBox(
                  width: MediaQuery.sizeOf(context).width * 0.5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: logoHeight, child: Align(alignment: Alignment.bottomLeft, child: _logoOrTitle(item, logoHeight))),
                      SizedBox(height: 8 * scale),
                      SizedBox(height: 26 * scale, child: SimpleInfoRow(item: item)),
                      ..._extraLine(context, item),
                      if ((item.overview ?? '').isNotEmpty) ...[
                        SizedBox(height: 6 * scale),
                        Text(
                          item.overview!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13 * scale, height: 1.4, color: Colors.white.withValues(alpha: 0.78)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  List<Widget> _extraLine(BuildContext context, AggregatedItem item) {
    if (item.type != 'Series') return const [];
    final s = FluxerStrings.of(context);
    final left = item.unplayedItemCount ?? 0;
    final parts = [
      if (nextUp != null && left > 0) s.favNextUp(nextUp!),
      if (left > 0) s.favRemaining(left),
    ];
    if (parts.isEmpty) return const [];
    return [
      SizedBox(height: 4 * scale),
      Text(
        parts.join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 14 * scale, color: Colors.white.withValues(alpha: 0.85)),
      ),
    ];
  }

  Widget _logoOrTitle(AggregatedItem item, double height) {
    final title = Text(
      item.type == 'Episode' ? (item.seriesName ?? item.name) : item.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 30 * scale, fontWeight: FontWeight.w700, color: Colors.white),
    );
    final String? logoId;
    final String? logoTag;
    if (item.type == 'Episode') {
      logoId = item.rawData['ParentLogoItemId']?.toString() ?? item.seriesId;
      logoTag = item.rawData['ParentLogoImageTag'] as String?;
    } else {
      logoId = item.logoImageTag != null ? item.id : null;
      logoTag = item.logoImageTag;
    }
    if (logoId == null || logoTag == null) return title;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 420 * scale),
      child: Image(
        image: offlineAwareImageProvider(imageApi.getLogoImageUrl(logoId, maxWidth: 640, tag: logoTag)),
        height: height,
        fit: BoxFit.contain,
        alignment: Alignment.bottomLeft,
        errorBuilder: (_, _, _) => title,
      ),
    );
  }
}

/// Botón redondeado: filtros, y el orden.
class _Chip extends StatefulWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.scale,
    this.focusNode,
    this.trailing,
    this.outlined = true,
    this.onLeftEdge,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double scale;
  final FocusNode? focusNode;
  final IconData? trailing;
  final bool outlined;
  final VoidCallback? onLeftEdge;

  @override
  State<_Chip> createState() => _ChipState();
}

class _ChipState extends State<_Chip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scale = widget.scale;
    final focusColor = _focusColor;
    final selected = widget.selected;
    return Focus(
      focusNode: widget.focusNode,
      onFocusChange: (f) => setState(() => _focused = f),
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.select || key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.gameButtonA) {
          widget.onTap();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowLeft && widget.onLeftEdge != null) {
          widget.onLeftEdge!();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 7 * scale),
          decoration: BoxDecoration(
            color: selected ? Colors.white : (widget.outlined ? Colors.transparent : Colors.white.withValues(alpha: 0.08)),
            borderRadius: BorderRadius.circular(20 * scale),
            border: Border.all(
              color: _focused
                  ? focusColor
                  : selected
                      ? Colors.white
                      : Colors.white.withValues(alpha: widget.outlined ? 0.28 : 0),
              width: _focused ? 2.5 : 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 13 * scale,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? Colors.black : Colors.white.withValues(alpha: 0.85),
                ),
              ),
              if (widget.trailing != null)
                Icon(widget.trailing, size: 18 * scale, color: Colors.white.withValues(alpha: 0.85)),
            ],
          ),
        ),
      ),
    );
  }
}

/// «Ver todo» al final de una fila de «Todo».
class _SeeAllCard extends StatefulWidget {
  const _SeeAllCard({required this.width, required this.height, required this.total, required this.scale, required this.onTap});
  final double width;
  final double height;
  final int total;
  final double scale;
  final VoidCallback onTap;

  @override
  State<_SeeAllCard> createState() => _SeeAllCardState();
}

class _SeeAllCardState extends State<_SeeAllCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scale = widget.scale;
    final focusColor = _focusColor;
    return Align(
      alignment: Alignment.topCenter,
      child: Focus(
        onFocusChange: (f) => setState(() => _focused = f),
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.select ||
                  event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.gameButtonA)) {
            widget.onTap();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _focused ? focusColor : Colors.white.withValues(alpha: 0.2),
                width: _focused ? 3 : 2,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(FluxerStrings.of(context).favSeeAll, style: TextStyle(fontSize: 13 * scale, color: Colors.white70)),
                SizedBox(height: 4 * scale),
                Text('${widget.total}', style: TextStyle(fontSize: 24 * scale, fontWeight: FontWeight.w700, color: Colors.white)),
                Icon(Icons.arrow_forward, size: 20 * scale, color: Colors.white70),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RadioTile extends StatelessWidget {
  const _RadioTile({required this.label, required this.selected, required this.onTap, this.trailing});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final onSurface = AppColorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              size: 20,
              color: selected ? AppColorScheme.accent : onSurface.withValues(alpha: 0.5),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 15, color: selected ? onSurface : onSurface.withValues(alpha: 0.72)),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Orden, o vista y tamaño de portada.
class _OptionsDialog extends StatefulWidget {
  const _OptionsDialog({required this.vm, required this.sortOnly});
  final FluxerFavoritesViewModel vm;
  final bool sortOnly;

  @override
  State<_OptionsDialog> createState() => _OptionsDialogState();
}

class _OptionsDialogState extends State<_OptionsDialog> {
  final _prefs = GetIt.instance<UserPreferences>();

  @override
  void initState() {
    super.initState();
    widget.vm.addListener(_rebuild);
  }

  @override
  void dispose() {
    widget.vm.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
        child: Text(
          title,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColorScheme.onSurface.withValues(alpha: 0.6)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final l10n = AppLocalizations.of(context);
    final s = FluxerStrings.of(context);
    final onSurface = AppColorScheme.onSurface;
    final posterSize = _prefs.resolveScreenPosterSize(UserPreferences.favoritesPosterSize);
    return Dialog(
      backgroundColor: AppColorScheme.surface.withValues(alpha: 0.92),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.circular(20), side: ThemeRegistry.active.borders.chipBorder),
      child: SizedBox(
        width: (MediaQuery.sizeOf(context).width - 32).clamp(280.0, 380.0),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 20),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text(
                widget.sortOnly ? l10n.sortBy : l10n.display,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: onSurface),
              ),
            ),
            Divider(color: onSurface.withValues(alpha: 0.12)),
            if (widget.sortOnly)
              for (final option in LibrarySortBy.itemsApiValues)
                _RadioTile(
                  label: librarySortLabel(option, l10n),
                  selected: vm.sortBy == option,
                  trailing: vm.sortBy == option
                      ? Icon(
                          vm.sortDirection == SortDirection.ascending ? Icons.arrow_upward : Icons.arrow_downward,
                          color: AppColorScheme.accent,
                          size: 18,
                        )
                      : null,
                  onTap: () => vm.sortBy == option ? vm.toggleSortDirection() : vm.setSortBy(option),
                )
            else ...[
              _section(l10n.favoritesSwitchViewSection),
              for (final (style, label) in [
                (FavoritesViewStyle.fluxer, s.favViewFluxer),
                (FavoritesViewStyle.home, s.favViewHome),
                (FavoritesViewStyle.library, s.favViewLibrary),
              ])
                _RadioTile(
                  label: label,
                  selected: style == FavoritesViewStyle.fluxer,
                  onTap: () {
                    if (style == FavoritesViewStyle.fluxer) return;
                    Navigator.of(context).pop();
                    _prefs.set(UserPreferences.favoritesViewStyle, style);
                  },
                ),
              Divider(color: onSurface.withValues(alpha: 0.12)),
              _section(l10n.posterSize),
              for (final size in PosterSize.gridValues)
                _RadioTile(
                  label: switch (size) {
                    PosterSize.small => l10n.small,
                    PosterSize.medium => l10n.medium,
                    PosterSize.large => l10n.large,
                    PosterSize.extraLarge || PosterSize.grandparents => l10n.extraLarge,
                  },
                  selected: posterSize == size,
                  onTap: () async {
                    await _prefs.set(UserPreferences.favoritesPosterSize, size);
                    if (mounted) setState(() {});
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }
}
