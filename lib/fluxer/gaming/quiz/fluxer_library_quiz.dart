// FluxerPlayer: las preguntas de Fluxer Quiz que se hacen aquí, en la app, para
// mezclar en la partida libre con las del Hub. Salen de las fichas del servidor:
// la sintonía de una serie, carteles (año, director, reparto), portadas
// tapadas, escenas, sinopsis y la serie que más ha visto. El Hub no se entera:
// no suman en la clasificación ni en las estadísticas.

import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:server_core/server_core.dart';

import '../../fluxer_strings.dart';
import '../../hub/fluxer_hub_client.dart';
import 'fluxer_quiz.dart';

/// Una película o serie del servidor, con lo que hace falta para preguntar.
class QuizTitle {
  QuizTitle(QuizJson j)
      : id = '${j['Id']}',
        name = '${j['Name'] ?? ''}'.trim(),
        // En Emby, las series solo traen la fecha de estreno.
        year = (j['ProductionYear'] as num?)?.toInt() ?? int.tryParse('${j['PremiereDate'] ?? ''}'.split('-').first),
        minutes = ((j['RunTimeTicks'] as num?)?.toInt() ?? 0) ~/ 600000000,
        tmdb = _tmdb(j['ProviderIds']),
        genres = {for (final g in j['Genres'] as List? ?? const []) '$g'},
        poster = j['ImageTags'] is Map ? (j['ImageTags'] as Map)['Primary'] as String? : null,
        backdrop = (j['BackdropImageTags'] as List?)?.firstOrNull as String?;

  final String id, name;
  final int? year;

  /// Lo que dura; 0, no se sabe.
  final int minutes;
  final String? tmdb, poster, backdrop;

  final Set<String> genres;

  List<String> directors = const [], cast = const [];

  /// Los del reparto que tienen foto.
  List<({String name, String id, String tag, String? role})> faces = const [];

  /// Los personajes del reparto, tenga foto o no quien los hace.
  List<String> roles = const [];
  String overview = '';

  /// Un capítulo con imagen, en las series.
  ({String id, String tag})? episode;

  /// La misma en otra biblioteca o idioma es la misma.
  String get key => tmdb ?? '${name.toLowerCase()}·$year';

  static String? _tmdb(Object? ids) => ids is! Map
      ? null
      : ids.entries.where((e) => '${e.key}'.toLowerCase() == 'tmdb' && '${e.value}'.isNotEmpty).map((e) => '${e.value}').firstOrNull;

  /// En nuestro alfabeto: lo escrito en japonés, coreano, ruso… no se pregunta,
  /// que ni se entiende ni todos los aparatos tienen las letras.
  static bool readable(String text) => !text.contains(RegExp(r'[^\u0000-\u024F\u0300-\u036F\u1E00-\u1EFF\u2000-\u214F]'));

  void readPeople(Object? all) {
    final people = [for (final p in (all as List? ?? const []).whereType<Map>()) if (readable('${p['Name']}')) p];
    List<String> of(String type) => [
          for (final p in people)
            if (p['Type'] == type && '${p['Name'] ?? ''}'.isNotEmpty) '${p['Name']}',
        ];
    directors = of('Director');
    cast = of('Actor');
    faces = [
      for (final p in people)
        if (p case {'Type': 'Actor', 'Name': final String name, 'Id': final Object id, 'PrimaryImageTag': final String tag}) (name: name, id: '$id', tag: tag, role: _role(p['Role'])),
    ];
    roles = [
      for (final p in people)
        if (p['Type'] == 'Actor') ?_role(p['Role']),
    ];
  }

  /// El nombre del personaje, sin «(voz)» y similares. Null si no sirve para
  /// preguntar: hace varios o de sí mismo.
  static String? _role(Object? role) {
    final text = '${role ?? ''}'.replaceAll(RegExp(r'\([^)]*\)'), '').trim();
    if (text.length < 2 || text.length > 40 || !readable(text) || text.contains(RegExp(r'[/,;]'))) return null;
    return RegExp(r'^(self|himself|herself|él mismo|ella misma|narrador|narrator)\b', caseSensitive: false).hasMatch(text) ? null : text;
  }

