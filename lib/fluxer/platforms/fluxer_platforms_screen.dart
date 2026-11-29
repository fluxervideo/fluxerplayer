// FluxerPlayer: Pantalla «Plataformas» del menú lateral: las colecciones de la
// fila «Plataformas» del inicio de Emby, en carteles grandes.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart';

import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/focus/request_initial_focus.dart';
import '../../ui/widgets/media_card.dart';
import '../../ui/widgets/skeleton/skeleton_library_grid.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../home/fluxer_home_layout.dart';

class FluxerPlatformsScreen extends StatefulWidget {
  const FluxerPlatformsScreen({super.key});

  static const route = '/fluxer/platforms';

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

  String? _imageUrl(Map<String, dynamic> item, int maxWidth) {
    final tag = (item['ImageTags'] as Map?)?['Primary'] as String?;
    if (tag == null) return null;
    return _client.imageApi.getPrimaryImageUrl(item['Id'] as String, maxWidth: maxWidth, tag: tag);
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                hPad,
                compact ? MediaQuery.paddingOf(context).top + 12 : 28.0,
                hPad,
                4,
              ),
              child: Text(
                _title ?? strings.platforms,
                style: TextStyle(
                  fontSize: (compact ? 24 : 30) * _scale,
                  fontWeight: FontWeight.w300,
                  color: AppColorScheme.onSurface,
                ),
              ),
            ),
            Expanded(child: _body(strings, compact, hPad)),
          ],
        ),
      ),
    );
  }

  Widget _body(FluxerStrings strings, bool compact, double hPad) {
    if (_loading) return const SkeletonLibraryGrid(aspectRatio: 2 / 3);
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
        // Carteles más grandes que los de las filas de inicio.
        final targetWidth = compact ? 150.0 : 230.0 * _scale;
        final spacing = MediaCard.focusGap(targetWidth, minimum: compact ? 12 : 20 * _scale);
        final columns = ((constraints.maxWidth - hPad * 2 + spacing) / (targetWidth + spacing))
            .floor()
            .clamp(2, 8);
        final cardWidth = (constraints.maxWidth - hPad * 2 - spacing * (columns - 1)) / columns;
        final cardHeight = MediaCard.layoutHeight(context, width: cardWidth, aspectRatio: 2 / 3, hasSubtitle: true);
        final headroom = MediaCard.focusHeadroom(cardWidth * 3 / 2, expansion: expansion) + MediaCard.focusRingOutset;
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final imageWidth = (cardWidth * dpr).round().clamp(200, 900);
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
            return MediaCard(
              title: item['Name'] as String? ?? '',
              subtitle: count > 0 ? strings.titlesCount(count) : null,
              imageUrl: _imageUrl(item, imageWidth),
              width: double.infinity,
              aspectRatio: 2 / 3,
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
