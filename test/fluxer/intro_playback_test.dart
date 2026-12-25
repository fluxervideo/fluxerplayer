import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:playback_core/playback_core.dart';

/// A backend whose position and duration the test drives.
class _TestBackend extends Fake implements PlayerBackend {
  final positions = StreamController<Duration>.broadcast(sync: true);
  final durations = StreamController<Duration>.broadcast(sync: true);
  final completions = StreamController<bool>.broadcast();
  final List<Duration> playStarts = <Duration>[];
  final List<Duration> seeks = <Duration>[];
  final List<bool> autoPlays = <bool>[];
  int resumes = 0;
  bool buffering = false;
  bool playing = false;
  Duration currentPosition = Duration.zero;
  Duration currentDuration = Duration.zero;

  void emitPosition(Duration position) {
    currentPosition = position;
    positions.add(position);
  }

  @override
  Duration get position => currentPosition;

  @override
  Duration get duration => currentDuration;

  @override
  Duration get buffer => Duration.zero;

  @override
  bool get isPlaying => playing;

  @override
  bool get playWhenReady => playing;

  @override
  double get playbackSpeed => 1.0;

  @override
  bool get isBuffering => buffering;

  @override
  Stream<Duration> get positionStream => positions.stream;

  @override
  Stream<Duration> get durationStream => durations.stream;

  @override
  Stream<Duration> get bufferStream => const Stream<Duration>.empty();

  @override
  Stream<bool> get playingStream => const Stream<bool>.empty();

  @override
  Stream<bool> get bufferingStream => const Stream<bool>.empty();

  @override
  Stream<bool> get completedStream => completions.stream;

  @override
  Stream<Map<String, dynamic>>? get errorStream => null;

  @override
  bool get supportsRuntimeTrackSelection => false;

  @override
  bool get supportsDirectPlayAudioSwitch => false;

  @override
  bool get canRenderBitmapSubtitles => false;

  @override
  bool get requiresStartupMediaReadyCheck => false;

  @override
  bool get nativelyHandlesStartPosition => true;

  @override
  Map<String, dynamic> getDeviceProfile({
    bool useProgressiveTranscode = false,
  }) => <String, dynamic>{};

  @override
  Future<void> play(
    dynamic mediaItem, {
    Duration startPosition = Duration.zero,
  }) async {
    playStarts.add(startPosition);
    final auto = (mediaItem as Map)['autoPlay'] != false;
    autoPlays.add(auto);
    currentPosition = startPosition;
    playing = auto;
  }

  @override
  Future<void> seekTo(Duration position) async {
    seeks.add(position);
    currentPosition = position;
  }

  @override
  Future<void> pause() async => playing = false;

  @override
  Future<void> resume() async {
    resumes++;
    playing = true;
  }

  @override
  Future<void> stop() async => playing = false;

  @override
  Future<void> setSubtitleRendererMode(SubtitleRendererMode mode) async {}

  @override
  Future<void> waitForTracksReady() async {}

  @override
  void dispose() {}
}

class _Resolver extends MediaStreamResolver {
  @override
  Future<StreamResolutionResult> resolve(
    dynamic mediaItem, {
    Map<String, dynamic>? deviceProfile,
    int? maxStreamingBitrate,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    int? startTimeTicks,
    String? mediaSourceId,
    bool pinMediaSource = false,
    bool enableDirectPlay = true,
    bool enableDirectStream = true,
    bool enableTranscoding = true,
  }) async => const StreamResolutionResult(
    streamUrl: 'http://server.test/stream',
    mediaSourceId: 'source-1',
    playSessionId: 'session-1',
    playMethod: StreamPlayMethod.directPlay,
    mediaStreams: <Map<String, dynamic>>[],
    externalSubtitles: <ExternalSubtitle>[],
  );
}

const _movie = <String, dynamic>{'Id': 'movie', 'Type': 'Movie'};

