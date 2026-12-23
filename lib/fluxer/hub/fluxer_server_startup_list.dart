// FluxerPlayer: en la pantalla de carga, los servidores del usuario y si
// contestan (como texto solo con más de uno), lo que se va cargando, y abajo a
// la izquierda un icono por el Hub y por cada servidor con su estado.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../auth/repositories/session_repository.dart';
import '../../data/services/connectivity_service.dart';
import '../../data/repositories/multi_server_repository.dart';
import '../fluxer_strings.dart';
import '../home/fluxer_startup_preload.dart';
import 'fluxer_server_health.dart';

class FluxerServerStartupList extends StatelessWidget {
  const FluxerServerStartupList({super.key});

  /// Pregunta a todos los servidores de la sesión a la vez (máx. 8 s) y aparta
  /// los que no contestan. Con uno solo no hace nada.
  static Future<void> check() async {
    try {
      final sessions = await GetIt.instance<MultiServerRepository>().allLoggedInServers();
      if (sessions.isEmpty) return;
      // Con uno solo ya se ha comprobado al arrancar: solo se enseña.
      if (sessions.length == 1) {
        final server = sessions.first.server;
        final ok = GetIt.instance<ConnectivityService>().serverReachable;
        FluxerServerHealth.startup.value = [
          (id: server.id, name: server.name, state: ok ? FluxerServerState.ready : FluxerServerState.down),
        ];
        return;
      }
      await FluxerServerHealth.checkAtStartup(
        [for (final s in sessions) (id: s.server.id, name: s.server.name, address: s.server.address)],
        activeServerId: GetIt.instance<SessionRepository>().activeServerId,
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => const FluxerStartupLogView();
}

/// Lo que va pasando al arrancar, como texto que sube: la última línea abajo y
/// las anteriores cada vez más tenues. Sin iconos ni adornos.
class FluxerStartupLogView extends StatelessWidget {
  const FluxerStartupLogView({super.key});

  static const _visible = 5;
  static const _lineHeight = 20.0;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final color = AppColorScheme.onBackground;
    return ValueListenableBuilder(
      valueListenable: FluxerStartupLog.lines,
      builder: (context, lines, _) {
        if (lines.isEmpty) return const SizedBox(height: 24 + _lineHeight * _visible);
        final shown = lines.length > _visible ? lines.sublist(lines.length - _visible) : lines;
        return Padding(
          padding: const EdgeInsets.only(top: 24),
          child: SizedBox(
            height: _lineHeight * _visible,
            child: ClipRect(
              // Cada línea nueva empuja las demás hacia arriba.
              child: TweenAnimationBuilder<double>(
                key: ValueKey(lines.length),
                tween: Tween(begin: _lineHeight, end: 0),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                builder: (context, offset, child) => Transform.translate(offset: Offset(0, offset), child: child),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (var i = 0; i < shown.length; i++)
                      SizedBox(
                        height: _lineHeight,
                        child: Text(
                          shown[i](s),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: color.withValues(alpha: 0.6 * (i + 1 + _visible - shown.length) / _visible), fontSize: 13),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Abajo a la izquierda: el Hub y cada servidor, con su color y un punto
/// gris mientras conecta, verde si contesta y rojo si no. Mientras conecta,
/// el icono va apagado.
class FluxerStartupConnections extends StatelessWidget {
  const FluxerStartupConnections({super.key});

  static const _hubColor = Color(0xFF14A8F5);
  static const _checking = Color(0xFF8B93A1);
  static const _ready = Color(0xFF34C759);
  static const _down = Color(0xFFFF5A52);

  /// Cada servidor de Fluxer con el color de su nombre; los demás, el del tema.
  static Color _serverColor(String name) {
    final n = name.toLowerCase();
    if (n.contains('amber')) return const Color(0xFFFFB300);
    if (n.contains('beryl')) return const Color(0xFF5ED6B4);
    if (n.contains('negrite')) return const Color(0xFFA3A8B4);
    return AppColorScheme.accent;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([FluxerHubHealth.startup, FluxerServerHealth.startup]),
        builder: (context, _) => Wrap(
          spacing: 20,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _Connection(icon: Icons.hub_outlined, name: 'Hub', color: _hubColor, state: FluxerHubHealth.startup.value),
            for (final server in FluxerServerHealth.startup.value)
              _Connection(icon: Icons.dns_outlined, name: server.name, color: _serverColor(server.name), state: server.state),
          ],
        ),
      );
}

class _Connection extends StatelessWidget {
  const _Connection({required this.icon, required this.name, required this.color, required this.state});

  final IconData icon;
  final String name;
  final Color color;
  final FluxerServerState state;

  @override
  Widget build(BuildContext context) {
    final dot = switch (state) {
      FluxerServerState.checking => FluxerStartupConnections._checking,
      FluxerServerState.ready => FluxerStartupConnections._ready,
      FluxerServerState.down => FluxerStartupConnections._down,
    };
    return AnimatedOpacity(
      opacity: state == FluxerServerState.checking ? 0.25 : 1,
      duration: const Duration(milliseconds: 300),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 22,
            height: 22,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, size: 22, color: color),
                Positioned(
                  right: -3,
                  bottom: -3,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColorScheme.background, width: 2),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(name, style: TextStyle(color: AppColorScheme.onBackground.withValues(alpha: 0.8), fontSize: 13)),
        ],
      ),
    );
  }
}
