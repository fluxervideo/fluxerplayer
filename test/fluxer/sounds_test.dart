import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz_session.dart';
import 'package:moonfin/fluxer/setup/fluxer_own_settings_screen.dart';
import 'package:moonfin/fluxer/sound/fluxer_quiz_sounds.dart';
import 'package:moonfin/fluxer/sound/fluxer_sounds.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/navigation/app_router.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Heard implements FluxerSoundOutput {
  final played = <String>[];
  @override
  bool busy = false;
  @override
  void prepare(FluxerSound sound) {}
  @override
  void play(FluxerSound sound) => played.add(sound.name);
  @override
  void music(bool on) => played.add(on ? 'música' : 'sin música');
  @override
  void stop(Iterable<FluxerSound> sounds) {}

  List<String> take() {
    final all = [...played];
    played.clear();
    return all;
  }
}

/// Cinco preguntas de 12 s con la primera buena; la última trae su sonido.
class _Source extends QuizSource {
  int _at = 0, _streak = 0;

  QuizGame _game({bool finished = false}) => QuizGame({'id': 1, 'total': 5, 'answered': _at, 'streak': _streak, 'finished': finished});

  @override
  QuizGame get game => _game();

  @override
  Future<QuizNext> next() async {
    _at++;
    return (
      game: _game(),
      question: QuizQuestion({
        'id': _at,
        'number': _at,
        'total': 5,
        'text': '?',
        'answers': ['a', 'b', 'c', 'd'],
        'seconds': 12,
        'limit_ms': 12000,
        'left_ms': 12000,
        if (_at == 5) 'audio_url': 'https://example.com/a.mp3',
      }),
      rewards: const <QuizReward>[],
    );
  }

  @override
  Future<QuizAnswered> answer(QuizQuestion q, int? choice, Duration took) async {
    _streak = choice == 0 ? _streak + 1 : 0;
    return (game: _game(finished: _at == 5), result: QuizResult({'correct': choice == 0, 'correct_choice': 0, 'points': 1}), rewards: const <QuizReward>[]);
  }

}

void main() {
  late UserPreferences prefs;
  late _Heard heard;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    GetIt.instance
      ..registerSingleton<PreferenceStore>(store)
      ..registerSingleton<UserPreferences>(prefs);
    FluxerSounds.output = heard = _Heard();
  });

  tearDown(() async {
    FluxerSounds.output = null;
    PlayerRouteObserver.instance.isPlayerActive.value = false;
    await GetIt.instance.reset();
  });

  test('están todos los archivos, y ninguno de más', () {
    final files = Directory('assets/fluxer/sounds').listSync().map((f) => f.uri.pathSegments.last).toSet();
    expect(files, {for (final sound in FluxerSound.values) '${sound.file}.mp3'});
  });

  test('el ajuste manda, y con un vídeo o un tráiler se callan', () async {
    bool on(FluxerSound sound) => FluxerSounds.allowed(sound);
    expect([on(FluxerSound.open), on(FluxerSound.notice), on(FluxerSound.quizRight), on(FluxerSound.step0)], [true, true, true, false]);
    await prefs.set(FluxerSounds.stepsPreference, true);
    expect(on(FluxerSound.step0), isTrue);

    heard.busy = true;
    expect([on(FluxerSound.open), on(FluxerSound.step0), on(FluxerSound.quizRight)], [false, false, true]);
    heard.busy = false;
    PlayerRouteObserver.instance.isPlayerActive.value = true;
    expect(FluxerSound.values.where(on), isEmpty);
    PlayerRouteObserver.instance.isPlayerActive.value = false;

    await prefs.set(FluxerSounds.preference, FluxerSoundMode.quiz);
    expect(FluxerSound.values.where(on), FluxerSound.values.where((s) => s.ofQuiz));
    await prefs.set(FluxerSounds.preference, FluxerSoundMode.none);
    expect(FluxerSound.values.where(on), isEmpty);
  });

  testWidgets('moverse, abrir y volver', (tester) async {
    await prefs.set(FluxerSounds.stepsPreference, true);
    FluxerMenuSounds.instance.listen();
    addTearDown(FluxerMenuSounds.instance.unlisten);
    Future<void> wait() => tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 90)));

    await tester.pumpWidget(MaterialApp(
      navigatorObservers: [FluxerSoundObserver()],
      home: Builder(
        builder: (context) => Column(
          children: [
            for (var i = 0; i < 3; i++)
              TextButton(
                autofocus: i == 0,
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('ficha')))),
                child: Text('$i'),
              ),
          ],
        ),
      ),
    ));
    await tester.pump();
    expect(heard.take(), isEmpty);

    await wait();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await wait();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(heard.take(), ['step0', 'step1']);

    await wait();
    // Al llegar al final no se mueve: no suena.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(heard.take(), isEmpty);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(heard.take(), ['open']);
    await wait();
    Navigator.of(tester.element(find.text('ficha'))).pop();
    await tester.pumpAndSettle();
    expect(heard.take(), ['back']);
  });

  test('una partida entera', () {
    fakeAsync((async) {
      final session = FluxerQuizSession(_Source());
      final sounds = FluxerQuizSounds(session);
      void next() {
        session.next();
        async.flushMicrotasks();
      }

      void answer(int? choice) {
        session.answer(choice);
        async.flushMicrotasks();
      }

      for (var i = 0; i < 3; i++) {
        next();
        answer(0);
      }
      expect(heard.take().where((s) => s != 'sin música'), ['música', 'quizPick', 'quizRight', 'música', 'quizPick', 'quizRight', 'música', 'quizPick', 'quizStreak']);
      next();
      answer(2);
      expect(heard.take().where((s) => s != 'sin música'), ['música', 'quizPick', 'quizWrong']);
      // Con su propio sonido, sin música; y sin contestar.
      next();
      answer(null);
      expect(heard.take().where((s) => s != 'sin música'), ['quizTime']);
      sounds.dispose();
      session.dispose();
      async.elapse(const Duration(seconds: 6));
    });
  });

  testWidgets('el ajuste se ve, y el de moverse solo con todos', (tester) async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.desktop);
    addTearDown(() => PlatformDetection.setInterfaceLayout(InterfaceLayout.phone));
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(locale: Locale('es'), home: FluxerOwnSettingsScreen()));
    await tester.pump();
    expect(find.byIcon(Icons.music_note_outlined), findsOneWidget);
    expect(find.byIcon(Icons.water_drop_outlined), findsOneWidget);
    await prefs.set(FluxerSounds.preference, FluxerSoundMode.none);
    await tester.pump();
    expect(find.byIcon(Icons.water_drop_outlined), findsNothing);
  });
}
