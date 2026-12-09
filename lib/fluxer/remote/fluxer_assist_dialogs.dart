// FluxerPlayer: asistencia remota. La ventana con el número que el usuario le
// dice al administrador para darle permiso, y la de cerrar la conexión.

import 'dart:async';

import 'package:flutter/material.dart';

import '../../ui/navigation/app_router.dart';
import '../fluxer_strings.dart';

class FluxerAssistDialogs {
  FluxerAssistDialogs._();

  static Route<void>? _request;
  static Timer? _autoClose;

  /// Se quita sola pasado este rato; el número sigue valiendo en el Hub.
  static const _shown = Duration(minutes: 3);

  /// Enseña el número; [onDeny] si el usuario la cierra o deniega.
  static void showRequest(String code, {required VoidCallback onDeny}) {
    closeRequest();
    final navigator = appRouter.routerDelegate.navigatorKey.currentState;
    final context = appRouter.routerDelegate.navigatorKey.currentContext;
    if (navigator == null || context == null) return;
    final s = FluxerStrings.of(context);
    var answered = false;
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.support_agent_rounded, size: 36),
        title: Text(s.assistRequestTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.assistRequestText, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            SelectableText(
              code,
              style: const TextStyle(fontSize: 44, fontWeight: FontWeight.bold, letterSpacing: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () {
              answered = true;
              Navigator.of(context).pop();
              onDeny();
            },
            child: Text(s.assistDeny),
          ),
        ],
      ),
    );
    _request = route;
    _closing = false;
    _autoClose = Timer(_shown, closeRequest);
    navigator.push(route).whenComplete(() {
      if (identical(_request, route)) {
        _request = null;
        _autoClose?.cancel();
      }
      // Cerrada con «atrás»: también es denegar.
      if (!answered && !_closing) onDeny();
    });
  }

  static bool _closing = false;

  /// La cierra sin contar como denegar (permiso concedido o cancelado en el
  /// Hub, o pasados 3 minutos).
  static void closeRequest() {
    _autoClose?.cancel();
    _autoClose = null;
    final route = _request;
    _request = null;
    if (route == null) return;
    _closing = true;
    final navigator = route.navigator;
    if (navigator != null && route.isActive) navigator.removeRoute(route);
  }

  /// Al pulsar el aviso: true si el usuario corta la asistencia.
  static Future<bool> confirmClose() async {
    final context = appRouter.routerDelegate.navigatorKey.currentContext;
    if (context == null) return false;
    final s = FluxerStrings.of(context);
    final close = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.support_agent_rounded, size: 36),
        title: Text(s.remoteNoticeTitle),
        content: Text(s.assistConnectedText),
        actions: [
          TextButton(autofocus: true, onPressed: () => Navigator.of(context).pop(false), child: Text(s.assistKeep)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(s.assistClose)),
        ],
      ),
    );
    return close == true;
  }
}
