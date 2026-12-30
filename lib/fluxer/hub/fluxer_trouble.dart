// FluxerPlayer: cuando algo del Hub no se ha podido cargar, por qué: no hay
// internet, o Fluxer se está actualizando. Mientras dure se vuelve a mirar
// solo, y en cuanto se arregla, la pantalla sigue.

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart';

import '../fluxer_config.dart';
import '../fluxer_strings.dart';
import '../widgets/fluxer_wizard_button.dart';

enum FluxerTrouble {
  /// No responde ni el Hub ni el servidor de sus películas.
  offline,

  /// Hay internet, pero el Hub está parado: casi siempre, una actualización.
  updating,

  /// El Hub responde: el fallo ha sido otro, o ya ha pasado.
  none;

  static final _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 5),
      validateStatus: (_) => true,
      responseType: ResponseType.plain,
    ),
  );

  @visibleForTesting
  static set debugAdapter(HttpClientAdapter adapter) => _dio.httpClientAdapter = adapter;

  @visibleForTesting
  static Future<FluxerTrouble> Function()? debugFind;

  static Future<FluxerTrouble> find() async {
    if (debugFind case final debug?) return debug();
    final hub = await _status('$fluxerHubUrl/up');
    if (hub != null) return hub >= 500 ? updating : none;
    final getIt = GetIt.instance;
    final server = getIt.isRegistered<MediaServerClient>() ? getIt<MediaServerClient>().baseUrl : '';
    if (server.isEmpty) return offline;
    return await _status('$server/System/Info/Public') == null ? offline : updating;
  }

  /// Null: no ha respondido nadie.
  static Future<int?> _status(String url) async {
    try {
      return (await _dio.get<String>(url)).statusCode;
    } catch (_) {
      return null;
    }
  }

  /// Para los avisos pequeños; [other], si el fallo no es de conexión.
  static Future<String> message(FluxerStrings s, String other) async => switch (await find()) {
        offline => s.troubleOffline,
        updating => s.troubleUpdating,
        none => other,
      };
}

class FluxerTroubleView extends StatefulWidget {
  const FluxerTroubleView({
    super.key,
    required this.other,
    required this.onRetry,
    this.askFirst = false,
    this.leaveLabel,
    this.onLeave,
    this.focusNode,
    this.color,
  });

  /// Lo que se dice si el fallo no es de conexión.
  final String other;
  final VoidCallback onRetry;

  /// Al arreglarse, espera a que pulse «Continuar» (en una partida corre el tiempo).
  final bool askFirst;
  final String? leaveLabel;
  final VoidCallback? onLeave;

  /// El del botón principal; sin él, coge el foco solo.
  final FocusNode? focusNode;
  final Color? color;

  @visibleForTesting
  static void debugReset() => _FluxerTroubleViewState._resumed = null;

  @override
  State<FluxerTroubleView> createState() => _FluxerTroubleViewState();
}

class _FluxerTroubleViewState extends State<FluxerTroubleView> {
  static const _every = Duration(seconds: 5);

  /// Si vuelve a fallar tan pronto con el Hub en marcha, no es la conexión.
  static const _again = Duration(seconds: 30);
  static DateTime? _resumed;

  /// Null: aún se está mirando.
  FluxerTrouble? _trouble;
  bool _ready = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    final found = await FluxerTrouble.find();
    if (!mounted) return;
    if (found != FluxerTrouble.none) {
      _timer = Timer(_every, () => unawaited(_check()));
      return setState(() => _trouble = found);
    }
    final last = _resumed;
    final wasDown = _trouble != null;
    if (!wasDown && last != null && DateTime.now().difference(last) < _again) {
      return setState(() => _trouble = found);
    }
    if (widget.askFirst) {
      return setState(() {
        _trouble = found;
        _ready = true;
      });
    }
    _resume();
  }

  void _resume() {
    _timer?.cancel();
    _resumed = DateTime.now();
    widget.onRetry();
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final color = widget.color ?? AppColorScheme.onBackground;
    final waiting = _trouble != FluxerTrouble.none;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              if (waiting) const CircularProgressIndicator(),
              if (_trouble != null)
                Text(
                  switch (_trouble!) {
                    FluxerTrouble.offline => s.troubleOffline,
                    FluxerTrouble.updating => s.troubleUpdating,
                    FluxerTrouble.none => _ready ? s.troubleReady : widget.other,
                  },
                  textAlign: TextAlign.center,
                  style: TextStyle(color: color, fontSize: 16, height: 1.4),
                ),
              // Siempre los mismos botones: el foco del mando no se pierde.
              FluxerWizardButton(
                label: _ready ? s.troubleContinue : s.retry,
                filled: true,
                autofocus: widget.focusNode == null,
                focusNode: widget.focusNode,
                onPressed: _resume,
              ),
              if (widget.onLeave case final leave?)
                FluxerWizardButton(label: widget.leaveLabel ?? s.back, onPressed: leave),
            ],
          ),
        ),
      ),
    );
  }
}
