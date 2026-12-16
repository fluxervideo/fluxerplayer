// FluxerPlayer: la entrada de Fluxer Quiz, y su clasificación y estadísticas.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../auth/repositories/user_repository.dart';
import '../../../preference/user_preferences.dart';
import '../../../ui/widgets/overlay_sheet.dart';
import '../../../util/platform_detection.dart';
import '../../fluxer_strings.dart';
import '../../hub/fluxer_hub_client.dart';
import '../../server_message/fluxer_server_message.dart';
import '../../widgets/fluxer_tile.dart';
import '../../widgets/fluxer_wizard_button.dart';
import '../fluxer_gaming_page.dart';
import 'fluxer_quiz.dart';
import 'fluxer_quiz_play_screen.dart';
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
  QuizCategory? _category;
  int? _difficulty;
  bool _starting = false;

  void _reload() => setState(() {
    _home = FluxerQuiz.home();
    _category = null;
  });

  Future<void> _play(Future<QuizGame> Function() start, {bool daily = false}) async {
    if (_starting) return;
    setState(() => _starting = true);
    final s = FluxerStrings.of(context);
    try {
      var again = true;
      while (again && mounted) {
        final game = await start();
        if (!mounted) return;
        again = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => FluxerQuizPlayScreen(game: game))) ?? false;
      }
    } on FluxerHubMessage catch (e) {
      showFluxerServerMessage(text: e.message ?? s.quizFailed);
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
      builder: (_, size) => QuizLoader(future: _home, onRetry: _reload, builder: (home) => _content(home, size.side)),
    ),
  );

  Widget _content(QuizHome home, double side) {
    final s = FluxerStrings.of(context);
    final phone = PlatformDetection.useMobileUi;
    final daily = _daily(home, s);
    final free = home.hasFree ? _free(home, s) : null;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(side, 16, side, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          if (phone || free == null) ...[
            daily,
            ?free,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                Expanded(flex: 2, child: daily),
                Expanded(flex: 3, child: free),
              ],
            ),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              QuizChoice(
                label: s.quizRanking,
                selected: false,
                onPressed: () => _open(FluxerQuizRankingScreen(listed: home.public)),
              ),
              QuizChoice(label: s.quizStats, selected: false, onPressed: () => _open(const FluxerQuizStatsScreen())),
              QuizChoice(
                label: home.public && home.name != null ? s.quizNameIs(home.name!) : s.quizNameNone,
                selected: false,
                onPressed: () => unawaited(_editName(home)),
              ),
              if (!phone)
                QuizChoice(
                  label: s.quizReleasePicks,
                  selected: _prefs.get(FluxerQuiz.releasePicks),
                  onPressed: () async {
                    await _prefs.set(FluxerQuiz.releasePicks, !_prefs.get(FluxerQuiz.releasePicks));
                    if (mounted) setState(() {});
                  },
                ),
            ],
          ),
          Text(s.quizSource, style: quizText(11, alpha: 0.5)),
        ],
      ),
    );
  }

  Widget _daily(QuizHome home, FluxerStrings s) {
    final total = home.dailyTotal;
    final game = home.dailyGame;
    final playing = home.dailyStatus == QuizDailyStatus.playing;
    return QuizPanel(
      title: s.quizDaily,
      children: [
        if (total == null)
          Text(s.quizNoDaily, style: quizText(14, alpha: 0.75))
        else if (home.dailyStatus == QuizDailyStatus.done) ...[
          if (game != null) Text('${s.quizPoints(game.score)} · ${s.quizHits(game.correct, game.total)}', style: quizText(18, bold: true)),
          Text(s.quizDailyDone, style: quizText(14, alpha: 0.75)),
        ] else ...[
          Text(playing ? s.quizDailyPlaying : s.quizDailyHint(total), style: quizText(14, alpha: 0.75)),
          FluxerWizardButton(
            key: const ValueKey('quiz-daily'),
            label: playing ? s.quizResume : s.quizPlay,
            filled: true,
            autofocus: true,
            onPressed: _starting ? null : () => unawaited(_play(FluxerQuiz.startDaily, daily: true)),
          ),
        ],
      ],
    );
  }

  Widget _free(QuizHome home, FluxerStrings s) {
    final can = home.canPlay(category: _category, difficulty: _difficulty);
    final dailyOpen = home.dailyTotal != null && home.dailyStatus != QuizDailyStatus.done;
    return QuizPanel(
      title: s.quizFree,
      children: [
        Text(s.quizFreeHint(home.freeQuestions), style: quizText(14, alpha: 0.75)),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in [null, ...home.categories])
              QuizChoice(
                label: c?.name ?? s.quizAllCategories,
                selected: _category == c,
                onPressed: home.canPlay(category: c) ? () => setState(() => _category = c) : null,
              ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final d in const [null, 1, 2, 3])
              QuizChoice(
                label: d == null ? s.quizAnyDifficulty : s.quizDifficulty(d),
                selected: _difficulty == d,
                onPressed: home.canPlay(category: _category, difficulty: d) ? () => setState(() => _difficulty = d) : null,
              ),
          ],
        ),
        if (!can) Text(s.quizNotEnough, style: quizText(14, alpha: 0.75)),
        FluxerWizardButton(
          key: const ValueKey('quiz-free'),
          label: s.quizPlay,
          filled: true,
          autofocus: !dailyOpen,
          onPressed: !can || _starting
              ? null
              : () {
                  final (category, difficulty) = (_category?.id, _difficulty);
                  unawaited(_play(() => FluxerQuiz.startFree(category: category, difficulty: difficulty)));
                },
        ),
      ],
    );
  }
}

/// Con qué nombre sale en la clasificación, o si no quiere salir.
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
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message ?? s.quizFailed;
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
      child: QuizLoader(
        future: _ranking,
        onRetry: () => _show(_period),
        builder: (ranking) {
          final me = ranking.me;
          final rows = [...ranking.rows, if (me != null && !ranking.rows.any((r) => r.me)) me];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.listed) Text(s.quizNotListed, style: quizText(14, alpha: 0.75)),
              if (rows.isEmpty) Text(s.quizNoRanking, style: quizText(16)),
              Expanded(
                child: ListView.builder(itemCount: rows.length, itemBuilder: (_, i) => _RankRow(rows[i])),
              ),
            ],
          );
        },
      ),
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
            Expanded(
              child: Text(
                row.name,
                overflow: TextOverflow.ellipsis,
                style: quizText(16, bold: row.me),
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

  static const route = '${FluxerQuizScreen.route}/stats';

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
