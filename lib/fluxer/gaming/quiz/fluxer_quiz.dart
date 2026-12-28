// FluxerPlayer: Fluxer Quiz. Las preguntas, el tiempo y los puntos los lleva
// el Hub; aquí, lo que manda y cómo se le pide.

import 'package:flutter/foundation.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../hub/fluxer_hub_client.dart';

typedef QuizJson = Map<String, dynamic>;

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
QuizJson _map(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};
List<QuizJson> _list(Object? v) => v is List ? [for (final m in v.whereType<Map>()) m.cast<String, dynamic>()] : const [];

enum QuizPeriod { week, month, all }

enum QuizDailyStatus { fresh, playing, done }

/// Cómo va una partida.
class QuizGame {
  QuizGame(QuizJson j)
      : id = _int(j['id']),
        daily = j['mode'] == 'daily',
        total = _int(j['total']),
        answered = _int(j['answered']),
        correct = _int(j['correct']),
        score = _int(j['score']),
        streak = _int(j['streak']),
        bestStreak = _int(j['best_streak']),
        perfectBonus = _int(j['perfect_bonus']),
        finished = j['finished'] == true;

  final int id, total, answered, correct, score, streak, bestStreak;

  /// Los puntos de más por no fallar ninguna, ya sumados en [score].
  final int perfectBonus;
  final bool daily, finished;
}

/// Las preguntas que hace la app con las fichas del servidor.
enum QuizKind { theme, image, pixels, tiles, episode, synopsis, year, started, director, cast, absent, first, common, character, fact, mine }

class QuizQuestion {
  QuizQuestion(QuizJson j)
      : id = _int(j['id']),
        kind = QuizKind.values.asNameMap()[j['kind']],
        sound = j['sound'] as String?,
        audioUrl = j['audio_url'] as String?,
        reveal = switch (j['reveal']) {
          'pixels' => QuizKind.pixels,
          'tiles' => QuizKind.tiles,
          _ => null,
        },
        detail = j['detail'] as String?,
        photos = [for (final i in j['photos'] as List? ?? const []) '$i'],
        answerImages = [for (final i in j['answer_images'] as List? ?? const []) i as String?],
        number = _int(j['number']),
        total = _int(j['total']),
        difficulty = _int(j['difficulty']),
        text = '${j['text'] ?? ''}',
        imageUrl = j['image_url'] as String?,
        category = j['category'] as String?,
        answers = [for (final a in j['answers'] as List? ?? const []) '$a'],
        limit = Duration(seconds: _int(j['seconds'])),
        left = Duration(milliseconds: _int(j['left_ms']));

  final int id;

  /// Por dónde va la partida.
  int number, total;

  /// Null: una del Hub.
  final QuizKind? kind;

  /// La serie de la que suena la sintonía.
  final String? sound;

  /// El sonido subido al Hub, en las del reto.
  final String? audioUrl;

  /// En las del Hub, si la imagen se va destapando (pixels o tiles).
  final QuizKind? reveal;

  /// La imagen se va destapando: cómo.
  QuizKind? get cover => kind == QuizKind.pixels || kind == QuizKind.tiles ? kind : reveal;

  bool get hasSound => sound != null || audioUrl != null;

  /// Debajo de la pregunta: la sinopsis.
  final String? detail;

  /// Los actores por los que se pregunta.
  final List<String> photos;

  /// La foto de cada respuesta, si las hay.
  final List<String?> answerImages;

  /// 1 fácil, 2 normal, 3 difícil.
  final int difficulty;
  final String text;
  final String? imageUrl, category;
  final List<String> answers;

  /// Solo dos respuestas, a izquierda y derecha: vale la mitad.
  bool get duel => answers.length == 2;
  final Duration limit, left;
}

class QuizResult {
  QuizResult(QuizJson j)
      : correct = j['correct'] == true,
        rightChoice = _int(j['correct_choice']),
        points = _int(j['points']),
        explanation = j['explanation'] as String?,
        lost = false;

  /// Se ha perdido el Hub al responder una suya: ni bien ni mal, no cuenta.
  QuizResult.lost()
      : correct = false,
        rightChoice = -1,
        points = 0,
        explanation = null,
        lost = true;

  final bool correct, lost;
  final int rightChoice, points;
  final String? explanation;
}

/// Un logro o avatar ganado al acabar.
class QuizReward {
  QuizReward(QuizJson j)
      : name = '${j['name'] ?? ''}',
        avatar = j['type'] == 'avatar',
        imageUrl = j['image_url'] as String?;

  final String name;
  final bool avatar;
  final String? imageUrl;
}

class QuizCategory {
  QuizCategory(QuizJson j)
      : id = _int(j['id']),
        name = '${j['name']}',
        _total = _int(j['total']),
        _byDifficulty = _counts(j['by_difficulty']);

