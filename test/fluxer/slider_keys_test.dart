import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/data/models/media_bar_slide_item.dart';
import 'package:moonfin/data/viewmodels/media_bar_view_model.dart';
import 'package:moonfin/fluxer/media_bar/fluxer_media_bar_widget.dart';
import 'package:moonfin/fluxer/media_bar/fluxer_slider_view.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Bar extends ChangeNotifier implements MediaBarViewModel {
  @override
  List<MediaBarSlideItem> get items => [
        for (var i = 0; i < 5; i++) MediaBarSlideItem(itemId: '$i', serverId: 's', title: 'Película $i'),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('el mando va de los pósteres a los botones y al revés', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    final prefs = UserPreferences(store);
    final focus = FocusNode();
    final done = <String>[];
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: FluxerMediaBar(
              viewModel: _Bar(),
              prefs: prefs,
              height: 560,
              slider: true,
              focusNode: focus,
              onNavigateUp: () => done.add('up'),
              onNavigateLeft: () => done.add('left'),
              onNavigateDown: () async => done.add('down'),
            ),
          ),
        ),
      ],
      errorBuilder: (_, state) {
        done.add('${state.uri}');
        return const SizedBox();
      },
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    focus.requestFocus();
    await tester.pump();
    FluxerSliderView view() => tester.widget(find.byType(FluxerSliderView));
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 500));
    }

    await press(LogicalKeyboardKey.arrowRight);
    expect(view().index, 1);
    await press(LogicalKeyboardKey.arrowUp);
    expect(view().spot, FluxerSliderSpot.play);
    await press(LogicalKeyboardKey.arrowRight);
    expect(view().spot, FluxerSliderSpot.info);
    expect(view().index, 1);
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.arrowUp);
    expect(done, ['left', 'up']);
    // En los botones no cambia sola.
    await tester.pump(const Duration(minutes: 1));
    expect(view().index, 1);
    await press(LogicalKeyboardKey.arrowDown);
    expect(view().spot, FluxerSliderSpot.posters);
    await press(LogicalKeyboardKey.arrowDown);
    expect(done.last, 'down');
    await press(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(done.join(' '), contains('autoPlay'));
    await tester.pumpWidget(const SizedBox());
    focus.dispose();
  });
}
