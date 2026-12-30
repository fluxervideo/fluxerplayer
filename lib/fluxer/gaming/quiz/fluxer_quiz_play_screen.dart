// FluxerPlayer: la partida de Fluxer Quiz. Lo que pasa está en
// fluxer_quiz_session.dart; aquí, cómo se ve y con qué se contesta.

import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderStack;
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../data/services/theme_music_service.dart';
import '../../../preference/user_preferences.dart';
import '../../../ui/widgets/offline_aware_image.dart';
import '../../../ui/widgets/overlay_sheet.dart';
import '../../../util/focus/dpad_keys.dart';
import '../../../util/platform_detection.dart';
import '../../fluxer_strings.dart';
import '../../hub/fluxer_trouble.dart';
import '../../widgets/fluxer_wizard_button.dart';
import '../fluxer_achievement_image.dart';
import '../../motion/fluxer_count.dart';
import '../../motion/fluxer_motion.dart';
import '../../sound/fluxer_quiz_sounds.dart';
import 'fluxer_quiz.dart';
import 'fluxer_quiz_play_widgets.dart';
import 'fluxer_quiz_session.dart';
import 'fluxer_quiz_widgets.dart';

/// Se cierra con true si quiere otra partida.
class FluxerQuizPlayScreen extends StatefulWidget {
  const FluxerQuizPlayScreen({super.key, required this.source});

  final QuizSource source;

  @override
  State<FluxerQuizPlayScreen> createState() => _FluxerQuizPlayScreenState();
}

class _FluxerQuizPlayScreenState extends State<FluxerQuizPlayScreen> {
  late final _session = FluxerQuizSession(widget.source, prepare: _prepare)..addListener(_changed);
  late final FluxerQuizSounds _sounds;
  final _releasePicks = GetIt.instance<UserPreferences>().get(FluxerQuiz.releasePicks);
  final _keys = FocusNode(debugLabel: 'quiz');

  /// El botón principal del resultado o del fallo.
  final _button = FocusNode(debugLabel: 'quizButton');

  /// De dónde salen los puntos ganados y a dónde van.
  final _scoreAt = GlobalKey();
  final _answersAt = [for (var i = 0; i < 4; i++) GlobalKey()];

  /// La dirección que está apretada; al soltarla se elige, si lo tiene así.
  LogicalKeyboardKey? _held;

