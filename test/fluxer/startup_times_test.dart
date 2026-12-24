import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/home/fluxer_first_rows.dart';
import 'package:moonfin/fluxer/home/fluxer_startup_times.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('primeras filas', () {
    Future<bool> isReady(FluxerFirstRows rows) async {
      var ready = false;
      unawaited(rows.ready.then((_) => ready = true));
      await pumpEventQueue();
      return ready;
    }

    test('listas con las tres de arriba, sin esperar a las demás', () async {
      final rows = FluxerFirstRows()..expect(['a', 'b', 'c', 'd', 'e']);
      rows.loaded('a', 1);
      rows.loaded('c', 1);
      rows.loaded('d', 1);
      expect(await isReady(rows), isFalse, reason: 'falta la b, que va antes');
      rows.loaded('b', 1);
      expect(await isReady(rows), isTrue);
    });

    test('las vacías no cuentan', () async {
      final rows = FluxerFirstRows()..expect(['a', 'b', 'c', 'd']);
      for (final id in ['a', 'b']) {
        rows.loaded(id, 1);
      }
      rows.loaded('c', 0);
      expect(await isReady(rows), isFalse);
      rows.loaded('d', 1);
      expect(await isReady(rows), isTrue);
    });

    test('espera a «Seguir viendo», aunque falle, y también al acabar la carga', () async {
      final merged = Completer<void>();
      final rows = FluxerFirstRows()
        ..alsoWaitFor(merged.future)
        ..expect(['a']);
      rows.loaded('a', 1);
      rows.finish();
      expect(await isReady(rows), isFalse);
      merged.completeError('caído');
      expect(await isReady(rows), isTrue);
    });
  });

  group('tiempos del arranque', () {
    setUp(FluxerStartupTimes.reset);
    tearDown(FluxerStartupTimes.reset);

    test('las partes suman el total y solo se dan una vez', () async {
      FluxerStartupTimes.begin();
      FluxerStartupTimes.onLoadingScreen();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      FluxerStartupTimes.mark(FluxerStartupPart.session);
      FluxerStartupTimes.server('Amber', 12, ok: true);
      FluxerStartupTimes.mark(FluxerStartupPart.rows);
      FluxerStartupTimes.entering();
      final times = FluxerStartupTimes.finish()!;
      final parts = (times['parts'] as Map).cast<String, int>();
      expect(parts.keys, ['boot', 'session', 'rows', 'home']);
      expect(parts['session'], greaterThanOrEqualTo(15));
      expect(times['total_ms'] - parts.values.reduce((a, b) => a + b), inInclusiveRange(0, 5));
      expect(times['servers'], [{'name': 'Amber', 'ms': 12, 'ok': true}]);
      expect(FluxerStartupTimes.finish(), isNull);
    });

    test('entrando a mano o con la app en segundo plano no cuenta', () {
      FluxerStartupTimes.begin();
      FluxerStartupTimes.onLoadingScreen();
      FluxerStartupTimes.onHome();
      FluxerStartupTimes.entering();
      expect(FluxerStartupTimes.finish(), isNull);

      FluxerStartupTimes.reset();
      FluxerStartupTimes.begin();
      FluxerStartupTimes.onLoadingScreen();
      FluxerStartupTimes.entering();
      FluxerStartupTimes.discard();
      expect(FluxerStartupTimes.finish(), isNull);
    });
  });
}
