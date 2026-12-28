// FluxerPlayer: el Inicio del usuario en pequeño, con el tema que se está
// viendo (FluxerThemes.shown), su efecto y sus adornos.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/screens/setup/setup_wizard_previews.dart';
import '../../ui/widgets/playback/loading_animation_widget.dart';
import '../../ui/widgets/playback/player_loading_overlay.dart';
import '../../ui/widgets/seasonal/seasonal_effects.dart';
import '../../ui/widgets/settings/settings_preview_scope.dart';
import '../../util/device_performance.dart';
import '../screensaver/fluxer_screensaver_videos.dart';
import '../seasonal/fluxer_sakura.dart';
import 'fluxer_decoration.dart';
import 'fluxer_theme_options.dart';
import 'fluxer_themes.dart';

/// Qué enseña: el Inicio, el salvapantallas o la pantalla de carga.
enum FluxerThemeScene { home, screensaver, loading }

class FluxerThemePreview extends StatefulWidget {
  const FluxerThemePreview({super.key, this.scene = FluxerThemeScene.home});

  final FluxerThemeScene scene;

  static FluxerThemeScene sceneOf(String? option) => switch (option) {
        'screensaver' => FluxerThemeScene.screensaver,
        'loadingLogo' || 'loadingAnimationSize' || 'loadingAnimationPosition' || 'loadingAnimationSpeed' => FluxerThemeScene.loading,
        _ => FluxerThemeScene.home,
      };

  @override
  State<FluxerThemePreview> createState() => _FluxerThemePreviewState();
}

class _FluxerThemePreviewState extends State<FluxerThemePreview> {
  /// Sin él, lo de dentro se cree la pantalla de verdad.
  final _controller = SettingsPreviewController();
  final _atTop = ValueNotifier(true);

  @override
  void dispose() {
    _controller.dispose();
    _atTop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = setupPreviewSize();
    final prefs = GetIt.instance<UserPreferences>();
    return ExcludeSemantics(
      child: ExcludeFocus(
        child: IgnorePointer(
          child: AspectRatio(
            aspectRatio: size.aspectRatio,
            child: ListenableBuilder(
              listenable: prefs,
              builder: (context, _) {
                final look = FluxerThemes.shown;
                return Container(
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: look?.spec.borders.focusBorder.color ?? AppColorScheme.accent, width: 2),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SettingsPreviewScope(
                      controller: _controller,
                      // Los colores son de toda la app: con otro tema, de nuevo.
                      child: KeyedSubtree(
                        key: ValueKey((identityHashCode(look), widget.scene)),
                        child: switch (widget.scene) {
                          FluxerThemeScene.home => _home(size, prefs),
                          FluxerThemeScene.screensaver => _screensaver(look),
                          FluxerThemeScene.loading => _loading(size, prefs),
                        },
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _full(Size size, Widget child) => FittedBox(fit: BoxFit.fill, child: SizedBox.fromSize(size: size, child: child));

  Widget _home(Size size, UserPreferences prefs) {
    final effect = prefs.get(UserPreferences.seasonalSurprise);
    return Stack(
      fit: StackFit.expand,
      children: [
        SetupPreview(child: settingsHomePreview(focusCard: true)),
        if (FluxerDecoration.active != null) _full(size, FluxerDecorationLayer.home(atTop: _atTop)),
        if (effect != UserPreferences.seasonalNone)
          ClipRect(
            child: _full(
              size,
              SeasonalEffectsHost(
                effect: effect,
                density: prefs.get(UserPreferences.seasonalDensity),
                sakuraScale: FluxerSakura.scaleOf(prefs.get(FluxerSakura.sizePreference)),
                reducedFrameRate: prefs.resolveDevicePerformanceTier() == DevicePerformanceTier.reduced,
              ),
            ),
          ),
      ],
    );
  }

  static const _pictures = {
    'moonfin': 'moonfin',
    'clock': 'digital_clock',
    'video:54cSgCCPblM': 'hoguera',
    'video:784dsKVrdjQ': 'gargantua',
    'video:Cz5tfnCSZtc': 'lineas',
    'video:HHi8qOtHnhE': 'natura',
    'video:ESanQKqE2WU': 'carta',
    'video:DS5fcM72f-o': 'garden',
  };

  Widget _screensaver(FluxerThemeLook? look) {
    final prefs = GetIt.instance<UserPreferences>();
    var now = look?.options['screensaver'] as String? ?? FluxerThemeOptions.encodeScreensaver(prefs.get);
    // Los de una categoría, o todos: el primero.
    if (now.startsWith('videos')) {
      final video = FluxerScreensaverVideos.video(now.length > 7 ? now.substring(7) : '', '');
      if (video != null) now = 'video:${video.youtubeId}';
    }
    const off = ColoredBox(color: Colors.black, child: Center(child: Icon(Icons.nightlight_outlined, color: Color(0xFF7F8AA8), size: 56)));
    if (_pictures[now] case final name?) return Image.asset('assets/fluxer/setup/screensaver_$name.webp', fit: BoxFit.cover);
    if (!now.startsWith('video:')) return off;
    return CachedNetworkImage(
      imageUrl: 'https://i.ytimg.com/vi/${now.substring(6)}/hqdefault.jpg',
      fit: BoxFit.cover,
      placeholder: (_, _) => const ColoredBox(color: Colors.black),
      errorWidget: (_, _, _) => off,
    );
  }

  Widget _loading(Size size, UserPreferences prefs) {
    final position = prefs.get(UserPreferences.loadingAnimationPosition);
    Widget overlay({bool? movingLeft}) => PlayerLoadingOverlay(label: AppLocalizations.of(context).playerLoadingStream, flipHorizontal: movingLeft);
    return ColoredBox(
      color: Colors.black,
      child: _full(
        size,
        position == LoadingAnimationPosition.bouncing
            ? BouncingPositionWrapper(
                speed: prefs.get(UserPreferences.loadingAnimationSpeed),
                safePadding: const EdgeInsets.all(40),
                builder: (context, movingLeft) => overlay(movingLeft: movingLeft),
              )
            : Align(alignment: position.alignment, child: Padding(padding: position.safePadding, child: overlay())),
      ),
    );
  }
}