  /// Con la pregunta de salir delante no se pasa sola a la siguiente.
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _sounds = FluxerQuizSounds(_session);
    unawaited(_session.next());
  }

  /// Solo las de la app esperan: en las del Hub el tiempo ya corre (su
  /// sonido empieza en cuanto se puede, y si no se puede, se sigue sin él).
  Future<bool> _prepare(QuizQuestion q) async {
    if (_playing) _themes.stop();
    _playing = false;
    if (q.kind == null && q.audioUrl != null && mounted) {
      _playing = true;
      unawaited(_themes.playUrlForQuiz(q.audioUrl!));
      return true;
    }
    if (q.kind == null || !mounted) return true;
    if (q.sound case final id?) return _playing = await _themes.playForQuiz(id);
    var ok = true;
    // Sin la foto queda el nombre; en las de dos se ven tan grandes que se espera.
    final photos = [for (final url in q.answerImages.nonNulls) precacheImage(CachedNetworkImageProvider(url), context, onError: (_, _) {})];
    if (q.duel) await Future.wait(photos).timeout(const Duration(seconds: 6), onTimeout: () => const []);
    for (final url in [?q.imageUrl, ...q.photos]) {
      if (!mounted) return true;
      await precacheImage(CachedNetworkImageProvider(url), context, onError: (_, _) => ok = false).timeout(const Duration(seconds: 6), onTimeout: () => ok = false);
    }
    return ok;
  }

  ThemeMusicService get _themes => GetIt.instance<ThemeMusicService>();
  bool _playing = false;

  @override
  void dispose() {
    if (_playing) _themes.stop();
    _sounds.dispose();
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
      if (_playing) _themes.stop();
      _playing = false;
      // El foco sigue en la zona de las preguntas: `autofocus` no lo mueve.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _keys.hasPrimaryFocus) _button.requestFocus();
      });
    }
  }

  /// La respuesta de cada dirección; -1, ninguna.
  int? _choiceOf(LogicalKeyboardKey key) {
    final at = _crossOf(key);
    return at != null && (_session.question?.duel ?? false) ? const [-1, 0, 1, -1][at] : at;
  }

  /// En la cruz: arriba, izquierda, derecha y abajo.
  static int? _crossOf(LogicalKeyboardKey key) => key.isUpKey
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
      if (choice < 0) return KeyEventResult.handled;
      if (asking && event is KeyDownEvent) {
        _held = event.logicalKey;
        _session.mark(choice);
      } else if (asking && event is KeyUpEvent && _releasePicks && _held == event.logicalKey) {
        _held = null;
        _session.release();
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
              child: _withPoints(switch (_session.phase) {
                QuizPhase.loading => const Center(child: CircularProgressIndicator()),
                QuizPhase.failed => _failure(s),
                QuizPhase.finished => _result(s),
                _ => phone ? _phoneQuestion(s) : _crossQuestion(s),
              }),
            ),
          ),
        ),
      ),
    );
  }

  /// Al acertar, los puntos vuelan de la respuesta al marcador.
  Widget _withPoints(Widget page) {
    final result = _session.result;
    final right = result?.rightChoice ?? -1;
    final flies = _session.phase == QuizPhase.answered && result!.correct && result.points > 0 && right >= 0 && right < _answersAt.length;
    return Stack(
      fit: StackFit.expand,
      children: [
        page,
        if (flies && FluxerMotion.on(context))
          IgnorePointer(
            child: _PointsFlight(key: ValueKey('points-${_session.question!.number}'), from: _answersAt[right], to: _scoreAt, points: result.points),
          ),
      ],
    );
  }

  Widget _failure(FluxerStrings s) => _session.error == null
      ? FluxerTroubleView(
          other: s.quizFailed,
          onRetry: () => unawaited(_session.next()),
          askFirst: true,
          leaveLabel: s.quizLeave,
          onLeave: () => unawaited(_leave()),
          focusNode: _button,
          color: Colors.white,
        )
      : Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            Text(_session.error!, textAlign: TextAlign.center, style: quizText(16)),
            FluxerWizardButton(label: s.retry, filled: true, focusNode: _button, onPressed: () => unawaited(_session.next())),
            FluxerWizardButton(label: s.quizLeave, onPressed: () => unawaited(_leave())),
          ],
        ),
      );

  // --- La pregunta ---

  /// Los puntos y la racha, por dónde va y el tiempo. [k], lo que crece todo.
  Widget _header(FluxerStrings s, double k) {
    final q = _session.question!;
    final game = _session.game;
    final phone = PlatformDetection.useMobileUi;
    // Cuenta cuando llegan los puntos.
    final points = FluxerCount(
      key: _scoreAt,
      value: game.score,
      delay: const Duration(milliseconds: 800),
      duration: const Duration(milliseconds: 600),
      builder: (_, score) => Text(s.quizPoints(score), style: quizText(18 * k, bold: true)),
    );
    final streak = game.streak > 1
        ? Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Icon(Icons.local_fire_department_rounded, size: 18 * k, color: const Color(0xFFF0B429)),
              Text(s.quizStreak(game.streak), style: quizText(14 * k, alpha: 0.85)),
            ],
          )
        : null;
    final progress = QuizProgress(number: q.number, total: q.total, fontSize: 18 * k);
    final time = QuizCountdown(left: _session.left, limit: q.limit, size: (phone ? 72 : 80) * k);
    // Con el mando se sale con Atrás.
    final close = IconButton(
      focusNode: _noFocus,
      tooltip: s.quizLeave,
      icon: Icon(Icons.close, color: AppColorScheme.onBackground),
      onPressed: () => unawaited(_leave()),
    );
    if (phone) {
      return Column(
        spacing: 12,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [points, ?streak]),
              ),
              time,
              Expanded(child: Align(alignment: Alignment.centerRight, child: close)),
            ],
          ),
          progress,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [points, ?streak])),
        SizedBox(width: 420 * k, child: progress),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: 8,
            children: [time, if (!PlatformDetection.isTV) close],
          ),
        ),
      ],
    );
  }

  static final _noFocus = FocusNode(canRequestFocus: false, skipTraversal: true);

  Widget _image(double width, double height, {String? url}) => Container(
        width: width,
        height: height,
        decoration: quizGlow(),
        foregroundDecoration: BoxDecoration(
          borderRadius: AppRadius.circular(18),
          border: Border.all(color: AppColorScheme.accent.withValues(alpha: 0.6), width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: switch (_session.question!) {
          _ when url != null => OfflineAwareImage(imageUrl: url, fit: BoxFit.cover),
          // Al contestar, entera.
          QuizQuestion(:final cover?, :final imageUrl?, :final id) when _session.result == null =>
            QuizHiddenCover(image: CachedNetworkImageProvider(imageUrl), left: _session.left, pixels: cover == QuizKind.pixels, seed: id),
          QuizQuestion(:final kind, :final imageUrl) => OfflineAwareImage(imageUrl: imageUrl!, fit: kind == null ? BoxFit.contain : BoxFit.cover),
        },
      );

  /// La imagen o, si suena algo, que se vea que suena.
  Widget? _media({required bool phone}) {
    final q = _session.question!;
    if (q.hasSound) {
      return QuizSound(width: phone ? double.infinity : 230, height: phone ? 130 : 230, playing: _session.phase != QuizPhase.loading);
    }
    if (q.photos.isNotEmpty) {
      final one = q.photos.length == 1;
      final (w, h) = phone ? (130.0, 190.0) : one ? (214.0, 320.0) : (160.0, 240.0);
      return Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [for (final url in q.photos) _image(w, h, url: url)],
      );
    }
    if (q.imageUrl == null) return null;
    // La de una película, apaisada; los pósteres, de pie.
    if (q.kind case QuizKind.image || QuizKind.episode) return phone ? AspectRatio(aspectRatio: 16 / 9, child: _image(double.infinity, double.infinity)) : _image(336, 189);
    // Las del Hub pueden ser de cualquier forma: el recuadro, como la imagen.
    if (q.kind == null) {
      final size = quizImageSize(_shapeOf(q.imageUrl!), phone: phone);
      return _image(size.width, size.height);
    }
    return phone ? _image(147, 220) : _image(214, 320);
  }

  /// Ancho entre alto de cada imagen del Hub ya cargada.
  final _shapes = <String, double?>{};

  /// Null hasta que carga; entonces se vuelve a dibujar.
  double? _shapeOf(String url) {
    if (_shapes.containsKey(url)) return _shapes[url];
    _shapes[url] = null;
    final stream = CachedNetworkImageProvider(url).resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, sync) {
        _shapes[url] = info.image.width / info.image.height;
        info.dispose();
        stream.removeListener(listener);
        if (!sync && mounted) setState(() {});
      },
      onError: (_, _) => stream.removeListener(listener),
    );
    stream.addListener(listener);
    return _shapes[url];
  }

  /// El recuadro de la pregunta, con el icono de su categoría.
  Widget _question(FluxerStrings s, double size) {
    final q = _session.question!;
    final long = q.text.length > 130;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: quizGlow(),
      child: IntrinsicHeight(
        child: Row(
          spacing: 18,
          children: [
            Icon(quizKindIcon(q.kind) ?? quizIcon(q.category ?? ''), size: size * 1.7, color: AppColorScheme.accent),
            VerticalDivider(width: 2, thickness: 2, color: AppColorScheme.onSurface.withValues(alpha: 0.25)),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 4,
                children: [
                  // En pantallas estrechas, lo que no cabe baja a otra línea.
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      if (q.category != null) Text(q.category!, maxLines: 1, overflow: TextOverflow.ellipsis, style: quizText(13, alpha: 0.7)),
                      if (q.difficulty case >= 1 && <= 3)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 8,
                          children: [QuizLevel(q.difficulty), Text(s.quizDifficulty(q.difficulty), style: quizText(13, alpha: 0.7))],
                        ),
                      if (q.duel) Text(s.quizHalfPoints, style: quizText(13, alpha: 0.7)),
                    ],
                  ),
                  Text(q.text, textAlign: TextAlign.center, style: quizText(long ? size * 0.8 : size, bold: true)),
                  if (q.detail case final detail?) Text(detail, textAlign: TextAlign.center, style: quizText(size * 0.74, alpha: 0.9)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _answer(int i, {bool compact = false}) {
    final answers = _session.question!.answers;
    final duel = _session.question!.duel;
    if (i >= answers.length) return const SizedBox.shrink();
    final result = _session.result;
    final marked = result == null && (_session.picked ?? _session.marked) == i;
    final color = result == null
        ? null
        : i == result.rightChoice
            ? QuizColors.right
            : i == _session.picked && !result.lost
                ? QuizColors.wrong
                : null;
    final accent = AppColorScheme.accent;
    final strong = marked || color != null;
    final text = color != null ? Colors.white : AppColorScheme.onSurface;
    final arrow = compact
        ? null
        : RotatedBox(
            quarterTurns: const [0, 3, 1, 2][duel ? i + 1 : i],
            child: CustomPaint(size: const Size(16, 10), painter: _ArrowPainter(strong ? text : accent)),
          );
    final photo = _session.question!.answerImages.elementAtOrNull(i);
    final name = Text(
      answers[i],
      textAlign: TextAlign.center,
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: text,
        fontSize: answers[i].length > 60 ? 14 : duel && photo == null ? 26 : 18,
        height: 1.15,
        fontWeight: FontWeight.w700,
      ),
    );
    final label = photo == null
        ? name
        : duel
        ? Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              ClipRRect(
                borderRadius: AppRadius.circular(10),
                child: OfflineAwareImage(
                  imageUrl: photo,
                  width: compact ? 124 : 150,
                  height: compact ? 186 : 225,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => Icon(Icons.movie_outlined, size: 48, color: text),
                ),
              ),
              // Las dos igual de altas, ocupe lo que ocupe el título.
              SizedBox(height: 44, child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: compact ? 130 : 260), child: name)))),
            ],
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 12,
            children: [
              ClipOval(
                child: OfflineAwareImage(
                  imageUrl: photo,
                  width: 54,
                  height: 54,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  errorWidget: (_, _, _) => Icon(Icons.person, size: 40, color: text),
                ),
              ),
              Flexible(child: name),
            ],
          );
    return KeyedSubtree(
      key: _answersAt[i],
      child: GestureDetector(
      onTap: () => unawaited(_session.answer(i)),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: result != null && color == null ? 0.5 : 1,
        child: _Beat(on: result != null && result.correct && i == result.rightChoice, child: Container(
          key: ValueKey('quiz-answer-$i'),
          constraints: BoxConstraints(minHeight: compact ? 56 : duel ? 96 : 62),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: quizGlow(
            color: color,
            fill: color ?? (marked ? Color.alphaBlend(accent.withValues(alpha: 0.35), AppColorScheme.surface) : null),
            strength: strong ? 1 : 0.45,
            width: strong ? 3 : 2,
          ),
          // La flecha, del lado de su dirección.
          child: switch (duel ? i + 1 : i) {
            _ when arrow == null => label,
            0 => Column(mainAxisSize: MainAxisSize.min, spacing: 6, children: [arrow, label]),
            3 => Column(mainAxisSize: MainAxisSize.min, spacing: 6, children: [label, arrow]),
            1 => Row(spacing: 10, children: [arrow, Expanded(child: label)]),
            _ => Row(spacing: 10, children: [Expanded(child: label), arrow]),
          },
        )),
      ),
    ));
  }

  /// Antes de contestar, cómo se hace.
  Widget _hint(FluxerStrings s) {
    final parts = (_releasePicks ? s.quizKeysReleaseHint : s.quizKeysHint).split('*');
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 24, 7),
      decoration: quizGlow(radius: 30, strength: 0.35),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          QuizDpad(size: 38, sides: _session.question!.duel),
          // Si no cabe en una línea, en dos.
          Flexible(
            child: Text.rich(
              TextSpan(
                style: quizText(16, bold: true),
                children: [
                  for (final (i, part) in parts.indexed)
                    TextSpan(text: part, style: i.isOdd ? TextStyle(color: AppColorScheme.accent) : null),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Bien o mal, la explicación y siguiente.
  Widget _outcome(FluxerStrings s, {required bool phone}) {
    final result = _session.result!;
    final color = result.correct
        ? QuizColors.right
        : result.lost
            ? AppColorScheme.onBackground.withValues(alpha: 0.5)
            : QuizColors.wrong;
    final title = result.correct
        ? '${s.quizRight} +${s.quizPoints(result.points)}'
        : result.lost
            ? s.quizHubLost
            : _session.picked == null
            ? s.quizTimeUp
            : s.quizWrong;
    final next = ExcludeFocus(
      child: _NextButton(
        key: ValueKey(_session.question!.number),
        label: _session.game.finished ? s.quizSeeResult : s.quizNext,
        paused: _leaving,
        onNext: () => unawaited(_session.goOn()),
      ),
    );
    final text = Row(
      spacing: 14,
      children: [
        Icon(
          result.correct
              ? Icons.check_circle_rounded
              : result.lost
                  ? Icons.cloud_off_rounded
                  : _session.picked == null
                  ? Icons.timer_off_rounded
                  : Icons.cancel_rounded,
          size: 34,
          color: color,
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(title, style: quizText(18, bold: true)),
              if (result.explanation?.isNotEmpty ?? false)
                Text(result.explanation!, maxLines: 4, overflow: TextOverflow.ellipsis, style: quizText(14, alpha: 0.8)),
            ],
          ),
        ),
        if (!phone) next,
      ],
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: quizGlow(color: color, strength: 0.7),
      child: phone ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [text, next]) : text,
    );
  }

  /// Tele y ordenador: las respuestas en cruz, como la cruceta. Todo crece o
  /// encoge a la vez para llenar la pantalla sin salirse.
  Widget _crossQuestion(FluxerStrings s) => LayoutBuilder(
        builder: (context, box) {
          final k = (box.maxHeight / 500).clamp(1.0, 1.5);
          final duel = _session.question!.duel;
          final media = _media(phone: false);
          final image = media != null;
          final side = image ? 12.0 : 24.0;
          Widget slim(int i) => FractionallySizedBox(widthFactor: image ? 0.56 : 0.46, child: _answer(i));
          final cross = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _question(s, image ? 20 : 22),
              const SizedBox(height: 14),
              if (!duel) ...[slim(0), const SizedBox(height: 6)],
              Row(
                spacing: side / 2,
                children: [
                  Expanded(child: _answer(duel ? 0 : 1)),
                  QuizDpad(size: 72, marked: _session.picked ?? _session.marked, sides: duel),
                  Expanded(child: _answer(duel ? 1 : 2)),
                ],
              ),
              if (!duel) ...[const SizedBox(height: 6), slim(3)],
            ],
          );
          return Column(
            children: [
              _header(s, k),
              SizedBox(height: 10 * k),
              Expanded(
                child: Center(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 1400),
                    width: double.infinity,
                    height: double.infinity,
                    child: FittedBox(
                      child: SizedBox(
                        width: 864,
                        // Que no toque el borde la luz.
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: media != null
                              ? Row(spacing: 20, children: [media, Expanded(child: cross)])
                              : cross,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: 10 * k),
              SizedBox(
                height: 76 * k,
                width: 864 * k,
                child: FittedBox(
                  child: SizedBox(
                    width: 864,
                    child: _session.result == null ? Center(child: _hint(s)) : _outcome(s, phone: false),
                  ),
                ),
              ),
            ],
          );
        },
      );

  Widget _phoneQuestion(FluxerStrings s) => Column(
        children: [
          _header(s, 1),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 12,
                  children: [
                    ?_media(phone: true),
                    _question(s, 19),
                    if (_session.question!.duel)
                      Row(spacing: 12, children: [for (var i = 0; i < 2; i++) Expanded(child: _answer(i, compact: true))])
                    else
                      for (var i = 0; i < _session.question!.answers.length; i++) _answer(i, compact: true),
                  ],
                ),
              ),
            ),
          ),
          if (_session.result != null) _outcome(s, phone: true),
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

