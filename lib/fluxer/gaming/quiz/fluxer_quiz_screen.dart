// FluxerPlayer: la entrada de Fluxer Quiz, y su clasificación y estadísticas.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart';

import '../../../auth/repositories/user_repository.dart';
import '../../../preference/user_preferences.dart';
import '../../../ui/widgets/overlay_sheet.dart';
import '../../../util/platform_detection.dart';
import '../../fluxer_strings.dart';
import '../../hub/fluxer_hub_client.dart';
import '../../hub/fluxer_trouble.dart';
import '../../server_message/fluxer_server_message.dart';
import '../../widgets/fluxer_tile.dart';
import '../../widgets/fluxer_wizard_button.dart';
import '../fluxer_gaming.dart';
import '../fluxer_gaming_links.dart';
import '../fluxer_gaming_page.dart';
import 'fluxer_library_quiz.dart';
import 'fluxer_quiz.dart';
import 'fluxer_quiz_chart.dart';
import 'fluxer_quiz_play_screen.dart';
import 'fluxer_quiz_podium.dart';
import 'fluxer_quiz_widgets.dart';

/// Reto de hoy, partida libre y lo demás.
class FluxerQuizScreen extends StatefulWidget {
  const FluxerQuizScreen({super.key});

  static const route = '/fluxer/quiz';

  @override
  State<FluxerQuizScreen> createState() => _FluxerQuizScreenState();
}

class _FluxerQuizScreenState extends State<FluxerQuizScreen> {
  final _prefs = GetIt.instance<UserPreferences>();
  late Future<QuizHome> _home = FluxerQuiz.home();
  late Future<QuizRanking> _podium = FluxerQuiz.ranking(QuizPeriod.week);
  QuizCategory? _category;
  int? _difficulty;
  bool _starting = false;

  void _reload() => setState(() {
    _home = FluxerQuiz.home();
    _podium = FluxerQuiz.ranking(QuizPeriod.week);
    _category = null;
  });

