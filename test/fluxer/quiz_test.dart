import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/auth/models/user.dart';
import 'package:moonfin/auth/repositories/user_repository.dart';
import 'package:moonfin/fluxer/gaming/fluxer_gaming.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz_chart.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz_play_screen.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz_screen.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz_session.dart';
import 'package:moonfin/fluxer/hub/fluxer_hub_client.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/offline_aware_image.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Con FLUXER_SHOTS=<carpeta> guarda cada paso como imagen.
final _shots = Platform.environment['FLUXER_SHOTS'];
final _boundary = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots == null) return;
  await tester.runAsync(() async {
    final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/quiz_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

/// Un Hub de mentira con dos preguntas; la correcta es siempre la 2.
class _Hub {
  int answered = 0, correct = 0;
  final sent = <Map<String, dynamic>>[];
  bool offline = false;

  String? image, name;

  Map<String, dynamic>? recent = {
    'today': '2026-12-28', 'days': 30,
    'scores': [
      for (final (day, score, correct) in [(16, 2341, 11), (17, 2747, 13), (18, 1840, 9), (19, 5978, 25), (20, 6936, 29), (24, 0, 0), (27, 2543, 15), (28, 3886, 19)])
        {'date': '2026-12-$day', 'score': score, 'correct': correct, 'total': 30},
    ],
  };

  Map<String, dynamic> get game => {
        'id': 7, 'mode': 'free', 'total': 2, 'answered': answered, 'correct': correct, 'score': correct * 150,
        'streak': correct, 'best_streak': correct, 'finished': answered == 2, 'perfect_bonus': correct == 2 ? 500 : 0,
      };

  String daily = 'new';

  Future<Map<String, dynamic>> call(String method, String path, Map<String, dynamic>? data) async {
    if (offline) throw const FluxerHubMessage(null);
    if (path == '') {
      return {
        'seconds': 20,
        'profile': {'name': name, 'public': name != null, 'asked': false},
        'daily': {'date': '2026-12-16', 'total': 30, 'status': daily, 'game': daily == 'new' ? null : game},
        'free': {
          'questions': 10, 'min_questions': 5, 'total': 715, 'by_difficulty': {'1': 246, '2': 330, '3': 139},
          'categories': [
            for (final (i, name) in ['Cine', 'Televisión', 'Anime y manga', 'Dibujos animados y animación'].indexed)
              {'id': i + 1, 'name': name, 'total': 100, 'by_difficulty': {'1': 50, '2': 47, '3': 3}},
          ],
        },
      };
    }
    if (path == '/games') {
      sent.add(data!);
      return {'game': {...game, 'mode': data['mode']}};
    }
    if (path == '/profile') {
      if (data!['name'] == 'admin') throw const FluxerHubMessage('Ese nombre no se puede usar.');
      sent.add(data);
      return {};
    }
    if (path == '/stats') {
      return {
        'games': 3, 'daily': 1, 'perfect': 0, 'best_score': 1500, 'answered': 50, 'correct': 31, 'best_streak': 8, 'avg_ms': 4200,
        'categories': [{'name': 'Cine', 'answered': 50, 'correct': 31}],
        'recent': ?recent,
      };
    }
    if (path.startsWith('/ranking')) {
      return {
        'rows': [for (var i = 1; i < 6; i++) {'position': i, 'name': 'Persona $i', 'score': 9000 - i * 700, 'correct': 20, 'me': i == 3, 'title': i.isOdd ? 'Señor de los maratones $i' : null, 'badge': i == 2 ? null : {'name': 'Cinéfilo', 'rarity': i == 1 ? 'gold' : 'silver', 'image_url': null}}],
        'me': null,
      };
    }
    if (path.endsWith('/next')) {
      return {
        'game': game,
        'question': answered == 2
            ? null
            : {
                'id': 100 + answered, 'number': answered + 1, 'total': 2, 'difficulty': 1, 'category': 'Cine', 'image_url': image,
                'text': '¿En qué película protagonizada por Bruce Willis se dice «En ocasiones veo muertos»?',
                'answers': ['El quinto elemento', 'Jungla de cristal', 'El sexto sentido', 'Armageddon'],
                'seconds': 20, 'left_ms': 20000,
              },
        'rewards': <Object>[],
      };
    }
    sent.add(data!);
    answered++;
    final right = data['choice'] == 2;
    if (right) correct++;
    return {
      'game': game, 'correct': right, 'correct_choice': 2, 'points': right ? 150 : 0,
      'explanation': 'La dirigió M. Night Shyamalan en 1999.',
      'rewards': answered == 2 ? [{'type': 'achievement', 'id': 1, 'name': 'Primera partida', 'rarity': 'common', 'image_url': null}] : <Object>[],
    };
  }
}

void main() {
  late _Hub hub;
  late UserPreferences prefs;

  setUpAll(() async {
    // La letra de verdad: la de las pruebas es mucho más ancha.
    for (final (family, path) in [
      ('Roboto', 'assets/fonts/Roboto-Regular.ttf'),
      ('MaterialIcons', '${Platform.environment['FLUTTER_ROOT'] ?? '/home/devilgaia/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ]) {
      if (!File(path).existsSync()) continue;
      final bytes = File(path).readAsBytesSync();
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    GetIt.instance
      ..registerSingleton<PreferenceStore>(store)
      ..registerSingleton<UserPreferences>(prefs)
      ..registerSingleton<UserRepository>(UserRepository()..setCurrentUser(const PublicUser(id: 'u', name: 'Marina', serverId: 's', hasPassword: true)));
    FluxerGaming.available = true;
    hub = _Hub();
    FluxerQuiz.send = hub.call;
  });
  tearDown(() async {
    FluxerGaming.available = false;
    PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic);
    await GetIt.instance.reset();
  });

  Future<void> open(WidgetTester tester, InterfaceLayout layout, Size size, {Widget? home}) async {
    PlatformDetection.setInterfaceLayout(layout);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(
      key: _boundary,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home ?? FluxerQuizPlayScreen(source: QuizHubSource(QuizGame(hub.game))),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> readAnswer(WidgetTester tester) async {
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
    await tester.pump(const Duration(milliseconds: 300));
  }

  for (final (layout, size, platform) in [
    (InterfaceLayout.tv, const Size(960, 540), TargetPlatform.android),
    (InterfaceLayout.desktop, const Size(1280, 720), TargetPlatform.linux),
  ]) {
    testWidgets('la cruceta marca y OK confirma (${layout.name})', (tester) async {
      await open(tester, layout, size);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(hub.sent, isEmpty);
      await _shot(tester, '${layout.name}_1');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await readAnswer(tester);
      expect(hub.sent.single['choice'], 2);
      expect(find.textContaining('¡Correcto!'), findsOneWidget);
      await _shot(tester, '${layout.name}_2');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await readAnswer(tester);
      expect(hub.sent.last['choice'], 0);
      await _shot(tester, '${layout.name}_3');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('1 de 2 aciertos'), findsOneWidget);
      expect(find.text('Primera partida'), findsOneWidget);
      await _shot(tester, '${layout.name}_4');
    }, variant: TargetPlatformVariant.only(platform));
  }

  for (final (how, leave) in [
    ('OK', (WidgetTester tester) => tester.sendKeyEvent(LogicalKeyboardKey.select)),
    ('Atrás', (WidgetTester tester) => tester.binding.handlePopRoute()),
  ]) {
    testWidgets('con el mando se sale del resultado con $how', (tester) async {
      await open(tester, InterfaceLayout.tv, const Size(960, 540), home: const Scaffold(body: Text('Inicio')));
      final navigator = Navigator.of(tester.element(find.text('Inicio')));
      navigator.push(MaterialPageRoute<void>(builder: (_) => FluxerQuizPlayScreen(source: QuizHubSource(QuizGame({...hub.game, 'mode': 'daily'})))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await readAnswer(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.text('0 de 2 aciertos'), findsOneWidget);
      await leave(tester);
      await tester.pumpAndSettle();
      expect(find.byType(FluxerQuizPlayScreen), findsNothing);
      expect(find.text('Inicio'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  for (final (name, width, height) in [('apaisada', 160, 90), ('cuadrada', 100, 100), ('de pie', 60, 90)]) {
    for (final (layout, size) in [
      (InterfaceLayout.tv, const Size(960, 540)),
      (InterfaceLayout.desktop, const Size(1600, 900)),
      (InterfaceLayout.phone, const Size(360, 740)),
    ]) {
      testWidgets('el recuadro de una imagen $name tiene su forma (${layout.name})', (tester) async {
        final url = hub.image = 'https://x/$width.png';
        const paths = MethodChannel('plugins.flutter.io/path_provider');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, (_) async => Directory.systemTemp.path);
        addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, null));
        final image = await tester.runAsync(() async {
          final recorder = ui.PictureRecorder();
          Canvas(recorder).drawRect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), Paint()..color = const Color(0xFF1565C0));
          return recorder.endRecording().toImage(width, height);
        });
        imageCache.putIfAbsent(CachedNetworkImageProvider(url), () => OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: image!))));
        addTearDown(imageCache.clear);
        await open(tester, layout, size);
        final box = tester.getSize(find.ancestor(of: find.byType(OfflineAwareImage), matching: find.byType(Container)).first);
        expect(box.width / box.height, closeTo(width / height, 0.02));
        expect(tester.takeException(), isNull);
        await _shot(tester, 'forma_${width}_${layout.name}');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 30));
      });
    }
  }

  testWidgets('con la opción, soltar la cruceta ya elige', (tester) async {
    await prefs.set(FluxerQuiz.releasePicks, true);
    await open(tester, InterfaceLayout.tv, const Size(960, 540));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(hub.sent, isEmpty);
    // Medio segundo para cambiar de idea.
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(milliseconds: 300));
    expect(hub.sent, isEmpty);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump(const Duration(milliseconds: 800));
    expect(hub.sent, isEmpty);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump(const Duration(milliseconds: 600));
    expect(hub.sent.single['choice'], 0);
  });

  testWidgets('a los 2 segundos de contestar pasa sola, menos al preguntar si sale', (tester) async {
    await open(tester, InterfaceLayout.phone, const Size(390, 844));
    await tester.tap(find.text('Armageddon'));
    await readAnswer(tester);
    expect(find.text('Siguiente'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
    await _shot(tester, 'phone_filling');
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Pregunta 1 de 2'), findsOneWidget);
    await tester.tap(find.text('Seguir jugando'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Pregunta 1 de 2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump();
    expect(find.text('Pregunta 2 de 2'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('en el móvil se toca, y salir pregunta antes', (tester) async {
    await open(tester, InterfaceLayout.phone, const Size(390, 844));
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('¿Salir de la partida?'), findsOneWidget);
    await _shot(tester, 'phone_0');
    await tester.tap(find.text('Seguir jugando'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await _shot(tester, 'phone_1');
    await tester.tap(find.text('Armageddon'));
    await readAnswer(tester);
    expect(hub.sent.single['choice'], 3);
    await _shot(tester, 'phone_2');
    await tester.tap(find.text('Siguiente'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Pregunta 2 de 2'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  for (final (layout, size, platform) in [
    (InterfaceLayout.tv, const Size(960, 540), TargetPlatform.android),
    (InterfaceLayout.desktop, const Size(1600, 900), TargetPlatform.linux),
    (InterfaceLayout.phone, const Size(390, 844), TargetPlatform.android),
  ]) {
    testWidgets('el inicio, la clasificación y las estadísticas (${layout.name})', (tester) async {
      Future<void> settle() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
      }

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pump();
        await tester.tap(finder);
        await settle();
      }

      await open(tester, layout, size, home: const FluxerQuizScreen());
      await settle();
      await _shot(tester, '${layout.name}_home');
      for (final link in ['Mis logros', 'Mis avatares']) {
        expect(find.text(link), findsOneWidget);
      }
      await tap(find.text('Clasificación'));
      expect(find.text('Persona 3'), findsOneWidget);
      expect(find.text('Señor de los maratones 1'), findsOneWidget);
      await _shot(tester, '${layout.name}_ranking');
      await tap(find.byIcon(Icons.arrow_back));
      await tap(find.text('Mis estadísticas'));
      // En la tele, la última línea queda más abajo.
      expect(find.text('31 / 50 (62 %)', skipOffstage: false), findsNWidgets(2));
      await _shot(tester, '${layout.name}_stats');
      await tap(find.byIcon(Icons.arrow_back));

      // Difícil en Cine no llega a cinco preguntas.
      await tap(find.text('Cine'));
      await tap(find.text('Difícil'));
      await tap(find.text('Fácil'));
      await tap(find.byKey(const ValueKey('quiz-free')));
      expect(hub.sent.single, {'mode': 'free', 'category_id': 1, 'difficulty': 1});
      Navigator.of(tester.element(find.byType(FluxerQuizPlayScreen))).pop();
      await settle();

      // Al acabar el primer reto, pregunta por la clasificación una vez.
      for (final asks in [true, false]) {
        await tap(find.byKey(const ValueKey('quiz-daily')));
        hub.daily = 'done';
        Navigator.of(tester.element(find.byType(FluxerQuizPlayScreen))).pop();
        await settle();
        expect(find.text('Nombre en la clasificación'), asks ? findsOneWidget : findsNothing);
        if (!asks) break;
        // Sale su nombre de la app; para poner otro, el botón.
        expect(find.text('Marina'), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        await _shot(tester, '${layout.name}_name_default');
        await tap(find.text('Cambiar nombre'));
        await tester.enterText(find.byType(TextField), 'admin');
        await tap(find.text('Salir con este nombre'));
        expect(find.text('Ese nombre no se puede usar.'), findsOneWidget);
        await _shot(tester, '${layout.name}_name');
        hub.daily = 'new';
        await tap(find.text('No salir'));
        expect(hub.sent.last['public'], isFalse);
      }
      await _shot(tester, '${layout.name}_done');
    }, variant: TargetPlatformVariant.only(platform));
  }

  for (final size in const [Size(960, 540), Size(1280, 720), Size(1920, 1080), Size(1536, 730)]) {
    testWidgets('el inicio cabe en una pantalla de ${size.width.toInt()}×${size.height.toInt()}', (tester) async {
      hub.name = 'Un nombre bien largo';
      for (final daily in ['new', 'done']) {
        hub.daily = daily;
        await open(tester, InterfaceLayout.tv, size, home: FluxerQuizScreen(key: ValueKey(daily)));
        await tester.pump(const Duration(milliseconds: 400));
        final column = tester.state<ScrollableState>(find.ancestor(of: find.text('Partida libre'), matching: find.byType(Scrollable)).first);
        expect(column.position.maxScrollExtent, 0);
        final row = [for (final text in ['Mis estadísticas', 'Nombre público: Un nombre bien largo', 'Elegir al soltar la cruceta']) tester.getCenter(find.text(text)).dy];
        expect(row.toSet(), hasLength(1));
        await _shot(tester, 'cabe_${size.width.toInt()}_$daily');
      }
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  testWidgets('el inicio se recorre con el mando', (tester) async {
    await open(tester, InterfaceLayout.tv, const Size(960, 540), home: const FluxerQuizScreen());
    await tester.pump(const Duration(milliseconds: 400));
    String? text() => find
        .descendant(of: find.byElementPredicate((e) => e == FocusManager.instance.primaryFocus?.context), matching: find.byType(Text))
        .evaluate()
        .map((e) => (e.widget as Text).data)
        .firstOrNull;
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(text(), 'Jugar');
    await press(LogicalKeyboardKey.arrowDown);
    for (var i = 0; i < 8 && text() != 'Cine'; i++) {
      await press(text() == 'Todo' ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft);
      // Si las categorías ocupan dos líneas, de la segunda se sube a la primera.
      for (var j = 0; j < 3 && ['Cualquiera', 'Anime y manga', 'Dibujos animados y animación'].contains(text()); j++) {
        await press(LogicalKeyboardKey.arrowUp);
      }
    }
    expect(text(), 'Cine');
    await press(LogicalKeyboardKey.select);
    for (var i = 0; i < 8 && text() != 'Jugar'; i++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    expect(text(), 'Jugar');
    await press(LogicalKeyboardKey.select);
    expect(hub.sent.single, {'mode': 'free', 'category_id': 1, 'difficulty': null});
    await tester.pump(const Duration(milliseconds: 500));
    Navigator.of(tester.element(find.byType(FluxerQuizPlayScreen))).pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    // Bajando se llega a los botones de abajo.
    bool below() => text() == 'Elegir al soltar la cruceta' || (text()?.startsWith('Sin nombre público') ?? false);
    for (var i = 0; i < 8 && !below(); i++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    expect(text(), anyOf('Elegir al soltar la cruceta', startsWith('Sin nombre público')));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('el gráfico se recorre con el mando, saltando los días sin jugar', (tester) async {
    await open(tester, InterfaceLayout.tv, const Size(960, 540), home: const FluxerQuizStatsScreen());
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 300));
    }

    bool focused() => Focus.of(tester.element(find.text('Reto diario · Últimos 30 días'))).hasFocus;
    for (var i = 0; i < 3 && !focused(); i++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    expect(focused(), isTrue);
    expect(find.text('Hoy: 3886 puntos · 19 de 30 aciertos'), findsOneWidget);
    await press(LogicalKeyboardKey.arrowRight);
    expect(focused(), isTrue);
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.arrowLeft);
    expect(find.text('24 dic: 0 puntos · 0 de 30 aciertos'), findsOneWidget);
    await press(LogicalKeyboardKey.arrowLeft);
    expect(find.text('20 dic: 6936 puntos · 29 de 30 aciertos'), findsOneWidget);
    await _shot(tester, 'grafico_tv');
    await press(LogicalKeyboardKey.arrowDown);
    expect(focused(), isFalse);
    await press(LogicalKeyboardKey.arrowUp);
    expect(focused(), isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('el gráfico se toca en el móvil', (tester) async {
    await open(tester, InterfaceLayout.automatic, const Size(390, 844), home: const FluxerQuizStatsScreen());
    await _shot(tester, 'grafico_movil');
    final chart = tester.getRect(find.descendant(of: find.byType(QuizChart), matching: find.byType(CustomPaint)).last);
    await tester.tapAt(chart.centerRight - const Offset(18, 0));
    await tester.pump();
    expect(find.text('27 dic: 2543 puntos · 15 de 30 aciertos'), findsOneWidget);
    await tester.tapAt(chart.centerLeft);
    await tester.pump();
    expect(find.text('29 nov: sin jugar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('sin retos jugados, o con un Hub de antes, no hay gráfico', (tester) async {
    for (final recent in [null, {'today': '2026-12-28', 'days': 30, 'scores': <Object>[]}]) {
      hub.recent = recent;
      await open(tester, InterfaceLayout.automatic, const Size(390, 844), home: FluxerQuizStatsScreen(key: UniqueKey()));
      expect(find.text('Partidas'), findsOneWidget);
      expect(find.byType(QuizChart), findsNothing);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  test('las líneas del gráfico van en números redondos', () {
    expect([0, 40, 900, 6936, 7400].map(quizChartStep), [10, 20, 500, 2000, 5000]);
  });

  test('sin conexión al contestar, reintentar sigue donde iba', () async {
    final session = FluxerQuizSession(QuizHubSource(QuizGame(hub.game)));
    addTearDown(session.dispose);
    await session.next();
    hub.offline = true;
    await session.answer(1);
    expect(session.phase, QuizPhase.failed);
    hub.offline = false;
    await session.next();
    expect(session.phase, QuizPhase.asking);
    expect(session.picked, isNull);
  });

  test('el inicio solo deja jugar con bastantes preguntas', () {
    final home = QuizHome({
      'profile': {'name': null, 'public': false, 'asked': false},
      'daily': null,
      'free': {
        'questions': 10, 'min_questions': 5, 'total': 9, 'by_difficulty': {'1': 6, '2': 3, '3': 0},
        'categories': [{'id': 1, 'name': 'Cine', 'total': 5, 'by_difficulty': {'1': 2, '2': 3, '3': 0}}],
      },
    });
    expect(home.canPlay(), isTrue);
    expect(home.canPlay(difficulty: 2), isFalse);
    expect(home.canPlay(category: home.categories.single), isTrue);
    expect(home.canPlay(category: home.categories.single, difficulty: 1), isFalse);
  });

  test('las del reto traen sus piezas y el inicio avisa si hay que actualizar', () {
    final q = QuizQuestion({
      'id': 7, 'text': '¿Qué suena?', 'answers': ['A', 'B'], 'image_url': 'https://hub/i.png', 'reveal': 'tiles',
      'audio_url': 'https://hub/s.mp3', 'detail': 'Apoyo', 'photos': ['https://hub/p.png'], 'answer_images': [null, 'https://hub/a.png'],
    });
    expect(q.kind, isNull);
    expect(q.cover, QuizKind.tiles);
    expect(q.hasSound, isTrue);
    expect(q.duel, isTrue);
    expect(q.answerImages, [null, 'https://hub/a.png']);
    expect(QuizQuestion({'id': 1, 'kind': 'pixels', 'image_url': 'x'}).cover, QuizKind.pixels);
    expect(QuizQuestion({'id': 1, 'text': 'Sin nada'}).cover, isNull);
    expect(FluxerHubClient.quizFeatures, containsAll(['answers2', 'answers3', 'reveal', 'detail', 'photos', 'answer_images', 'audio']));

    final home = QuizHome({'profile': {}, 'daily': {'total': 30, 'status': 'new', 'update': true}, 'free': null});
    expect(home.dailyUpdate, isTrue);
    expect(QuizHome({'profile': {}, 'daily': {'total': 30, 'status': 'new'}, 'free': null}).dailyUpdate, isFalse);
  });
}
