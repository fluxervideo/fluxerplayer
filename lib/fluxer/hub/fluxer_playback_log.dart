// FluxerPlayer: cómo ha ido cada reproducción: si se paró a cargar, a qué
// velocidad llegaba y cuánta precarga tenía. Se mide mientras se ve y va al Hub
// una sola vez, al terminar, para poder ayudar a quien dice que se le corta.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:playback_core/playback_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/repositories/server_repository.dart';
import '../../data/models/aggregated_item.dart';
import '../../playback/playback_network_stats.dart';
import '../fluxer_build_info.dart';
import '../home/fluxer_startup_times.dart';
import 'fluxer_companions.dart';
import 'fluxer_events.dart';
import 'fluxer_hub_client.dart';

/// Cómo está el reproductor en un momento.
class FluxerPlayerMoment {
  const FluxerPlayerMoment({
    required this.position,
    required this.bufferAhead,
    this.duration = Duration.zero,
    this.speed = 1,
    this.playing = false,
    this.paused = false,
    this.buffering = false,
    this.starting = false,
    this.bitsPerSecond,
  });

  final Duration position;
  final Duration duration;
  final Duration bufferAhead;
  final double speed;
  final bool playing;
  final bool paused;
  final bool buffering;

  /// Abriendo el vídeo, o cambiando de pista o de calidad.
  final bool starting;

  /// Null si este reproductor no da la velocidad.
  final int? bitsPerSecond;
}

/// Las cuentas de una reproducción. Sin reloj ni reproductor propios.
class FluxerPlaybackMeter {
  static const _maxSamples = 480;
  static const _maxStalls = 200;

  /// Menos que esto no se nota.
  static const _minStall = Duration(milliseconds: 500);

  /// Tras un salto, lo que tarde en cargar no es un corte.
  static const _seekGrace = Duration(seconds: 2);

  Duration _elapsed = Duration.zero;
  Duration _waiting = Duration.zero;
  Duration _watched = Duration.zero;
  Duration _paused = Duration.zero;
  Duration _stalled = Duration.zero;
  Duration? _startedAt;
  Duration? _last;
  Duration? _stallFrom;
  Duration? _seekAt;
  bool _seekLoading = false;
  int _stallCount = 0;
  final _stalls = <List<int>>[];

  var _samples = <List<num?>>[];
  int _step = 30;
  Duration _window = Duration.zero;
  final _bits = <int>[];

  bool get started => _startedAt != null;

  /// Si hay algo que contar: visto un minuto, o si algo fue mal.
  bool get worthSending => _watched.inSeconds >= 60 || (started ? _stallCount > 0 : _waiting.inSeconds >= 10);

  void tick(Duration step, FluxerPlayerMoment m) {
    final last = _last;
    _last = m.position;
    _elapsed += step;
    // La app ha estado dormida: ese rato no se sabe.
    if (step > const Duration(seconds: 5)) {
      _stallFrom = null;
      _resetWindow();
      return;
    }

    if (!started) {
      if (m.starting || m.buffering) _waiting += step;
      final moved = last == null ? Duration.zero : m.position - last;
      if (!m.playing || m.buffering || m.starting || moved <= Duration.zero || moved > const Duration(seconds: 2)) return;
      _startedAt = _elapsed;
      return;
    }

    if (last != null) {
      final moved = m.position - last;
      final most = step * m.speed + const Duration(milliseconds: 1500);
      if (moved > most || moved < const Duration(seconds: -1)) {
        _seekAt = _elapsed;
        _seekLoading = true;
        _stallFrom = null;
      }
    }
    final atEnd = m.duration > Duration.zero && m.duration - m.position < const Duration(seconds: 2);
    if (m.starting) {
      _seekAt = _elapsed;
      _seekLoading = true;
    }
    if (!m.buffering && !m.starting && _seekLoading && _elapsed - _seekAt! >= _seekGrace) _seekLoading = false;

    if (m.buffering && !m.paused && !_seekLoading && !atEnd) {
      _stallFrom ??= _elapsed - step;
    } else {
      if (m.starting || m.paused) {
        _stallFrom = null;
      } else {
        _endStall(_elapsed - step);
      }
    }

    if (m.paused) {
      _paused += step;
      return;
    }
    if (m.playing && !m.buffering) _watched += step;

    _window += step;
    if (m.bitsPerSecond case final bits?) _bits.add(bits);
    if (_window.inSeconds >= _step) {
      _samples.add([
        _elapsed.inSeconds,
        _bits.isEmpty ? null : _round(_bits.reduce((a, b) => a + b) / _bits.length / 1e6),
        m.bufferAhead.inSeconds,
      ]);
      _resetWindow();
      if (_samples.length >= _maxSamples) _halve();
    }
  }

  void _resetWindow() {
    _window = Duration.zero;
    _bits.clear();
  }