  Future<void> _play(Future<QuizSource> Function() start, {bool daily = false}) async {
    if (_starting) return;
    setState(() => _starting = true);
    final s = FluxerStrings.of(context);
    try {
      var again = true;
      while (again && mounted) {
        final source = await start();
        if (!mounted) return;
        again = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => FluxerQuizPlayScreen(source: source))) ?? false;
      }
    } on FluxerHubMessage catch (e) {
      showFluxerServerMessage(text: e.message ?? await FluxerTrouble.message(s, s.quizFailed));
    }
    if (!mounted) return;
    setState(() => _starting = false);
    _reload();
    if (!daily) return;
    // Tras su primer reto, si quiere salir en la clasificación.
    try {
      final home = await _home;
      if (!mounted || home.dailyStatus != QuizDailyStatus.done || home.asked || _prefs.get(FluxerQuiz.nameAsked)) return;
      await _prefs.set(FluxerQuiz.nameAsked, true);
      await _editName(home);
    } on FluxerHubMessage {
      // La pantalla ya enseña el fallo.
    }
  }

  Future<void> _editName(QuizHome home) async {
    final saved = await showFocusRestoringDialog<bool>(
      context: context,
      builder: (_) => _NameDialog(name: home.name),
    );
    if (saved == true && mounted) _reload();
  }

  void _open(Widget page) => unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)));

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _home,
    builder: (context, snapshot) => FluxerGamingPage(
      title: FluxerStrings.of(context).quiz,
      ready: snapshot.connectionState == ConnectionState.done,
      builder: (_, size) => QuizLoader(future: _home, onRetry: _reload, builder: (home) => _content(home, size)),
    ),
  );

  // Con sitio, el podio a la derecha; en el móvil, debajo de los modos.
  Widget _content(QuizHome home, FluxerPageSize size) {
    final s = FluxerStrings.of(context);
    final k = size.s;
    final podium = _podiumPanel(home, s, size);
    final actions = [
      _Action(Icons.bar_chart_rounded, s.quizStats, () => _open(const FluxerQuizStatsScreen()), end: Icons.chevron_right_rounded),
      _Action(
        Icons.person_outline_rounded,
        home.public && home.name != null
            ? (size.wide ? s.quizNameShort(home.name!) : s.quizNameIs(home.name!))
            : (size.wide ? s.quizNameNoneShort : s.quizNameNone),
        () => unawaited(_editName(home)),
        end: Icons.edit_outlined,
      ),
      if (!PlatformDetection.useMobileUi)
        _Action(_prefs.get(FluxerQuiz.releasePicks) ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, s.quizReleasePicks, () async {
          await _prefs.set(FluxerQuiz.releasePicks, !_prefs.get(FluxerQuiz.releasePicks));
          if (mounted) setState(() {});
        }),
    ];
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _daily(home, s, size),
        if (home.hasFree) ...[SizedBox(height: 14 * k), _free(home, s, size)],
        if (FluxerGaming.enabled) ...[
          SizedBox(height: 14 * k),
          LayoutBuilder(builder: (_, box) => FluxerGamingLinks(width: box.maxWidth, scale: k, fromQuiz: true, low: size.wide)),
        ],
        if (!size.wide) ...[SizedBox(height: 14 * k), podium],
        SizedBox(height: 14 * k),
        // Con sitio, siempre en una línea.
        if (size.wide)
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(spacing: 10 * k, children: actions),
          )
        else
          Wrap(spacing: 10, runSpacing: 10, children: actions),
        SizedBox(height: 10 * k),
        Text(s.quizSource, style: quizText(11, alpha: 0.5)),
      ],
    );
    final padding = EdgeInsets.fromLTRB(size.side, 14 * k, size.side, 32 * k);
    if (!size.wide) return SingleChildScrollView(padding: padding, child: main);
    return Padding(
      padding: EdgeInsets.fromLTRB(size.side, 0, size.side, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 22 * k,
        children: [
          Expanded(
            flex: 62,
            child: SingleChildScrollView(
              padding: EdgeInsets.only(top: 14 * k, bottom: 14 * k),
              child: main,
            ),
          ),
          Expanded(
            flex: 38,
            child: Padding(
              padding: EdgeInsets.only(top: 14 * k, bottom: 18 * k),
              child: podium,
            ),
          ),
        ],
      ),
    );
  }

  /// Los tres primeros de la semana y, debajo, la clasificación completa.
  Widget _podiumPanel(QuizHome home, FluxerStrings s, FluxerPageSize size) {
    final k = size.s;
    final button = Center(
      child: _Action(Icons.leaderboard_outlined, s.quizRanking, () => _open(FluxerQuizRankingScreen(listed: home.public)), end: Icons.chevron_right_rounded),
    );
    final podium = FutureBuilder<QuizRanking>(
      future: _podium,
      builder: (context, snapshot) {
        final rows = snapshot.data?.rows;
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        // Sin datos o sin nadie, un aviso y el botón.
        if (rows == null || rows.isEmpty) {
          return Center(
            child: Text(rows == null ? s.quizFailed : s.quizNoRanking, textAlign: TextAlign.center, style: quizText(15, alpha: 0.75)),
          );
        }
        return LayoutBuilder(
          builder: (context, box) => QuizPodium(rows: rows, width: box.maxWidth, height: box.maxHeight),
        );
      },
    );
    return _Panel(
      size: size,
      child: Column(
        mainAxisSize: size.wide ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12 * k,
        children: [
          Text(s.quizPodiumTitle, style: quizText(math.max(15, 18 * k), bold: true)),
          if (size.wide) Expanded(child: podium) else SizedBox(height: math.min(320.0, size.width * 0.75), child: podium),
          button,
        ],
      ),
    );
  }

  Widget _daily(QuizHome home, FluxerStrings s, FluxerPageSize size) {
    final k = size.s;
    final total = home.dailyTotal;
    final game = home.dailyGame;
    final done = home.dailyStatus == QuizDailyStatus.done;
    final playing = home.dailyStatus == QuizDailyStatus.playing;
    final body = math.max(13.0, 16 * k);
    final update = home.dailyUpdate && !done;
    final button = total == null || done || update
        ? null
        : _PlayButton(
            key: const ValueKey('quiz-daily'),
            label: playing ? s.quizResume : s.quizPlay,
            size: size,
            autofocus: true,
            onPressed: _starting ? null : () => unawaited(_play(() async => QuizHubSource(await FluxerQuiz.startDaily()), daily: true)),
          );
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6 * k,
      children: [
        Text(s.quizDaily, style: quizText(22 * k, bold: true)),
        if (done && game != null) Text(_points(s, game.score), style: quizText(30 * k, bold: true).copyWith(height: 1.15)),
        Text(
          total == null
              ? s.quizNoDaily
              : update
              ? s.quizDailyUpdate
              : done
              ? s.quizDailyDone
              : playing
              ? s.quizDailyPlaying
              : s.quizDailyHint(total),
          style: quizText(body, alpha: 0.8),
        ),
      ],
    );
    // Lo acertado; sin terminar, lo que lleva; sin empezar, el trofeo.
    final ring = _Ring(
      size: (size.wide ? 92 : 104) * k,
      part: game == null || game.total == 0 ? null : (done ? game.correct : game.answered) / game.total,
      child: game == null || game.total == 0
          ? Icon(Icons.emoji_events_rounded, size: 52 * k, color: const Color(0xFFFFC83C))
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${done ? game.correct : game.answered}/${game.total}', style: quizText(21 * k, bold: true).copyWith(height: 1.1)),
                if (done) Text(s.quizCorrect, style: quizText(math.max(10, 12 * k), alpha: 0.8)),
              ],
            ),
    );
    return _Panel(
      size: size,
      strong: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            spacing: 22 * k,
            children: [
              if (size.wide) ring,
              Expanded(child: text),
              if (size.wide) ?button else ring,
            ],
          ),
          if (!size.wide) ?button,
        ],
      ),
    );
  }

  String _points(FluxerStrings s, int n) => s.quizPoints(n).replaceFirst('$n', MaterialLocalizations.of(context).formatDecimal(n));

  Widget _free(QuizHome home, FluxerStrings s, FluxerPageSize size) {
    final k = size.s;
    final wide = size.wide;
    final can = home.canPlay(category: _category, difficulty: _difficulty);
    final dailyOpen = home.dailyTotal != null && home.dailyStatus != QuizDailyStatus.done;

    // Lo que se elige antes de jugar: su nombre y las opciones.
    Widget options(String label, List<Widget> choices) {
      final name = Text(label, style: quizText(math.max(12, 14 * k), alpha: 0.65));
      final all = Wrap(spacing: wide ? 8 * k : 8, runSpacing: wide ? 7 * k : 8, children: choices);
      return wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: math.max(68, 88 * k), child: Padding(padding: EdgeInsets.only(top: 7 * k), child: name)),
                Expanded(child: all),
              ],
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [name, all]);
    }

    final title = [
      Text(s.quizFree, style: quizText(22 * k, bold: true)),
      Text(s.quizFreeHint(home.freeQuestions, mixed: _category == null), style: quizText(math.max(12, 14 * k), alpha: 0.65)),
    ];
    final choices = [
        options(s.quizCategory, [
          for (final c in [null, ...home.categories])
            QuizChoice(
              option: true,
              scale: wide ? math.max(0.82, 0.94 * k) : 1,
              label: c?.name ?? s.quizAllCategories,
              leading: Icon(quizIcon(c?.name), size: 17, color: AppColorScheme.onSurface.withValues(alpha: 0.75)),
              selected: _category == c,
              onPressed: home.canPlay(category: c) ? () => setState(() => _category = c) : null,
            ),
        ]),
        options(s.quizLevel, [
          for (final d in const [null, 1, 2, 3])
            QuizChoice(
              option: true,
              scale: wide ? math.max(0.82, 0.94 * k) : 1,
              label: d == null ? s.quizAnyDifficulty : s.quizDifficulty(d),
              leading: d == null ? null : QuizLevel(d),
              selected: _difficulty == d,
              onPressed: home.canPlay(category: _category, difficulty: d) ? () => setState(() => _difficulty = d) : null,
            ),
        ]),
        if (!can) Text(s.quizNotEnough, style: quizText(math.max(12, 14 * k), alpha: 0.75)),
    ];
    final play = _PlayButton(
      key: const ValueKey('quiz-free'),
      label: s.quizPlay,
      size: size,
      low: true,
      autofocus: !dailyOpen,
      onPressed: !can || _starting
          ? null
          : () {
              final (category, difficulty) = (_category?.id, _difficulty);
              unawaited(_play(
                // Con una categoría elegida, solo las del Hub: las otras no la tienen.
                () => category == null && GetIt.instance.isRegistered<MediaServerClient>()
                    ? FluxerMixedQuiz.start(GetIt.instance<MediaServerClient>(), s, count: home.freeQuestions, difficulty: difficulty)
                    : FluxerQuiz.startFree(category: category, difficulty: difficulty).then(QuizHubSource.new),
              ));
            },
    );
    if (!wide) {
      return _Panel(
        size: size,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [Wrap(spacing: 12, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: title), ...choices, play],
        ),
      );
    }
    return _Panel(
      size: size,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10 * k,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: title),
          ...choices,
          play,
        ],
      ),
    );
  }
}

