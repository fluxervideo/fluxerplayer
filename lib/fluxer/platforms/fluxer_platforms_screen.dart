// FluxerPlayer: Pantalla «Plataformas» del menú lateral: las colecciones de la
// fila «Plataformas» del inicio de Emby, en carteles grandes.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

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

class FluxerPlatformsScreen extends StatefulWidget {
  const FluxerPlatformsScreen({super.key});

  static const route = '/fluxer/platforms';

  /// Tipo de imagen y tamaño de los carteles (rueda de ajustes de la pantalla).
  static const imageType = EnumPreference(
    key: 'fluxer_platforms_image_type',
    defaultValue: ImageType.poster,
    values: ImageType.values,
  );
  static const posterSize = EnumPreference(
    key: 'fluxer_platforms_poster_size',
    defaultValue: PosterSize.large,
    values: PosterSize.gridValues,
  );

  @override
  State<FluxerPlatformsScreen> createState() => _FluxerPlatformsScreenState();
}

class _FluxerPlatformsScreenState extends State<FluxerPlatformsScreen> {
  final _client = GetIt.instance<MediaServerClient>();
  final _prefs = GetIt.instance<UserPreferences>();

  bool _loading = true;
  String? _title;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await FluxerHomeLayout.platforms(_client);
      if (result != null) {
        _title = result.$1.isEmpty ? null : result.$1;
        _items = result.$2.where((i) => (i['Id'] as String?) != null).toList();
      }
    } catch (_) {
      // Sin conexión: sale el aviso de que no hay plataformas.
    }
    if (mounted) setState(() => _loading = false);
  }

  bool get _compact =>
      !PlatformDetection.isTV &&
      (PlatformDetection.useMobileUi || MediaQuery.sizeOf(context).width < 600);

  double get _scale => _prefs.get(UserPreferences.desktopUiScale).scaleFactor;

  ImageType get _imageType => _prefs.get(FluxerPlatformsScreen.imageType);
  PosterSize get _posterSize => _prefs.get(FluxerPlatformsScreen.posterSize);

  double get _aspectRatio => switch (_imageType) {
        ImageType.poster => 2 / 3,
        ImageType.thumb => 16 / 9,
        ImageType.banner => kBannerAspectRatio,
      };

  double get _targetWidth => _scale *
      switch (_imageType) {
        ImageType.poster => _posterSize.portraitHeight * (2 / 3),
        ImageType.thumb => _posterSize.landscapeHeight * (16 / 9),
        ImageType.banner => kBannerCardHeight * kBannerAspectRatio,
      };

  /// La imagen del tipo elegido; si la colección no la tiene, su cartel
  /// entero dentro de la tarjeta (`fit`).
  (String?, bool) _image(Map<String, dynamic> item, int maxWidth) {
    final id = item['Id'] as String;
    final tags = (item['ImageTags'] as Map?) ?? const {};
    final api = _client.imageApi;
    switch (_imageType) {
      case ImageType.thumb:
        if (tags['Thumb'] case final String tag) return (api.getThumbImageUrl(id, maxWidth: maxWidth, tag: tag), false);
        final backdrops = item['BackdropImageTags'];
        if (backdrops is List && backdrops.isNotEmpty) {
          return (api.getBackdropImageUrl(id, maxWidth: maxWidth, tag: backdrops.first as String?), false);
        }
      case ImageType.banner:
        if (tags['Banner'] case final String tag) return (api.getBannerImageUrl(id, maxWidth: maxWidth, tag: tag), false);
      case ImageType.poster:
        break;
    }
    final primary = tags['Primary'] as String?;
    if (primary == null) return (null, false);
    return (api.getPrimaryImageUrl(id, maxWidth: maxWidth, tag: primary), _imageType != ImageType.poster);
  }

  Future<void> _showSettings() async {
    await showFocusRestoringDialog(
      context: context,
      builder: (_) => PosterSizeSettingsDialog(
        prefs: _prefs,
        imageTypePreference: FluxerPlatformsScreen.imageType,
        posterSizePreference: FluxerPlatformsScreen.posterSize,
      ),
    );
    if (mounted) setState(() {});
  }

  int _count(Map<String, dynamic> item) =>
      ((item['ChildCount'] ?? item['RecursiveItemCount']) as num?)?.toInt() ?? 0;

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
                    icon: Icons.home,
                    size: 42 * _scale,
                    iconSize: 24 * _scale,
                    tooltip: AppLocalizations.of(context).home,
                    onTap: () => context.go(Destinations.home),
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
                      _title ?? strings.platforms,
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
            Expanded(child: _body(strings, compact, hPad)),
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
          strings.noPlatforms,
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
            .clamp(_imageType == ImageType.banner || compact ? 1 : 2, compact ? 4 : 8);
        final cardWidth = (constraints.maxWidth - hPad * 2 - spacing * (columns - 1)) / columns;
        final cardHeight = MediaCard.layoutHeight(context, width: cardWidth, aspectRatio: aspect, hasSubtitle: true);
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
            final item = _items[index];
            final count = _count(item);
            final (imageUrl, fit) = _image(item, imageWidth);
            return MediaCard(
              title: item['Name'] as String? ?? '',
              subtitle: count > 0 ? strings.titlesCount(count) : null,
              imageUrl: imageUrl,
              fitImage: fit,
              width: double.infinity,
              aspectRatio: aspect,
              itemType: 'BoxSet',
              cardFocusExpansion: expansion,
              autofocus: index == 0,
              onTap: () => context.push(Destinations.item(item['Id'] as String)),
            );
          },
        );
      },
    );
  }
}