  void _endStall(Duration at) {
    final from = _stallFrom;
    _stallFrom = null;
    if (from == null) return;
    final length = at - from;
    if (length < _minStall) return;
    _stallCount++;
    _stalled += length;
    if (_stalls.length < _maxStalls) _stalls.add([from.inSeconds, length.inMilliseconds]);
  }

  /// Muy larga: una muestra de cada dos, con la media de las dos.
  void _halve() {
    final half = <List<num?>>[];
    for (var i = 0; i + 1 < _samples.length; i += 2) {
      final (a, b) = (_samples[i], _samples[i + 1]);
      final speeds = [?a[1], ?b[1]];
      half.add([b[0], speeds.isEmpty ? null : _round(speeds.reduce((x, y) => x + y) / speeds.length), b[2]]);
    }
    _samples = half;
    _step *= 2;
  }

  static double _round(double v) => double.parse(v.toStringAsFixed(1));

  /// Lo medido hasta ahora. Si se quedó cargando y se salió, esa parada cuenta.
  Map<String, dynamic> result() {
    final from = _stallFrom;
    final open = from == null ? Duration.zero : _elapsed - from;
    final counts = open >= _minStall;
    return {
      'start_ms': ?_startedAt?.inMilliseconds,
      'watched_s': _watched.inSeconds,
      'paused_s': _paused.inSeconds,
      'stall_count': _stallCount + (counts ? 1 : 0),
      'stall_ms': (_stalled + (counts ? open : Duration.zero)).inMilliseconds,
      'stalls': [
        ..._stalls,
        if (counts && _stalls.length < _maxStalls) [from!.inSeconds, open.inMilliseconds],
      ],
      'samples': [..._samples],
    };
  }
}

/// Mide lo que se ve en el reproductor y lo manda al cambiar de vídeo o salir.
class FluxerPlaybackLog {
  FluxerPlaybackLog({required this.manager, required this.item, required this.net});

  static const _every = Duration(milliseconds: 500);
  static const _saveEvery = Duration(minutes: 2);
  static const _types = {'Movie', 'Episode', 'Video'};

  final PlaybackManager manager;
  final Object? Function() item;
  final PlaybackNetworkStats? Function() net;

  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  final _clock = Stopwatch();
  Duration _lastTick = Duration.zero;
  Duration _lastSave = Duration.zero;

  AggregatedItem? _item;
  FluxerPlaybackMeter? _meter;
  Map<String, dynamic>? _about;
  Map<String, dynamic> _stream = const {};

  void start() {
    if (_timer != null) return;
    _clock.start();
    _timer = Timer.periodic(_every, (_) => _tick());
    // Si el sistema cierra la app por detrás, queda guardado.
    _lifecycle = AppLifecycleListener(onHide: _save);
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _finish();
  }

  void _tick() {
    final now = _clock.elapsed;
    final step = now - _lastTick;
    _lastTick = now;
    final current = item();
    if (!identical(current, _item) && !(current is AggregatedItem && current.id == _item?.id)) {
      _finish();
      if (current is AggregatedItem) _begin(current);
    }
    final meter = _meter;
    if (meter == null) return;
    // Viéndolo en grupo, las esperas pueden ser por los demás.
    if (manager.hasTransportInterceptor) return _drop();

    final state = manager.state;
    final stats = net();
    final ahead = stats?.bufferAhead ?? state.buffer - state.position;
    meter.tick(
      step,
      FluxerPlayerMoment(
        position: state.position,
        duration: state.duration,
        bufferAhead: ahead.isNegative ? Duration.zero : ahead,
        speed: state.playbackSpeed,
        playing: state.isPlaying,
        paused: state.isPaused && !state.isBuffering,
        buffering: state.isBuffering,
        starting: manager.isStarting,
        bitsPerSecond: stats?.activityBitsPerSecond,
      ),
    );
    if (!manager.isStarting) {
      final resolution = manager.currentResolution;
      // Descargado en el aparato: no pasa por la conexión.
      if (resolution != null && resolution.isLocalMedia) return _drop();
      if (meter.started && _stream.isEmpty && resolution != null) _stream = _streamOf(resolution);
    }
    if (now - _lastSave >= _saveEvery) _save();
  }

  void _begin(AggregatedItem current) {
    _item = current;
    final owner = FluxerHubClient.activeOwner;
    if (owner == null || !_types.contains(current.type)) return;
    final random = Random();
    final series = current.type == 'Episode' ? current.seriesName : null;
    _meter = FluxerPlaybackMeter();
    _stream = const {};
    _lastSave = _clock.elapsed;
    _about = {
      'owner': owner,
      'ref': '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}-${random.nextInt(1 << 32).toRadixString(36)}',
      'item_id': current.id,
      'item_type': ?current.type,
      'server_url': ?_companionUrl(current.serverId),
      'title': _cut(current.name.isEmpty ? '?' : current.name),
      'series_name': ?(series == null ? null : _cut(series)),
      'season_number': ?current.parentIndexNumber,
      'episode_number': ?current.indexNumber,
      'started_at': DateTime.now().toUtc().toIso8601String(),
      'app_version': fluxerVersion,
    };
  }

