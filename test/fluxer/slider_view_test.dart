import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/media_bar_slide_item.dart';
import 'package:moonfin/fluxer/media_bar/fluxer_slider_view.dart';

final _items = [
  for (var i = 0; i < 12; i++)
    MediaBarSlideItem(
      itemId: '$i',
      serverId: 's',
      title: 'Película número $i con un nombre bastante largo',
      overview: 'Un resumen de la película. ' * 12,
      year: 2024,
      officialRating: '12',
      genres: const ['Ciencia ficción', 'Aventura'],
      runtime: const Duration(minutes: 166),
      communityRating: 8.2,
    ),
];

void main() {
  for (final size in const [Size(960, 378), Size(1920, 842), Size(700, 560), Size(360, 520), Size(412, 677), Size(740, 330)]) {
    testWidgets('cabe todo en $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('es'),
        home: Scaffold(body: FluxerSliderView(items: _items, index: 0, focused: true)),
      ));
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.text(_items[0].title).first).top, greaterThanOrEqualTo(0));
    });
  }

  testWidgets('pulsar un póster lo elige; pulsar el elegido lo abre', (tester) async {
    tester.view.physicalSize = const Size(1280, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final done = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FluxerSliderView(
          items: _items,
          index: 0,
          onSelect: (i) => done.add('select $i'),
          onOpen: (item) => done.add('open ${item.itemId}'),
          onPlay: (item) => done.add('play ${item.itemId}'),
        ),
      ),
    ));
    await tester.tap(find.text(_items[2].title));
    await tester.tap(find.text(_items[0].title).last);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    expect(done, ['select 2', 'open 0', 'play 0']);
  });

  testWidgets('con el ratón encima un momento, el póster se elige como con el mando', (tester) async {
    tester.view.physicalSize = const Size(1280, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final done = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FluxerSliderView(items: _items, index: 0, onSelect: (i) => done.add('select $i')),
      ),
    ));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    // De pasada no elige.
    await mouse.moveTo(tester.getCenter(find.text(_items[3].title)));
    await tester.pump(const Duration(milliseconds: 100));
    await mouse.moveTo(tester.getCenter(find.text(_items[2].title)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(done, ['select 2']);
  });
}