  final int id;
  final String name;
  final int _total;
  final Map<int, int> _byDifficulty;

  int count(int? difficulty) => difficulty == null ? _total : _byDifficulty[difficulty] ?? 0;

  static Map<int, int> _counts(Object? v) => {for (final e in _map(v).entries) _int(e.key): _int(e.value)};
}

/// La pantalla de inicio del quiz.
class QuizHome {
  QuizHome(QuizJson j)
      : name = _map(j['profile'])['name'] as String?,
        public = _map(j['profile'])['public'] == true,
        asked = _map(j['profile'])['asked'] == true,
        dailyTotal = j['daily'] == null ? null : _int(_map(j['daily'])['total']),
        dailyStatus = switch (_map(j['daily'])['status']) {
          'playing' => QuizDailyStatus.playing,
          'done' => QuizDailyStatus.done,
          _ => QuizDailyStatus.fresh,
        },
        dailyGame = _map(j['daily'])['game'] is Map ? QuizGame(_map(_map(j['daily'])['game'])) : null,
        dailyUpdate = _map(j['daily'])['update'] == true,
        hasFree = j['free'] != null,
        freeQuestions = _int(_map(j['free'])['questions']),
        _min = _int(_map(j['free'])['min_questions']),
        _freeTotal = _int(_map(j['free'])['total']),
        _freeByDifficulty = QuizCategory._counts(_map(j['free'])['by_difficulty']),
        categories = [for (final c in _list(_map(j['free'])['categories'])) QuizCategory(c)];

  /// El nombre de la clasificación, si ya lo ha elegido.
  final String? name;
  final bool public;

  /// Ya tiene nombre.
  final bool asked;

  /// Null: hoy no hay reto.
  final int? dailyTotal;
  final QuizDailyStatus dailyStatus;
  final QuizGame? dailyGame;

  /// El reto de hoy lleva algo que esta versión no sabe enseñar.
  final bool dailyUpdate;

  final bool hasFree;
  final int freeQuestions, _min, _freeTotal;
  final Map<int, int> _freeByDifficulty;
  final List<QuizCategory> categories;

  /// ¿Hay bastantes preguntas así para una partida?
  bool canPlay({QuizCategory? category, int? difficulty}) {
    final count = category?.count(difficulty) ?? (difficulty == null ? _freeTotal : _freeByDifficulty[difficulty] ?? 0);
    return hasFree && count >= _min;
  }
}

class QuizRank {
  QuizRank(QuizJson j)
      : position = _int(j['position']),
        name = '${j['name']}',
        avatarUrl = j['avatar_url'] as String?,
        title = j['title'] as String?,
        badge = switch (j['badge']) {
          final Map b => (name: '${b['name']}', rarity: b['rarity'] as String?, imageUrl: b['image_url'] as String?, frameUrl: b['frame_url'] as String?),
          _ => null,
        },
        score = _int(j['score']),
        correct = _int(j['correct']),
        me = j['me'] == true;

  final int position, score, correct;
  final String name;

  /// El avatar que lleva puesto, si lleva uno.
  final String? avatarUrl;

  /// El título que ha elegido llevar, si lleva uno.
  final String? title;

  /// La medalla que lleva junto a su nombre, si lleva una.
  final ({String name, String? rarity, String? imageUrl, String? frameUrl})? badge;
  final bool me;
}

class QuizRanking {
  QuizRanking(QuizJson j)
      : rows = [for (final r in _list(j['rows'])) QuizRank(r)],
        me = j['me'] is Map ? QuizRank(_map(j['me'])) : null;

  final List<QuizRank> rows;

  /// Mi puesto; null si no salgo.
  final QuizRank? me;
}

/// Un día del gráfico de «Mis estadísticas». Sin [played], no jugó el reto.
typedef QuizDay = ({DateTime date, bool played, int score, int correct, int total});

/// El reto diario de los últimos días, hasta hoy (el del Hub), con los que no jugó.
class QuizRecent {
  const QuizRecent(this.days);

  static QuizRecent? parse(Object? json) {
    final j = _map(json);
    final today = DateTime.tryParse('${j['today']}');
    final scores = {for (final d in _list(j['scores'])) '${d['date']}': d};
    // Un Hub de antes no lo manda; sin haber jugado, no hay nada que enseñar.
    if (today == null || scores.isEmpty) return null;
    return QuizRecent([
      for (var i = _int(j['days']) - 1; i >= 0; i--)
        if (DateTime.utc(today.year, today.month, today.day - i) case final date)
          if (scores[date.toIso8601String().substring(0, 10)] case final d)
            (date: date, played: d != null, score: _int(d?['score']), correct: _int(d?['correct']), total: _int(d?['total'])),
    ]);
  }

  final List<QuizDay> days;
}

