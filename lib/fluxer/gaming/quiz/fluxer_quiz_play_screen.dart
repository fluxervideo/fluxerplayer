// FluxerPlayer: la partida de Fluxer Quiz. Lo que pasa está en
// fluxer_quiz_session.dart; aquí, cómo se ve y con qué se contesta.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../preference/user_preferences.dart';
import '../../../ui/widgets/offline_aware_image.dart';
import '../../../ui/widgets/overlay_sheet.dart';
import '../../../util/focus/dpad_keys.dart';
import '../../../util/platform_detection.dart';
import '../../fluxer_strings.dart';
import '../../widgets/fluxer_wizard_button.dart';
import '../fluxer_achievement_image.dart';
import 'fluxer_quiz.dart';
import 'fluxer_quiz_session.dart';
import 'fluxer_quiz_widgets.dart';

/// Se cierra con true si quiere otra partida.
class FluxerQuizPlayScreen extends StatefulWidget {
  const FluxerQuizPlayScreen({super.key, required this.game});

  final QuizGame game;

  @override
  State<FluxerQuizPlayScreen> createState() => _FluxerQuizPlayScreenState();
}

class _FluxerQuizPlayScreenState extends State<FluxerQuizPlayScreen> {
  late final _session = FluxerQuizSession(widget.game)..addListener(_changed);
  final _releasePicks = GetIt.instance<UserPreferences>().get(FluxerQuiz.releasePicks);
  final _keys = FocusNode(debugLabel: 'quiz');

  /// El botón principal del resultado o del fallo.
  final _button = FocusNode(debugLabel: 'quizButton');

  /// La dirección que está apretada; al soltarla se elige, si lo tiene así.
  LogicalKeyboardKey? _held;

