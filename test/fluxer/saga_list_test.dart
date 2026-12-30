import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/fluxer/sagas/fluxer_saga_list_view.dart';
import 'package:moonfin/fluxer/sagas/fluxer_sagas.dart';

FluxerSagaPart part(int id, {bool series = false, int? left, bool played = false, double percent = 0, FluxerSagaStatus status = FluxerSagaStatus.available, String? backdrop}) =>
    FluxerSagaPart(
      tmdbId: id,
      title: 'Película número $id de la saga',
      year: 2000 + id,
      overview: 'Un resumen de la película. ' * 12,
      posterUrl: null,
      status: status,
      package: null,
      current: false,
      isSeries: series,
      seasons: series ? 3 : null,
      backdropUrl: backdrop,
      item: status != FluxerSagaStatus.available
          ? null
          : AggregatedItem(id: '$id', serverId: 's', rawData: {
              'Id': '$id',
              'Type': series ? 'Series' : 'Movie',
              'RecursiveItemCount': ?(series ? 10 : null),
              'Overview': 'Un resumen de la película. ' * 12,
              'RunTimeTicks': 78000000000,
              'CommunityRating': 7.4,
              'UserData': {'Played': played, 'PlayedPercentage': percent, 'UnplayedItemCount': ?left},
            }),
    );

FluxerSaga saga(List<FluxerSagaPart> parts) => FluxerSaga(
      id: 1,
      name: 'trilogía de las películas de prueba',
      overview: null,
      position: 1,
      total: parts.length,
      parts: parts,
      requests: FluxerSagaRequests(3),
    );

void main() {
  test('sigue por la que está a medias, o por la siguiente sin ver', () {
    expect(FluxerSagaListView.nextIndex([part(1), part(2)]), 0);
    expect(FluxerSagaListView.nextIndex([part(1, played: true), part(2), part(3)]), 1);
    expect(FluxerSagaListView.nextIndex([part(1, played: true), part(2, status: FluxerSagaStatus.missing), part(3)]), 2);
    expect(FluxerSagaListView.nextIndex([part(1), part(2), part(3, percent: 20)]), 2);
    expect(FluxerSagaListView.nextIndex([part(1), part(2, played: true)]), 0);
    expect(FluxerSagaListView.nextIndex([part(1, played: true), part(2, played: true)]), 0);
    expect(FluxerSagaListView.nextIndex([]), 0);
  });

  test('una serie lleva lo visto por episodios', () {
    expect(part(1, series: true, left: 4).progress, 0.6);
    expect(part(1, series: true, left: 10).progress, 0);
    expect(FluxerSagaListView.nextIndex([part(1), part(2, series: true, left: 4)]), 1);
  });

  final opened = <String>[];
  Widget app(FluxerSaga s) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(),
        locale: const Locale('es'),
        home: Scaffold(
          body: FluxerSagaListView(
              saga: s,
              onBack: () {},
              onOpen: (p) => opened.add('open ${p.tmdbId}'),
              onPlay: (p) => opened.add('play ${p.tmdbId}'),
          ),
        ),
      );

  FluxerSaga sample() => saga([
        part(1, played: true),
        part(2, played: true),
        part(3, percent: 40),
        part(4, status: FluxerSagaStatus.missing),
        for (var i = 5; i < 12; i++) part(i),
      ])
        ..others = [saga([part(20), part(21)])];

  for (final size in const [Size(960, 540), Size(1280, 720), Size(1920, 1080), Size(2560, 1080), Size(840, 460), Size(844, 390), Size(390, 844), Size(360, 640), Size(820, 1180)]) {
    testWidgets('cabe en $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(sample()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
    testWidgets('con portada cabe en $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(sample()..posterUrl = '/no-existe.jpg'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('con el mando: baja, abre, y a la izquierda reproduce', (tester) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(sample()));
    await tester.pumpAndSettle();
    opened.clear();
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.select);
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowRight);
    for (var i = 0; i < 20; i++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    await press(LogicalKeyboardKey.enter);
    // La última es una película: las demás sagas no salen.
    expect(opened, ['open 3', 'open 5', 'play 5', 'open 11']);
  });

  testWidgets('sin fondo propio se queda en negro, no con el de la anterior', (tester) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(saga([part(1, backdrop: '/no-existe.jpg'), part(2, status: FluxerSagaStatus.upcoming)])));
    await tester.pumpAndSettle();
    final image = find.byKey(const ValueKey('/no-existe.jpg'));
    final black = find.byWidgetPredicate((w) => w is ColoredBox && w.key == const ValueKey('') && w.color == Colors.black);
    expect(image, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(image, findsNothing);
    expect(black, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(image, findsOneWidget);
    expect(black, findsNothing);
  });

  testWidgets('con portada: se entra por ella, baja a la que toca y se vuelve subiendo', (tester) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(app(saga([part(1, played: true), part(2), part(3)])..posterUrl = '/no-existe.jpg'));
    await tester.pumpAndSettle();
    opened.clear();
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    int? selected() => [
          for (var i = 0; i < 3; i++)
            if (tester.widgetList<Semantics>(find.byType(Semantics)).any((w) =>
                w.properties.selected == true && w.properties.label == 'Película número ${i + 1} de la saga'))
              i + 1,
        ].firstOrNull;

    expect(selected(), isNull);
    await press(LogicalKeyboardKey.enter); // en la portada: el botón de la que le toca
    await press(LogicalKeyboardKey.arrowUp);
    expect(selected(), isNull);
    await press(LogicalKeyboardKey.arrowDown);
    expect(selected(), 2);
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowUp);
    expect(selected(), 1);
    await press(LogicalKeyboardKey.arrowUp);
    expect(selected(), isNull);
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowRight);
    expect(selected(), 2);
    expect(opened, ['play 2', 'open 2', 'play 2']);
    semantics.dispose();
  });
}