  /// La sinopsis, recortada y sin decir el título.
  String? get synopsis {
    var text = overview.replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    for (final title in {name, name.split(RegExp(r'[:(]')).first.trim()}) {
      if (title.length > 2) text = text.replaceAll(RegExp('(?<![\\p{L}\\p{N}])${RegExp.escape(title)}(?![\\p{L}\\p{N}])', caseSensitive: false, unicode: true), '…');
    }
    if (text.length < 80 || !readable(text)) return null;
    if (text.length <= 260) return text;
    final cut = text.substring(0, 260);
    return '${cut.substring(0, cut.lastIndexOf(' '))}…';
  }
}

/// Hace las preguntas. Sin nada del servidor, para poder probarlo.
class QuizMaker {
  QuizMaker({required this.s, required this.movies, required this.series, required this.shows, required this.poster, required this.backdrop, required this.episode, required this.face, this.watched = const [], Random? random})
      : _random = random ?? Random();

  static const _answers = 4;

  final FluxerStrings s;

  /// Las películas, las series que tienen sintonía y todas las series.
  final List<QuizTitle> movies, series, shows;
  final String Function(QuizTitle) poster, backdrop, episode;

  /// La foto de una persona.
  final String Function(String id, String tag) face;
  /// Las series que ha visto, de más a menos horas.
  final List<({String name, double hours})> watched;
  final Random _random;
  final _used = <String>{};

  /// Como mucho [count], de fácil a difícil si no se pide una dificultad.
  /// Cada título sale una vez.
  List<QuizJson> make(int count, {int? difficulty}) {
    final out = <QuizJson>[];
    // Las de sí o no, el doble: hay muchas distintas.
    final kinds = [...QuizKind.values, QuizKind.fact]..shuffle(_random);
    for (var i = 0; out.length < count && i < count * kinds.length; i++) {
      final level = difficulty ?? 1 + out.length * 3 ~/ count;
      final q = _question(kinds[i % kinds.length], level);
      if (q != null) out.add({...q, 'difficulty': level});
    }
    return out;
  }

  QuizJson? _question(QuizKind kind, int level) {
    final q = switch (kind) {
        QuizKind.theme => _pick(series, (t) => _named(t, {for (final o in [...series, ...shows]) o.key: o}.values.toList(), level, s.quizAskTheme, {'sound': t.id})),
        QuizKind.image => _pick(
            movies.where((t) => t.backdrop != null),
            (t) => _named(t, movies, level, s.quizAskImage, {'image_url': backdrop(t)}),
          ),
        QuizKind.pixels || QuizKind.tiles => _pick(
            movies.where((t) => t.poster != null),
            (t) => _named(t, movies, level, s.quizAskCover, {'image_url': poster(t)}),
          ),
        QuizKind.episode => _pick(
            shows.where((t) => t.episode != null),
            (t) => _named(t, shows, level, s.quizAskEpisode, {'image_url': episode(t)}),
          ),
        QuizKind.synopsis => _pick(
            movies.where((t) => t.synopsis != null),
            (t) => _named(t, movies, level, s.quizAskSynopsis, {'detail': t.synopsis}),
          ),
        QuizKind.mine => _mine(),
        QuizKind.fact => _fact(level),
        QuizKind.first => _pick(movies.where((t) => t.year != null && t.poster != null), (t) => _first(t, level)),
        QuizKind.common => _pick(movies.where((t) => t.faces.length >= 2), (t) => _common(t, level)),
        QuizKind.character => _pick(movies.where((t) => t.faces.isNotEmpty && t.roles.length >= _answers), _character),
        QuizKind.absent => _pick(movies.where((t) => t.faces.length >= 3), (t) => _absent(t, level)),
        QuizKind.year => _pick(movies.where((t) => t.year != null && t.poster != null), (t) => _year(t, level, s.quizAskYear)),
        QuizKind.started => _pick(shows.where((t) => t.year != null && t.poster != null), (t) => _year(t, level, s.quizAskStarted)),
        QuizKind.director => _pick(
            movies.where((t) => t.directors.length == 1 && t.poster != null),
            (t) => _person(t, s.quizAskDirector, t.directors.first, (o) => o.directors, level),
          ),
        QuizKind.cast => _pick(
            movies.where((t) => t.cast.length >= 3 && t.poster != null),
            // Los principales.
            (t) => _person(t, s.quizAskCast, t.cast[_random.nextInt(3)], (o) => o.cast.take(3), level),
          ),
      };
    return q == null ? null : {...q, 'kind': kind.name};
  }

