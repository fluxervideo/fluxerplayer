// FluxerPlayer: la vista previa del inicio nuevo: el vídeo o el tráiler de la
// tarjeta elegida, como en el inicio de siempre. Solo suena una a la vez.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:playback_core/playback_core.dart' hide PlayerState;
import 'package:server_core/server_core.dart' show MediaServerClient;

import '../../data/models/aggregated_item.dart';
import '../../data/services/theme_music_service.dart';
import '../../data/services/youtube_stream_resolver.dart';
import '../../playback/mpv_client_certificate.dart';
import '../../playback/mpv_player_registry.dart';
import '../../preference/user_preferences.dart';
import '../../ui/screens/home/home_screen.dart';
import '../../ui/screensaver/screensaver_controller.dart';
import '../../util/platform_detection.dart';

class FluxerHomePreview with WidgetsBindingObserver implements AudioOwnable {
  FluxerHomePreview(this._prefs, {required this.isActive}) {
    WidgetsBinding.instance.addObserver(this);
    _prefs.addListener(_onPrefs);
    register();
  }

  static const _startDelay = Duration(milliseconds: 1200);
  static const _openTimeout = Duration(seconds: 10);
  static const _clipLength = Duration(seconds: 30);

  final UserPreferences _prefs;

  /// El inicio está a la vista y sin nada encima.
  final bool Function() isActive;

  /// La tarjeta que tiene el vídeo en marcha.
  final playing = ValueNotifier<String?>(null);

  Timer? _delay;
  Timer? _end;
  Player? _player;
  VideoController? _controller;
  StreamSubscription<bool>? _completed;
  String? _key;
  String? _ended;
  int _request = 0;
  bool _holdsAudio = false;
  bool _disposed = false;
  ({MediaServerClient client, String session})? _encoding;

  VideoController? get controller => _controller;

  PlaybackArbiter? get _arbiter => GetIt.instance.isRegistered<PlaybackArbiter>() ? GetIt.instance<PlaybackArbiter>() : null;

  double get _volume =>
      kIsWeb || !_prefs.get(UserPreferences.previewAudioEnabled) ? 0 : _prefs.get(UserPreferences.previewVolume).toDouble();

  bool supports(AggregatedItem item) => HomeRowListState.fluxerCanPreview(item, _prefs.resolveMediaPreviewMode());

  /// Tras volver de una pantalla con vistas previas propias.
  void register() => _arbiter?.register(this);

  /// Se elige la tarjeta [key]: si sigue elegida un momento, se pone en marcha.
  void enter(String key, AggregatedItem item) {
    if (_disposed || _key == key || _ended == key) return;
    finish();
    if (!supports(item)) return;
    _key = key;
    _delay = Timer(_startDelay, () => unawaited(_start(key, item)));
  }

  void leave(String key) {
    if (_ended == key) _ended = null;
    if (_key == key) finish();
  }

  void finish({bool release = false}) {
    _delay?.cancel();
    _end?.cancel();
    _request++;
    _key = null;
    if (!_disposed) playing.value = null;
    final player = _player;
    if (player != null) {
      if (release || kIsWeb) {
        _drop();
      } else {
        unawaited(player.setVolume(0));
        unawaited(player.stop());
      }
    }
    if (_encoding case (:final client, :final session)) {
      _encoding = null;
      unawaited(client.playbackApi
          .stopActiveEncodings(deviceId: client.deviceInfo.id, playSessionId: session)
          .catchError((_) {}));
    }
    if (_holdsAudio) {
      _holdsAudio = false;
      GetIt.instance<ThemeMusicService>().setExternalAudioActive(false);
      GetIt.instance<ScreensaverController>().setHomePreviewActive(false);
    }
  }

  void _drop() {
    unawaited(_completed?.cancel());
    _completed = null;
    _controller = null;
    final player = _player;
    _player = null;
    if (player != null) unawaited(MpvPlayerRegistry.instance.dispose(player));
  }

  /// Se queda en la imagen: con el ratón quieto encima no vuelve a empezar.
  void _onEnd() {
    final key = _key;
    finish();
    _ended = key;
  }

  bool _live(int request) => !_disposed && request == _request && isActive();

  Future<void> _start(String key, AggregatedItem item) async {
    final playback = GetIt.instance<PlaybackManager>();
    if (!isActive() || playback.state.isPlaying) return finish(release: true);
    final request = ++_request;
    try {
      _holdsAudio = true;
      GetIt.instance<ThemeMusicService>().setExternalAudioActive(true);
      final session = '${DateTime.now().microsecondsSinceEpoch}';
      final found = await HomeRowListState.fluxerPreviewSource(item, _prefs.resolveMediaPreviewMode(), session);
      if (!_live(request)) return _abandon(request);
      final source = found?.source;
      final uri = Uri.tryParse(source?.url ?? '');
      if (source == null || uri == null || !uri.hasScheme || uri.host.isEmpty) return finish();
      if (found!.client case final client? when !source.youTube) _encoding = (client: client, session: session);
      await _arbiter?.acquire(AudioProducer.inlinePreview);
      if (!_live(request)) return _abandon(request);

      final player = _ensure();
      final media = await YouTubeStreamResolver.previewMedia(
        player,
        source.url,
        youTube: source.youTube,
        // La tarjeta es pequeña: con 720p sobra.
        maxHeight: 720,
        audioLanguage: source.audioLanguage,
      );
      if (!_live(request)) return _abandon(request);
      await applyMpvClientCertificate(player, source.url);
      await player.setVolume(_volume);
      await player.open(media).timeout(_openTimeout);
      if (!_live(request)) return _abandon(request);
      await player.setPlaylistMode(source.trailer ? PlaylistMode.none : PlaylistMode.loop);
      // Hasta que se mueve no se enseña: se vería en negro.
      if (source.youTube) await player.stream.position.firstWhere((at) => at > Duration.zero).timeout(_openTimeout);
      if (!_live(request)) return _abandon(request);
      if (!source.trailer) {
        _end = Timer(_clipLength, () {
          if (request == _request) _onEnd();
        });
      }
      GetIt.instance<ScreensaverController>().setHomePreviewActive(true);
      playing.value = key;
    } catch (error) {
      // Sin vista previa se queda la imagen.
      if (request == _request) {
        HomeRowListState.fluxerLogPreview(error);
        finish();
        _ended = key;
      }
    }
  }

