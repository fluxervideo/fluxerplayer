import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/data/services/theme_music_service.dart';
import 'package:moonfin/fluxer/fluxer_strings.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_library_quiz.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz_play_screen.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz_play_widgets.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz_session.dart';
import 'package:moonfin/fluxer/hub/fluxer_hub_client.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Themes extends Mock implements ThemeMusicService {}

/// Con FLUXER_SHOTS=<carpeta> guarda cada pregunta como imagen.
final _shots = Platform.environment['FLUXER_SHOTS'];
final _boundary = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots == null) return;
  await tester.runAsync(() async {
    final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/lib_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

class _Client extends Mock implements MediaServerClient {}

class _Items extends Mock implements ItemsApi {}

class _Images extends Mock implements ImageApi {}

Map<String, dynamic> _title(String kind, int i) => {
      'Id': '$kind$i', 'Name': '$kind $i', 'ProductionYear': 1980 + i, 'RunTimeTicks': (70 + i * 3) * 600000000, 'ProviderIds': {'Tmdb': '${kind.length}-$i'},
      'Genres': [i.isEven ? 'Drama' : 'Acción'], 'ImageTags': {'Primary': 'p$i'}, 'BackdropImageTags': ['b$i'],
      'People': [
        {'Name': 'Dirige $i', 'Type': 'Director'},
        for (var a = 0; a < 4; a++) {'Name': 'Actúa $i-$a', 'Type': 'Actor', 'Id': '$i$a', 'PrimaryImageTag': 'f', 'Role': 'Papel $i-$a (voz)'},
      ],
    };

void main() {
  late FluxerStrings s;
  late _Client client;
  var movies = 45;

  Future<void> strings(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      s = FluxerStrings.of(c);
      return const SizedBox();
    })));
  }

  setUpAll(() async {
    if (_shots == null) return;
    for (final (family, path) in [
      ('Roboto', 'assets/fonts/Roboto-Regular.ttf'),
      ('MaterialIcons', '${Platform.environment['FLUTTER_ROOT'] ?? '/home/devilgaia/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ]) {
      final bytes = File(path).readAsBytesSync();
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });

  setUp(() {
    movies = 45;
    client = _Client();
    final items = _Items();
    final images = _Images();
    when(() => client.itemsApi).thenReturn(items);
    when(() => client.imageApi).thenReturn(images);
    when(() => images.getPrimaryImageUrl(any(), maxWidth: any(named: 'maxWidth'), maxHeight: any(named: 'maxHeight'), tag: any(named: 'tag')))
        .thenAnswer((c) => 'https://x/${c.positionalArguments.first}/primary');
    when(() => images.getBackdropImageUrl(any(), maxWidth: any(named: 'maxWidth'), tag: any(named: 'tag')))
        .thenAnswer((c) => 'https://x/${c.positionalArguments.first}/backdrop');
    when(() => items.getItems(
          parentId: any(named: 'parentId'),
          ids: any(named: 'ids'),
          includeItemTypes: any(named: 'includeItemTypes'),
          recursive: any(named: 'recursive'),
          sortBy: any(named: 'sortBy'),
          limit: any(named: 'limit'),
          hasThemeSong: any(named: 'hasThemeSong'),
          collapseBoxSetItems: any(named: 'collapseBoxSetItems'),
          fields: any(named: 'fields'),
          enableImageTypes: any(named: 'enableImageTypes'),
          imageTypeLimit: any(named: 'imageTypeLimit'),
          enableTotalRecordCount: any(named: 'enableTotalRecordCount'),
          enableUserData: any(named: 'enableUserData'),
          filters: any(named: 'filters'),
        )).thenAnswer((c) async {
      final type = (c.namedArguments[#includeItemTypes] as List?)?.first;
      if (c.namedArguments[#filters] != null) {
        final n = int.parse('${c.namedArguments[#parentId]}'.replaceAll('Serie', ''));
        return {'Items': [for (var i = 0; i < n * 2; i++) {'RunTimeTicks': 36000000000}]};
      }
      if (type == 'Series' && c.namedArguments[#fields] == 'RecursiveItemCount') {
        return {'Items': [for (var i = 1; i < 12; i++) {'Id': 'Serie$i', 'Name': 'Serie $i', 'RecursiveItemCount': 50, 'UserData': {'UnplayedItemCount': 50 - i * 2}}]};
      }
      if (type == 'Episode') return {'Items': [{'Id': 'cap-${c.namedArguments[#parentId]}', 'ImageTags': {'Primary': 'e'}}]};
      if (type == 'Series') return {'Items': [for (var i = 0; i < 12; i++) _title('Serie', i)]};
      return {'Items': [for (var i = 0; i < movies; i++) _title('Película', i)]};
    });
  });

  testWidgets('salen de todos los tipos, con una sola correcta y sin repetir título', (tester) async {
    await strings(tester);
    final facts = <QuizJson>[];
    for (var seed = 0; seed < 20; seed++) {
      final titles = [for (var i = 0; i < 45; i++) QuizTitle(_title('Película', i))..readPeople(_title('Película', i)['People'])..overview = 'En Película $i pasan cosas. ${'Y más cosas. ' * 30}'];
      final shows = [for (var i = 20; i < 40; i++) QuizTitle(_title('Serie', i))..episode = (id: 'e$i', tag: 't')];
      final all = QuizMaker(
        s: s, movies: titles, series: shows, shows: shows, random: Random(seed),
        poster: (t) => t.id, backdrop: (t) => t.id, episode: (t) => t.id, face: (id, _) => id,
        watched: const [(name: 'Vista 1', hours: 50), (name: 'Vista 2', hours: 30), (name: 'Vista 3', hours: 20), (name: 'Vista 4', hours: 1)],
      ).make(36);
      expect(all, hasLength(36));
      expect({for (final q in all) q['kind']}, hasLength(QuizKind.values.length));
      expect({for (final q in all) q['explanation']}, hasLength(36));
      for (final q in all) {
        final answers = q['answers'] as List<String>;
        expect(answers.toSet(), hasLength(const ['first', 'fact'].contains(q['kind']) ? 2 : 4), reason: '$q');
        if (q['kind'] == 'mine') {
          expect(answers[q['right'] as int], 'Vista 1');
          continue;
        }
        if (q['kind'] == 'fact') {
          facts.add(q);
          continue;
        }
        if (q['kind'] == 'first') {
          int year(String name) => 1980 + int.parse(name.split(' ').last);
          final right = year(answers[q['right'] as int]);
          expect(answers.where((a) => year(a) >= right + 2), hasLength(1));
          expect(q['answer_images'], hasLength(2));
          continue;
        }
        if (q['kind'] == 'common') {
          expect(q['photos'], hasLength(2));
          expect('${q['explanation']}', endsWith('in ${answers[q['right'] as int]}.'));
          continue;
        }
        if (q['kind'] == 'character') {
          expect(q['photos'], hasLength(1));
          expect('${q['explanation']}', contains(' is ${answers[q['right'] as int]} in '));
          expect(answers.join(), isNot(contains('voz')));
          continue;
        }
        final n = RegExp(r'(\d+) \(').firstMatch('${q['explanation']}')!.group(1);
        final right = answers[q['right'] as int];
        if (q['kind'] == 'synopsis') expect(q['detail'], isNot(contains('Película')));
        if (q['kind'] == 'absent') expect(q['answer_images'], hasLength(4));
        expect(right, switch (q['kind']) {
          'year' || 'started' => '${1980 + int.parse(n!)}',
          'director' => 'Dirige $n',
          'absent' => isNot(startsWith('Actúa $n-')),
          'cast' => startsWith('Actúa $n-'),
          'theme' || 'episode' => 'Serie $n',
          _ => 'Película $n',
        });
      }
      expect([for (final q in all) q['difficulty'] as int], [for (final q in all) q['difficulty'] as int]..sort());
    }
    // Las de sí o no: se comprueba cada una con los datos de la ficha.
    final asked = <String>{};
    for (final q in facts) {
      final text = '${q['text']}';
      final n = [for (final m in RegExp(r'"(?:Película|Serie) (\d+)"').allMatches(text)) int.parse(m.group(1)!)];
      int minutes(int i) => 70 + i * 3;
      final (type, truth) = switch (text) {
        _ when text.startsWith('Did Dirige') => ('dirige', text.contains('Dirige ${n[0]} ')),
        _ when text.startsWith('Is Actúa') => ('sale', text.contains('Actúa ${n[0]}-')),
        _ when text.startsWith('In "') => ('personaje', RegExp(r'Actúa (\S+)\x27s character called Papel \1\?').hasMatch(text)),
        _ when text.contains('longer than "') => ('más que', minutes(n[0]) > minutes(n[1])),
        _ when text.contains('an hour and a half') => ('dura', minutes(n[0]) > 90),
        _ when text.contains('two and a half') => ('dura', minutes(n[0]) > 150),
        _ when text.contains('longer than') => ('dura', minutes(n[0]) > 60 * int.parse(RegExp(r'(\d) hours').firstMatch(text)!.group(1)!)),
        _ => (text.startsWith('Was') ? 'antes' : 'empezó', 1980 + n[0] < int.parse(RegExp(r'before (\d+)').firstMatch(text)!.group(1)!)),
      };
      expect(q['right'], truth ? 0 : 1, reason: '$q');
      asked.add('$type $truth');
    }
    expect(asked, hasLength(14));
  });

  testWidgets('las respuestas falsas se parecen, y ninguna más vale', (tester) async {
    await strings(tester);
    QuizTitle film(String name, int year, List<String> genres, List<String> directors) => QuizTitle({
          'Id': name, 'Name': name, 'ProductionYear': year, 'Genres': genres, 'ImageTags': {'Primary': 'p'},
        })..readPeople([for (final d in directors) {'Name': d, 'Type': 'Director'}]);
    const scifi = ['Ciencia ficción', 'Aventura'];
    final movies = [
      film('Interstellar', 2014, scifi, ['Christopher Nolan']),
      film('Arrival', 2016, scifi, ['Denis Villeneuve']),
      film('Minority', 2002, scifi, ['Steven Spielberg']),
      film('Marte', 2015, scifi, ['Ridley Scott']),
      // Nolan escrito de otra forma no puede salir como falsa.
      film('Origen', 2010, scifi, ['CHRISTOPHER  NOLÁN']),
      film('Ex', 2014, scifi, ['Alex Garland']),
      film('Gravedad', 2013, scifi, ['Alfonso Cuarón']),
      for (var i = 0; i < 40; i++) film('Comedia $i', 1950 + i % 20, ['Comedia'], ['Cómico $i']),
    ];
    for (var seed = 0; seed < 40; seed++) {
      final all = QuizMaker(
        s: s, movies: movies, series: const [], shows: const [], random: Random(seed),
        poster: (t) => t.id, backdrop: (t) => t.id, episode: (t) => t.id, face: (id, _) => id,
      ).make(30, difficulty: 3);
      for (final q in all.where((q) => q['kind'] == 'director' && q['image_url'] == 'Interstellar')) {
        final answers = q['answers'] as List<String>;
        expect(answers.where((a) => a.startsWith('Cómico')), isEmpty);
        expect(answers.where((a) => a.toLowerCase().contains('nol')), ['Christopher Nolan']);
      }
    }
  });

  testWidgets('dos actores en común: no vale ninguna otra en la que salgan los dos', (tester) async {
    await strings(tester);
    QuizTitle film(String name, List<String> cast) => QuizTitle({'Id': name, 'Name': name, 'Genres': ['Drama']})
      ..readPeople([for (final a in cast) {'Name': a, 'Type': 'Actor', 'Id': a, 'PrimaryImageTag': 'f'}]);
    final movies = [film('Una', ['Ana', 'Luis']), film('Dos', ['Luis', 'ANA', 'Eva']), film('Tres', ['Ana', 'Pau']), film('Cuatro', ['Pau']), film('Cinco', ['Eva', 'Leo'])];
    for (var seed = 0; seed < 40; seed++) {
      final all = QuizMaker(
        s: s, movies: movies, series: const [], shows: const [], random: Random(seed),
        poster: (t) => t.id, backdrop: (t) => t.id, episode: (t) => t.id, face: (id, _) => id,
      ).make(10);
      for (final q in all.where((q) => q['kind'] == 'common')) {
        final both = {for (final p in q['photos'] as List) '$p'.toLowerCase()};
        final fits = movies.where((m) => (q['answers'] as List).contains(m.name) && {for (final c in m.cast) c.toLowerCase()}.containsAll(both));
        expect(fits, hasLength(1));
      }
    }
  });

  testWidgets('entre dos se contesta con izquierda y derecha, y vale la mitad', (tester) async {
    QuizJson q(List<String> answers) => {'text': '?', 'kind': 'first', 'difficulty': 1, 'right': 1, 'answers': answers};
    final quiz = FluxerLibraryQuiz([q(['a', 'b']), q(['a', 'b', 'c', 'd'])], 2);
    final duel = await quiz.answer((await quiz.next()).question!, 1, Duration.zero);
    final four = await quiz.answer((await quiz.next()).question!, 1, Duration.zero);
    expect((duel.result.points, four.result.points), (100, 210));
  });

  test('lo que no está en nuestro alfabeto no se pregunta', () {
    expect(['Amélie', '¿Qué…?', 'WALL·E', 'Señor «X» – 2½', 'Łódź', 'Việt'].every(QuizTitle.readable), isTrue);
    expect(['千と千尋の神隠し', 'ナルト', '기생충', 'Брат', 'Naruto ナルト'].any(QuizTitle.readable), isFalse);
    final t = QuizTitle({'Id': 1, 'Name': 'Naruto'})
      ..readPeople([
        {'Name': '竹内順子', 'Type': 'Actor', 'Id': 1, 'PrimaryImageTag': 'f', 'Role': 'Naruto'},
        {'Name': 'Junko', 'Type': 'Actor', 'Id': 2, 'PrimaryImageTag': 'f', 'Role': 'うずまき'},
      ])
      ..overview = 'ナルト ' * 60;
    expect(t.cast, ['Junko']);
    expect([t.faces.single.role, t.synopsis], [null, null]);
    expect(t.roles, isEmpty);
  });

  testWidgets('la serie más vista sale del historial', (tester) async {
    await strings(tester);
    final found = <String>{};
    for (var i = 0; i < 12 && found.isEmpty; i++) {
      final quiz = await FluxerLibraryQuiz.start(client, s, count: 20);
      for (var r = await quiz.next(); r.question != null; r = await quiz.next()) {
        final answered = await quiz.answer(r.question!, 0, Duration.zero);
        if (r.question!.kind == QuizKind.mine) found.add(r.question!.answers[answered.result.rightChoice]);
      }
    }
    // Serie 11 lleva 22 horas y la 10, 20: no se distinguen lo bastante.
    expect(found, isEmpty);
  });

  testWidgets('una partida entera, y la que no carga se cambia', (tester) async {
    await strings(tester);
    final quiz = await FluxerLibraryQuiz.start(client, s, count: 10);
    var refused = 0;
    final session = FluxerQuizSession(quiz, prepare: (q) async => refused++ > 0);
    await session.next();
    for (var i = 0; i < 10; i++) {
      expect(session.phase, QuizPhase.asking);
      expect(session.question!.number, i + 1);
      expect(session.question!.total, 10);
      await session.answer(i == 3 ? null : 0);
      expect(session.phase, QuizPhase.answered);
      if (i < 9) await session.next();
    }
    expect(session.game.finished, isTrue);
    expect(session.game.correct, lessThan(10));
    session.dispose();
  });

  testWidgets('en la partida libre van mezcladas con las del Hub: entre el 20 % y el 80 %', (tester) async {
    await strings(tester);
    var answered = 0, given = 10;
    var old = false;
    Map<String, dynamic> hub() => {'id': 7, 'mode': 'free', 'total': given, 'answered': answered, 'correct': answered, 'score': answered * 100, 'finished': answered == given, 'perfect_bonus': answered == given ? 500 : 0};
    FluxerQuiz.send = (method, path, data) async {
      if (path == '/games') {
        answered = 0;
        given = old ? 10 : (data! as Map)['questions'] as int? ?? 10;
        return {'game': hub()};
      }
      if (path.endsWith('/next')) {
        return {'game': hub(), 'question': answered == given ? null : {'id': answered, 'number': answered + 1, 'total': given, 'text': 'Hub $answered', 'answers': ['a', 'b', 'c', 'd'], 'seconds': 20, 'left_ms': 20000}};
      }
      answered++;
      return {'game': hub(), 'correct': true, 'correct_choice': 0, 'points': 100};
    };
    final shares = <int>{};
    for (var seed = 0; seed < 60; seed++) {
      final quiz = await FluxerMixedQuiz.start(client, s, count: 10, random: Random(seed));
      expect(quiz.game.total, 10);
      shares.add(given);
    }
    expect(shares, {2, 3, 4, 5, 6, 7, 8});

    final quiz = await FluxerMixedQuiz.start(client, s, count: 10);
    var own = 0;
    var refused = false;
    final session = FluxerQuizSession(quiz, prepare: (q) async => q.kind == null || refused || !(refused = true));
    await session.next();
    for (var i = 1; i <= 10; i++) {
      expect((session.question!.number, session.question!.total), (i, 10));
      if (session.question!.kind != null) own++;
      await session.answer(session.question!.kind == null ? 0 : null);
      if (i < 10) await session.next();
    }
    expect((own, answered), (10 - given, given));
    expect(session.game.finished, isTrue);
    expect((session.game.correct, session.game.total, session.game.perfectBonus), (given, 10, 0));
    session.dispose();

    // Un Hub que no sabe dar menos: las suyas, y un 20 % de las otras.
    old = true;
    expect((await FluxerMixedQuiz.start(client, s, count: 10)).game.total, 13);

    // Sin fichas del servidor, solo las del Hub.
    when(() => client.itemsApi).thenThrow(StateError('sin conexión'));
    expect(await FluxerMixedQuiz.start(client, s, count: 10), isA<QuizHubSource>());
  });

  testWidgets('si se pierde el Hub a media partida libre, sigue con las de la biblioteca', (tester) async {
    await strings(tester);
    var answered = 0, given = 10;
    var down = false;
    Map<String, dynamic> hub() => {'id': 7, 'mode': 'free', 'total': given, 'answered': answered, 'correct': answered, 'score': answered * 100, 'finished': answered == given};
    FluxerQuiz.send = (method, path, data) async {
      if (path == '/games') {
        answered = 0;
        given = (data! as Map)['questions'] as int? ?? 10;
        return {'game': hub()};
      }
      if (down) throw const FluxerHubMessage(null);
      if (path.endsWith('/next')) {
        return {'game': hub(), 'question': answered == given ? null : {'id': answered, 'number': answered + 1, 'total': given, 'text': 'Hub $answered', 'answers': ['a', 'b', 'c', 'd'], 'seconds': 20, 'left_ms': 20000}};
      }
      answered++;
      return {'game': hub(), 'correct': true, 'correct_choice': 0, 'points': 100};
    };

    // Primero se cae al responder una suya (esa no cuenta, ni bien ni mal);
    // luego, al pedir la siguiente.
    for (final atAnswer in [true, false]) {
      down = false;
      final quiz = await FluxerMixedQuiz.start(client, s, count: 10, random: Random(1));
      final session = FluxerQuizSession(quiz, prepare: (q) async => true);
      await session.next();
      var own = 0, lost = 0;
      while (true) {
        expect(session.phase, QuizPhase.asking);
        final mine = session.question!.kind != null;
        if (mine) own++;
        if (!mine && answered == 1 && atAnswer) down = true;
        await session.answer(0);
        expect(session.phase, QuizPhase.answered);
        if (session.result!.lost) lost++;
        if (!mine && answered == 1 && !atAnswer) down = true;
        if (session.game.finished) break;
        await session.next();
      }
      expect(lost, atAnswer ? 1 : 0);
      expect(own, greaterThan(0));
      expect((session.game.total, session.game.answered), (own + 1, own + 1));
      session.dispose();
    }
  });

  testWidgets('sin películas ni series suficientes, lo dice', (tester) async {
    await strings(tester);
    when(() => client.itemsApi).thenThrow(StateError('sin conexión'));
    await expectLater(() => FluxerLibraryQuiz.start(client, s, count: 10), throwsA(anything));
    expect(const FluxerHubMessage(null).message, isNull);
  });

  for (final (layout, size) in [(InterfaceLayout.tv, const Size(960, 540)), (InterfaceLayout.phone, const Size(390, 844))]) {
    testWidgets('cada tipo cabe en la pantalla, y la sintonía suena y se calla (${layout.name})', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = PreferenceStore();
      await store.init();
      final folder = Directory.systemTemp.createTempSync('quiz').path;
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, (_) async => folder);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, null));
      // Los carteles, como si ya se hubieran cargado.
      final picture = (await tester.runAsync(() async {
        final data = await rootBundle.load('assets/fluxer/setup/screensaver_hoguera.webp');
        return (await (await ui.instantiateImageCodec(data.buffer.asUint8List())).getNextFrame()).image;
      }))!;
      final themes = _Themes();
      when(() => themes.playForQuiz(any())).thenAnswer((_) async => true);
      GetIt.instance
        ..registerSingleton(UserPreferences(store))
        ..registerSingleton<ThemeMusicService>(themes);
      addTearDown(GetIt.instance.reset);
      PlatformDetection.setInterfaceLayout(layout);
      addTearDown(() => PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic));
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final kind in QuizKind.values) {
        // De cada tipo las suyas: las que no cargan en pequeño se borran.
        for (final url in ['https://x/a${kind.name}', 'https://x/b${kind.name}']) {
          imageCache.putIfAbsent(CachedNetworkImageProvider(url), () => OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: picture.clone()))));
        }
        final quiz = FluxerLibraryQuiz([
          {
            'text': kind == QuizKind.absent ? '¿Quién NO aparece en «El señor de los anillos: la comunidad del anillo»?' : 'Pregunta de ${kind.name}',
            'kind': kind.name, 'difficulty': 2, 'right': 1, 'explanation': 'Título (1999) · Dirección: Alguien',
            'answers': kind == QuizKind.fact ? ['Sí', 'No'] : kind == QuizKind.first ? ['Piratas del Caribe: la maldición de la Perla Negra', 'Titanic'] : ['Interstellar', 'Piratas del Caribe: la maldición de la Perla Negra', 'El señor de los anillos', 'Titanic'],
            if (kind == QuizKind.theme) 'sound': 's1',
            if (kind == QuizKind.first) 'answer_images': ['https://x/a${kind.name}', 'https://x/b${kind.name}'],
            if (kind == QuizKind.common) 'photos': ['https://x/a${kind.name}', 'https://x/b${kind.name}'],
            if (kind == QuizKind.fact) 'image_url': 'https://x/a${kind.name}',
            if (kind == QuizKind.character) 'photos': ['https://x/a${kind.name}'],
            if (kind == QuizKind.synopsis) 'detail': 'Un grupo de exploradores viaja por un agujero de gusano. ' * 5,
          },
        ], 1);
        await tester.pumpWidget(RepaintBoundary(
          key: _boundary,
          child: MaterialApp(
            theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
            locale: const Locale('es'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: FluxerQuizPlayScreen(key: ValueKey(kind), source: quiz),
          ),
        ));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(kind == QuizKind.fact ? 'Sí' : 'Titanic'), findsOneWidget);
        expect(find.byType(QuizSound), kind == QuizKind.theme ? findsOneWidget : findsNothing);
        await _shot(tester, '${layout.name}_${kind.name}');
        if (kind == QuizKind.first && layout == InterfaceLayout.tv) {
          // Arriba no es ninguna; derecha, la segunda.
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
          await tester.sendKeyEvent(LogicalKeyboardKey.select);
          await tester.pump();
          expect(quiz.game.answered, 0);
          await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
          await tester.pump();
          await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
          await tester.sendKeyEvent(LogicalKeyboardKey.select);
          await tester.pump(const Duration(milliseconds: 600));
          expect((quiz.game.answered, quiz.game.correct), (1, 1));
          await _shot(tester, '${layout.name}_${kind.name}_bien');
        }
      }
      verify(() => themes.playForQuiz('s1')).called(1);
      verify(themes.stop).called(1);
      await tester.pumpWidget(const SizedBox());
      // La limpieza de la caché de imágenes.
      await tester.pump(const Duration(seconds: 11));
    });
  }

  testWidgets('la portada tapada se va viendo', (tester) async {
    tester.view.physicalSize = const Size(1320, 660);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const image = AssetImage('assets/fluxer/setup/screensaver_hoguera.webp');
    await tester.pumpWidget(RepaintBoundary(
      key: _boundary,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: GridView.count(
          crossAxisCount: 6,
          childAspectRatio: 2 / 3,
          children: [
            for (final pixels in [true, false])
              for (final left in [1.0, 0.8, 0.6, 0.4, 0.2, 0.0]) QuizHiddenCover(image: image, left: ValueNotifier(left), pixels: pixels, seed: 1),
          ],
        ),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
    await tester.pump();
    expect(tester.widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity)).where((o) => o.opacity == 0), hasLength(greaterThan(40)));
    await _shot(tester, 'cover');
  });
}