/// El recuadro de cada modo; [strong], con más color.
class _Panel extends StatelessWidget {
  const _Panel({required this.size, required this.child, this.strong = false});

  final FluxerPageSize size;
  final Widget child;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final accent = AppColorScheme.accent;
    Color tint(double alpha) => Color.alphaBlend(accent.withValues(alpha: alpha), AppColorScheme.background);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 22 * size.s, vertical: 16 * size.s),
      decoration: BoxDecoration(
        borderRadius: AppRadius.circular(16 * size.s),
        border: Border.all(color: accent.withValues(alpha: strong ? 0.4 : 0.25)),
        gradient: LinearGradient(colors: strong ? [tint(0.34), tint(0.07)] : [tint(0.12), tint(0.05)]),
      ),
      child: child,
    );
  }
}

/// «Jugar»: lo único relleno de la pantalla.
class _PlayButton extends StatelessWidget {
  const _PlayButton({super.key, required this.label, required this.size, required this.onPressed, this.autofocus = false, this.low = false});

  final String label;
  final FluxerPageSize size;

  /// A todo el ancho y más bajo, si hay sitio para columnas.
  final bool low;
  final VoidCallback? onPressed;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final k = size.s;
    final on = AppColorScheme.onAccent;
    return QuizPressable(
      onPressed: onPressed,
      autofocus: autofocus,
      builder: (focused, hovered) => Container(
        width: size.wide && !low ? 190 * k : double.infinity,
        height: size.wide ? (low ? 46 : 66) * k : 60,
        decoration: BoxDecoration(
          color: focused || hovered ? Color.lerp(AppColorScheme.accent, Colors.white, 0.12) : AppColorScheme.accent,
          borderRadius: AppRadius.circular(14),
          border: Border.all(color: focused ? AppColorScheme.onBackground : Colors.transparent, width: 3),
          boxShadow: [if (focused) BoxShadow(color: AppColorScheme.accent.withValues(alpha: 0.55), blurRadius: 22, spreadRadius: 1)],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            spacing: 8,
            children: [
              Icon(Icons.play_arrow_rounded, size: size.wide ? (low ? 26 : 36) * k : 32, color: on),
              Text(label, style: TextStyle(color: on, fontSize: size.wide ? (low ? 18 : 23) * k : 20, fontWeight: FontWeight.w700)),
              SizedBox(width: 10 * k),
            ],
          ),
        ),
      ),
    );
  }
}

