// FluxerPlayer: la música de un universo o de una saga mientras se está en él. Se quita en
// Ajustes → FluxerPlayer; su volumen es el de la música de las fichas.

import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../data/services/theme_music_service.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/route_lifecycle_observer.dart';
import '../sound/fluxer_sounds.dart';

/// Suena con su página delante: calla al abrir otra y sigue al volver.
class FluxerUniverseMusic extends StatefulWidget {
  const FluxerUniverseMusic({super.key, required this.url, required this.child});

  static final preference = Preference(key: 'fluxer_universe_music', defaultValue: true);

  static bool get enabled {
    final prefs = GetIt.instance<UserPreferences>();
    return prefs.get(preference) && prefs.get(FluxerSounds.preference) != FluxerSoundMode.none;
  }

  /// Null mientras no se sabe o si no tiene. La misma en dos páginas seguidas
  /// no se corta al pasar de una a otra.
  final String? url;
  final Widget child;

  @override
  State<FluxerUniverseMusic> createState() => _FluxerUniverseMusicState();
}

class _FluxerUniverseMusicState extends State<FluxerUniverseMusic> with RouteAware {
  final _music = GetIt.instance<ThemeMusicService>();
  late final AppLifecycleListener _app;
  PageRoute<dynamic>? _route;
  bool _covered = false;

  @override
  void initState() {
    super.initState();
    // En segundo plano el servicio la para.
    _app = AppLifecycleListener(onResume: _play);
    _play();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is! PageRoute || route == _route) return;
    _route = route;
    pageRouteLifecycleObserver
      ..unsubscribe(this)
      ..subscribe(this, route);
  }

  @override
  void didUpdateWidget(FluxerUniverseMusic oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.url != oldWidget.url) _play();
  }

  void _play() {
    final url = widget.url;
    if (!_covered && url != null && FluxerUniverseMusic.enabled) _music.playForUniverse(this, url);
  }

  @override
  void didPushNext() {
    _covered = true;
    _music.leaveUniverse(this);
  }

  @override
  void didPopNext() {
    _covered = false;
    _play();
  }

  @override
  void dispose() {
    pageRouteLifecycleObserver.unsubscribe(this);
    _app.dispose();
    _music.leaveUniverse(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
