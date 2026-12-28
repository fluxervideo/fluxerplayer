import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:playback_core/playback_core.dart';


/// A backend whose position and duration the test drives.
class _TestBackend extends Fake implements PlayerBackend {
  final positions = StreamController<Duration>.broadcast(sync: true);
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
  bool get isBuffering => false;

  @override
  Stream<Duration> get positionStream => positions.stream;

  @override
  Stream<Duration> get durationStream => const Stream<Duration>.empty();

  @override
  Stream<Duration> get bufferStream => const Stream<Duration>.empty();

  @override
  Stream<bool> get playingStream => const Stream<bool>.empty();

  @override
  Stream<bool> get bufferingStream => const Stream<bool>.empty();

  @override
  Stream<bool> get completedStream => const Stream<bool>.empty();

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
    currentPosition = startPosition;
    playing = true;
  }

  @override
  Future<void> pause() async => playing = false;

  @override
  Future<void> resume() async => playing = true;

  @override
  Future<void> stop() async => playing = false;

  @override
  Future<void> setSubtitleRendererMode(SubtitleRendererMode mode) async {}

  @override
  Future<void> waitForTracksReady() async {}

  @override
  void dispose() {}
}

/// Falla las veces que diga [failures], con el error que diga [error].
class _CutResolver extends MediaStreamResolver {
  int failures = 0;
  int asked = 0;
  Object error = Exception('DioException [connection timeout]: took too long');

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
  }) async {
    asked++;
    if (failures > 0) {
      failures--;
      throw error;
    }
    return const StreamResolutionResult(
      streamUrl: 'https://example.test/stream',
      mediaSourceId: 'source',
      playSessionId: 'session',
      playMethod: StreamPlayMethod.directStream,
    );
  }
}

class _TestService extends Fake implements PlayerService {
  @override
  Future<void> onPlaybackStart(
    dynamic mediaItem,
    StreamResolutionResult resolution, {
    int? positionTicks,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
  }) async {}

  @override
  Future<void> onPlaybackProgress(
    dynamic mediaItem,
    StreamResolutionResult resolution,
    Duration position, {
    bool isPaused = false,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    int? volumeLevel,
    bool? isMuted,
  }) async {}

  @override
  Future<void> onPlaybackStop(
    dynamic mediaItem,
    StreamResolutionResult resolution,
    Duration position, {
    bool releaseLiveStream = true,
  }) async {}

  @override
  Future<void> closeLiveStream(String liveStreamId) async {}

  @override
  Future<void> stopTranscoding(StreamResolutionResult resolution) async {}

  @override
  void dispose() {}
}

void main() {
  late _TestBackend backend;
  late _CutResolver resolver;
  late PlaybackManager manager;

  setUp(() async {
    backend = _TestBackend();
    resolver = _CutResolver();
    manager = PlaybackManager()
      ..setBackend(backend)
      ..setResolver(resolver)
      ..setPlayerService(_TestService());
    await manager.playItems(<dynamic>[
      <String, dynamic>{'Id': 'episode1', 'Type': 'Episode'},
      <String, dynamic>{'Id': 'episode2', 'Type': 'Episode'},
    ]);
    resolver.asked = 0;
  });

  tearDown(() => manager.dispose());

  test('un corte al pasar de capítulo se intenta otra vez', () async {
    resolver.failures = 1;
    await manager.nextInQueueAsFinished();
    expect(resolver.asked, 2);
    expect(manager.queueService.currentIndex, 1);
    expect(backend.playing, isTrue);
  });

  test('solo una vez: si sigue cortado, falla', () async {
    resolver.failures = 5;
    await expectLater(manager.nextInQueue(), throwsException);
    expect(resolver.asked, 2);
  });

  test('otro error no se repite', () async {
    resolver
      ..failures = 1
      ..error = Exception('PlaybackInfo failed for item 1: HTTP 500');
    await expectLater(manager.nextInQueue(), throwsException);
    expect(resolver.asked, 1);
  });

  test('si se sale mientras espera, no vuelve a pedirlo', () async {
    resolver.failures = 1;
    final next = manager.nextInQueue().catchError((Object _) {});
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await manager.stop();
    await next;
    expect(resolver.asked, 1);
  });
}
