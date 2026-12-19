import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/update/fluxer_min_version.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('la mínima del Hub se guarda y se borra', () async {
    SharedPreferences.setMockInitialValues({});
    await FluxerMinVersion.set('2.5.0');
    expect(FluxerMinVersion.required.value, '2.5.0');
    expect((await SharedPreferences.getInstance()).getString('fluxer_min_version'), '2.5.0');

    await FluxerMinVersion.set(null);
    expect(FluxerMinVersion.required.value, isNull);
    expect((await SharedPreferences.getInstance()).getString('fluxer_min_version'), isNull);

    await FluxerMinVersion.set('');
    expect(FluxerMinVersion.required.value, isNull);
  });

  test('fuera de Android y Windows no bloquea', () async {
    SharedPreferences.setMockInitialValues({});
    await FluxerMinVersion.set('99.0.0');
    expect(FluxerMinVersion.blocks, isFalse);
  });
}