  QuizJson? _pick(Iterable<QuizTitle> from, QuizJson? Function(QuizTitle) ask) {
    final left = from.where((t) => !_used.contains(t.key)).toList()..shuffle(_random);
    for (final t in left.take(10)) {
      final q = ask(t);
      if (q == null) continue;
      _used.add(t.key);
      return q;
    }
    return null;
  }

  /// Las demás, primero las que se le parecen: mismos géneros y misma época.
  /// Cuanto más difícil, de menos se elige y más se parecen.
  List<QuizTitle> _others(QuizTitle t, List<QuizTitle> from, int level) {
    double alike(QuizTitle o) {
      final all = o.genres.union(t.genres).length;
      final years = o.year == null || t.year == null ? 15 : (o.year! - t.year!).abs();
      return (all == 0 ? 0 : o.genres.intersection(t.genres).length / all) - min(years, 40) / 25;
    }

    final others = from.where((o) => o.key != t.key).toList()
      ..shuffle(_random)
      ..sort((a, b) => alike(b).compareTo(alike(a)));
    final near = const [20, 10, 5][level - 1];
    return [...others.take(near).toList()..shuffle(_random), ...others.skip(near)];
  }

  QuizJson? _named(QuizTitle t, List<QuizTitle> from, int level, String text, QuizJson extra) =>
      _build(t, text, t.name, _others(t, from, level).map((o) => o.name), extra);

  QuizJson? _person(QuizTitle t, String text, String right, Iterable<String> Function(QuizTitle) of, int level) {
    // Nadie que también valga: ni otro director ni otro del reparto.
    final own = {for (final n in [...t.directors, ...t.cast]) _plain(n)};
    return _build(
      t,
      text,
      right,
      _others(t, movies, level).expand((o) => (of(o).toList()..shuffle(_random)).take(1)).where((n) => !own.contains(_plain(n))),
      {'image_url': poster(t)},
    );
  }

  /// Dos películas con su cartel; [t] es la más antigua, y por bastante.
  QuizJson? _first(QuizTitle t, int level) {
    final gap = const [8, 4, 2][level - 1];
    final later = _others(t, movies, level).where((o) => o.year != null && o.poster != null && o.year! >= t.year! + gap && _plain(o.name) != _plain(t.name)).firstOrNull;
    if (later == null) return null;
    final both = [t, later]..shuffle(_random);
    return {
      'text': s.quizAskFirst,
      'answers': [for (final o in both) o.name],
      'answer_images': [for (final o in both) poster(o)],
      'right': both.indexOf(t),
      'explanation': '${t.name} (${t.year}) · ${later.name} (${later.year})',
    };
  }