/// Un aro con lo que lleva; sin [part], solo su contenido en un círculo.
class _Ring extends StatelessWidget {
  const _Ring({required this.size, required this.part, required this.child});

  final double size;
  final double? part;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      fit: StackFit.expand,
      children: [
        CircularProgressIndicator(
          value: part ?? 0,
          strokeWidth: size * 0.075,
          strokeCap: StrokeCap.round,
          color: const Color(0xFFFFC83C),
          backgroundColor: AppColorScheme.onBackground.withValues(alpha: 0.15),
        ),
        Center(child: child),
      ],
    ),
  );
}

/// Los botones de abajo.
class _Action extends StatelessWidget {
  const _Action(this.icon, this.label, this.onPressed, {this.end});

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  /// Al final: una flecha si abre otra pantalla, un lápiz si se cambia.
  final IconData? end;

  @override
  Widget build(BuildContext context) => QuizPressable(
    onPressed: onPressed,
    builder: (focused, hovered) {
      final on = AppColorScheme.onBackground;
      return Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: on.withValues(alpha: focused || hovered ? 0.2 : 0.1),
          borderRadius: AppRadius.circular(10),
          border: Border.all(color: focused ? on : on.withValues(alpha: 0.22), width: 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Icon(icon, size: 20, color: on),
            Flexible(
              child: Text(label, style: quizText(14).copyWith(fontWeight: FontWeight.w600)),
            ),
            if (end != null) Icon(end, size: 18, color: on.withValues(alpha: 0.7)),
          ],
        ),
      );
    },
  );
}

