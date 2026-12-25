// FluxerPlayer: los trabajos que mide el test de rendimiento. Cada uno repite
// lo mismo durante un tiempo fijo y devuelve cuánto le ha dado tiempo a hacer.

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

/// Un trozo de catálogo, como los que lee la app a todas horas.
final _catalogue = jsonEncode([
  for (var i = 0; i < 60; i++)
    {
      'Id': 'item-$i',
      'Name': 'Título número ${(i * 37) % 60}',
      'Year': 1960 + (i * 13) % 65,
      'Rating': (i * 7 % 100) / 10,
      'Genres': ['Acción', 'Drama', if (i.isEven) 'Comedia'],
      'Images': {'Primary': 'p$i', 'Backdrop': 'b$i'},
    },
]);

/// Leer el catálogo, ordenarlo y hacer cuentas. Devuelve algo para que el
/// compilador no se lo salte.
int _round(int seed) {
  final items = (jsonDecode(_catalogue) as List).cast<Map<String, dynamic>>()
    ..sort((a, b) => (a['Name'] as String).compareTo(b['Name'] as String));
  var x = seed | 1;
  for (var i = 0; i < 40000; i++) {
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
  }
  final year = items.first['Year'] as int;
  return x ^ year;
}

/// Vueltas por segundo durante [ms], después de un calentamiento.
double fluxerCpuRate(int ms) {
  final watch = Stopwatch()..start();
  var x = 1;
  while (watch.elapsedMilliseconds < 250) {
    x = _round(x);
  }
  watch.reset();
  var rounds = 0;
  while (watch.elapsedMilliseconds < ms) {
    x = _round(x);
    rounds++;
  }
  return x == 0 ? 0 : rounds * 1e6 / watch.elapsedMicroseconds;
}

/// MB por segundo copiando de un sitio a otro de la memoria.
double fluxerMemoryRate(int ms) {
  const size = 8 << 20;
  final from = Uint8List(size)..fillRange(0, size, 7);
  final to = Uint8List(size)..setRange(0, size, from);
  final watch = Stopwatch()..start();
  var copies = 0;
  while (watch.elapsedMilliseconds < ms) {
    to.setRange(0, size, from);
    copies++;
  }
  return to[size - 1] == 0 ? 0 : copies * 8 * 1e6 / watch.elapsedMicroseconds;
}

/// Fuera del hilo de la app, para que la pantalla siga viva.
Future<double> fluxerCpuTest(int ms) => Isolate.run(() => fluxerCpuRate(ms));
Future<double> fluxerMemoryTest(int ms) => Isolate.run(() => fluxerMemoryRate(ms));

/// La suma de [cores] a la vez.
Future<double> fluxerCpuAllTest(int ms, int cores) async =>
    (await Future.wait([for (var i = 0; i < cores; i++) fluxerCpuTest(ms)])).fold<double>(0, (a, b) => a + b);
