// FluxerPlayer: en la web, el botón derecho y la tecla de menú abren también
// el menú del navegador: aquí dentro no, que tiene el suyo.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../util/focus/dpad_keys.dart';

class FluxerBrowserMenuOff extends StatefulWidget {
  const FluxerBrowserMenuOff({super.key, required this.child});

  final Widget child;

  @override
  State<FluxerBrowserMenuOff> createState() => _FluxerBrowserMenuOffState();
}

class _FluxerBrowserMenuOffState extends State<FluxerBrowserMenuOff> {
  bool _off = false;

  // Cada vez que se mueve el ratón: el reproductor, al cerrarse, lo enciende.
  void _set(bool off) {
    if (!kIsWeb || (off == _off && off == !BrowserContextMenu.enabled)) return;
    if (!off && !_off) return;
    _off = off;
    unawaited(off ? BrowserContextMenu.disableContextMenu() : BrowserContextMenu.enableContextMenu());
  }

  bool _onKey(KeyEvent event) {
    if (event.logicalKey.isContextMenuKey && (ModalRoute.of(context)?.isCurrent ?? true)) _set(true);
    return false;
  }

  @override
  void initState() {
    super.initState();
    if (kIsWeb) HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    if (kIsWeb) HardwareKeyboard.instance.removeHandler(_onKey);
    _set(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !kIsWeb
      ? widget.child
      : MouseRegion(opaque: false, onHover: (_) => _set(true), onExit: (_) => _set(false), child: widget.child);
}