/// La respuesta acertada late dos veces.
class _Beat extends StatefulWidget {
  const _Beat({required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  State<_Beat> createState() => _BeatState();
}

class _BeatState extends State<_Beat> with SingleTickerProviderStateMixin {
  late final _beat = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));

  @override
  void didUpdateWidget(_Beat old) {
    super.didUpdateWidget(old);
    if (widget.on == old.on) return;
    widget.on && FluxerMotion.on(context) ? _beat.forward(from: 0) : _beat.value = 0;
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _beat,
        builder: (_, child) => Transform.scale(scale: 1 + 0.06 * math.sin(_beat.value * math.pi * 2).abs(), child: child),
        child: widget.child,
      );
}

/// «+120», de la respuesta al marcador.
class _PointsFlight extends StatelessWidget {
  const _PointsFlight({super.key, required this.from, required this.to, required this.points});

  final GlobalKey from;
  final GlobalKey to;
  final int points;

  static Offset? _center(GlobalKey key, RenderBox base) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return MatrixUtils.transformPoint(box.getTransformTo(base), box.size.center(Offset.zero));
  }

  @override
  Widget build(BuildContext context) => FluxerOnce(
        delay: const Duration(milliseconds: 180),
        duration: const Duration(milliseconds: 720),
        curve: Curves.linear,
        builder: (context, animation, _) => AnimatedBuilder(
          animation: animation,
          builder: (context, _) {
            final t = animation.value;
            final base = context.findAncestorRenderObjectOfType<RenderStack>();
            if (t <= 0 || t >= 1 || base == null || !base.hasSize) return const SizedBox.shrink();
            final start = _center(from, base), end = _center(to, base);
            if (start == null || end == null) return const SizedBox.shrink();
            final go = Curves.easeInOutCubic.transform(t);
            // En arco, no en línea recta.
            final at = Offset.lerp(start, end, go)! - Offset(0, math.sin(go * math.pi) * 46);
            return Align(
              alignment: Alignment.topLeft,
              child: Transform.translate(
                offset: at,
                child: FractionalTranslation(
                  translation: const Offset(-0.5, -0.5),
                  child: Opacity(
                    opacity: t < 0.15 ? t / 0.15 : t > 0.85 ? (1 - t) / 0.15 : 1,
                    child: Transform.scale(
                      scale: 1.25 - 0.45 * go,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        decoration: BoxDecoration(
                          color: QuizColors.right,
                          borderRadius: AppRadius.circular(30),
                          boxShadow: [BoxShadow(color: QuizColors.right.withValues(alpha: 0.6), blurRadius: 18)],
                        ),
                        child: Text('+$points', style: quizText(24, bold: true).copyWith(color: Colors.white)),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
}

/// Una flecha rellena hacia arriba.
class _ArrowPainter extends CustomPainter {
  _ArrowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
        Path()
          ..moveTo(size.width / 2, 0)
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close(),
        Paint()..color = color,
      );

  @override
  bool shouldRepaint(_ArrowPainter old) => old.color != color;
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
