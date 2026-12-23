// FluxerPlayer: en la pantalla de carga, los servidores del usuario y si
// contestan (solo con más de uno) y lo que se va cargando, como texto.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../auth/repositories/session_repository.dart';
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
      if (sessions.length < 2) return;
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
