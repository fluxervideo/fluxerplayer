// FluxerPlayer: la pantalla de una plataforma (Netflix, Disney+…). Lo que se
// ve, en fluxer_platform_view.dart. Sale en lugar de la ficha de la colección,
// se llegue desde donde se llegue.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../../data/models/aggregated_item.dart';
import '../../data/repositories/item_mutation_repository.dart';
import '../../data/services/media_server_client_factory.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/focus/context_menu_sheet.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../ui/widgets/poster_size_settings_dialog.dart';
import 'fluxer_platform.dart';
import 'fluxer_platform_view.dart';

class FluxerPlatformScreen extends StatefulWidget {
  const FluxerPlatformScreen({super.key, required this.platform});

  /// Su colección en el servidor.
  final AggregatedItem platform;

  /// Tamaño de los carteles (rueda de ajustes de la pantalla).
  static const posterSize = EnumPreference(
    key: 'fluxer_platform_poster_size',
    defaultValue: PosterSize.large,
    values: PosterSize.gridValues,
  );

  /// La pantalla, si lo que se abre ya se sabe que es una plataforma.
  static Page<void>? pageFor(GoRouterState state) {
    final extra = state.extra;
    if (extra is! AggregatedItem || !FluxerPlatform.isPlatform(extra)) return null;
    return MaterialPage<void>(
      key: state.pageKey,
      name: state.name ?? state.path,
      arguments: {...state.pathParameters, ...state.uri.queryParameters},
      child: FluxerPlatformScreen(platform: extra),
    );
  }

  @override
  State<FluxerPlatformScreen> createState() => _FluxerPlatformScreenState();
}

class _FluxerPlatformScreenState extends State<FluxerPlatformScreen> {
  final _prefs = GetIt.instance<UserPreferences>();
  late bool _favorite = widget.platform.isFavorite;

  MediaServerClient _client(String serverId) =>
      GetIt.instance<MediaServerClientFactory>().getClientIfExists(serverId) ?? GetIt.instance<MediaServerClient>();

  @override
  void initState() {
    super.initState();
    _readPlatform();
  }

  String? _logoTag;

  /// Las tarjetas no siempre traen el logo ni si es favorita.
  Future<void> _readPlatform() async {
    final platform = widget.platform;
    _logoTag = platform.logoImageTag;
    try {
      final full = AggregatedItem(
        id: platform.id,
        serverId: platform.serverId,
        rawData: await _client(platform.serverId).itemsApi.getItem(platform.id),
      );
      if (!mounted) return;
      setState(() {
        _logoTag = full.logoImageTag;
        _favorite = full.isFavorite;
      });
    } catch (_) {
      // Se queda el nombre y lo que dijera la tarjeta.
    }
  }

  String? _image(AggregatedItem item, int maxWidth) {
    final tag = item.primaryImageTag;
    if (tag == null) return null;
    return _client(item.serverId).imageApi.getPrimaryImageUrl(item.id, maxWidth: maxWidth, tag: tag);
  }

  Future<void> _toggleFavorite() async {
    final wanted = !_favorite;
    setState(() => _favorite = wanted);
    try {
      await ItemMutationRepository(_client(widget.platform.serverId)).setFavorite(widget.platform.id, isFavorite: wanted);
    } catch (_) {
      if (mounted) setState(() => _favorite = !wanted);
    }
  }

  Future<void> _showSettings() async {
    await showFocusRestoringDialog(
      context: context,
      builder: (_) => PosterSizeSettingsDialog(prefs: _prefs, posterSizePreference: FluxerPlatformScreen.posterSize),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final platform = widget.platform;
    final scale = _prefs.get(UserPreferences.desktopUiScale).scaleFactor;
    final logoTag = _logoTag;
    return Scaffold(
      backgroundColor: AppColorScheme.background,
      body: FluxerPlatformView(
        name: platform.name,
        logo: logoTag == null
            ? null
            : _client(platform.serverId).imageApi.getLogoImageUrl(platform.id, maxWidth: 800, tag: logoTag),
        heroImage: FluxerPlatform.heroImage(platform.name),
        favorite: _favorite,
        load: () => FluxerPlatform.titles(platform),
        imageOf: _image,
        scale: scale,
        posterWidth: scale * _prefs.resolveScreenPosterSize(FluxerPlatformScreen.posterSize).portraitHeight * 2 / 3,
        expansion: _prefs.get(UserPreferences.cardFocusExpansion),
        watchedBehavior: _prefs.get(UserPreferences.watchedIndicatorBehavior),
        onBack: () => context.canPop() ? context.pop() : context.go(Destinations.home),
        onHome: () => context.go(Destinations.home),
        onSettings: _showSettings,
        onFavorite: _toggleFavorite,
        onOpen: (item) => context.push(Destinations.item(item.id, serverId: item.serverId), extra: item),
        onMenu: (item, changed) => showContextMenu(context, item, onChanged: changed),
      ),
    );
  }
}
