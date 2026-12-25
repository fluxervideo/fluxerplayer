import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/fluxer/gaming/fluxer_rewards.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz.dart';
import 'package:moonfin/fluxer/gaming/quiz/fluxer_quiz_podium.dart';
import 'package:moonfin/fluxer/home_new/fluxer_new_home_bar.dart';
import 'package:moonfin/fluxer/motion/fluxer_card_flight.dart';
import 'package:moonfin/fluxer/motion/fluxer_cascade.dart';
import 'package:moonfin/fluxer/motion/fluxer_count.dart';
import 'package:moonfin/fluxer/motion/fluxer_focus_glide.dart';
import 'package:moonfin/fluxer/motion/fluxer_medal_drop.dart';
import 'package:moonfin/fluxer/motion/fluxer_motion.dart';
import 'package:moonfin/fluxer/motion/fluxer_pops.dart';
import 'package:moonfin/fluxer/motion/fluxer_progress.dart';
import 'package:moonfin/fluxer/motion/fluxer_roulette.dart';
import 'package:moonfin/fluxer/motion/fluxer_saga_fan.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Con FLUXER_SHOTS=<carpeta> guarda cada momento como imagen.
final _shots = Platform.environment['FLUXER_SHOTS'];
final _boundary = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  if (_shots == null) return;
  await tester.runAsync(() async {
    final image = await (_boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/motion_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

final _art = [for (final name in const ['clapperboard', 'genres', 'kf', 'moonfin']) File('assets/icons/$name.png').absolute.path];

const _ring = BoxDecoration(border: Border.fromBorderSide(BorderSide(color: Colors.white, width: 3)));

Widget _app(Widget child, {bool still = false}) => RepaintBoundary(
      key: _boundary,
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        debugShowCheckedModeBanner: false,
        builder: (context, page) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: FluxerFocusGlide(child: page!),
        ),
        home: Scaffold(body: child),
      ),
    );

void main() {
  late UserPreferences prefs;

  setUpAll(() async {
    if (_shots == null) return;
    for (final (family, path) in [
      ('Roboto', 'assets/fonts/Roboto-Regular.ttf'),
      ('MaterialIcons', '${Platform.environment['FLUTTER_ROOT'] ?? '/home/devilgaia/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())))).load();
    }
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    GetIt.instance
      ..registerSingleton<PreferenceStore>(store)
      ..registerSingleton<UserPreferences>(prefs);
  });
  tearDown(() => GetIt.instance.reset());

  test('vienen encendidas y se apagan en Ajustes', () async {
    expect(FluxerMotion.wanted(prefs), isTrue);
    await prefs.set(FluxerMotion.preference, false);
    expect(FluxerMotion.wanted(prefs), isFalse);
  });

  group('el marco', () {
    Widget cards(ValueNotifier<int> at) => ValueListenableBuilder(
          valueListenable: at,
          builder: (_, value, _) => Row(
            children: [
              for (var i = 0; i < 4; i++)
                SizedBox(width: 100, height: 150, child: i == value ? const FluxerGlideRing(decoration: _ring) : const SizedBox()),
            ],
          ),
        );

    testWidgets('resbala de una a otra y lo acaba dibujando la tarjeta', (tester) async {
      final at = ValueNotifier(0);
      await tester.pumpWidget(_app(cards(at)));
      await tester.pump();
      Finder drawn() => find.descendant(of: find.byType(FluxerGlideRing), matching: find.byType(DecoratedBox));
      expect(drawn(), findsOneWidget);
      at.value = 2;
      await tester.pump();
      expect(drawn(), findsNothing);
      final overlay = tester.renderObject(find.descendant(of: find.byType(FluxerFocusGlide), matching: find.byType(CustomPaint)).last);
      await tester.pump(const Duration(milliseconds: 80));
      Rect? rect;
      expect(
        overlay,
        paints
          ..something((method, args) {
            if (method == #drawDRRect || method == #drawRect) rect = args.first is RRect ? (args.first as RRect).outerRect : args.first as Rect;
            return rect != null;
          }),
      );
      expect(rect!.left, inExclusiveRange(0, 200));
      // Otra a medio camino: sigue desde donde iba.
      at.value = 3;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(drawn(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin animaciones, salta', (tester) async {
      final at = ValueNotifier(0);
      await tester.pumpWidget(_app(cards(at), still: true));
      at.value = 1;
      await tester.pump();
      expect(find.descendant(of: find.byType(FluxerGlideRing), matching: find.byType(DecoratedBox)), findsOneWidget);
    });
  });

  group('la carátula vuela a su ficha', () {
    Widget page() => Builder(
          builder: (context) => Align(
            alignment: Alignment.bottomRight,
            child: SizedBox(
              width: 100,
              height: 150,
              child: GestureDetector(
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  settings: const RouteSettings(name: '/item/:itemId'),
                  builder: (_) => const Scaffold(body: Center(child: Text('Ficha'))),
                )),
                child: const FluxerFlightSource(
                  image: ColoredBox(key: ValueKey('flying'), color: Colors.red),
                  aspect: 2 / 3,
                  focused: false,
                  child: ColoredBox(color: Colors.red, child: SizedBox.expand()),
                ),
              ),
            ),
          ),
        );

    testWidgets('sale de la tarjeta, y al volver hace el camino contrario', (tester) async {
      await tester.pumpWidget(_app(page()));
      final card = tester.getRect(find.byType(FluxerFlightSource));
      await tester.tap(find.byType(FluxerFlightSource));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      Rect flying() => tester.getRect(find.byKey(const ValueKey('flying')));
      expect((flying().topLeft - card.topLeft).distance, lessThan(20));
      await tester.pump(const Duration(milliseconds: 180));
      expect(flying().height, greaterThan(card.height * 1.3));
      await _shot(tester, 'ficha');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('flying')), findsNothing);
      expect(find.text('Ficha'), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect((flying().topLeft - card.topLeft).distance, lessThan(60));
      await tester.pumpAndSettle();
      expect(find.text('Ficha'), findsNothing);
      // La tarjeta se vuelve a ver.
      expect(tester.widget<Opacity>(find.descendant(of: find.byType(FluxerFlightSource), matching: find.byType(Opacity)).first).opacity, 1);
    });

    testWidgets('sin animaciones se abre sin más', (tester) async {
      await tester.pumpWidget(_app(page(), still: true));
      await tester.tap(find.byType(FluxerFlightSource));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byKey(const ValueKey('flying')), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('Ficha'), findsOneWidget);
    });
  });

  testWidgets('la píldora resbala hasta la pestaña nueva', (tester) async {
    final keys = [GlobalKey(), GlobalKey()];
    Widget bar(int at) => _app(Align(
          alignment: Alignment.topLeft,
          child: FluxerTabMarker(
            target: keys[at],
            color: Colors.red,
            child: Row(mainAxisSize: MainAxisSize.min, children: [for (final key in keys) SizedBox(key: key, width: 100, height: 40)]),
          ),
        ));
    Finder paint() => find.descendant(of: find.byType(FluxerTabMarker), matching: find.byType(CustomPaint)).first;
    await tester.pumpWidget(bar(0));
    expect(paint(), paints..rrect(rrect: RRect.fromLTRBR(0, 0, 100, 40, const Radius.circular(20))));
    await tester.pumpWidget(bar(1));
    await tester.pump(const Duration(milliseconds: 120));
    expect(paint(), isNot(paints..rrect(rrect: RRect.fromLTRBR(100, 0, 200, 40, const Radius.circular(20)))));
    await tester.pumpAndSettle();
    expect(paint(), paints..rrect(rrect: RRect.fromLTRBR(100, 0, 200, 40, const Radius.circular(20))));
  });

  testWidgets('las tarjetas entran en cascada una sola vez, y otra al volver', (tester) async {
    final cascade = FluxerCascadeController();
    addTearDown(cascade.dispose);
    Widget row({Key? key}) => _app(FluxerCascadeScope(
          controller: cascade,
          child: FluxerCascade(
            key: key,
            id: 'fila',
            firstShown: () => 0,
            builder: (_, wrap) => Row(children: [for (var i = 0; i < 5; i++) wrap(i, Text('$i'))]),
          ),
        ));
    double opacity(int i) => tester.widget<Opacity>(find.ancestor(of: find.text('$i'), matching: find.byType(Opacity)).first).opacity;
    await tester.pumpWidget(row());
    await tester.pump(const Duration(milliseconds: 150));
    expect(opacity(0), greaterThan(opacity(3)));
    await tester.pumpAndSettle();
    expect([for (var i = 0; i < 5; i++) opacity(i)], everyElement(1));
    // Al salir y entrar en la pantalla, ya puesta.
    await tester.pumpWidget(row(key: UniqueKey()));
    expect(opacity(4), 1);
    cascade.replay(except: 'fila');
    await tester.pump();
    expect(opacity(4), 1);
    cascade.replay();
    await tester.pump();
    expect(opacity(4), 0);
    await tester.pumpAndSettle();
  });

  testWidgets('la barra crece desde donde iba, y espera a que se vea', (tester) async {
    Widget bar(double value, {bool seen = true}) => _app(TickerMode(
          enabled: seen,
          child: FluxerProgress(id: 'x', value: value, builder: (_, part, moving) => Text('${(part * 100).round()} $moving')),
        ));
    await tester.pumpWidget(bar(0.2));
    expect(find.text('20 false'), findsOneWidget);
    await tester.pumpWidget(bar(0.6, seen: false));
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('20 true'), findsOneWidget);
    await tester.pumpWidget(bar(0.6));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('20 true'), findsNothing);
    expect(find.text('60 false'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('60 false'), findsOneWidget);
  });

  testWidgets('el número cuenta hasta el total', (tester) async {
    Widget count(int value) => _app(FluxerCount(value: value, builder: (_, v) => Text('$v')));
    await tester.pumpWidget(count(100));
    expect(find.text('100'), findsOneWidget);
    await tester.pumpWidget(count(200));
    expect(find.text('100'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('200'), findsOneWidget);
  });

  testWidgets('el corazón late solo al marcarlo', (tester) async {
    Widget heart(bool on) => _app(Center(child: FluxerIconPop(icon: Icons.favorite, active: on, child: const Icon(Icons.favorite, size: 40))));
    double scale() => tester.widget<Transform>(find.descendant(of: find.byType(FluxerPop), matching: find.byType(Transform)).first).transform.getMaxScaleOnAxis();
    await tester.pumpWidget(heart(true));
    await tester.pump(const Duration(milliseconds: 200));
    expect(scale(), 1);
    await tester.pumpWidget(heart(false));
    await tester.pumpWidget(heart(true));
    await tester.pump(const Duration(milliseconds: 280));
    expect(scale(), greaterThan(1.1));
    await _shot(tester, 'corazon');
    await tester.pumpAndSettle();
    expect(scale(), 1);
  });

  testWidgets('la saga abre sus portadas al elegirla', (tester) async {
    FluxerSagaFan.postersOf = (_) async => ['a', 'b', 'c'];
    const item = AggregatedItem(id: '1', serverId: 's', rawData: {'FluxerSaga': true, 'ProviderIds': {'Tmdb': '5'}});
    expect(FluxerSagaFan.applies(item), isTrue);
    Widget saga(bool focused) => _app(Center(
          child: FluxerSagaFan(item: item, focused: focused, width: 100, height: 150, child: const SizedBox(width: 100, height: 150)),
        ));
    await tester.pumpWidget(saga(false));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ClipRRect), findsNothing);
    await tester.pumpWidget(saga(true));
    await tester.pump(const Duration(milliseconds: 310));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.descendant(of: find.byType(FluxerSagaFan), matching: find.byType(ClipRRect)), findsNWidgets(3));
    await tester.pumpWidget(saga(false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.descendant(of: find.byType(FluxerSagaFan), matching: find.byType(ClipRRect)), findsNothing);
  });

  group('el logro', () {
    final data = FluxerRewardsData({
      'rarities': [{'key': 'gold', 'frame_url': null}],
      'achievements': [
        {'id': 1, 'name': 'Viejo', 'owned': true, 'new': true, 'earned_at': '2026-12-20T10:00:00Z'},
        {'id': 2, 'name': 'Maratón de Navidad', 'description': 'Has visto cinco películas en un día.', 'rarity': 'gold', 'owned': true, 'new': true, 'earned_at': '2026-12-25T10:00:00Z'},
        {'id': 3, 'name': 'Otro'},
      ],
      'collection': [
        {'type': 'avatar', 'name': 'Avatares', 'shape': 'circle', 'items': [{'id': 9, 'name': 'Reno', 'new': true, 'earned_at': '2026-12-25T10:00:30Z'}]},
      ],
    });

    test('se enseña el último, aunque traiga premio', () {
      final news = fluxerMedalNews(data, 2)!;
      expect((news.name, news.medal, news.more, news.owned, news.total), ('Maratón de Navidad', true, 1, 2, 3));
      expect(fluxerMedalNews(FluxerRewardsData({}), 1), isNull);
    });

    for (final size in const [Size(1280, 720), Size(390, 844), Size(740, 360)]) {
      testWidgets('cae, cuenta y se va sola en $size', (tester) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_app(const SizedBox.expand()));
        showFluxerMedal(tester.state<NavigatorState>(find.byType(Navigator)).overlay!, fluxerMedalNews(data, 2)!);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await _shot(tester, 'logro_${size.width.round()}_a');
        await tester.pump(const Duration(milliseconds: 700));
        await _shot(tester, 'logro_${size.width.round()}_b');
        await tester.pump(const Duration(milliseconds: 1400));
        expect(find.text('Maratón de Navidad'), findsOneWidget);
        expect(find.textContaining('2 '), findsWidgets);
        await _shot(tester, 'logro_${size.width.round()}_c');
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 4));
        await tester.pump();
        expect(find.byType(FluxerMedalDrop), findsNothing);
      });
    }
  });

  testWidgets('la ruleta se para en la primera, y OK se la salta', (tester) async {
    var done = 0;
    Widget wheel(Key key) => _app(FluxerRoulette(key: key, posters: _art, onDone: () => done++));
    await tester.pumpWidget(wheel(const ValueKey(1)));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await _shot(tester, 'ruleta_a');
    await tester.pump(const Duration(milliseconds: 2650));
    await _shot(tester, 'ruleta_b');
    expect(done, 0);
    await tester.pumpAndSettle();
    expect(done, 1);
    await tester.pumpWidget(wheel(const ValueKey(2)));
    await tester.pump(const Duration(seconds: 1));
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    expect(done, 2);
    await tester.pumpAndSettle();
    expect(done, 2);
  });

  testWidgets('el podio sube de uno en uno', (tester) async {
    tester.view
      ..physicalSize = const Size(1000, 620)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final rows = [for (var i = 1; i < 4; i++) QuizRank({'position': i, 'name': 'Persona $i', 'score': 9000 - i * 700, 'correct': 20})];
    await tester.pumpWidget(_app(Center(child: QuizPodium(rows: rows, width: 900, height: 560))));
    double opacity(int i) => tester.widget<Opacity>(find.ancestor(of: find.text('Persona $i'), matching: find.byType(Opacity)).last).opacity;
    await tester.pump(const Duration(milliseconds: 900));
    expect((opacity(1), opacity(3)), (0, 1));
    expect(opacity(2), greaterThan(0));
    await _shot(tester, 'podio_a');
    await tester.pump(const Duration(milliseconds: 1250));
    await _shot(tester, 'podio_b');
    await tester.pumpAndSettle();
    expect([for (var i = 1; i < 4; i++) opacity(i)], everyElement(1));
    await _shot(tester, 'podio_c');
    expect(tester.takeException(), isNull);
  });
}
