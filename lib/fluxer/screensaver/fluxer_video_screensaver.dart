// FluxerPlayer: salvapantallas «Vídeos»: un vídeo de YouTube con sonido, en
// bucle y llenando la pantalla.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../data/services/youtube_stream_resolver.dart';
import '../../playback/appletv_preview_player.dart';
import '../../playback/mpv_player_registry.dart';
import '../../preference/user_preferences.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../../util/platform_detection.dart';

class FluxerVideoScreensaver extends StatelessWidget {
  const FluxerVideoScreensaver({super.key, required this.videoId, required this.dimming, this.preview = false});

  /// El de YouTube.
  final String videoId;

  /// De 0 a 90, como en el de Moonfin.
  final int dimming;

  /// En la vista previa de Ajustes: solo la imagen del vídeo.
  final bool preview;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (preview)
            OfflineAwareImage(
              imageUrl: 'https://i.ytimg.com/vi/$videoId/maxresdefault.jpg',
              fit: BoxFit.cover,
              placeholder: (_, _) => const SizedBox.shrink(),
              // No todos tienen la imagen grande.
              errorWidget: (_, _, _) => OfflineAwareImage(
                imageUrl: 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg',
                fit: BoxFit.cover,
                placeholder: (_, _) => const SizedBox.shrink(),
                errorWidget: (_, _, _) => const SizedBox.shrink(),
              ),
            )
          else
            _LoopingVideo(videoId: videoId),
          if (dimming > 0) ColoredBox(color: Colors.black.withValues(alpha: dimming.clamp(0, 90) / 100)),
        ],
      ),
    );
  }
}

class _LoopingVideo extends StatefulWidget {
  const _LoopingVideo({required this.videoId});

  final String videoId;

  @override
  State<_LoopingVideo> createState() => _LoopingVideoState();
}

class _LoopingVideoState extends State<_LoopingVideo> {
  /// Sin avanzar este tiempo (sin red, enlace caducado…), se vuelve a cargar.
  static const _stallLimit = Duration(seconds: 40);
  static const _retryDelay = Duration(seconds: 10);

  final _subs = <StreamSubscription<void>>[];
  Player? _player;
  VideoController? _video;
  AppleTvPreviewPlayer? _apple;
  Timer? _reload;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    if (PlatformDetection.useApplePreviewPlayer) {
      final apple = _apple = AppleTvPreviewPlayer();
      _subs.add(apple.completedStream.listen((_) => _open()));
      _subs.add(apple.errorStream.listen((_) => _scheduleReload(_retryDelay)));
    } else {
      final player = _player = MpvPlayerRegistry.instance.create(
        configuration: const PlayerConfiguration(libass: false),
      );
      final hardware = GetIt.instance<UserPreferences>().get(UserPreferences.hardwareDecoding);
      _video = VideoController(
        player,
        configuration: VideoControllerConfiguration(
          hwdec: !hardware
              ? 'no'
              : PlatformDetection.isAndroid
                  ? 'auto'
                  : PlatformDetection.isLinux
                      ? 'auto-safe'
                      : null,
        ),
      );
      // Mientras avanza, la recarga se va aplazando.
      var second = -1;
      _subs.add(player.stream.position.listen((position) {
        if (position.inSeconds == second) return;
        second = position.inSeconds;
        if (!_opening) _scheduleReload(_stallLimit);
      }));
      _subs.add(player.stream.completed.listen((done) {
        if (done) _scheduleReload(const Duration(seconds: 1));
      }));
    }
    unawaited(_open());
  }

  void _scheduleReload(Duration delay) {
    if (!mounted) return;
    _reload?.cancel();
    _reload = Timer(delay, _open);
  }

  /// También al acabar: los enlaces de YouTube caducan a las pocas horas, así
  /// que cada vuelta pide uno nuevo.
  Future<void> _open() async {
    if (_opening || !mounted) return;
    _opening = true;
    _reload?.cancel();
    var opened = false;
    try {
      opened = await _load().timeout(const Duration(seconds: 30));
    } catch (_) {}
    _opening = false;
    if (!mounted) return;
    if (_apple == null || !opened) _scheduleReload(opened ? _stallLimit : _retryDelay);
    setState(() {});
  }

  Future<bool> _load() async {
    final stream = await YouTubeStreamResolver.resolve(widget.videoId);
    if (stream == null || !mounted) return false;
    final apple = _apple;
    if (apple != null) {
      await apple.open(
        stream.url,
        headers: YouTubeStreamResolver.youtubeHeaders,
        volume: 100,
        audioLanguage: stream.audioLanguage,
      );
      await apple.resume();
      return true;
    }
    final player = _player!;
    await player.setVolume(100);
    await YouTubeStreamResolver.showCaptions(player, false);
    final media = await YouTubeStreamResolver.previewMedia(
      player,
      stream.url,
      youTube: true,
      audioLanguage: stream.audioLanguage,
    );
    if (!mounted) return false;
    await player.open(media);
    return true;
  }

  @override
  void dispose() {
    _reload?.cancel();
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    final player = _player;
    if (player != null) unawaited(MpvPlayerRegistry.instance.dispose(player));
    unawaited(_apple?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final apple = _apple;
    if (apple != null) {
      return ValueListenableBuilder<int?>(
        valueListenable: apple.textureIdListenable,
        builder: (context, id, _) => id == null
            ? const SizedBox.shrink()
            : FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(width: 1920, height: 1080, child: Texture(textureId: id)),
              ),
      );
    }
    return Video(
      controller: _video!,
      wakelock: false,
      controls: NoVideoControls,
      fit: BoxFit.cover,
      pauseUponEnteringBackgroundMode: false,
      fill: Colors.black,
    );
  }
}
