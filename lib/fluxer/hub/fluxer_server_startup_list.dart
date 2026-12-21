// FluxerPlayer: en la pantalla de carga, los servidores del usuario y si
// contestan. Solo sale con más de un servidor; con uno, el logo como siempre.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../auth/repositories/session_repository.dart';
import '../../data/repositories/multi_server_repository.dart';
import '../fluxer_strings.dart';
import 'fluxer_server_health.dart';

class FluxerServerStartupList extends StatelessWidget {
  const FluxerServerStartupList({super.key});

  /// Pregunta a todos los servidores de la sesión a la vez (máx. 8 s) y aparta
  /// los que no contestan. Con uno solo no hace nada.
  static Future<void> check() async {
    try {
      final sessions = await GetIt.instance<MultiServerRepository>().allLoggedInServers();
      if (sessions.length < 2) return;
      await FluxerServerHealth.checkAtStartup(
        [for (final s in sessions) (id: s.server.id, name: s.server.name, address: s.server.address)],
        activeServerId: GetIt.instance<SessionRepository>().activeServerId,
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: FluxerServerHealth.startup,
      builder: (context, servers, _) {
        if (servers.length < 2) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [for (final s in servers) _row(FluxerStrings.of(context), s.name, s.state)],
          ),
        );
      },
    );
  }

  Widget _row(FluxerStrings t, String name, FluxerServerState state) {
    final (icon, color, text) = switch (state) {
      FluxerServerState.checking => (null, AppColorScheme.accent, t.serverConnecting),
      FluxerServerState.ready => (Icons.check_circle, Colors.greenAccent.shade400, t.serverReady),
      FluxerServerState.down => (Icons.cloud_off, Colors.orangeAccent, t.serverUnavailable),
    };
    final textColor = Colors.white.withValues(alpha: 0.8);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: icon == null
                ? CircularProgressIndicator(strokeWidth: 2, color: color.withValues(alpha: 0.7))
                : Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Text(name, style: TextStyle(color: textColor, fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(width: 8),
          Text(text, style: TextStyle(color: textColor.withValues(alpha: 0.6), fontSize: 13)),
        ],
      ),
    );
  }
}