  /// Sí o no. La mitad de las veces es que sí.
  QuizJson? _fact(int level) {
    final yes = _random.nextBool();
    QuizJson ask(QuizTitle t, String text, {String? also, QuizTitle? other}) => {
          'text': text,
          'answers': [s.quizYes, s.quizNo],
          'right': yes ? 0 : 1,
          'explanation': [_about(t), ?also].join(' · '),
          if (other == null) 'image_url': poster(t) else 'photos': [poster(t), poster(other)],
        };
    // Uno de los suyos o, si es que no, de una película parecida y que no salga en esta.
    String? someone(QuizTitle t, Iterable<String> Function(QuizTitle) of) {
      if (yes) return (of(t).toList()..shuffle(_random)).firstOrNull;
      final own = {for (final n in [...t.directors, ...t.cast]) _plain(n)};
      return _others(t, movies, level).expand((o) => (of(o).toList()..shuffle(_random)).take(1)).where((n) => !own.contains(_plain(n))).firstOrNull;
    }

    // Años redondos, y lejos del suyo: de un país a otro baila.
    int? limit(QuizTitle t) {
      final gap = const [7, 4, 2][level - 1];
      final y = yes ? ((t.year! + gap) / 5).ceil() * 5 : (t.year! - gap) ~/ 5 * 5;
      return y > DateTime.now().year ? null : y;
    }

    final films = movies.where((t) => t.poster != null);
    final asks = <QuizJson? Function()>[
      () => _pick(films.where((t) => t.directors.length == 1), (t) {
            final who = someone(t, (o) => o.directors);
            return who == null ? null : ask(t, s.quizFactDirected(who, t.name));
          }),
      () => _pick(films.where((t) => t.cast.length >= 3), (t) {
            final who = someone(t, (o) => o.cast.take(3));
            return who == null ? null : ask(t, s.quizFactAppears(who, t.name), also: yes ? null : s.quizNotIn(who));
          }),
      () => _pick(films.where((t) => t.faces.isNotEmpty), (t) {
            final who = (t.faces.take(5).where((f) => f.role != null).toList()..shuffle(_random)).firstOrNull;
            final role = who == null || yes ? who?.role : (_otherRoles(t, who.role!).toList()..shuffle(_random)).firstOrNull;
            return role == null ? null : {...ask(t, s.quizFactPlays(who!.name, role, t.name)), 'explanation': s.quizPlays(who.name, who.role!, t.name)};
          }),
      () => _pick(films.where((t) => t.minutes > 60), (t) {
            final gap = const [20, 12, 6][level - 1];
            final limits = const [90, 120, 150, 180].where((l) => yes ? t.minutes >= l + gap : t.minutes <= l - gap).toList();
            // La más cercana a lo que dura.
            final l = yes ? limits.lastOrNull : limits.firstOrNull;
            return l == null ? null : ask(t, s.quizFactLasts(t.name, l), also: s.quizLasts(t.minutes));
          }),
      () => _pick(films.where((t) => t.minutes > 60), (t) {
            final gap = const [30, 20, 10][level - 1];
            final o = _others(t, movies, level).where((o) => o.poster != null && o.minutes > 60 && (yes ? t.minutes >= o.minutes + gap : t.minutes <= o.minutes - gap)).firstOrNull;
            return o == null
                ? null
                : {...ask(t, s.quizFactLonger(t.name, o.name), other: o), 'explanation': '${t.name}: ${s.quizLasts(t.minutes)} · ${o.name}: ${s.quizLasts(o.minutes)}'};
          }),
      () => _pick(films.where((t) => t.year != null), (t) {
            final y = limit(t);
            return y == null ? null : ask(t, s.quizFactBefore(t.name, y));
          }),
      () => _pick(shows.where((t) => t.year != null && t.poster != null), (t) {
            final y = limit(t);
            return y == null ? null : ask(t, s.quizFactStarted(t.name, y));
          }),
    ]..shuffle(_random);
    for (final a in asks) {
      if (a() case final q?) return q;
    }
    return null;
  }

  /// Los demás personajes de [t]. «Cooper» y «Murph Cooper» a la vez confunden.
  Iterable<String> _otherRoles(QuizTitle t, String role) {
    final right = _plain(role);
    return t.roles.where((r) => !_plain(r).contains(right) && !right.contains(_plain(r))).take(8);
  }

  /// Dos actores que salen en [t]. En las otras, como mucho sale uno.
  QuizJson? _common(QuizTitle t, int level) {
    final two = (t.faces.take(4).toList()..shuffle(_random)).take(2).toList();
    final names = {for (final f in two) _plain(f.name)};
    if (names.length < 2) return null;
    int shared(QuizTitle o) => {for (final n in o.cast) _plain(n)}.intersection(names).length;
    final others = _others(t, movies, level).where((o) => shared(o) < 2 && _plain(o.name) != _plain(t.name)).toList();
    final q = _build(
      t,
      s.quizAskCommon,
      t.name,
      [...others.where((o) => shared(o) == 1), ...others.where((o) => shared(o) == 0)].map((o) => o.name),
      {'photos': [for (final f in two) face(f.id, f.tag)]},
    );
    return q == null ? null : {...q, 'explanation': s.quizBothIn(two[0].name, two[1].name, t.name)};
  }

  /// El personaje de uno de los principales; las otras, de la misma película.
  QuizJson? _character(QuizTitle t) {
    final who = (t.faces.take(5).where((f) => f.role != null).toList()..shuffle(_random)).firstOrNull;
    if (who == null) return null;
    final wrong = _otherRoles(t, who.role!).toList()..shuffle(_random);
    final q = _build(t, s.quizAskCharacter(t.name), who.role!, wrong, {'photos': [face(who.id, who.tag)]});
    return q == null ? null : {...q, 'explanation': s.quizPlays(who.name, who.role!, t.name)};
  }

