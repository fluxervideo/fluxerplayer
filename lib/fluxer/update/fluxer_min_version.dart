// FluxerPlayer: la versión mínima que pide el Hub (FluxerPlayer → Instalaciones).
// Por debajo, una pantalla que no se puede cerrar descarga e instala la última
// versión sola; si no puede, lo dice y deja volver a intentarlo. Solo donde la
// app se actualiza sola (Android con APK y Windows).

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/services/app_update_service.dart';
import '../../util/platform_detection.dart';
import '../fluxer_build_info.dart';
import '../fluxer_config.dart';
import '../fluxer_strings.dart';
import 'fluxer_background_update.dart';
import 'fluxer_beta_channel.dart';
import 'fluxer_update_progress.dart';

class FluxerMinVersion {
  FluxerMinVersion._();

  static const _key = 'fluxer_min_version';

  /// La mínima que ha dicho el Hub (se guarda para abrir sin conexión).
  static final required = ValueNotifier<String?>(null);

  static bool _loaded = false;

  /// ¿Hay que actualizar antes de seguir?
  static bool get blocks {
    final minimum = required.value;
    return minimum != null && FluxerBackgroundUpdate.supported && fluxerCompareVersions(fluxerVersion, minimum) < 0;
  }

  static Future<void> load() async {
    if (_loaded || kIsWeb) return;
    _loaded = true;
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      if (saved != null && required.value == null) required.value = saved;
    } catch (_) {}
  }

  /// Lo que ha dicho el Hub; null = ninguna.
  static Future<void> set(String? version) async {
    final value = version == null || version.isEmpty ? null : version;
    _loaded = true;
    required.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value == null) {
        await prefs.remove(_key);
      } else {
        await prefs.setString(_key, value);
      }
    } catch (_) {}
  }

  /// Se la pregunta al Hub (al buscar actualizaciones). Sin conexión, se queda la guardada.
  static Future<void> refresh() async {
    if (kIsWeb || !FluxerBackgroundUpdate.supported) return;
    try {
      final response = await Dio(
        BaseOptions(connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 10)),
      ).get<Map<String, dynamic>>(
        '$fluxerHubUrl/api/app/install/min-version',
        queryParameters: {'platform': Platform.operatingSystem},
      );
      final data = response.data;
      if (data != null && data.containsKey('min_version')) await set(data['min_version']?.toString());
    } catch (_) {}
  }
}

enum _Phase { searching, downloading, installing, failed }

/// La pantalla, encima de todo, mientras [FluxerMinVersion.blocks].
class FluxerMinVersionScreen extends StatefulWidget {
  const FluxerMinVersionScreen({super.key, required this.minimum});

  final String minimum;

  @override
  State<FluxerMinVersionScreen> createState() => _FluxerMinVersionScreenState();
}

