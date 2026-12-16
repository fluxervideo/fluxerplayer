// FluxerPlayer: una partida de Fluxer Quiz, sin nada de diseño: qué pregunta
// toca, el tiempo que queda y qué se ha contestado. La pantalla solo la pinta.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../hub/fluxer_hub_client.dart';
import 'fluxer_quiz.dart';

enum QuizPhase { loading, asking, checking, answered, finished, failed }

class FluxerQuizSession extends ChangeNotifier {
  FluxerQuizSession(this.game);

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

  Timer? _timer;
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
      final r = await FluxerQuiz.next(game.id);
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
    if (phase == QuizPhase.asking && timeLeft == Duration.zero) unawaited(answer(null));
  }

  void mark(int choice) {
    if (phase != QuizPhase.asking || marked == choice || choice >= question!.answers.length) return;
    marked = choice;
    notifyListeners();
  }

  Future<void> pickMarked() async {
    if (marked != null) await answer(marked);
  }

  /// null: se ha acabado el tiempo.
  Future<void> answer(int? choice) async {
    if (phase != QuizPhase.asking) return;
    final q = question!;
    final took = q.limit - timeLeft;
    _timer?.cancel();
    picked = choice;
    _set(QuizPhase.checking);
    try {
      final r = await FluxerQuiz.answer(game.id, q.id, choice, took);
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
