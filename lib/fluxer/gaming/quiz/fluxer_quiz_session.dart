// FluxerPlayer: una partida de Fluxer Quiz, sin nada de diseño: qué pregunta
// toca, el tiempo que queda y qué se ha contestado. La pantalla solo la pinta.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../hub/fluxer_hub_client.dart';
import 'fluxer_quiz.dart';

enum QuizPhase { loading, asking, checking, answered, finished, failed }

class FluxerQuizSession extends ChangeNotifier {
  FluxerQuizSession(this.source, {this.prepare}) : game = source.game;

  final QuizSource source;

  /// Carga la imagen y el sonido antes de que corra el tiempo; false, no se puede.
  final Future<bool> Function(QuizQuestion)? prepare;

  static const _tick = Duration(milliseconds: 100);

  /// Al acabarse el tiempo justo cuando se pulsa, que no se salte la respuesta.
  static const _readAtLeast = Duration(milliseconds: 500);

  QuizGame game;
  QuizPhase phase = QuizPhase.loading;
  QuizQuestion? question;

  /// La que está marcada (aún sin elegir) y la elegida.
  int? marked;
  int? picked;
  QuizResult? result;
  List<QuizReward> rewards = const [];

  /// El texto del Hub, si lo hay.
  String? error;

  /// Lo que queda, de 1 a 0.
  final left = ValueNotifier<double>(1);

  /// Al soltar la cruceta, lo que se espera por si se cambia de dirección.
  static const releaseWait = Duration(milliseconds: 500);

  Timer? _timer;
  Timer? _release;

  /// Lo que se tardó hasta soltar: la espera no cuenta.
  Duration _releasedAfter = Duration.zero;
  DateTime _deadline = DateTime(0);
  DateTime _answeredAt = DateTime(0);
  bool _disposed = false;

  Duration get timeLeft {
    final d = _deadline.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  @override
  void dispose() {
    _disposed = true;
    _release?.cancel();
    _timer?.cancel();
    left.dispose();
    super.dispose();
  }

  void _set(QuizPhase value) {
    if (_disposed) return;
    phase = value;
    notifyListeners();
  }

  /// La siguiente pregunta. Vale también para reintentar: el Hub sabe por
  /// dónde va.
  Future<void> next() async {
    _timer?.cancel();
    error = null;
    _set(QuizPhase.loading);
    try {
      var r = await source.next();
      if (_disposed) return;
      while (r.question != null && prepare != null && !await prepare!(r.question!)) {
        if (_disposed || !source.replace()) break;
        r = await source.next();
      }
      if (_disposed) return;
      game = r.game;
      if (r.rewards.isNotEmpty) rewards = r.rewards;
      question = r.question ?? question;
      marked = picked = null;
      result = null;
      if (r.question == null) return _set(QuizPhase.finished);
      _deadline = DateTime.now().add(r.question!.left);
      _updateLeft();
      _timer = Timer.periodic(_tick, (_) => _updateLeft());
      _set(QuizPhase.asking);
    } on FluxerHubMessage catch (e) {
      error = e.message;
      _set(QuizPhase.failed);
    }
  }

  void _updateLeft() {
    if (_disposed) return;
    final limit = question!.limit.inMilliseconds;
    left.value = limit == 0 ? 0 : (timeLeft.inMilliseconds / limit).clamp(0, 1).toDouble();
    if (phase == QuizPhase.asking && timeLeft == Duration.zero) {
      unawaited(_release?.isActive ?? false ? answer(marked, after: _releasedAfter) : answer(null));
    }
  }

  void mark(int choice) {
    _release?.cancel();
    if (phase != QuizPhase.asking || marked == choice || choice >= question!.answers.length) return;
    marked = choice;
    notifyListeners();
  }

  /// Ha soltado la dirección: la marcada se elige si no pulsa otra enseguida.
  void release() {
    if (phase != QuizPhase.asking || marked == null) return;
    _releasedAfter = question!.limit - timeLeft;
    _release?.cancel();
    _release = Timer(releaseWait, () => unawaited(answer(marked, after: _releasedAfter)));
  }

  Future<void> pickMarked() async {
    if (marked != null) await answer(marked);
  }

  /// null: se ha acabado el tiempo.
  Future<void> answer(int? choice, {Duration? after}) async {
    if (phase != QuizPhase.asking) return;
    final q = question!;
    final took = after ?? q.limit - timeLeft;
    _release?.cancel();
    _timer?.cancel();
    picked = choice;
    _set(QuizPhase.checking);
    try {
      final r = await source.answer(q, choice, took);
      game = r.game;
      result = r.result;
      if (r.rewards.isNotEmpty) rewards = r.rewards;
      _answeredAt = DateTime.now();
      _set(QuizPhase.answered);
    } on FluxerHubMessage catch (e) {
      error = e.message;
      _set(QuizPhase.failed);
    }
  }

  Future<void> goOn() async {
    if (phase != QuizPhase.answered || DateTime.now().difference(_answeredAt) < _readAtLeast) return;
    if (game.finished) return _set(QuizPhase.finished);
    await next();
  }
}