  /// Tres que salen y uno que no, con su foto.
  QuizJson? _absent(QuizTitle t, int level) {
    final cast = {for (final n in t.cast) _plain(n)};
    final inside = (t.faces.take(6).toList()..shuffle(_random)).take(3);
    final outside = _others(t, movies, level).expand((o) => o.faces.take(4)).where((f) => !cast.contains(_plain(f.name))).firstOrNull;
    if (outside == null) return null;
    final photos = {for (final f in [outside, ...inside]) f.name: face(f.id, f.tag)};
    final q = _build(t, s.quizAskAbsent(t.name), outside.name, inside.map((f) => f.name), {if (t.poster != null) 'image_url': poster(t)});
    return q == null ? null : {...q, 'answer_images': [for (final a in q['answers'] as List) photos[a]]};
  }

  /// Cuanto más difícil, más juntos los años; nunca seguidos, que el del estreno
  /// baila uno de un país a otro.
  QuizJson? _year(QuizTitle t, int level, String text) {
    final gap = const [8, 4, 2][level - 1];
    final now = DateTime.now().year;
    // Que la correcta no esté siempre en medio.
    final below = _random.nextInt(_answers);
    final years = [
      for (var i = 1; i <= below; i++) t.year! - i * gap - (gap > 1 ? _random.nextInt(gap ~/ 2) : 0),
      for (var i = 1; i < _answers; i++) t.year! + i * gap + (gap > 1 ? _random.nextInt(gap ~/ 2) : 0),
    ].where((y) => y <= now).take(_answers - 1).toList();
    for (var y = t.year! - (below + 1) * gap; years.length < _answers - 1; y -= gap) {
      years.add(y);
    }
    return _build(t, text, '${t.year}', years.map((y) => '$y'), {'image_url': poster(t)}, sorted: true);
  }

  /// Para comparar: sin mayúsculas, tildes ni signos.
  static String _plain(String text) {
    const from = 'áàäâãåéèëêíìïîóòöôõúùüûñç', to = 'aaaaaaeeeeiiiiooooouuuunc';
    return text
        .toLowerCase()
        .split('')
        .map((c) => from.contains(c) ? to[from.indexOf(c)] : c)
        .join()
        .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
        .trim();
  }

  /// La serie que más horas ha visto, con las tres siguientes. Solo si va
  /// claramente por delante, y una vez por partida.
  QuizJson? _mine() {
    if (watched.length < _answers || !_used.add('mine')) return null;
    final [first, second, ...] = watched;
    if (first.hours < second.hours * 1.15 || first.hours - second.hours < 1) return null;
    final rest = watched.skip(1).take(6).toList()..shuffle(_random);
    final answers = [first.name, ...rest.take(_answers - 1).map((w) => w.name)];
    if ({for (final a in answers) _plain(a)}.length < _answers) return null;
    answers.shuffle(_random);
    return {'text': s.quizAskMine, 'answers': answers, 'right': answers.indexOf(first.name), 'explanation': s.quizMineHours(first.name, first.hours.round())};
  }

  QuizJson? _build(QuizTitle t, String text, String right, Iterable<String> wrong, QuizJson extra, {bool sorted = false}) {
    final seen = {_plain(right)};
    final answers = [right, ...wrong.where((w) => _plain(w).isNotEmpty && seen.add(_plain(w))).take(_answers - 1)];
    if (answers.length < _answers) return null;
    sorted ? answers.sort() : answers.shuffle(_random);
    return {
      'text': text,
      'answers': answers,
      'right': answers.indexOf(right),
      'explanation': _about(t),
      ...extra,
    };
  }

  String _about(QuizTitle t) => [
        t.year == null ? t.name : '${t.name} (${t.year})',
        if (t.directors.isNotEmpty) s.quizDirectedBy(t.directors.take(2).join(', ')),
      ].join(' · ');
}

