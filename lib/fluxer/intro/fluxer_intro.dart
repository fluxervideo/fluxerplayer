// FluxerPlayer: la cortinilla antes de una película o un episodio que empieza
// desde el principio. El vídeo se abre detrás, en pausa, y arranca al acabar; si
// aún no está listo, el logo se queda hasta que lo esté. Se salta con OK o un
// toque, y se quita en Ajustes → FluxerPlayer.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:playback_core/playback_core.dart';

import '../group/fluxer_group.dart';
import '../../data/models/aggregated_item.dart';
import '../../preference/user_preferences.dart';
import '../../syncplay/syncplay_manager.dart';

abstract final class FluxerIntro {
  static final preference = Preference<bool>(key: 'fluxer_intro', defaultValue: true);

  /// Por si el vídeo no llega nunca: después se ve la carga de siempre.
  static const _limit = Duration(seconds: 20);

  /// La que se está viendo; null si ninguna.
  static ValueListenable<FluxerIntroHold?> get current => _current;
  static final _current = ValueNotifier<FluxerIntroHold?>(null);

  /// Pantallas abiertas que saben enseñarla: sin ninguna, no se espera nada.
  static int views = 0;

  static void install(PlaybackManager manager) =>
      manager.fluxerIntro = (item, startPosition) => _begin(manager, item, startPosition);

  /// Solo películas y episodios, desde el principio y sin nadie más mirando.
  @visibleForTesting
  static bool wanted(dynamic item, Duration startPosition) {
    if (startPosition > Duration.zero || item is! AggregatedItem) return false;
    if (item.type != 'Movie' && item.type != 'Episode') return false;
    if (PlatformDispatcher.instance.accessibilityFeatures.disableAnimations) return false;
    final di = GetIt.instance;
    if (FluxerGroup.inRoom) return false;
    if (di.isRegistered<SyncPlayManager>() && di<SyncPlayManager>().state.groupId != null) return false;
    return !di.isRegistered<UserPreferences>() || di<UserPreferences>().get(preference);
  }

  static FluxerIntroHold? _begin(PlaybackManager manager, dynamic item, Duration startPosition) {
    if (views == 0 || !wanted(item, startPosition)) return null;
    final hold = FluxerIntroHold();
    final limit = Timer(_limit, hold.cancel);
    final bringup = manager.bringupStateStream.listen((state) {
      if (state.phase == PlaybackBringupPhase.failed) hold.cancel();
    });
    _current.value = hold;
    unawaited(hold.done.then((_) {
      limit.cancel();
      unawaited(bringup.cancel());
      if (identical(_current.value, hold)) _current.value = null;
    }));
    return hold;
  }
}
