import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/preference/user_preferences.dart';

void main() {
  test('los nombres nuevos y los de antes dan el mismo estilo', () {
    String mode(String name) => UserPreferences.normalizeMediaBarMode(name);
    expect(mode('Cartelera'), UserPreferences.mediaBarModeFluxer);
    expect(mode('fluxer'), UserPreferences.mediaBarModeFluxer);
    expect(mode('portada'), UserPreferences.mediaBarModeMoonfin);
    expect(mode('moonfin'), UserPreferences.mediaBarModeMoonfin);
    expect(mode('Kayrousel'), UserPreferences.mediaBarModeFluxerSlider);
    expect(mode('off'), UserPreferences.mediaBarModeOff);
  });
}