  static String _cut(String text) => text.length <= 255 ? text : text.substring(0, 255);

  static String? _companionUrl(String serverId) => FluxerCompanions.isCompanionServer(serverId)
      ? GetIt.instance<ServerRepository>().getServer(serverId)?.address
      : null;

  static Map<String, dynamic> _streamOf(StreamResolutionResult r) {
    final video = r.mediaStreams.where((s) => s['Type'] == 'Video').firstOrNull;
    int? number(Object? v) => v is num && v > 0 ? v.toInt() : null;
    final codec = video?['Codec'];
    return {
      'play_method': r.playMethod.name,
      'bitrate_bps': ?number(r.sourceBitrate),
      if (codec is String && codec.isNotEmpty && codec.length <= 40) 'video_codec': codec,
      'video_height': ?number(video?['Height']),
      'video_bits': ?number(video?['BitDepth']),
    };
  }

  void _drop() {
    _meter = null;
    _about = null;
    unawaited(FluxerPlaybackOutbox.keep(null));
  }

  Map<String, dynamic>? _entry() {
    final (meter, about) = (_meter, _about);
    if (meter == null || about == null || !meter.worthSending) return null;
    return {...about, ..._stream, ...meter.result(), 'ended_at': DateTime.now().toUtc().toIso8601String()};
  }

  void _save() {
    _lastSave = _clock.elapsed;
    final entry = _entry();
    if (entry != null) unawaited(FluxerPlaybackOutbox.keep(entry));
  }

  void _finish() {
    final entry = _entry();
    final had = _meter != null;
    _item = null;
    _meter = null;
    _about = null;
    if (had) unawaited(FluxerPlaybackOutbox.add(entry));
  }
}

/// Lo que falta por mandar. Se guarda antes: sin conexión, o si la app se
/// cierra de golpe, sale la próxima vez.
abstract final class FluxerPlaybackOutbox {
  static const _pendingKey = 'fluxer_pending_playbacks';
  static const _openKey = 'fluxer_open_playback';
  static const _maxPending = 30;

  static Future<void> _queue = Future.value();
  static bool _sending = false;

  /// De uno en uno, para que lo último guardado sea lo último que pasó.
  static Future<void> _run(Future<void> Function(SharedPreferences prefs) work) => _queue = _queue.then((_) async {
        try {
          await work(await SharedPreferences.getInstance());
        } catch (_) {}
      });

  /// La que se está viendo, por si la app se cierra. Null: ya no hay.
  static Future<void> keep(Map<String, dynamic>? entry) => _run((prefs) async {
        entry == null ? await prefs.remove(_openKey) : await prefs.setString(_openKey, jsonEncode(entry));
      });

  /// Una terminada (null: no había nada que contar).
  static Future<void> add(Map<String, dynamic>? entry) async {
    await _run((prefs) async {
      if (entry != null) await _push(prefs, jsonEncode(entry));
      await prefs.remove(_openKey);
    });
    await flush();
  }

  static Future<void> _push(SharedPreferences prefs, String entry) async {
    final pending = [...?prefs.getStringList(_pendingKey), entry];
    await prefs.setStringList(_pendingKey, pending.length > _maxPending ? pending.sublist(pending.length - _maxPending) : pending);
  }

  /// Al abrir la app: lo que quedó a medias y lo que no se pudo mandar.
  static Future<void> start() async {
    await _run((prefs) async {
      final open = prefs.getString(_openKey);
      if (open == null) return;
      await _push(prefs, open);
      await prefs.remove(_openKey);
    });
    await flush();
  }

  @visibleForTesting
  static Future<void> flush() async {
    if (_sending) return;
    _sending = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final common = {
        ...kIsWeb ? const {'platform': 'web'} : await FluxerEvents.deviceInfo(),
        'connection': ?await FluxerStartupTimes.connection(),
      };
      while (true) {
        final next = prefs.getStringList(_pendingKey)?.firstOrNull;
        if (next == null) break;
        var done = true;
        try {
          final body = Map<String, dynamic>.from(jsonDecode(next) as Map);
          final owner = body.remove('owner') as String;
          done = await FluxerHubClient.instance.playback(
            {...common, ...body, 'sent_at': DateTime.now().toUtc().toIso8601String()},
            owner: owner,
          );
        } on FormatException catch (_) {}
        if (!done) break;
        await _run((prefs) async {
          final now = [...?prefs.getStringList(_pendingKey)]..remove(next);
          await prefs.setStringList(_pendingKey, now);
        });
      }
    } catch (_) {
    } finally {
      _sending = false;
    }
  }
}