class QuizStats {
  QuizStats(QuizJson j)
      : games = _int(j['games']),
        daily = _int(j['daily']),
        perfect = _int(j['perfect']),
        bestScore = _int(j['best_score']),
        answered = _int(j['answered']),
        correct = _int(j['correct']),
        bestStreak = _int(j['best_streak']),
        average = Duration(milliseconds: _int(j['avg_ms'])),
        categories = [for (final c in _list(j['categories'])) (name: '${c['name']}', answered: _int(c['answered']), correct: _int(c['correct']))],
        recent = QuizRecent.parse(j['recent']);

  final int games, daily, perfect, bestScore, answered, correct, bestStreak;
  final Duration average;
  final List<({String name, int answered, int correct})> categories;

  /// Null: sin gráfico.
  final QuizRecent? recent;
}

typedef QuizNext = ({QuizGame game, QuizQuestion? question, List<QuizReward> rewards});
typedef QuizAnswered = ({QuizGame game, QuizResult result, List<QuizReward> rewards});

/// De dónde salen las preguntas de una partida y quién lleva la cuenta.
abstract class QuizSource {
  QuizGame get game;

  /// La pregunta que toca; sin ella, se ha acabado.
  Future<QuizNext> next();

  /// [choice] null: se le ha acabado el tiempo.
  Future<QuizAnswered> answer(QuizQuestion question, int? choice, Duration took);

  /// La que toca no se puede enseñar (no carga): pone otra, si puede.
  bool replace() => false;
}

class QuizHubSource extends QuizSource {
  QuizHubSource(this.game);

  @override
  final QuizGame game;

  @override
  Future<QuizNext> next() => FluxerQuiz.next(game.id);

  @override
  Future<QuizAnswered> answer(QuizQuestion question, int? choice, Duration took) => FluxerQuiz.answer(game.id, question.id, choice, took);
}

/// Lo que se le pide al Hub. Todo lanza [FluxerHubMessage] si no se puede.
abstract final class FluxerQuiz {
  /// Con la cruceta, soltar la dirección ya elige.
  static final releasePicks = Preference<bool>(key: 'fluxer_quiz_release_picks', defaultValue: false);

  /// Si en este aparato ya se le ha preguntado por salir en la clasificación.
  static Preference<bool> get nameAsked => Preference<bool>(key: 'fluxer_quiz_name_asked_${FluxerHubClient.activeOwner}', defaultValue: false);

  /// Usuarios («servidor:usuario») a los que el Hub les enseña el quiz.
  static final available = ValueNotifier<Set<String>>(const {});

  static bool get offered => available.value.contains(FluxerHubClient.activeOwner);

  /// Con cada «me» del Hub.
  static void remember(String? owner, Object? on) {
    if (owner == null || available.value.contains(owner) == (on == true)) return;
    available.value = on == true ? {...available.value, owner} : ({...available.value}..remove(owner));
  }

  @visibleForTesting
  static Future<Map<String, dynamic>> Function(String method, String path, Map<String, dynamic>? data) send = FluxerHubClient.instance.quiz;

  static Future<QuizHome> home() async => QuizHome(await send('GET', '', null));

  static Future<QuizGame> startDaily() => _start({'mode': 'daily'});

  static Future<QuizGame> startFree({int? category, int? difficulty, int? questions}) =>
      _start({'mode': 'free', 'category_id': category, 'difficulty': difficulty, 'questions': ?questions});

  static Future<QuizGame> _start(QuizJson body) async => QuizGame(_map((await send('POST', '/games', body))['game']));

  /// La pregunta que toca (su tiempo empieza a contar); sin ella, se ha acabado.
  static Future<QuizNext> next(int game) async {
    final j = await send('POST', '/games/$game/next', null);
    return (
      game: QuizGame(_map(j['game'])),
      question: j['question'] is Map ? QuizQuestion(_map(j['question'])) : null,
      rewards: [for (final r in _list(j['rewards'])) QuizReward(r)],
    );
  }

  /// [choice] null: se le ha acabado el tiempo.
  static Future<QuizAnswered> answer(int game, int question, int? choice, Duration took) async {
    final j = await send('POST', '/games/$game/answer', {'question_id': question, 'choice': choice, 'ms': took.inMilliseconds});
    return (game: QuizGame(_map(j['game'])), result: QuizResult(j), rewards: [for (final r in _list(j['rewards'])) QuizReward(r)]);
  }

  static Future<QuizRanking> ranking(QuizPeriod period) async => QuizRanking(await send('GET', '/ranking?period=${period.name}', null));

  static Future<QuizStats> stats() async => QuizStats(await send('GET', '/stats', null));

  static Future<void> saveProfile({String? name, required bool public}) => send('PUT', '/profile', {'name': name, 'public': public});
}
