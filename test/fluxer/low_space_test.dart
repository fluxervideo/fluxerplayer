import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/storage/fluxer_low_space.dart';

void main() {
  const mb = 1024 * 1024;
  int budget(int chosen, int used, int free) =>
      FluxerLowSpace.budget(chosen: chosen * mb, used: used * mb, free: free * mb) ~/ mb;

  test('con sitio de sobra vale el límite elegido', () {
    expect(budget(150, 140, 5000), 150);
    expect(budget(0, 900, 5000), 0);
  });

  test('con poco sitio guarda menos, nunca por debajo de 50 MB', () {
    expect(budget(350, 340, 200), 240);
    expect(budget(150, 140, 10), 50);
    expect(budget(0, 900, 100), 700);
  });

  test('nunca sube del límite elegido', () {
    expect(budget(50, 400, 250), 50);
  });

  test('avisa con menos de 200 MB, y como mucho cada 3 días', () {
    final now = DateTime(2027, 1, 10);
    bool warn(int? free, DateTime last) => FluxerLowSpace.shouldWarn(
      free: free == null ? null : free * mb,
      now: now,
      warnedAt: last.millisecondsSinceEpoch,
    );
    expect(warn(120, DateTime(2027)), isTrue);
    expect(warn(120, DateTime(2027, 1, 9)), isFalse);
    expect(warn(120, DateTime(2030)), isTrue);
    expect(warn(250, DateTime(2027)), isFalse);
    expect(warn(null, DateTime(2027)), isFalse);
  });
}