/// Las preguntas de la app en una partida, con la cuenta como la lleva el Hub.
class FluxerLibraryQuiz extends QuizSource {
  @visibleForTesting
  FluxerLibraryQuiz(List<QuizJson> questions, int count)
      : _questions = questions.take(count).toList(),
        _spare = questions.skip(count).toList();

  static const _seconds = 20;

  final List<QuizJson> _questions, _spare;
  int _answered = 0, _correct = 0, _score = 0, _streak = 0, _best = 0;

  /// Lanza [FluxerHubMessage] si no se puede.
  static Future<FluxerLibraryQuiz> start(MediaServerClient client, FluxerStrings s, {required int count, int? difficulty}) async {
    final items = client.itemsApi;
    Future<List<QuizTitle>> titles(String type, int limit, {bool? theme}) async {
      final response = await items.getItems(
        includeItemTypes: [type],
        recursive: true,
        sortBy: 'Random',
        limit: limit,
        hasThemeSong: theme,
        collapseBoxSetItems: false,
        fields: 'Genres,ProviderIds,ProductionYear,PremiereDate',
        enableImageTypes: 'Primary,Backdrop',
        imageTypeLimit: 1,
        enableTotalRecordCount: false,
        enableUserData: false,
      );
      final seen = <String>{};
      return [
        for (final j in (response['Items'] as List? ?? const []).whereType<Map>())
          if (QuizTitle(j.cast<String, dynamic>()) case final t when t.name.isNotEmpty && QuizTitle.readable(t.name) && seen.add(t.key)) t,
      ];
    }

    try {
      final (all, series, shows) = await (titles('Movie', 140), titles('Series', 60, theme: true), titles('Series', 60)).wait;
      var movies = all.take(120).toList();
      if (movies.isNotEmpty) {
        final people = await items.getItems(ids: [for (final t in movies) t.id], fields: 'People,Overview', enableTotalRecordCount: false, enableUserData: false);
        final byId = {for (final j in (people['Items'] as List? ?? const []).whereType<Map>()) '${j['Id']}': j};
        for (final t in movies) {
          t.readPeople(byId[t.id]?['People']);
          t.overview = '${byId[t.id]?['Overview'] ?? ''}';
        }
      }
      // Las más conocidas: casi siempre, las que tienen a más gente con foto.
      movies = (movies..sort((a, b) => b.faces.length.compareTo(a.faces.length))).take(70).toList();
      // Un capítulo al azar de unas cuantas. Si falla alguna, sin ella.
      await Future.wait([
        for (final t in shows.take(8))
          items
              .getItems(parentId: t.id, includeItemTypes: ['Episode'], recursive: true, sortBy: 'Random', limit: 3, enableTotalRecordCount: false, enableUserData: false)
              .then((r) {
                for (final j in (r['Items'] as List? ?? const []).whereType<Map>()) {
                  if (j['ImageTags'] case {'Primary': final String tag}) t.episode = (id: '${j['Id']}', tag: tag);
                }
              }, onError: (_) {}),
      ]);
      final watched = await _watched(items).timeout(const Duration(seconds: 6)).catchError((_) => const <({String name, double hours})>[]);
      final images = client.imageApi;
      final questions = QuizMaker(
        s: s,
        movies: movies,
        series: series,
        shows: shows,
        watched: watched,
        episode: (t) => images.getPrimaryImageUrl(t.episode!.id, maxWidth: 960, tag: t.episode!.tag),
        face: (id, tag) => images.getPrimaryImageUrl(id, maxHeight: 480, tag: tag),
        poster: (t) => images.getPrimaryImageUrl(t.id, maxHeight: 720, tag: t.poster),
        backdrop: (t) => images.getBackdropImageUrl(t.id, maxWidth: 960, tag: t.backdrop),
        // Unas de más, por si alguna sintonía o imagen no carga.
      ).make(count + 4, difficulty: difficulty);
      if (questions.isEmpty) throw FluxerHubMessage(s.quizNotEnough);
      return FluxerLibraryQuiz(questions, count);
    } on FluxerHubMessage {
      rethrow;
    } catch (_) {
      throw const FluxerHubMessage(null);
    }
  }