  /// Con la pregunta de salir delante no se pasa sola a la siguiente.
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_session.next());
  }

  @override
  void dispose() {
    _session.dispose();
    _keys.dispose();
    _button.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (_session.phase == QuizPhase.asking && _session.marked == null) {
      // Pregunta nueva.
      _held = null;
      _keys.requestFocus();
    } else if (_session.phase == QuizPhase.finished || _session.phase == QuizPhase.failed) {
      // El foco sigue en la zona de las preguntas: `autofocus` no lo mueve.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _keys.hasPrimaryFocus) _button.requestFocus();
      });
    }
  }

  /// En la cruz: arriba, izquierda, derecha y abajo.
  static int? _choiceOf(LogicalKeyboardKey key) => key.isUpKey
      ? 0
      : key.isLeftKey
          ? 1
          : key.isRightKey
              ? 2
              : key.isDownKey
                  ? 3
                  : null;

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final choice = _choiceOf(event.logicalKey);
    final asking = switch (_session.phase) {
      QuizPhase.asking => true,
      QuizPhase.checking || QuizPhase.answered => false,
      _ => null,
    };
    if (asking == null) {
      // Si el botón se queda sin el foco, la siguiente tecla se lo devuelve.
      if (event is! KeyDownEvent || !_keys.hasPrimaryFocus || _button.context == null) return KeyEventResult.ignored;
      if (choice == null && !event.logicalKey.isSelectKey) return KeyEventResult.ignored;
      _button.requestFocus();
      return KeyEventResult.handled;
    }
    if (choice != null) {
      if (asking && event is KeyDownEvent) {
        _held = event.logicalKey;
        _session.mark(choice);
      } else if (asking && event is KeyUpEvent && _releasePicks && _held == event.logicalKey) {
        _held = null;
        unawaited(_session.pickMarked());
      }
      return KeyEventResult.handled;
    }
    if (!event.logicalKey.isSelectKey) return KeyEventResult.ignored;
    if (isActivateKey(event)) unawaited(asking ? _session.pickMarked() : _session.goOn());
    return KeyEventResult.handled;
  }

  Future<void> _leave() async {
    final s = FluxerStrings.of(context);
    if (_session.phase == QuizPhase.finished) return Navigator.of(context).pop();
    setState(() => _leaving = true);
    final leave = await showFocusRestoringDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColorScheme.surface,
        title: Text(s.quizLeaveTitle),
        content: Text(
          _session.game.daily ? s.quizLeaveDaily(running: _session.phase == QuizPhase.asking) : s.quizLeaveFree,
        ),
        actions: [
          FluxerWizardButton(label: s.quizLeave, onPressed: () => Navigator.pop(context, true)),
          const SizedBox(height: 8),
          FluxerWizardButton(label: s.quizKeepPlaying, filled: true, autofocus: true, onPressed: () => Navigator.pop(context)),
        ],
      ),
    );
    if (!mounted) return;
    setState(() => _leaving = false);
    if (leave == true) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final phone = PlatformDetection.useMobileUi;
    return PopScope(
      canPop: _session.phase == QuizPhase.finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        backgroundColor: AppColorScheme.background,
        body: SafeArea(
          child: Focus(
            focusNode: _keys,
            autofocus: true,
            onKeyEvent: _onKey,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: phone ? 16 : 48, vertical: phone ? 12 : 20),
              child: switch (_session.phase) {
                QuizPhase.loading => const Center(child: CircularProgressIndicator()),
                QuizPhase.failed => _failure(s),
                QuizPhase.finished => _result(s),
                _ => phone ? _phoneQuestion(s) : _crossQuestion(s),
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _failure(FluxerStrings s) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            Text(_session.error ?? s.quizFailed, textAlign: TextAlign.center, style: quizText(16)),
            FluxerWizardButton(label: s.retry, filled: true, focusNode: _button, onPressed: () => unawaited(_session.next())),
            FluxerWizardButton(label: s.quizLeave, onPressed: () => unawaited(_leave())),
          ],
        ),
      );

  // --- La pregunta ---

  Widget _header(FluxerStrings s) {
    final q = _session.question!;
    final game = _session.game;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          spacing: 16,
          children: [
            Expanded(child: Text(s.quizQuestion(q.number, q.total), style: quizText(15, alpha: 0.75))),
            if (game.streak > 1) Text(s.quizStreak(game.streak), style: quizText(15, alpha: 0.75)),
            Text(s.quizPoints(game.score), style: quizText(17, bold: true)),
            // Con el mando o el teclado se sale con Atrás.
            IconButton(
              focusNode: _noFocus,
              tooltip: s.quizLeave,
              icon: Icon(Icons.close, color: AppColorScheme.onBackground),
              onPressed: () => unawaited(_leave()),
            ),
          ],
        ),
        ValueListenableBuilder(
          valueListenable: _session.left,
          builder: (_, left, _) => LinearProgressIndicator(
            value: left,
            minHeight: 8,
            borderRadius: AppRadius.circular(4),
            backgroundColor: AppColorScheme.onBackground.withValues(alpha: 0.15),
            color: left < 0.25 ? QuizColors.wrong : AppColorScheme.accent,
          ),
        ),
      ],
    );
  }

  static final _noFocus = FocusNode(canRequestFocus: false, skipTraversal: true);

  Widget _question(FluxerStrings s, double size) {
    final q = _session.question!;
    final about = [
      if (q.category != null) q.category!,
      if (q.difficulty > 0) s.quizDifficulty(q.difficulty),
    ].join(' · ');
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Text(about, style: quizText(13, alpha: 0.6)),
        if (q.imageUrl != null)
          Flexible(
            child: ClipRRect(
              borderRadius: AppRadius.circular(12),
              child: OfflineAwareImage(imageUrl: q.imageUrl!, height: 180, fit: BoxFit.contain),
            ),
          ),
        Text(q.text, textAlign: TextAlign.center, style: quizText(size, bold: true)),
      ],
    );
  }

  Widget _answer(int i, {bool compact = false}) {
    final answers = _session.question!.answers;
    if (i >= answers.length) return const SizedBox.shrink();
    final result = _session.result;
    final marked = result == null && (_session.picked ?? _session.marked) == i;
    final color = result == null
        ? (marked ? AppColorScheme.accent : AppColorScheme.surface)
        : i == result.rightChoice
            ? QuizColors.right
            : i == _session.picked
                ? QuizColors.wrong
                : AppColorScheme.surface;
    final plain = color == AppColorScheme.surface;
    return GestureDetector(
      onTap: () => unawaited(_session.answer(i)),
      child: Container(
        key: ValueKey('quiz-answer-$i'),
        constraints: const BoxConstraints(minHeight: 56),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: color,
          borderRadius: AppRadius.circular(14),
          border: Border.all(color: AppColorScheme.onSurface.withValues(alpha: marked ? 1 : 0.2), width: 2),
        ),
        child: Row(
          spacing: 10,
          children: [
            if (!compact)
              Icon(
                const [Icons.arrow_upward, Icons.arrow_back, Icons.arrow_forward, Icons.arrow_downward][i],
                size: 18,
                color: plain ? AppColorScheme.onSurface.withValues(alpha: 0.5) : Colors.white,
              ),
            Expanded(
              child: Text(
                answers[i],
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: plain ? AppColorScheme.onSurface : Colors.white, fontSize: answers[i].length > 60 ? 13 : 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Bien o mal, la explicación y siguiente; antes de contestar, cómo se hace.
  Widget _footer(FluxerStrings s) {
    final result = _session.result;
    if (result == null) {
      return PlatformDetection.useMobileUi
          ? const SizedBox.shrink()
          : Text(_releasePicks ? s.quizKeysReleaseHint : s.quizKeysHint, style: quizText(13, alpha: 0.6));
    }
    final title = result.correct
        ? '${s.quizRight} +${s.quizPoints(result.points)}'
        : _session.picked == null
            ? s.quizTimeUp
            : s.quizWrong;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Text(title, style: quizText(18, bold: true).copyWith(color: result.correct ? QuizColors.right : QuizColors.wrong)),
        if (result.explanation?.isNotEmpty ?? false)
          Text(result.explanation!, textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis, style: quizText(14, alpha: 0.8)),
        ExcludeFocus(
          child: _NextButton(
            key: ValueKey(_session.question!.number),
            label: _session.game.finished ? s.quizSeeResult : s.quizNext,
            paused: _leaving,
            onNext: () => unawaited(_session.goOn()),
          ),
        ),
      ],
    );
  }

  /// Tele y ordenador: las respuestas en cruz, como la cruceta.
  Widget _crossQuestion(FluxerStrings s) => Column(
        children: [
          _header(s),
          Expanded(flex: 3, child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900), child: _question(s, 22)))),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              spacing: 8,
              children: [
                FractionallySizedBox(widthFactor: 0.5, child: _answer(0)),
                Row(spacing: 24, children: [Expanded(child: _answer(1)), Expanded(child: _answer(2))]),
                FractionallySizedBox(widthFactor: 0.5, child: _answer(3)),
              ],
            ),
          ),
          Expanded(flex: 2, child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900), child: _footer(s))))),
        ],
      );

  Widget _phoneQuestion(FluxerStrings s) => Column(
        children: [
          _header(s),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 12,
                  children: [
                    _question(s, 20),
                    const SizedBox(height: 4),
                    for (var i = 0; i < _session.question!.answers.length; i++) _answer(i, compact: true),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _footer(s),
        ],
      );

  // --- El resultado ---

  Widget _rewardImage(QuizReward r) {
    final trophy = Icon(Icons.emoji_events_rounded, size: 80, color: AppColorScheme.accent);
    if (r.imageUrl == null) return trophy;
    if (!r.avatar) return FluxerAchievementImage(r.imageUrl!, fallback: trophy);
    return ClipOval(child: OfflineAwareImage(imageUrl: r.imageUrl!, fit: BoxFit.cover, errorWidget: (_, _, _) => trophy));
  }

  Widget _result(FluxerStrings s) {
    final game = _session.game;
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 14,
          children: [
            Text(game.daily ? s.quizDaily : s.quizResult, style: quizText(18, alpha: 0.75)),
            Text(s.quizPoints(game.score), style: quizText(40, bold: true)),
            Text(s.quizHits(game.correct, game.total), style: quizText(18)),
            if (game.perfectBonus > 0)
              Text('${s.quizPerfectGame} +${s.quizPoints(game.perfectBonus)}', style: quizText(18, bold: true).copyWith(color: QuizColors.right)),
            Text('${s.quizBestStreak}: ${game.bestStreak}', style: quizText(16, alpha: 0.75)),
            if (_session.rewards.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(s.quizWon, style: quizText(16, bold: true)),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 16,
                runSpacing: 12,
                children: [
                  for (final r in _session.rewards)
                    SizedBox(
                      width: 110,
                      child: Column(
                        spacing: 6,
                        children: [
                          SizedBox.square(dimension: 80, child: _rewardImage(r)),
                          Text(r.name, textAlign: TextAlign.center, style: quizText(13)),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            if (!game.daily)
              FluxerWizardButton(label: s.quizAgain, filled: true, focusNode: _button, onPressed: () => Navigator.of(context).pop(true)),
            FluxerWizardButton(label: s.quizBack, filled: game.daily, focusNode: game.daily ? _button : null, onPressed: () => Navigator.of(context).pop()),
          ],
        ),
      ),
    );
  }
}

/// «Siguiente», que se va llenando: al completarse, pasa sola.
class _NextButton extends StatefulWidget {
  const _NextButton({super.key, required this.label, required this.paused, required this.onNext});

  static const wait = Duration(seconds: 2);

  final String label;
  final bool paused;
  final VoidCallback onNext;

  @override
  State<_NextButton> createState() => _NextButtonState();
}

class _NextButtonState extends State<_NextButton> with SingleTickerProviderStateMixin {
  // Con las animaciones quitadas en el sistema, también espera lo suyo.
  late final _filling = AnimationController(vsync: this, duration: _NextButton.wait, animationBehavior: AnimationBehavior.preserve)
    ..addStatusListener((status) {
      if (status.isCompleted) widget.onNext();
    });

  @override
  void initState() {
    super.initState();
    if (!widget.paused) _filling.forward();
  }

  @override
  void didUpdateWidget(_NextButton old) {
    super.didUpdateWidget(old);
    if (widget.paused == old.paused) return;
    widget.paused ? _filling.stop() : _filling.forward();
  }

  @override
  void dispose() {
    _filling.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: AppRadius.circular(PlatformDetection.useMobileUi ? 12 : 8),
        child: Stack(
          children: [
            FluxerWizardButton(label: widget.label, filled: true, onPressed: widget.onNext),
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _filling,
                  builder: (_, _) => FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: _filling.value,
                    child: ColoredBox(color: AppColorScheme.onAccent.withValues(alpha: 0.3)),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}
