// FluxerPlayer: los sonidos de una partida de Fluxer Quiz. En las preguntas que
// llevan su propio sonido no hay ni música ni tictac.

import 'dart:async';

import '../gaming/quiz/fluxer_quiz_session.dart';
import 'fluxer_sounds.dart';

class FluxerQuizSounds {
  FluxerQuizSounds(this._session) {
    _letGo?.cancel();
    FluxerSounds.prepare(_all);
    _session.addListener(_changed);
    _session.left.addListener(_onTime);
  }

  static final _all = FluxerSound.values.where((sound) => sound.ofQuiz);

  /// Los últimos segundos, con tictac; si la pregunta es muy corta, no.
  static const _ticks = 5;
  static const _longEnough = Duration(seconds: 8);

  /// Al salir se espera a que acabe lo que suena, o a otra partida.
  static Timer? _letGo;

  final FluxerQuizSession _session;
  QuizPhase _phase = QuizPhase.loading;
  int? _second;

  void _changed() {
    final phase = _session.phase;
    if (phase == _phase) return;
    _phase = phase;
    switch (phase) {
      case QuizPhase.asking:
        _second = null;
        if (!_session.question!.hasSound) FluxerSounds.quizMusic(true);
      case QuizPhase.checking:
        FluxerSounds.quizMusic(false);
        if (_session.picked != null) FluxerSounds.play(FluxerSound.quizPick);
      case QuizPhase.answered:
        if (_session.result!.lost) return;
        final streak = _session.game.streak;
        FluxerSounds.play(switch (_session.result!.correct) {
          true when streak > 0 && streak % 3 == 0 => FluxerSound.quizStreak,
          true => FluxerSound.quizRight,
          false when _session.picked == null => FluxerSound.quizTime,
          false => FluxerSound.quizWrong,
        });
      case QuizPhase.finished:
        FluxerSounds.quizMusic(false);
        FluxerSounds.play(FluxerSound.quizEnd);
      case QuizPhase.loading || QuizPhase.failed:
        FluxerSounds.quizMusic(false);
    }
  }

  void _onTime() {
    final q = _session.question;
    if (_phase != QuizPhase.asking || q == null || q.hasSound || q.limit < _longEnough) return;
    final second = (_session.timeLeft.inMilliseconds / 1000).ceil();
    if (second == _second || second > _ticks || second < 1) return;
    _second = second;
    FluxerSounds.play(FluxerSound.quizTick);
  }

  /// Antes que la partida.
  void dispose() {
    _session.removeListener(_changed);
    _session.left.removeListener(_onTime);
    FluxerSounds.quizMusic(false);
    if (FluxerSounds.on) _letGo = Timer(const Duration(seconds: 5), () => FluxerSounds.stop(_all));
  }
}