  /// La página ha dejado de verse mientras cargaba. Si ya hay otra petición,
  /// lo suyo lo lleva ella.
  void _abandon(int request) {
    if (!_disposed && request == _request) return finish(release: true);
    if (_key == null) unawaited(_player?.stop());
  }

  Player _ensure() {
    if (_player case final player?) return player;
    final player = _player = MpvPlayerRegistry.instance.create(configuration: const PlayerConfiguration(libass: false));
    _completed = player.stream.completed.listen((done) {
      if (done && playing.value != null) _onEnd();
    });
    _controller = VideoController(player, configuration: VideoControllerConfiguration(hwdec: HomeRowListState.fluxerPreviewHwdec));
    return player;
  }

  void _onPrefs() {
    if (_key == null) return;
    if (_prefs.resolveMediaPreviewMode() == UserPreferences.mediaPreviewOff) {
      finish(release: true);
    } else {
      unawaited(_player?.setVolume(_volume));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final hidden = state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached;
    if (hidden) finish(release: true);
  }

  @override
  AudioProducer get audioProducerId => AudioProducer.inlinePreview;

  @override
  Future<void> onAudioRevoked(RevokeReason reason) async => finish(release: true);

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _prefs.removeListener(_onPrefs);
    _arbiter?.unregister(this);
    _disposed = true;
    finish(release: true);
    playing.dispose();
  }
}

/// Una tarjeta con vista previa: avisa cuando se elige, con el mando o el
/// ratón, y pasa a [builder] el vídeo cuando está en marcha.
class FluxerPreviewArea extends StatefulWidget {
  const FluxerPreviewArea({
    super.key,
    required this.preview,
    required this.row,
    required this.item,
    required this.focused,
    required this.builder,
  });

  /// Sin él (en «Ordenar Inicio»), solo la imagen.
  final FluxerHomePreview? preview;
  final String row;
  final AggregatedItem item;
  final bool focused;
  final Widget Function(BuildContext context, Widget? video) builder;

  @override
  State<FluxerPreviewArea> createState() => _FluxerPreviewAreaState();
}

class _FluxerPreviewAreaState extends State<FluxerPreviewArea> {
  bool _hovered = false;
  bool _on = false;

  String _keyOf(FluxerPreviewArea widget) => '${widget.row}|${widget.item.serverId}|${widget.item.id}';

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(FluxerPreviewArea old) {
    super.didUpdateWidget(old);
    if (_on && _keyOf(old) != _keyOf(widget)) _leave(old);
    _sync();
  }

  @override
  void dispose() {
    if (_on) _leave(widget);
    super.dispose();
  }

  // Avisar rehace la otra tarjeta, y aquí se está en mitad de un dibujo.
  void _leave(FluxerPreviewArea area) {
    _on = false;
    final key = _keyOf(area);
    scheduleMicrotask(() => area.preview?.leave(key));
  }

  void _sync() {
    final preview = widget.preview;
    if (preview == null || PlatformDetection.useMobileUi) return;
    final on = widget.focused || _hovered;
    if (on == _on) return;
    if (!on) return _leave(widget);
    _on = true;
    final key = _keyOf(widget);
    final item = widget.item;
    scheduleMicrotask(() {
      if (mounted && _on && _keyOf(widget) == key) preview.enter(key, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    if (preview == null || PlatformDetection.useMobileUi) return widget.builder(context, null);
    return MouseRegion(
      opaque: false,
      onEnter: (event) {
        if (event.kind != PointerDeviceKind.mouse) return;
        _hovered = true;
        _sync();
      },
      onExit: (_) {
        _hovered = false;
        _sync();
      },
      child: ValueListenableBuilder(
        valueListenable: preview.playing,
        builder: (context, playing, _) {
          final controller = playing == _keyOf(widget) ? preview.controller : null;
          return widget.builder(
            context,
            controller == null
                ? null
                : IgnorePointer(
                    child: Video(
                      controller: controller,
                      wakelock: false,
                      controls: NoVideoControls,
                      fit: BoxFit.cover,
                      pauseUponEnteringBackgroundMode: false,
                      fill: Colors.black,
                    ),
                  ),
          );
        },
      ),
    );
  }
}
