// FluxerPlayer: Mensajes del servidor y avisos del Hub (arriba a la derecha) y tarjeta centrada, si hay que elegir.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../ui/navigation/app_router.dart';
import '../../ui/navigation/destinations.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../sound/fluxer_sounds.dart';

OverlayEntry? _current;
VoidCallback? _closeCurrent;

OverlayEntry? _toast;
void Function(FluxerNoticeResult result)? _toastDone;

/// Cómo acabó un aviso: lo leyó o lo cerró, se fue solo, o no llegó a salir
/// entero (sin pantalla, u otro aviso ocupó su sitio).
enum FluxerNoticeResult { read, expired, notShown }

/// Sin TimeoutMs, el aviso se va solo a los 10 s: no coge el foco, así que en
/// la tele no habría cómo cerrarlo.
const _toastDefault = Duration(seconds: 10);

/// Mensaje del servidor: aviso pequeño arriba a la derecha, sin oscurecer ni
/// quitar el foco (no interrumpe el vídeo ni el mando). Devuelve false si no
/// hay dónde enseñarlo (la app aún no tiene pantalla), para que se use la vía
/// de siempre.
bool showFluxerServerMessage({
  required String text,
  String? header,
  String? timeoutMs,
  FluxerSound sound = FluxerSound.notice,
}) => _showToast(
  text: text,
  header: header,
  duration: switch (int.tryParse(timeoutMs?.trim() ?? '') ?? 0) {
    final ms when ms > 0 => Duration(milliseconds: ms),
    _ => _toastDefault,
  },
  sound: sound,
);

bool _showToast({
  required String text,
  String? header,
  required Duration duration,
  required FluxerSound sound,
  VoidCallback? onOpen,
  void Function(FluxerNoticeResult result)? onDone,
}) {
  final context = appRouter.routerDelegate.navigatorKey.currentContext;
  if (context == null || !context.mounted) return false;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return false;

  if (_toast?.mounted == true) _toast!.remove();
  _toastDone?.call(FluxerNoticeResult.notShown);
  _toastDone = onDone;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _FluxerToast(
      header: header?.trim() ?? '',
      text: text.trim(),
      duration: duration,
      onOpen: onOpen,
      onDismissed: (byUser) {
        if (entry.mounted) entry.remove();
        if (!identical(_toast, entry)) return;
        _toast = null;
        _toastDone = null;
        onDone?.call(byUser ? FluxerNoticeResult.read : FluxerNoticeResult.expired);
      },
    ),
  );
  _toast = entry;
  overlay.insert(entry);
  FluxerSounds.play(sound);
  return true;
}

/// Aviso informativo del Hub: arriba, más grande que un mensaje normal, y se
/// va solo. Con OK (o al tocarlo) se abre entero en la tarjeta. En la tele el
/// mando empieza en su botón: cualquier flecha vuelve a la pantalla de detrás.
/// Espera a que no haya reproductor.
Future<FluxerNoticeResult> showFluxerNotice({required String title, required String text}) async {
  if (fluxerPlayerOnScreen()) await fluxerWaitForNoPlayer();
  var open = false;
  final done = Completer<FluxerNoticeResult>();
  final shown = _showToast(
    header: title,
    text: text,
    duration: _toastDefault,
    sound: FluxerSound.notice,
    onOpen: () => open = true,
    onDone: done.complete,
  );
  if (!shown) return FluxerNoticeResult.notShown;
  final result = await done.future;
  if (open) await showFluxerCard(title: title, text: text);
  return result;
}

/// Hay un reproductor en pantalla (vídeo, tele en directo, tráiler, juego…).
bool fluxerPlayerOnScreen() {
  if (PlayerRouteObserver.instance.isPlayerActive.value) return true;
  final config = appRouter.routerDelegate.currentConfiguration;
  return Destinations.isPlayerRoute(config.uri.path) ||
      config.matches.any((m) => Destinations.isPlayerRoute(m.matchedLocation));
}