class _FluxerMinVersionScreenState extends State<FluxerMinVersionScreen> {
  _Phase _phase = _Phase.searching;
  DesktopUpdateInfo? _update;
  String? _error;
  StreamSubscription<(FluxerInstallStatus, String?)>? _status;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _status = FluxerBackgroundUpdate.installStatus.listen((event) {
      final (status, message) = event;
      if (!mounted) return;
      if (status == FluxerInstallStatus.failed) {
        setState(() {
          _phase = _Phase.failed;
          _error = message;
        });
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  @override
  void dispose() {
    unawaited(_status?.cancel());
    super.dispose();
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    try {
      setState(() {
        _phase = _Phase.searching;
        _error = null;
      });
      // La última, aunque estén apagados los avisos de versión nueva.
      final update = GetIt.instance.isRegistered<AppUpdateService>()
          ? await GetIt.instance<AppUpdateService>().checkForUpdateNow()
          : null;
      if (!mounted) return;
      if (update == null || !FluxerBackgroundUpdate.supports(update)) return _fail();
      setState(() {
        _update = update;
        _phase = _Phase.downloading;
      });
      if (await FluxerBackgroundUpdate.prepare(update, force: true) != FluxerUpdateDownload.ready) return _fail();
      if (!mounted) return;
      setState(() => _phase = _Phase.installing);
      switch (await FluxerBackgroundUpdate.install()) {
        case FluxerInstallStart.failed:
          _fail();
        case FluxerInstallStart.installer:
          // Android ha abierto su instalador: si lo cancelan, se vuelve aquí.
          if (mounted) setState(() => _phase = _Phase.failed);
        case FluxerInstallStart.committed:
        case FluxerInstallStart.busy:
          break;
      }
    } catch (_) {
      _fail();
    } finally {
      _running = false;
    }
  }

  void _fail() {
    if (mounted) setState(() => _phase = _Phase.failed);
  }

  Future<void> _androidInstaller() async {
    if (!await FluxerBackgroundUpdate.openAndroidInstaller()) _fail();
  }

  static bool _isOk(KeyEvent event) =>
      event.logicalKey == LogicalKeyboardKey.select ||
      event.logicalKey == LogicalKeyboardKey.enter ||
      event.logicalKey == LogicalKeyboardKey.numpadEnter ||
      event.logicalKey == LogicalKeyboardKey.gameButtonA;

  Widget _button({required Widget child, required VoidCallback onPressed, bool primary = false}) {
    final button = primary
        ? FilledButton(autofocus: true, onPressed: onPressed, child: child)
        : OutlinedButton(onPressed: onPressed, child: child);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent && _isOk(event)) {
          onPressed();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: button,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final mobile = PlatformDetection.useMobileUi;
    final muted = AppColorScheme.onSurface.withValues(alpha: 0.7);
    final latest = _update?.version.replaceFirst(RegExp('^[vV]'), '');
    final ready = FluxerBackgroundUpdate.ready.value != null;

    final Widget status = switch (_phase) {
      _Phase.searching => Column(
          children: [
            const LinearProgressIndicator(minHeight: 8),
            const SizedBox(height: 12),
            Text(s.minVersionSearching, textAlign: TextAlign.center, style: TextStyle(color: muted)),
          ],
        ),
      _Phase.downloading => AnimatedBuilder(
          animation: Listenable.merge([
            FluxerBackgroundUpdate.progress,
            FluxerBackgroundUpdate.patchSizes,
            FluxerBackgroundUpdate.applying,
          ]),
          builder: (context, _) => FluxerUpdateProgress(
            progress: FluxerBackgroundUpdate.progress.value,
            total: _update?.fluxerSize,
            patch: FluxerBackgroundUpdate.patchSizes.value,
            applying: FluxerBackgroundUpdate.applying.value,
          ),
        ),
      _Phase.installing => Column(
          children: [
            const LinearProgressIndicator(minHeight: 8),
            const SizedBox(height: 12),
            Text(s.updateInstallingNow, textAlign: TextAlign.center, style: TextStyle(color: muted)),
          ],
        ),
      _Phase.failed => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              [s.minVersionFailed, ?_error].join('\n'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, color: Color(0xFFFF8A80)),
            ),
            const SizedBox(height: 20),
            _button(
              primary: true,
              onPressed: () => unawaited(_run()),
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text(s.retry)),
            ),
            if (Platform.isAndroid && ready) ...[
              const SizedBox(height: 12),
              _button(
                onPressed: () => unawaited(_androidInstaller()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(s.updateUseAndroidInstaller),
                ),
              ),
            ],
          ],
        ),
    };

    return PopScope(
      canPop: false,
      child: Material(
        color: AppColorScheme.background,
        child: FocusScope(
          autofocus: true,
          // Atrás no hace nada: hay que actualizar.
          onKeyEvent: (_, event) =>
              event.logicalKey == LogicalKeyboardKey.goBack || event.logicalKey == LogicalKeyboardKey.escape
                  ? KeyEventResult.handled
                  : KeyEventResult.ignored,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(Icons.system_update_alt_rounded, size: 64, color: AppColorScheme.accent),
                      const SizedBox(height: 16),
                      Text(
                        s.minVersionTitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: mobile ? 24 : 30, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        s.minVersionBody(widget.minimum, fluxerVersion, latest),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: muted, height: 1.4),
                      ),
                      const SizedBox(height: 28),
                      // Con el foco dentro, para que Atrás llegue al FocusScope.
                      if (_phase != _Phase.failed) Focus(autofocus: true, child: status) else status,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
