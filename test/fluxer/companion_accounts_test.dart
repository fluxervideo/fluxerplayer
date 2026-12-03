import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/hub/fluxer_companions.dart';

void main() {
  // Cada usuario de Fluxer solo tiene sus acompañantes: la fusión de
  // servidores no junta los de otro usuario guardado en el aparato.
  final data = <String, dynamic>{
    'amber:main': {'at': 0, 'accounts': ['negrite:main-negrite']},
    'amber:kids': {'at': 0, 'accounts': <String>[]},
  };

  test('el acompañante es el del propio usuario', () {
    expect(FluxerCompanions.companionUserIn(data, 'amber:main', 'negrite'), 'main-negrite');
  });

  test('otro usuario sin acompañante en ese servidor no coge el de nadie', () {
    expect(FluxerCompanions.companionUserIn(data, 'amber:kids', 'negrite'), isNull);
    expect(FluxerCompanions.companionUserIn(data, 'otro:cliente', 'negrite'), isNull);
  });

  test('un servidor que no es acompañante suyo no se junta', () {
    expect(FluxerCompanions.companionUserIn(data, 'amber:main', 'servidor-de-otro'), isNull);
  });
}