Future<void> _wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  late _TestBackend backend;
  late PlaybackManager manager;
  late List<FluxerIntroHold> holds;

  setUp(() {
    backend = _TestBackend()..currentDuration = const Duration(minutes: 90);
    holds = [];
    manager = PlaybackManager()
      ..setBackend(backend)
      ..setResolver(_Resolver())
      ..fluxerIntro = (item, start) {
        if (start > Duration.zero) return null;
        holds.add(FluxerIntroHold());
        return holds.last;
      };
    addTearDown(manager.dispose);
  });

  test('se abre en pausa y arranca al acabar la cortinilla', () async {
    backend.buffering = true;
    final play = manager.playItems(<dynamic>[_movie]);
    await _wait(700);
    expect(holds, hasLength(1));
    expect(backend.autoPlays, [false]);
    expect(holds.single.isReady, isFalse);
    backend.buffering = false;
    await _wait(250);
    expect(holds.single.isReady, isTrue);
    expect(backend.playing, isFalse);
    expect(manager.bringupState.phase.isInProgress, isTrue);
    holds.single.cancel();
    await play;
    expect(backend.playing, isTrue);
    expect(backend.resumes, 1);
    expect(manager.bringupState.phase, PlaybackBringupPhase.ready);
    expect(manager.viewerPaused, isFalse);
  });

  test('saltarla antes de que cargue no deja el vídeo parado', () async {
    backend.buffering = true;
    final play = manager.playItems(<dynamic>[_movie]);
    await _wait(300);
    holds.single.cancel();
    await play;
    expect(backend.playing, isTrue);
  });

  test('salir mientras se ve no arranca nada', () async {
    final play = manager.playItems(<dynamic>[_movie]);
    await _wait(200);
    await manager.stop();
    holds.single.cancel();
    await play;
    await _wait(50);
    expect(backend.resumes, 0);
    expect(backend.playing, isFalse);
  });

  test('al reanudar no hay cortinilla', () async {
    await manager.playItems(<dynamic>[_movie], startPosition: const Duration(minutes: 5));
    expect(holds, isEmpty);
    expect(backend.autoPlays, [true]);
  });

  test('en pausa a propósito tampoco', () async {
    await manager.playItems(<dynamic>[_movie], autoPlay: false);
    expect(holds, isEmpty);
    expect(backend.playing, isFalse);
  });

  for (final (name, first, expected) in [
    ('el siguiente, si salta solo, va sin ella', _movie, 1),
    ('tras un tráiler, la película la lleva', const {..._movie, '__moonfinIsPreroll': true}, 1),
  ]) {
    test(name, () async {
      final play = manager.playItems(<dynamic>[
        first,
        <String, dynamic>{'Id': 'otro', 'Type': 'Episode'},
      ]);
      await _wait(500);
      if (holds.isNotEmpty) holds.single.cancel();
      await play;
      final before = holds.length;
      manager.clock = () => DateTime.now().add(const Duration(hours: 1));
      backend.emitPosition(backend.currentDuration);
      backend.completions.add(true);
      await _wait(600);
      expect(backend.playStarts, hasLength(2));
      expect(holds, hasLength(expected));
      expect(backend.autoPlays.last, before == 1);
      if (before == 0) holds.last.cancel();
      await _wait(100);
      expect(backend.playing, isTrue);
    });
  }

  test('en la tarjeta de siguiente, sin ella solo si salta sola', () async {
    final play = manager.playItems(<dynamic>[
      _movie,
      <String, dynamic>{'Id': 'dos', 'Type': 'Episode'},
      <String, dynamic>{'Id': 'tres', 'Type': 'Episode'},
    ]);
    await _wait(500);
    holds.single.cancel();
    await play;
    manager.fluxerNextIsAutomatic = true;
    await manager.nextInQueueAsFinished();
    expect(holds, hasLength(1));
    expect(backend.playing, isTrue);
    final next = manager.nextInQueueAsFinished();
    await _wait(500);
    expect(holds, hasLength(2));
    holds.last.cancel();
    await next;
  });

  test('el siguiente elegido a mano lleva la suya', () async {
    final play = manager.playItems(<dynamic>[
      _movie,
      <String, dynamic>{'Id': 'otro', 'Type': 'Episode'},
    ]);
    await _wait(500);
    holds.single.cancel();
    await play;
    final next = manager.next();
    await _wait(600);
    expect(holds, hasLength(2));
    expect(backend.playing, isFalse);
    holds.last.cancel();
    await next;
    expect(backend.playing, isTrue);
  });
}