  /// Las horas que ha visto de las series que más ha visto, capítulo a capítulo.
  static Future<List<({String name, double hours})>> _watched(ItemsApi items) async {
    List<Map<dynamic, dynamic>> list(Map<String, dynamic> r) => (r['Items'] as List? ?? const []).whereType<Map>().toList();
    int ticks(Map<dynamic, dynamic> j) => (j['RunTimeTicks'] as num?)?.toInt() ?? 0;
    const hour = 36000000000;
    final all = list(await items.getItems(
      includeItemTypes: ['Series'],
      recursive: true,
      fields: 'RecursiveItemCount',
      enableImageTypes: '',
      enableTotalRecordCount: false,
      enableUserData: true,
    ));
    // A ojo, para pedir los capítulos solo de las primeras.
    double about(Map<dynamic, dynamic> j) {
      final total = (j['RecursiveItemCount'] as num?)?.toInt() ?? 0;
      final left = j['UserData'] is Map ? ((j['UserData'] as Map)['UnplayedItemCount'] as num?)?.toInt() : null;
      return left == null ? 0 : (total - left) * (ticks(j) == 0 ? 0.6 : ticks(j) / hour);
    }

    final top = (all.where((j) => about(j) > 0).toList()..sort((a, b) => about(b).compareTo(about(a)))).take(8);
    final out = await Future.wait([
      for (final j in top)
        items
            .getItems(
              parentId: '${j['Id']}',
              includeItemTypes: ['Episode'],
              recursive: true,
              filters: ['IsPlayed'],
              enableImageTypes: '',
              enableTotalRecordCount: false,
              enableUserData: false,
            )
            .then((r) => (name: '${j['Name']}', hours: list(r).fold(0, (sum, e) => sum + ticks(e)) / hour)),
    ]);
    return out.where((w) => w.hours > 0 && QuizTitle.readable(w.name)).toList()..sort((a, b) => b.hours.compareTo(a.hours));
  }

  bool get _finished => _answered >= _questions.length;

  /// Se queda con [count], repartidas: van de fácil a difícil.
  void keep(int count) {
    final all = [..._questions];
    if (count >= all.length) return;
    final chosen = {for (var i = 0; i < count; i++) i * all.length ~/ count};
    _questions.clear();
    for (final (i, q) in all.indexed) {
      (chosen.contains(i) ? _questions : _spare).add(q);
    }
  }

  @override
  QuizGame get game => QuizGame({
        'mode': 'library', 'total': _questions.length, 'answered': _answered, 'correct': _correct, 'score': _score,
        'streak': _streak, 'best_streak': _best, 'finished': _finished,
      });

  @override
  Future<QuizNext> next() async => (
        game: game,
        question: _finished
            ? null
            : QuizQuestion({
                ..._questions[_answered],
                'id': _answered, 'number': _answered + 1, 'total': _questions.length, 'seconds': _seconds, 'left_ms': _seconds * 1000,
              }),
        rewards: const <QuizReward>[],
      );

  @override
  bool replace() {
    if (_finished) return false;
    if (_spare.isNotEmpty) {
      _questions[_answered] = {..._spare.removeLast(), 'difficulty': _questions[_answered]['difficulty']};
    } else {
      _questions.removeAt(_answered);
    }
    return true;
  }

  @override
  Future<QuizAnswered> answer(QuizQuestion question, int? choice, Duration took) async {
    final q = _questions[_answered];
    final right = choice == q['right'];
    var points = 0;
    _streak = right ? _streak + 1 : 0;
    if (right) {
      final speed = 1 - (took.inMilliseconds / (_seconds * 1000)).clamp(0, 1);
      points = ((100 + 100 * speed) * const [1, 1.25, 1.5][question.difficulty - 1]).round() + min(100, 10 * (_streak - 1));
      // Entre dos se acierta con más facilidad.
      if (question.duel) points = (points / 2).round();
      _correct++;
    }
    _best = max(_best, _streak);
    _score += points;
    _answered++;
    return (
      game: game,
      result: QuizResult({'correct': right, 'correct_choice': q['right'], 'points': points, 'explanation': q['explanation']}),
      rewards: const <QuizReward>[],
    );
  }
}

/// La partida libre: las del Hub, con las de la app mezcladas.
class FluxerMixedQuiz extends QuizSource {
  FluxerMixedQuiz(this._hub, this._library, {Random? random})
      : _turns = [
          for (var i = 0; i < _hub.game.total; i++) true,
          for (var i = 0; i < _library.game.total; i++) false,
        ]..shuffle(random) {
    _hubGame = _hub.game;
  }

