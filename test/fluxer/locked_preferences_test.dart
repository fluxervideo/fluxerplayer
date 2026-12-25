import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:moonfin/util/platform_detection.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('an unlocked preference read as nullable keeps its saved value', () async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    final prefs = UserPreferences(store);
    await prefs.set(UserPreferences.seasonalSurprise, UserPreferences.seasonalLeaves);

    String? read(String? value) => value;
    expect(read(prefs.get(UserPreferences.seasonalSurprise)), UserPreferences.seasonalLeaves);
    expect(
      UserPreferences.normalizeSeasonalSurprise(prefs.get(UserPreferences.seasonalSurprise)),
      UserPreferences.seasonalLeaves,
    );
  });

  test('en la tele se guardan menos carátulas, si no se ha elegido otra cosa', () async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    final prefs = UserPreferences(store);
    addTearDown(() => PlatformDetection.setTvMode(false));
    expect(prefs.get(UserPreferences.imageCacheLimitMb), 350);
    PlatformDetection.setTvMode(true);
    expect(prefs.get(UserPreferences.imageCacheLimitMb), 150);
    await prefs.set(UserPreferences.imageCacheLimitMb, 350);
    expect(prefs.get(UserPreferences.imageCacheLimitMb), 350);
  });
}
