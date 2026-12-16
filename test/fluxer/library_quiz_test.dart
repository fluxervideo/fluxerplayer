import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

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
      'Id': '$kind$i', 'Name': '$kind $i', 'ProductionYear': 1980 + i, 'ProviderIds': {'Tmdb': '${kind.length}-$i'},
      'Genres': [i.isEven ? 'Drama' : 'Acción'], 'ImageTags': {'Primary': 'p$i'}, 'BackdropImageTags': ['b$i'],
      'People': [
        {'Name': 'Dirige $i', 'Type': 'Director'},
        for (var a = 0; a < 4; a++) {'Name': 'Actúa $i-$a', 'Type': 'Actor', 'Id': '$i$a', 'PrimaryImageTag': 'f'},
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
    for (var seed = 0; seed < 20; seed++) {
      final titles = [for (var i = 0; i < 45; i++) QuizTitle(_title('Película', i))..readPeople(_title('Película', i)['People'])..overview = 'En Película $i pasan cosas. ${'Y más cosas. ' * 30}'];
      final shows = [for (var i = 20; i < 40; i++) QuizTitle(_title('Serie', i))..episode = (id: 'e$i', tag: 't')];
      final all = QuizMaker(
        s: s, movies: titles, series: shows, shows: shows, random: Random(seed),
        poster: (t) => t.id, backdrop: (t) => t.id, episode: (t) => t.id, face: (id, _) => id,
        watched: const [(name: 'Vista 1', hours: 50), (name: 'Vista 2', hours: 30), (name: 'Vista 3', hours: 20), (name: 'Vista 4', hours: 1)],
      ).make(30);
      expect(all, hasLength(30));
      expect({for (final q in all) q['kind']}, hasLength(QuizKind.values.length));
      expect({for (final q in all) q['explanation']}, hasLength(30));
      for (final q in all) {
        final answers = q['answers'] as List<String>;
        expect(answers.toSet(), hasLength(4), reason: '$q');
        if (q['kind'] == 'mine') {
          expect(answers[q['right'] as int], 'Vista 1');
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

  testWidgets('en la partida libre van mezcladas con las del Hub', (tester) async {
    await strings(tester);
    var answered = 0;
    Map<String, dynamic> hub() => {'id': 7, 'mode': 'free', 'total': 10, 'answered': answered, 'correct': answered, 'score': answered * 100, 'finished': answered == 10, 'perfect_bonus': answered == 10 ? 500 : 0};
    FluxerQuiz.send = (method, path, data) async {
      if (path == '/games') return {'game': hub()};
      if (path.endsWith('/next')) {
        return {'game': hub(), 'question': {'id': answered, 'number': answered + 1, 'total': 10, 'text': 'Hub $answered', 'answers': ['a', 'b', 'c', 'd'], 'seconds': 20, 'left_ms': 20000}};
      }
      answered++;
      return {'game': hub(), 'correct': true, 'correct_choice': 0, 'points': 100};
    };
    final quiz = await FluxerMixedQuiz.start(client, s, count: 10);
    final own = <int>[];
    var refused = false;
    final session = FluxerQuizSession(quiz, prepare: (q) async => q.kind == null || refused || !(refused = true));
    await session.next();
    for (var i = 1; i <= 15; i++) {
      expect((session.question!.number, session.question!.total), (i, 15));
      if (session.question!.kind != null) own.add(i);
      await session.answer(session.question!.kind == null ? 0 : null);
      if (i < 15) await session.next();
    }
    expect(own, hasLength(5));
    expect(answered, 10);
    expect(session.game.finished, isTrue);
    expect((session.game.correct, session.game.total, session.game.perfectBonus), (10, 15, 0));
    session.dispose();

    // Sin fichas del servidor, solo las del Hub.
    answered = 0;
    when(() => client.itemsApi).thenThrow(StateError('sin conexión'));
    expect(await FluxerMixedQuiz.start(client, s, count: 10), isA<QuizHubSource>());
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
        final quiz = FluxerLibraryQuiz([
          {
            'text': kind == QuizKind.absent ? '¿Quién NO aparece en «El señor de los anillos: la comunidad del anillo»?' : 'Pregunta de ${kind.name}',
            'kind': kind.name, 'difficulty': 2, 'right': 1, 'explanation': 'Título (1999) · Dirección: Alguien',
            'answers': ['Interstellar', 'Piratas del Caribe: la maldición de la Perla Negra', 'El señor de los anillos', 'Titanic'],
            if (kind == QuizKind.theme) 'sound': 's1',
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
        expect(find.text('Titanic'), findsOneWidget);
        expect(find.byType(QuizSound), kind == QuizKind.theme ? findsOneWidget : findsNothing);
        await _shot(tester, '${layout.name}_${kind.name}');
      }
      verify(() => themes.playForQuiz('s1')).called(1);
      verify(themes.stop).called(1);
      await tester.pumpWidget(const SizedBox());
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
