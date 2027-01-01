import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/data/services/theme_music_service.dart';
import 'package:moonfin/fluxer/sagas/fluxer_saga_list.dart';
import 'package:moonfin/fluxer/sound/fluxer_sounds.dart';
import 'package:moonfin/fluxer/universes/fluxer_universe_music.dart';
import 'package:moonfin/fluxer/universes/fluxer_universes.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/navigation/route_lifecycle_observer.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Music extends Mock implements ThemeMusicService {}

void main() {
  late _Music music;
  late UserPreferences prefs;
  const url = 'https://hub.example/a.mp3';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    music = _Music();
    when(() => music.playForUniverse(any(), any(), volume: any(named: 'volume'))).thenAnswer((_) async {});
    GetIt.instance
      ..registerSingleton<PreferenceStore>(store)
      ..registerSingleton<UserPreferences>(prefs)
      ..registerSingleton<ThemeMusicService>(music);
  });
  tearDown(GetIt.instance.reset);

  Widget app(String? url) => MaterialApp(
        navigatorObservers: [pageRouteLifecycleObserver],
        home: FluxerUniverseMusic(url: url, child: const Scaffold(body: Text('universo'))),
      );
  void played(int times) => verify(() => music.playForUniverse(any(), url, volume: any(named: 'volume'))).called(times);
  void silent() => verifyNever(() => music.playForUniverse(any(), any(), volume: any(named: 'volume')));

  test('la manda el Hub', () {
    expect(FluxerUniverse.parse({'id': 1, 'music_url': url})!.music, url);
    expect(FluxerUniverse.parse({'id': 1, 'music_url': null})!.music, isNull);
    final sagas = FluxerUniverse.parse({
      'id': 1,
      'sagas': [
        {'id': 2, 'music_url': url},
        {'id': 3, 'music_url': null},
      ],
    })!.sagas;
    expect(sagas.map((s) => s.music), [url, null]);
    expect(Uri.parse(FluxerSagaList.universeLocation(2, name: 'a', universe: 'b', music: url)).queryParameters['music'], url);
    expect(FluxerSagaList.universeLocation(3, name: 'a', universe: 'b'), isNot(contains('music')));
  });

  testWidgets('suena al saberse, calla con otra página delante y sigue al volver', (tester) async {
    await tester.pumpWidget(app(null));
    silent();
    await tester.pumpWidget(app(url));
    played(1);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    // Un menú o un diálogo no la para.
    showDialog<void>(context: tester.element(find.text('universo')), builder: (_) => const Text('menú'));
    await tester.pumpAndSettle();
    verifyNever(() => music.leaveUniverse(any()));
    navigator.pop();
    await tester.pumpAndSettle();

    navigator.push(MaterialPageRoute<void>(builder: (_) => const Text('ficha')));
    await tester.pumpAndSettle();
    verify(() => music.leaveUniverse(any())).called(1);
    navigator.pop();
    await tester.pumpAndSettle();
    played(1);

    await tester.pumpWidget(const SizedBox());
    verify(() => music.leaveUniverse(any())).called(1);
  });

  testWidgets('tiene su volumen, aparte del de las fichas', (tester) async {
    await prefs.set(UserPreferences.themeMusicVolume, 10);
    await tester.pumpWidget(app(url));
    verify(() => music.playForUniverse(any(), url, volume: 50)).called(1);

    await tester.pumpWidget(const SizedBox());
    await prefs.set(FluxerUniverseMusic.volume, 85);
    await tester.pumpWidget(app(url));
    verify(() => music.playForUniverse(any(), url, volume: 85)).called(1);
  });

  testWidgets('se puede quitar', (tester) async {
    await prefs.set(FluxerUniverseMusic.preference, false);
    await tester.pumpWidget(app(url));
    silent();
  });

  testWidgets('sin sonidos en la app, tampoco', (tester) async {
    await prefs.set(FluxerSounds.preference, FluxerSoundMode.none);
    await tester.pumpWidget(app(url));
    silent();
  });
}
