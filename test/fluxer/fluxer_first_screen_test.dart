import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin/fluxer/widgets/fluxer_first_screen.dart';
import 'package:moonfin/ui/navigation/destinations.dart';

Widget _screen(String name) => Builder(
  builder: (context) => Scaffold(
    body: Column(children: [Text(name), Icon(fluxerBackIcon(context))]),
  ),
);

void main() {
  testWidgets('la primera pantalla encima del inicio lleva casita; la siguiente, flecha', (tester) async {
    final router = GoRouter(
      initialLocation: Destinations.home,
      routes: [
        GoRoute(path: Destinations.home, builder: (_, _) => _screen('inicio')),
        GoRoute(path: '/a', builder: (_, _) => _screen('a')),
        GoRoute(path: '/b', builder: (_, _) => _screen('b')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    IconData shown(String name) => tester
        .widget<Icon>(find.descendant(of: find.ancestor(of: find.text(name), matching: find.byType(Column)), matching: find.byType(Icon)))
        .icon!;

    router.push('/a');
    await tester.pumpAndSettle();
    expect(shown('a'), Icons.home);

    router.push('/b');
    await tester.pumpAndSettle();
    expect(shown('b'), Icons.arrow_back);

    router.pop();
    await tester.pumpAndSettle();
    expect(shown('a'), Icons.home);

    // Abierta sin nada debajo (como en la web): casita.
    router.go('/b');
    await tester.pumpAndSettle();
    expect(shown('b'), Icons.home);
  });
}