/// Con qué nombre sale en la clasificación: el suyo de la app, si no ha
/// elegido otro, y un botón para cambiarlo.
class _NameDialog extends StatefulWidget {
  const _NameDialog({this.name});

  /// El que ya eligió.
  final String? name;

  /// El de la app, si vale para la clasificación (un correo, por ejemplo, no).
  static String? get _userName {
    final getIt = GetIt.instance;
    final name = getIt.isRegistered<UserRepository>() ? getIt<UserRepository>().currentUser?.name.trim() : null;
    return name != null && RegExp(r'^[\p{L}\p{N} ._-]{3,20}$', unicode: true).hasMatch(name) ? name : null;
  }

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.name ?? _NameDialog._userName);
  late bool _editing = _name.text.isEmpty;
  final _field = FocusNode(debugLabel: 'quizName');
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _field.dispose();
    super.dispose();
  }

  void _edit() {
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _field.requestFocus();
    });
  }

  Future<void> _save({required bool public}) async {
    if (_busy) return;
    final s = FluxerStrings.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final name = public ? _name.text.trim() : widget.name;
      await FluxerQuiz.saveProfile(name: name, public: public);
      if (mounted) Navigator.of(context).pop(true);
    } on FluxerHubMessage catch (e) {
      final error = e.message ?? await FluxerTrouble.message(s, s.quizFailed);
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error;
        });
        // El Hub no admite ese nombre (o ya lo tiene otro): a cambiarlo.
        if (e.message != null) _edit();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return AlertDialog(
      backgroundColor: AppColorScheme.surface,
      title: Text(s.quizName),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (!_editing) Text(_name.text, textAlign: TextAlign.center, style: quizText(24, bold: true)),
          Text(s.quizNameHint),
          if (_editing)
            FluxerTvTextFieldEscape(
              enabled: PlatformDetection.isTV,
              child: TextField(
                controller: _name,
                focusNode: _field,
                maxLength: 20,
                autofocus: true,
                decoration: InputDecoration(errorText: _error, errorMaxLines: 3),
                onSubmitted: (_) => unawaited(_save(public: true)),
              ),
            ),
          FluxerWizardButton(
            label: s.quizNameSave,
            filled: true,
            expand: true,
            autofocus: !_editing,
            onPressed: _busy ? null : () => unawaited(_save(public: true)),
          ),
          if (!_editing && _error != null) Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: QuizColors.wrong)),
          if (!_editing)
            Align(
              child: FluxerWizardButton(label: s.quizNameChange, onPressed: _busy ? null : _edit),
            ),
          Align(
            child: FluxerWizardButton(
              label: s.quizNameHide,
              onPressed: _busy ? null : () => unawaited(_save(public: false)),
            ),
          ),
        ],
      ),
    );
  }
}

class FluxerQuizRankingScreen extends StatefulWidget {
  const FluxerQuizRankingScreen({super.key, this.listed = true});

  static const route = '${FluxerQuizScreen.route}/ranking';

  /// Si él sale en la clasificación; si no, se avisa.
  final bool listed;

  @override
  State<FluxerQuizRankingScreen> createState() => _FluxerQuizRankingScreenState();
}

class _FluxerQuizRankingScreenState extends State<FluxerQuizRankingScreen> {
  var _period = QuizPeriod.week;
  late Future<QuizRanking> _ranking = FluxerQuiz.ranking(_period);

