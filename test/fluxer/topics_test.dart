import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/fluxer/topics/fluxer_topics.dart';
import 'package:moonfin/fluxer/topics/fluxer_topics_view.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/ui/widgets/media_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

FluxerTopic _topic(int id, String name, List<String> subs, {bool featured = false}) => FluxerTopic.parse({
      'id': id,
      'name': name,
      'title': 'Título de $name',
      'description': 'Descripción de $name',
      'featured': featured,
      'subtopics': [
        for (final (i, sub) in subs.indexed) {'id': id * 10 + i, 'name': sub, 'icon': 'history', 'count': 3},
      ],
    })!;

final _topics = [
  _topic(1, 'Crimen real', ['Asesinos', 'Mafia'], featured: true),
  _topic(2, 'Documentales', ['Naturaleza', 'Historia', 'Ciencia']),
  for (var i = 3; i < 10; i++) _topic(i, 'Grupo $i', ['Subgrupo $i']),
];

class _Harness {
  _Harness({this.topics, this.titles});

  final List<FluxerTopic>? topics;
  final List<Map<String, dynamic>>? titles;
  final asked = <String>[];
  final batches = <int>[];
  final opened = <String>[];
  int count = 150;
  bool fail = false;

  Widget app() => MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: FluxerTopicsView(
            topics: topics ?? _topics,
            loadTitles: (sub) async {
              asked.add(sub.titlesPath);
              if (fail) return null;
              return titles ?? [for (var i = 0; i < count; i++) {'title': '${sub.path} n$i'}];
            },
            loadItems: (titles) async {
              batches.add(titles.length);
              return [
                for (final t in titles)
                  AggregatedItem(id: t['title'] as String, serverId: 's', rawData: {'Name': t['title'], 'Type': 'Movie'}),
              ];
            },
            imageOf: (_, _) => null,
            backdropOf: (_) => null,
            onHome: () => opened.add('home'),
            onSettings: () {},
            onOpen: (item) => opened.add(item.id),
            onMenu: (_, _) {},
          ),
        ),
      );
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance.registerSingleton<UserPreferences>(UserPreferences(store));
  });

  void screen(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  for (final size in const [Size(960, 540), Size(1920, 1080), Size(1280, 720), Size(360, 740), Size(740, 360)]) {
    testWidgets('cabe todo en $size', (tester) async {
      screen(tester, size);
      await tester.pumpWidget(_Harness().app());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(find.text('Título de Crimen real'), findsOneWidget);
      expect(find.text('Destacados'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  test('sin subgrupos no hay grupo', () {
    expect(FluxerTopic.parse({'id': 1, 'name': 'Vacío', 'subtopics': []}), isNull);
    expect(_topics[0].subtopics.first.path, '1/featured');
    expect(_topics[0].subtopics[1].path, 'subtopics/10');
    expect(_topics[0].subtopics[1].titlesPath, 'subtopics/10');
  });

  testWidgets('por años: una fila de años y en cada uno solo los suyos', (tester) async {
    screen(tester, const Size(1280, 720));
    final topic = FluxerTopic.parse({
      'id': 1,
      'name': 'Selecciones',
      'subtopics': [
        {'id': 7, 'name': 'Premiados', 'icon': 'trophy', 'years': [2026, 2025]},
      ],
    })!;
    expect(topic.subtopics.single.titlesPath, 'subtopics/7?years=1');
    final h = _Harness(topics: [topic], titles: [
      {'title': 'Uno 2026', 'edition': 2026},
      {'title': 'Dos 2026', 'edition': 2026},
      {'title': 'Uno 2025', 'edition': 2025},
    ]);
    await tester.pumpWidget(h.app());
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);
    expect(find.byType(MediaCard), findsNWidgets(2));

    // Grupo → subgrupo → años: a la derecha, 2025, sin volver a pedirlo al Hub.
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.arrowRight);
    expect(find.byType(MediaCard), findsOneWidget);
    expect(h.asked, ['subtopics/7?years=1']);
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.enter);
    expect(h.opened, ['Uno 2025']);
    // Desde la primera fila, arriba vuelve a los años.
    await key(tester, LogicalKeyboardKey.arrowUp);
    await key(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.byType(MediaCard), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('con el mando: grupo, subgrupo y título', (tester) async {
    screen(tester, const Size(1280, 720));
    final h = _Harness();
    await tester.pumpWidget(h.app());
    await tester.pump(const Duration(seconds: 1));
    expect(h.asked, ['1/featured']);

    await key(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('Título de Documentales'), findsOneWidget);
    expect(h.asked, ['1/featured', 'subtopics/20']);

    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.arrowRight);
    expect(h.asked.last, 'subtopics/21');

    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.arrowRight);
    await key(tester, LogicalKeyboardKey.enter);
    expect(h.opened, ['subtopics/21 n1']);

    // Arriba del todo, los botones; y de vuelta.
    await key(tester, LogicalKeyboardKey.arrowUp);
    await key(tester, LogicalKeyboardKey.arrowUp);
    await key(tester, LogicalKeyboardKey.arrowUp);
    await key(tester, LogicalKeyboardKey.enter);
    expect(h.opened.last, 'home');
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.text('Título de Crimen real'), findsOneWidget);
    // Lo ya cargado no se vuelve a pedir.
    expect(h.asked.where((p) => p == '1/featured').length, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('pasando rápido solo se piden los del último', (tester) async {
    screen(tester, const Size(1280, 720));
    final h = _Harness();
    await tester.pumpWidget(h.app());
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(seconds: 1));
    expect(h.asked, ['1/featured', 'subtopics/50']);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('bajando se cargan todos, por tandas y sin repetir', (tester) async {
    screen(tester, const Size(1280, 720));
    final h = _Harness();
    await tester.pumpWidget(h.app());
    await tester.pump(const Duration(seconds: 1));
    expect(h.batches, [60]);
    for (var i = 0; i < 30; i++) {
      await key(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(h.batches, [60, 60, 30]);
    await key(tester, LogicalKeyboardKey.enter);
    expect(h.opened.single, contains(' n14'));
    expect(find.text(h.opened.single), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('al tocar se elige al momento; si falla se puede reintentar', (tester) async {
    screen(tester, const Size(360, 740));
    final h = _Harness()..fail = true;
    await tester.pumpWidget(h.app());
    await tester.pump(const Duration(seconds: 1));
    h.fail = false;
    await tester.ensureVisible(find.text('Reintentar'));
    await tester.tap(find.text('Reintentar'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(MediaCard), findsWidgets);
    await tester.tap(find.text('Documentales'));
    await tester.pump();
    expect(find.text('Título de Documentales'), findsOneWidget);
    expect(h.asked.last, 'subtopics/20');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('el ratón enciende los grupos sin elegirlos; en los pósteres, como el mando', (tester) async {
    screen(tester, const Size(1280, 720));
    final h = _Harness();
    await tester.pumpWidget(h.app());
    await tester.pump(const Duration(seconds: 1));
    double scaleOf(Finder finder) => tester
        .widgetList<AnimatedScale>(find.ancestor(of: finder, matching: find.byType(AnimatedScale)))
        .fold(1.0, (scale, widget) => scale * widget.scale);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Documentales')));
    await tester.pump(const Duration(seconds: 1));
    expect(scaleOf(find.text('Documentales')) > 1, isTrue);
    expect(h.asked, ['1/featured']);
    await mouse.moveTo(tester.getCenter(find.byType(MediaCard).at(1)));
    await tester.pump(const Duration(seconds: 1));
    expect(scaleOf(find.text('Documentales')), 1);
    await key(tester, LogicalKeyboardKey.enter);
    expect(h.opened, ['1/featured n1']);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