  /// De las [count], entre el 20 % y el 80 % son del Hub, al azar. Si con las
  /// fichas del servidor no se puede, todas.
  static Future<QuizSource> start(MediaServerClient client, FluxerStrings s, {required int count, int? difficulty, Random? random}) async {
    final own = await FluxerLibraryQuiz.start(client, s, count: count, difficulty: difficulty)
        .timeout(const Duration(seconds: 15))
        .then<FluxerLibraryQuiz?>((q) => q, onError: (_) => null);
    if (own == null) return QuizHubSource(await FluxerQuiz.startFree(difficulty: difficulty));
    final least = (count * 0.2).ceil(), most = (count * 0.8).floor();
    final share = least + (random ?? Random()).nextInt(max(1, most - least + 1));
    final hub = QuizHubSource(await FluxerQuiz.startFree(difficulty: difficulty, questions: max(share, count - own.game.total)));
    // Si el Hub da más de las pedidas, que siga habiendo un 20 % de las otras.
    final given = hub.game.total;
    own.keep(max(count - given, (given / 4).ceil()));
    return FluxerMixedQuiz(hub, own);
  }

  final QuizSource _hub;
  final FluxerLibraryQuiz _library;

  /// De quién es cada pregunta que queda: true, del Hub.
  final List<bool> _turns;
  late QuizGame _hubGame;
  int _streak = 0, _best = 0;

  @override
  QuizGame get game {
    final own = _library.game;
    // El Hub da puntos por no fallar ninguna de las suyas; aquí, de ninguna.
    final perfect = _hubGame.perfectBonus > 0 && own.correct == own.answered;
    return QuizGame({
      'id': _hubGame.id, 'mode': 'free', 'total': _hubGame.total + own.total, 'answered': _hubGame.answered + own.answered,
      'correct': _hubGame.correct + own.correct, 'score': _hubGame.score + own.score - (perfect ? 0 : _hubGame.perfectBonus),
      'streak': _streak, 'best_streak': _best, 'finished': _turns.isEmpty, 'perfect_bonus': perfect ? _hubGame.perfectBonus : 0,
    });
  }

  @override
  Future<QuizNext> next() async {
    while (_turns.isNotEmpty) {
      final QuizNext r;
      try {
        r = await (_turns.first ? _hub : _library).next();
      } on Object {
        if (!_turns.first || !_dropHub()) rethrow;
        continue;
      }
      if (_turns.first) _hubGame = r.game;
      if (r.question case final q?) {
        final now = game;
        return (game: now, question: q..number = now.answered + 1..total = now.total, rewards: r.rewards);
      }
      // No le quedan: se han quitado por el camino.
      final done = _turns.first;
      _turns.removeWhere((t) => t == done);
    }
    return (game: game, question: null, rewards: const <QuizReward>[]);
  }

  @override
  bool replace() => _turns.isNotEmpty && !_turns.first && _library.replace();

  /// Sin Hub a media partida: si quedan de la biblioteca, se sigue con ellas
  /// y las suyas que faltan dejan de contar. false: no queda ninguna.
  bool _dropHub() {
    if (!_turns.contains(false)) return false;
    _turns.removeWhere((t) => t);
    final h = _hubGame;
    _hubGame = QuizGame({
      'id': h.id, 'mode': 'free', 'total': h.answered, 'answered': h.answered, 'correct': h.correct,
      'score': h.score, 'finished': true, 'perfect_bonus': 0,
    });
    return true;
  }

  @override
  Future<QuizAnswered> answer(QuizQuestion question, int? choice, Duration took) async {
    final QuizAnswered r;
    try {
      r = await (_turns.first ? _hub : _library).answer(question, choice, took);
    } on Object {
      if (!_turns.first || !_dropHub()) rethrow;
      return (game: game, result: QuizResult.lost(), rewards: const <QuizReward>[]);
    }
    if (_turns.removeAt(0)) _hubGame = r.game;
    _streak = r.result.correct ? _streak + 1 : 0;
    _best = max(_best, _streak);
    return (game: game, result: r.result, rewards: r.rewards);
  }
}