/// Espera a que no haya reproductor, y unos segundos más para que la
/// tarjeta no salga justo al cerrar el vídeo.
Future<void> fluxerWaitForNoPlayer() async {
  while (fluxerPlayerOnScreen()) {
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!fluxerPlayerOnScreen()) await Future<void>.delayed(const Duration(seconds: 3));
  }
}

/// Enseña una tarjeta y espera a que se cierre: true si pulsó la acción.
/// Null (sin esperar) si no hay pantalla donde enseñarla. Nunca sale encima
/// de un vídeo: espera a que se cierre el reproductor.
Future<bool>? showFluxerCard({
  String? title,
  required String text,
  Duration? duration,
  String? actionLabel,
  IconData icon = Icons.campaign_outlined,
  bool replaceCurrent = false,
}) {
  if (fluxerPlayerOnScreen()) {
    return fluxerWaitForNoPlayer().then((_) =>
        showFluxerCard(
          title: title,
          text: text,
          duration: duration,
          actionLabel: actionLabel,
          icon: icon,
          replaceCurrent: replaceCurrent,
        ) ??
        Future<bool>.value(false));
  }
  final context = appRouter.routerDelegate.navigatorKey.currentContext;
  if (context == null || !context.mounted) return null;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return null;

  if (replaceCurrent) _closeCurrent?.call();

  final result = Completer<bool>();
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _FluxerCard(
      header: title?.trim() ?? '',
      text: text.trim(),
      duration: duration,
      actionLabel: actionLabel,
      icon: icon,
      register: (close) {
        if (identical(_current, entry)) _closeCurrent = close;
      },
      onDismissed: (acted) {
        if (entry.mounted) entry.remove();
        if (identical(_current, entry)) {
          _current = null;
          _closeCurrent = null;
        }
        if (!result.isCompleted) result.complete(acted);
      },
    ),
  );
  _current = entry;
  overlay.insert(entry);
  FluxerSounds.play(FluxerSound.notice);
  return result.future;
}

class _FluxerCard extends StatefulWidget {
  const _FluxerCard({
    required this.header,
    required this.text,
    required this.duration,
    required this.actionLabel,
    required this.icon,
    required this.register,
    required this.onDismissed,
  });

  final String header;
  final String text;
  final Duration? duration;
  final String? actionLabel;
  final IconData icon;
  final void Function(VoidCallback close) register;
  final void Function(bool acted) onDismissed;

  @override
  State<_FluxerCard> createState() => _FluxerCardState();
}