  void _show(QuizPeriod period) => setState(() {
    _period = period;
    _ranking = FluxerQuiz.ranking(period);
  });

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return QuizSubpage(
      title: s.quizRanking,
      header: Wrap(
        spacing: 8,
        children: [
          for (final p in QuizPeriod.values)
            QuizChoice(
              label: switch (p) {
                QuizPeriod.week => s.quizWeek,
                QuizPeriod.month => s.quizMonth,
                QuizPeriod.all => s.quizAllTime,
              },
              selected: _period == p,
              autofocus: p == QuizPeriod.week,
              onPressed: () => _show(p),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _list()),
          const SizedBox(height: 12),
          // Los detalles, para quien los quiera.
          Center(
            child: _Action(
              Icons.bar_chart_rounded,
              s.quizStats,
              () => unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FluxerQuizStatsScreen()))),
              end: Icons.chevron_right_rounded,
            ),
          ),
        ],
      ),
    );
  }

  Widget _list() {
    final s = FluxerStrings.of(context);
    return QuizLoader(
        future: _ranking,
        onRetry: () => _show(_period),
        builder: (ranking) {
          final me = ranking.me;
          final rows = [...ranking.rows, if (me != null && !ranking.rows.any((r) => r.me)) me];
          final rest = [for (final r in rows) if (r.position > 3) r];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.listed) Text(s.quizNotListed, style: quizText(14, alpha: 0.75)),
              if (rows.isEmpty) Text(s.quizNoRanking, style: quizText(16)),
              if (rows.isNotEmpty)
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => Align(
                      // Sin nadie más debajo, en el centro.
                      alignment: rest.isEmpty ? Alignment.center : Alignment.topCenter,
                      child: ListView(
                        shrinkWrap: rest.isEmpty,
                        children: [
                          QuizPodium(
                            rows: ranking.rows,
                            width: box.maxWidth,
                            // Con más gente, que se vea que la lista sigue.
                            height: QuizPodium.heightFor(box.maxWidth, box.maxHeight - (rest.isEmpty ? 0 : 76)),
                          ),
                          if (rest.isNotEmpty) const SizedBox(height: 12),
                          for (final row in rest) _RankRow(row),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
  }
}

/// Se puede enfocar para bajar por la lista con el mando.
class _RankRow extends StatelessWidget {
  const _RankRow(this.row);

  final QuizRank row;

  @override
  Widget build(BuildContext context) => Focus(
    child: Builder(
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: row.me ? AppColorScheme.accent.withValues(alpha: 0.25) : null,
          borderRadius: AppRadius.circular(8),
          border: Border.all(color: Focus.of(context).hasFocus ? AppColorScheme.onBackground : Colors.transparent),
        ),
        child: Row(
          children: [
            SizedBox(width: 48, child: Text('${row.position}', style: quizText(16, bold: true))),
            QuizWornBadge(row, size: 19, child: QuizAvatar(row, size: 38)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(row.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: quizText(16, bold: row.me)),
                  if (row.title case final title?)
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: quizText(13, alpha: 0.7).copyWith(fontStyle: FontStyle.italic),
                    ),
                ],
              ),
            ),
            Text(FluxerStrings.of(context).quizPoints(row.score), style: quizText(16)),
          ],
        ),
      ),
    ),
  );
}

class FluxerQuizStatsScreen extends StatefulWidget {
  const FluxerQuizStatsScreen({super.key});

  @override
  State<FluxerQuizStatsScreen> createState() => _FluxerQuizStatsScreenState();
}

class _FluxerQuizStatsScreenState extends State<FluxerQuizStatsScreen> {
  late Future<QuizStats> _stats = FluxerQuiz.stats();

  static String _hits(int correct, int answered) => answered == 0 ? '—' : '$correct / $answered (${(100 * correct / answered).round()} %)';

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    Widget line(String label, String value) => Focus(
      child: Builder(
        builder: (context) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: AppRadius.circular(8),
            border: Border.all(color: Focus.of(context).hasFocus ? AppColorScheme.onBackground : Colors.transparent),
          ),
          child: Row(
            children: [
              Expanded(child: Text(label, style: quizText(16, alpha: 0.75))),
              Text(value, style: quizText(16, bold: true)),
            ],
          ),
        ),
      ),
    );
    return QuizSubpage(
      title: s.quizStats,
      child: QuizLoader(
        future: _stats,
        onRetry: () => setState(() {
          _stats = FluxerQuiz.stats();
        }),
        builder: (d) => ListView(
          children: [
            if (d.recent case final recent?) QuizChart(recent),
            line(s.quizGames, '${d.games}'),
            line(s.quizDailies, '${d.daily}'),
            line(s.quizPerfect, '${d.perfect}'),
            line(s.quizBestScore, '${d.bestScore}'),
            line(s.quizBestStreak, '${d.bestStreak}'),
            line(s.quizCorrect, _hits(d.correct, d.answered)),
            if (d.correct > 0) line(s.quizAverage, '${(d.average.inMilliseconds / 1000).toStringAsFixed(1)} s'),
            for (final c in d.categories) line(c.name, _hits(c.correct, c.answered)),
          ],
        ),
      ),
    );
  }
}
