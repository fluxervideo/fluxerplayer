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
import 'package:moonfin/ui/widgets/focus/locked_focus_row.dart';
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
    expect(files, {for (final sound in FluxerSound.values) if (sound != FluxerSound.own) '${sound.file}.mp3'});
  });

  test('el ajuste manda, y con un vídeo o un tráiler se callan', () async {
    bool on(FluxerSound sound) => FluxerSounds.allowed(sound);
    expect(FluxerSound.values.where(on), FluxerSound.values);

    heard.busy = true;
    expect([on(FluxerSound.notice), on(FluxerSound.step0), on(FluxerSound.quizRight)], [false, false, true]);
    heard.busy = false;
    PlayerRouteObserver.instance.isPlayerActive.value = true;
    expect(FluxerSound.values.where(on), isEmpty);
    PlayerRouteObserver.instance.isPlayerActive.value = false;

    await prefs.set(FluxerSounds.preference, FluxerSoundMode.quiz);
    expect(FluxerSound.values.where(on), FluxerSound.values.where((s) => s.ofQuiz));
    await prefs.set(FluxerSounds.preference, FluxerSoundMode.none);
    expect(FluxerSound.values.where(on), isEmpty);
  });

  test('el de Navidad toca «Jingle Bells», y al acabar vuelve a empezar', () {
    expect([for (var i = 0; i < 11; i++) FluxerMenuSound.christmas.at(i).name.substring(4)].join(), '22222224012');
    expect(FluxerMenuSound.christmas.at(49), FluxerSound.bell2);
    expect(FluxerMenuSound.christmas.at(48), FluxerSound.bell0);
    for (final menu in FluxerMenuSound.values) {
      expect(menu.sounds.every((s) => s.ofMenu && !s.ofQuiz), isTrue);
    }
    expect(FluxerSound.values.where((s) => s.ofMenu), [for (final menu in FluxerMenuSound.values) ...menu.sounds]);
  });

  testWidgets('suena al moverse, y no al abrir ni al volver', (tester) async {
    FluxerMenuSounds.instance.listen();
    addTearDown(FluxerMenuSounds.instance.unlisten);
    Future<void> wait() => tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 90)));

    await tester.pumpWidget(MaterialApp(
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
    expect(heard.take(), isEmpty);
    await wait();
    Navigator.of(tester.element(find.text('ficha'))).pop();
    await tester.pumpAndSettle();
    expect(heard.take(), isEmpty);
  });

  testWidgets('en una fila de portadas suena hacia los lados, y no al llegar al final', (tester) async {
    FluxerMenuSounds.instance.listen();
    addTearDown(FluxerMenuSounds.instance.unlisten);
    await tester.pumpWidget(MaterialApp(
      home: LockedFocusRow<int>(
        hubKey: 'fila',
        items: const [0, 1],
        autofocus: true,
        height: 50,
        itemExtent: 50,
        itemBuilder: (_, item, _, _) => Text('$item'),
      ),
    ));
    await tester.pump();
    heard.take();
    Future<List<String>> press(LogicalKeyboardKey key) async {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 90)));
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(seconds: 1));
      return heard.take();
    }

    expect(await press(LogicalKeyboardKey.arrowRight), hasLength(1));
    expect(await press(LogicalKeyboardKey.arrowRight), isEmpty);
    expect(await press(LogicalKeyboardKey.arrowLeft), hasLength(1));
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

  testWidgets('el ajuste se ve', (tester) async {
    PlatformDetection.setInterfaceLayout(InterfaceLayout.desktop);
    addTearDown(() => PlatformDetection.setInterfaceLayout(InterfaceLayout.phone));
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(locale: Locale('es'), home: FluxerOwnSettingsScreen()));
    await tester.pump();
    expect(find.byIcon(Icons.music_note_outlined), findsOneWidget);
  });
}
