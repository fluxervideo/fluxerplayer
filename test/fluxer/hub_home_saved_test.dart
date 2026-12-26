import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:mocktail/mocktail.dart';
import 'package:moonfin/data/services/plugin_sync_service.dart';
import 'package:moonfin/fluxer/hub/fluxer_hub_client.dart';
import 'package:moonfin/fluxer/hub/fluxer_hub_home.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Sync extends Mock implements PluginSyncService {}

void main() {
  tearDown(() => GetIt.instance.reset());

  Future<void> start(int? home) async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    final prefs = UserPreferences(store);
    final sync = _Sync();
    when(() => sync.currentDeviceProfile).thenReturn('tv');
    when(() => sync.fluxerReadWire(any())).thenReturn({});
    GetIt.instance
      ..registerSingleton<UserPreferences>(prefs)
      ..registerSingleton<PluginSyncService>(sync);
    await prefs.set(
      Preference<String>(key: 'fluxer_hub_home', defaultValue: ''),
      jsonEncode({
        'profile': 'tv',
        'home': ?home,
        'data': {
          'rows': [
            {'key': 'resume', 'kind': 'moonfin'},
          ],
        },
      }),
    );
    FluxerHubHome.restore();
  }

  test('lo guardado por una versión anterior se dibuja, pero no se ordena', () async {
    await start(null);
    expect(FluxerHubHome.data, isNotNull);
    expect(FluxerHubHome.complete, isFalse);
    // Si no se pudo guardar nada, sigue igual también al volver a abrir.
    await FluxerHubHome.replace(null);
    FluxerHubHome.restore();
    expect(FluxerHubHome.complete, isFalse);
  });

  test('lo guardado por esta versión se puede ordenar', () async {
    await start(FluxerHubClient.homeVersion);
    expect(FluxerHubHome.complete, isTrue);
  });

  test('con los ajustes del Hub, los del reproductor que no manda siguen siendo los de Fluxer', () async {
    await start(FluxerHubClient.homeVersion);
    final prefs = GetIt.instance<UserPreferences>();
    expect(FluxerHubHome.covers(UserPreferences.controlsHideDelay.key), isTrue);
    expect(prefs.get(UserPreferences.controlsHideDelay), 3000);
    expect(prefs.get(UserPreferences.showLoadingAnimationText), isFalse);
    expect(prefs.get(UserPreferences.sleepAfterIdle), 0);

    // Lo que mande el Hub gana, y lo que elija cada uno, más.
    when(() => GetIt.instance<PluginSyncService>().fluxerReadWire(any()))
        .thenReturn({UserPreferences.controlsHideDelay: 4000});
    await FluxerHubHome.replace({'settings': {'controlsHideDelay': 4000}});
    expect(prefs.get(UserPreferences.controlsHideDelay), 4000);
    await prefs.set(UserPreferences.controlsHideDelay, 1000);
    expect(prefs.get(UserPreferences.controlsHideDelay), 1000);
  });
}
