import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/util/system_ui.dart';

void main() {
  testWidgets('los tres botones de Android se esconden; con gestos, no', (tester) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method.startsWith('SystemChrome.setEnabledSystemUI')) calls.add(call);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    addTearDown(tester.view.reset);
    addTearDown(SystemUi.reset);
    SystemUi.reset();
    tester.view.devicePixelRatio = 2;

    // Con gestos: la rayita de abajo y los bordes de volver.
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    tester.view.systemGestureInsets = const FakeViewPadding(left: 40, right: 40, bottom: 48);
    SystemUi.install();
    expect(calls.last.arguments, 'SystemUiMode.edgeToEdge');

    // Con botones.
    tester.view.systemGestureInsets = const FakeViewPadding(bottom: 96);
    tester.view.viewPadding = const FakeViewPadding(bottom: 96);
    expect(calls.last.method, 'SystemChrome.setEnabledSystemUIOverlays');
    expect(calls.last.arguments, ['SystemUiOverlay.top']);

    // Escondidos ya no ocupan, y siguen escondidos al volver a la app y tras el reproductor.
    tester.view.viewPadding = const FakeViewPadding();
    calls.clear();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(calls.single.arguments, ['SystemUiOverlay.top']);
    final player = Object();
    SystemUi.hold(player);
    expect(calls.last.arguments, 'SystemUiMode.immersiveSticky');
    SystemUi.release(player);
    expect(calls.last.arguments, ['SystemUiOverlay.top']);

    // Al deslizar salen, y a los pocos segundos se vuelven a esconder.
    calls.clear();
    tester.view.viewPadding = const FakeViewPadding(bottom: 96);
    await tester.pump(const Duration(seconds: 2));
    expect(calls, isEmpty);
    await tester.pump(const Duration(seconds: 2));
    expect(calls.single.arguments, ['SystemUiOverlay.top']);
    tester.view.viewPadding = const FakeViewPadding();

    // Con el teclado abierto no se tocan; al cerrarlo, sí.
    calls.clear();
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    tester.view.viewPadding = const FakeViewPadding(bottom: 96);
    await tester.pump(const Duration(seconds: 5));
    expect(calls, isEmpty);
    tester.view.viewInsets = const FakeViewPadding();
    await tester.pump(const Duration(seconds: 4));
    expect(calls.single.arguments, ['SystemUiOverlay.top']);
    tester.view.viewPadding = const FakeViewPadding();

    tester.view.systemGestureInsets = const FakeViewPadding(left: 40, right: 40);
    expect(calls.last.arguments, 'SystemUiMode.edgeToEdge');
  });
}
