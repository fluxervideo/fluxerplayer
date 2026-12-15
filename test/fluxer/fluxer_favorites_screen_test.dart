import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/data/utils/blocked_ratings.dart';
import 'package:moonfin/fluxer/favorites/fluxer_favorites_screen.dart';
import 'package:moonfin/fluxer/widgets/fluxer_reveal_cell.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:server_core/server_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Client extends Mock implements MediaServerClient {}

class _ItemsApi extends Mock implements ItemsApi {}

class _ImageApi extends Mock implements ImageApi {}

Map<String, dynamic> _answer(Invocation call) {
  final types = (call.namedArguments[#includeItemTypes] as List<String>?) ?? const [];
  final limit = call.namedArguments[#limit] as int?;
  final type = types.isEmpty ? 'Movie' : types.first;
  final items = [
    for (var i = 0; i < 25; i++)
      {
        'Id': '$type$i',
        'Name': '$type con un nombre bastante largo $i',
        'Type': type,
        'ProductionYear': 2020,
        'Overview': 'Resumen',
        'UserData': {'Played': i % 3 == 0, 'UnplayedItemCount': type == 'Series' ? i : null},
      },
  ];
  final wanted = ['Movie', 'Series', 'Person', 'Episode'].contains(type);
  return {
    'Items': limit == 0 || !wanted ? const [] : items.take(limit ?? 25).toList(),
    'TotalRecordCount': wanted ? 40 : 0,
  };
}

void main() {
  setUp(() async {
    await GetIt.instance.reset();
    resetParentalFilterCache();
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    GetIt.instance.registerSingleton<UserPreferences>(UserPreferences(store));
    final api = _ItemsApi();
    when(
      () => api.getItems(
        recursive: any(named: 'recursive'),
        isFavorite: any(named: 'isFavorite'),
        includeItemTypes: any(named: 'includeItemTypes'),
        filters: any(named: 'filters'),
        limit: any(named: 'limit'),
        enableTotalRecordCount: any(named: 'enableTotalRecordCount'),
      ),
    ).thenAnswer((call) async => _answer(call));
    when(
      () => api.getItems(
        recursive: any(named: 'recursive'),
        isFavorite: any(named: 'isFavorite'),
        includeItemTypes: any(named: 'includeItemTypes'),
        filters: any(named: 'filters'),
        sortBy: any(named: 'sortBy'),
        sortOrder: any(named: 'sortOrder'),
        startIndex: any(named: 'startIndex'),
        limit: any(named: 'limit'),
        fields: any(named: 'fields'),
        enableTotalRecordCount: any(named: 'enableTotalRecordCount'),
      ),
    ).thenAnswer((call) async => _answer(call));
    final client = _Client();
    when(() => client.itemsApi).thenReturn(api);
    when(() => client.imageApi).thenReturn(_ImageApi());
    when(() => client.baseUrl).thenReturn('https://jellyfin.test');
    GetIt.instance.registerSingleton<MediaServerClient>(client);
  });

  tearDown(() => GetIt.instance.reset());

  for (final (name, size) in [('tele', Size(960, 540)), ('móvil', Size(390, 844)), ('PC', Size(1280, 720))]) {
    testWidgets('se dibuja sin desbordes en $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('es'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const FluxerFavoritesScreen(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Películas 40'), findsOneWidget);
      expect(find.text('Series  40', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final tab in ['Todo', 'Series 40']) {
    testWidgets('al bajar con el mando, el título se ve entero ($tab)', (tester) async {
      PlatformDetection.setInterfaceLayout(InterfaceLayout.tv);
      addTearDown(() => PlatformDetection.setInterfaceLayout(InterfaceLayout.automatic));
      tester.view.physicalSize = const Size(1500, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('es'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const FluxerFavoritesScreen(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      if (tab != 'Todo') {
        await tester.tap(find.text(tab));
        await tester.pump(const Duration(milliseconds: 500));
      }
      var seen = 0;
      for (final key in [
        for (var i = 0; i < 5; i++) LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowUp,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final cell = FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<FluxerRevealCell>();
        if (cell == null) continue;
        seen++;
        final title = find.descendant(of: find.byWidget(cell), matching: find.byType(Text)).last;
        expect(tester.getRect(title).bottom, lessThanOrEqualTo(540));
      }
      expect(seen, greaterThan(1));
    });
  }
}
