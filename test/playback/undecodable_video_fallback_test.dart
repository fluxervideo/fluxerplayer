import 'package:flutter_test/flutter_test.dart';
import 'package:playback_core/playback_core.dart';

class _TestBackend extends Fake implements PlayerBackend {
  _TestBackend(this.name);

  final String name;
  final List<Object?> played = <Object?>[];

  @override
  bool get decodesHevcOnlyFromOriginalFile => false;
  @override
  Duration get position => Duration.zero;
  @override
  Duration get duration => const Duration(minutes: 30);
  @override
  Duration get buffer => Duration.zero;
  @override
  bool get isPlaying => false;
  @override
  bool get isBuffering => false;
  @override
  double get playbackSpeed => 1.0;
  @override
  Stream<Duration> get positionStream => const Stream<Duration>.empty();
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
  bool get supportsDirectPlayAudioSwitch => false;
  @override
  bool get supportsRuntimeTrackSelection => true;
  @override
  bool get canRenderBitmapSubtitles => true;
  @override
  bool get requiresStartupMediaReadyCheck => false;
  @override
  bool get nativelyHandlesStartPosition => true;
  @override
  bool get demuxesEmbeddedSubtitles => true;

  @override
  Map<String, dynamic> getDeviceProfile({
    bool useProgressiveTranscode = false,
  }) => <String, dynamic>{'Name': name};

  @override
  Future<void> play(
    dynamic mediaItem, {
    Duration startPosition = Duration.zero,
  }) async => played.add(mediaItem);
  @override
  Future<void> stop() async {}
  @override
  Future<void> setSubtitleTrack(
    int trackId, {
    bool isBitmapSubtitle = false,
    String? subtitleCodec,
    bool isExternalSubtitle = false,
    String? externalSubtitleUrl,
  }) async {}
  @override
  Future<void> disableSubtitleTrack() async {}
  @override
  Future<void> waitForTracksReady() async {}
  @override
  Future<void> waitForEmbeddedSubtitleCount(int count) async {}
  @override
  Future<void> setAudioTrack(int trackId) async {}
  @override
  Future<void> addExternalSubtitle(
    String url, {
    String? title,
    String? language,
    String? codec,
  }) async {}
  @override
  Future<void> setSubtitleRendererMode(SubtitleRendererMode mode) async {}
  @override
  void dispose() {}
}

/// Turns the 10 bit title down for the device's player and lets everything
/// else through, keeping the profile each resolve was asked with.
class _TestResolver extends MediaStreamResolver {
  _TestResolver(this.reason);

  final String reason;
  final List<(String, String)> asks = <(String, String)>[];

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
    final id = (mediaItem as Map)['Id'] as String;
    final player = deviceProfile!['Name'] as String;
    asks.add((id, player));
    final refused = id == 'ten-bit' && player == 'device';
    return StreamResolutionResult(
      streamUrl: 'https://example.test/$id',
      mediaSourceId: id,
      playSessionId: 'session-${asks.length}',
      playMethod: refused
          ? StreamPlayMethod.transcode
          : StreamPlayMethod.directPlay,
      transcodingReasons: refused ? [reason] : const [],
      mediaStreams: const <Map<String, dynamic>>[
        <String, dynamic>{'Type': 'Video', 'Index': 0, 'Codec': 'hevc'},
      ],
    );
  }
}

const _tenBit = <String, dynamic>{'Id': 'ten-bit', 'Type': 'Movie'};
const _eightBit = <String, dynamic>{'Id': 'eight-bit', 'Type': 'Movie'};

void main() {
  late _TestBackend device;
  late _TestBackend software;
  late _TestResolver resolver;
  late PlaybackManager manager;

  void start({String reason = 'VideoProfileNotSupported'}) {
    device = _TestBackend('device');
    software = _TestBackend('software');
    resolver = _TestResolver(reason);
    manager = PlaybackManager()
      ..setBackend(device)
      ..setBackendSelector((_, _) => device)
      ..setUndecodableVideoFallback(
        (resolution, current) =>
            identical(current, device) && videoNeedsSoftwareDecoding(resolution)
            ? software
            : null,
      )
      ..setResolver(resolver);
  }

  tearDown(() => manager.dispose());

  test('a video the device cannot decode opens in the other player', () async {
    start();
    await manager.playItems(<dynamic>[_tenBit]);
    expect(resolver.asks, [('ten-bit', 'device'), ('ten-bit', 'software')]);
    expect(manager.backend, same(software));
    expect(manager.currentResolution?.playMethod, StreamPlayMethod.directPlay);
    expect(software.played, hasLength(1));
    expect(device.played, isEmpty);
  });

  test('the next title goes back to the usual player', () async {
    start();
    await manager.playItems(<dynamic>[_tenBit, _eightBit]);
    resolver.asks.clear();
    await manager.nextInQueue();
    expect(resolver.asks, [('eight-bit', 'device')]);
    expect(manager.backend, same(device));
    expect(device.played, hasLength(1));
  });

  test('a new queue goes back to the usual player', () async {
    start();
    await manager.playItems(<dynamic>[_tenBit]);
    resolver.asks.clear();
    await manager.playItems(<dynamic>[_eightBit]);
    expect(resolver.asks, [('eight-bit', 'device')]);
    expect(manager.backend, same(device));
  });

  test('changing the audio track keeps the other player', () async {
    start();
    await manager.playItems(<dynamic>[_tenBit]);
    resolver.asks.clear();
    await manager.changeAudioTrack(1);
    expect(resolver.asks, [('ten-bit', 'software')]);
    expect(manager.backend, same(software));
  });

  test('an audio refusal stays with the usual player', () async {
    start(reason: 'AudioCodecNotSupported');
    await manager.playItems(<dynamic>[_tenBit]);
    expect(resolver.asks, [('ten-bit', 'device')]);
    expect(manager.backend, same(device));
  });
}