class _FluxerCardState extends State<_FluxerCard> with TickerProviderStateMixin {
  late final AnimationController _appear = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  AnimationController? _countdown;
  final _primaryFocus = FocusNode();
  // Ámbito propio: las flechas no salen de la tarjeta.
  final _scope = FocusScopeNode(debugLabel: 'FluxerCard');
  FocusNode? _previousFocus;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    widget.register(() => _close(false));
    _previousFocus = FocusManager.instance.primaryFocus;
    _appear.forward();
    final duration = widget.duration;
    if (duration != null) {
      _countdown = AnimationController(vsync: this, duration: duration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _close(false);
        })
        ..forward();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _primaryFocus.requestFocus();
      FocusManager.instance.addListener(_keepFocus);
    });
  }

  /// La pantalla de detrás puede pedir el foco (al recargarse, por ejemplo):
  /// mientras la tarjeta esté encima, vuelve a ella.
  void _keepFocus() {
    if (!mounted || _closing || _scope.hasFocus) return;
    final focus = FocusManager.instance.primaryFocus;
    // Sin foco en ningún sitio: la app está en segundo plano.
    if (focus == null || focus == FocusManager.instance.rootScope) return;
    _primaryFocus.requestFocus();
  }

  @override
  void dispose() {
    _appear.dispose();
    _countdown?.dispose();
    FocusManager.instance.removeListener(_keepFocus);
    _primaryFocus.dispose();
    _scope.dispose();
    super.dispose();
  }

  Future<void> _close(bool acted) async {
    if (_closing) return;
    _closing = true;
    _countdown?.stop();
    if (mounted) await _appear.reverse();
    final previous = _previousFocus;
    widget.onDismissed(acted);
    if (previous != null && previous.context != null && previous.canRequestFocus) {
      previous.requestFocus();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.browserBack) {
      _close(false);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  ButtonStyle _style(bool big) => ButtonStyle(
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 28, vertical: 14),
    ),
    side: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? BorderSide(color: AppColorScheme.onSurface, width: 3)
          : BorderSide.none,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final size = MediaQuery.sizeOf(context);
    final big = size.shortestSide >= 600; // tele / ordenador
    final title = widget.header.isNotEmpty ? widget.header : s.serverMessageTitle;
    final hasAction = widget.actionLabel != null;

    return FadeTransition(
      opacity: CurvedAnimation(parent: _appear, curve: Curves.easeOut),
      child: Material(
        color: Colors.black.withValues(alpha: 0.55),
        child: FocusScope(
          node: _scope,
          onKeyEvent: _onKey,
          child: Center(
            child: ScaleTransition(
              scale: Tween(begin: 0.94, end: 1.0).animate(
                CurvedAnimation(parent: _appear, curve: Curves.easeOutBack),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: big ? 760 : size.width - 32,
                  maxHeight: size.height * 0.8,
                ),
                child: Container(
                  margin: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColorScheme.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColorScheme.accent.withValues(alpha: 0.6), width: 2),
                    boxShadow: const [BoxShadow(blurRadius: 40, color: Colors.black54)],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Flexible(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(28, big ? 28 : 22, 28, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(widget.icon, color: AppColorScheme.accent, size: big ? 34 : 28),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      title,
                                      style: TextStyle(
                                        fontSize: big ? 26 : 20,
                                        fontWeight: FontWeight.bold,
                                        color: AppColorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                widget.text,
                                style: TextStyle(
                                  fontSize: big ? 22 : 17,
                                  height: 1.4,
                                  color: AppColorScheme.onSurface.withValues(alpha: 0.9),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(28, 12, 28, 20),
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            if (hasAction)
                              OutlinedButton(
                                onPressed: () => _close(false),
                                style: _style(big),
                                child: Text(s.later, style: TextStyle(fontSize: big ? 18 : 16)),
                              ),
                            FilledButton(
                              focusNode: _primaryFocus,
                              onPressed: () => _close(hasAction),
                              style: _style(big),
                              child: Text(
                                widget.actionLabel ?? s.gotIt,
                                style: TextStyle(fontSize: big ? 18 : 16),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_countdown != null)
                        AnimatedBuilder(
                          animation: _countdown!,
                          builder: (_, _) => LinearProgressIndicator(
                            value: 1 - _countdown!.value,
                            minHeight: 4,
                            color: AppColorScheme.accent,
                            backgroundColor: Colors.transparent,
                          ),
                        ),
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

class _FluxerToast extends StatefulWidget {
  const _FluxerToast({required this.header, required this.text, required this.duration, this.onOpen, required this.onDismissed});

  final String header;
  final String text;
  final Duration duration;

  /// Aviso del Hub: más grande y con botón para abrirlo entero.
  final VoidCallback? onOpen;
  final void Function(bool byUser) onDismissed;

  @override
  State<_FluxerToast> createState() => _FluxerToastState();
}

class _FluxerToastState extends State<_FluxerToast> with TickerProviderStateMixin {
  late final AnimationController _appear = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..forward();
  late final AnimationController _countdown = AnimationController(vsync: this, duration: widget.duration)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _close(byUser: false);
    })
    ..forward();
  // La X, con ratón o dedo: no coge el foco del mando.
  final _closeFocus = FocusNode(skipTraversal: true, canRequestFocus: false);
  late final _openFocus = FocusNode(
    debugLabel: 'FluxerNotice',
    skipTraversal: true,
    canRequestFocus: widget.onOpen != null && PlatformDetection.isTV,
  );
  FocusNode? _previousFocus;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    if (!_openFocus.canRequestFocus) return;
    final focus = FocusManager.instance.primaryFocus;
    // Escribiendo no se le quita: se cerraría el teclado.
    if (focus?.context?.findAncestorWidgetOfExactType<EditableText>() != null) return;
    _previousFocus = focus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_closing) _openFocus.requestFocus();
    });
  }

  void _releaseFocus() {
    final previous = _previousFocus;
    if (_openFocus.hasFocus && previous?.context != null && previous!.canRequestFocus) previous.requestFocus();
  }

  void _open() {
    if (_closing) return;
    widget.onOpen!();
    _close();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key.isUpKey || key.isDownKey || key.isLeftKey || key.isRightKey) {
      _releaseFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.browserBack) {
      _close();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _releaseFocus();
    _appear.dispose();
    _countdown.dispose();
    _closeFocus.dispose();
    _openFocus.dispose();
    super.dispose();
  }

  Future<void> _close({bool byUser = true}) async {
    if (_closing) return;
    _closing = true;
    _countdown.stop();
    _releaseFocus();
    if (mounted) await _appear.reverse();
    widget.onDismissed(byUser);
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final big = size.shortestSide >= 600; // tele / ordenador
    // «Mensaje» a secas (lo que pone Emby por defecto) → «Mensaje de Fluxer».
    final generic = const {'', 'mensaje', 'message'}.contains(widget.header.toLowerCase());
    final title = generic ? s.serverMessageTitle : widget.header;
    final notice = widget.onOpen != null;
    final width = big ? (notice ? 600.0 : 440.0) : size.width - 24;
    final curve = CurvedAnimation(parent: _appear, curve: Curves.easeOutCubic);
    final fontSize = (big ? 15.0 : 14.0) + (notice ? 3 : 0);

    return Positioned(
      top: padding.top + (big ? 24 : 12),
      right: padding.right + (big ? 24 : 12),
      width: width,
      child: FadeTransition(
        opacity: curve,
        child: SlideTransition(
          position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(curve),
          child: Material(
            color: Colors.transparent,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF15191F).withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColorScheme.accent.withValues(alpha: 0.35)),
                boxShadow: const [BoxShadow(blurRadius: 24, color: Colors.black45)],
              ),
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Image.asset('assets/icons/app_icon.png', width: big ? 40 : 34, height: big ? 40 : 34),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.white, fontSize: (big ? 17 : 15) + (notice ? 3 : 0), fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              widget.text,
                              maxLines: notice ? 4 : 6,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: fontSize,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _close,
                        focusNode: _closeFocus,
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.close_rounded, color: Colors.white.withValues(alpha: 0.85)),
                      ),
                    ],
                  ),
                  if (notice)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10, right: 8),
                        child: Focus(
                          canRequestFocus: false,
                          skipTraversal: true,
                          onKeyEvent: _onKey,
                          child: FilledButton(
                            focusNode: _openFocus,
                            onPressed: _open,
                            style: ButtonStyle(
                              side: WidgetStateProperty.resolveWith(
                                (states) => states.contains(WidgetState.focused)
                                    ? const BorderSide(color: Colors.white, width: 3)
                                    : BorderSide.none,
                              ),
                            ),
                            child: Text(PlatformDetection.isTV ? s.noticeOpenTv : s.noticeOpen),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: AnimatedBuilder(
                        animation: _countdown,
                        builder: (_, _) => LinearProgressIndicator(
                          value: 1 - _countdown.value,
                          minHeight: 4,
                          color: AppColorScheme.accent,
                          backgroundColor: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
