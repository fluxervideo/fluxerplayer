// FluxerPlayer: pantalla «Temáticas» del menú. Lo que se ve, en
// fluxer_topics_view.dart.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../../data/models/aggregated_item.dart';
import '../../data/services/media_server_client_factory.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/focus/context_menu_sheet.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../ui/widgets/poster_size_settings_dialog.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_trouble.dart';
import 'fluxer_topics.dart';
import 'fluxer_topics_view.dart';

class FluxerTopicsScreen extends StatefulWidget {
  const FluxerTopicsScreen({super.key, this.topic});

  /// La que se abre; sin ella, la primera.
  final int? topic;

  static const route = '/fluxer/topics';

  /// Tamaño de los carteles (rueda de ajustes de la pantalla).
  static const posterSize = EnumPreference(
    key: 'fluxer_topics_poster_size',
    defaultValue: PosterSize.large,
    values: PosterSize.gridValues,
  );

  @override
  State<FluxerTopicsScreen> createState() => _FluxerTopicsScreenState();
}

class _FluxerTopicsScreenState extends State<FluxerTopicsScreen> {
  final _prefs = GetIt.instance<UserPreferences>();

  bool _loading = true;
  List<FluxerTopic>? _topics;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<FluxerTopic>? topics;
    try {
      topics = await FluxerTopics.load();
    } catch (_) {
      // Sin conexión: se ofrece reintentar.
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _topics = topics;
    });
  }

  String? _image(AggregatedItem item, int maxWidth) {
    final tag = (item.rawData['ImageTags'] as Map?)?['Primary'] as String?;
    if (tag == null) return null;
    return _client(item)?.imageApi.getPrimaryImageUrl(item.id, maxWidth: maxWidth, tag: tag);
  }

  String? _backdrop(AggregatedItem item) {
    final tag = (item.rawData['BackdropImageTags'] as List?)?.firstOrNull as String?;
    if (tag == null) return null;
    return _client(item)?.imageApi.getBackdropImageUrl(item.id, maxWidth: 1280, tag: tag);
  }

  MediaServerClient? _client(AggregatedItem item) =>
      GetIt.instance<MediaServerClientFactory>().getClientIfExists(item.serverId) ?? GetIt.instance<MediaServerClient>();

  Future<void> _showSettings() async {
    await showFocusRestoringDialog(
      context: context,
      builder: (_) => PosterSizeSettingsDialog(
        prefs: _prefs,
        posterSizePreference: FluxerTopicsScreen.posterSize,
      ),
    );
    if (mounted) setState(() {});
  }

  void _home() => context.go(Destinations.home);

  @override
  Widget build(BuildContext context) {
    final strings = FluxerStrings.of(context);
    final topics = _topics;
    final scale = _prefs.get(UserPreferences.desktopUiScale).scaleFactor;
    return Scaffold(
      backgroundColor: AppColorScheme.background,
      body: topics != null && topics.isNotEmpty
          ? FluxerTopicsView(
              topics: topics,
              initialTopic: widget.topic,
              loadTitles: FluxerTopics.titles,
              loadItems: FluxerTopics.items,
              imageOf: _image,
              backdropOf: _backdrop,
              scale: scale,
              posterWidth: scale * _prefs.resolveScreenPosterSize(FluxerTopicsScreen.posterSize).portraitHeight * 2 / 3,
              expansion: _prefs.get(UserPreferences.cardFocusExpansion),
              watchedBehavior: _prefs.get(UserPreferences.watchedIndicatorBehavior),
              onHome: _home,
              onSettings: _showSettings,
              onOpen: (item) => context.push(Destinations.item(item.id, serverId: item.serverId)),
              onMenu: (item, changed) => showContextMenu(context, item, onChanged: changed),
            )
          : Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : topics == null
                  ? FluxerTroubleView(
                      other: strings.topicsLoadFailed,
                      onRetry: () {
                        setState(() => _loading = true);
                        _load();
                      },
                      onLeave: _home,
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 12,
                      children: [
                        Text(
                          strings.noTopics,
                          style: TextStyle(color: AppColorScheme.onBackground),
                        ),
                        FilledButton(
                          autofocus: true,
                          onPressed: () {
                            setState(() => _loading = true);
                            _load();
                          },
                          child: Text(strings.retry),
                        ),
                        TextButton(onPressed: _home, child: Text(strings.back)),
                      ],
                    ),
            ),
    );
  }
}
