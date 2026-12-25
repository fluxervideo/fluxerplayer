// FluxerPlayer: abajo en la barra lateral, la versión de la app y, si hay una
// nueva (aunque se haya cancelado al abrir), un aviso para actualizar.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/services/app_update_service.dart';
import '../../ui/widgets/app_update_dialog.dart';
import '../fluxer_build_info.dart';
import '../fluxer_strings.dart';
import '../remote/fluxer_assist_dialogs.dart';
import '../remote/fluxer_remote.dart';
import '../update/fluxer_android_update.dart';
import '../update/fluxer_background_update.dart';
import '../update/fluxer_install_dialog.dart';
import '../update/fluxer_update_gate.dart';
import 'fluxer_version_label.dart';

class FluxerSidebarVersion extends StatelessWidget {
  const FluxerSidebarVersion({super.key, required this.expanded, this.onlyNotices = false, this.inline = false});

  /// En una línea, con «Versión de pruebas» a la derecha de la versión.
  final bool inline;

  /// Solo los avisos: en el modo Gaming la versión va junto a «Ajustes».
  final bool onlyNotices;

  /// Barra abierta: con la barra cerrada solo queda el icono si hay versión nueva.
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: FluxerRemote.notice,
      builder: (context, notice, child) => notice
          ? Column(mainAxisSize: MainAxisSize.min, children: [FluxerRemoteNotice(expanded: expanded), child!])
          : child!,
      child: inline
          ? _inline()
          : fluxerIsBeta(fluxerVersion)
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [_version(context), FluxerBetaNotice(expanded: expanded)],
            )
          : _version(context),
    );
  }

  Widget _inline() => ValueListenableBuilder<DesktopUpdateInfo?>(
        valueListenable: fluxerKnownUpdate,
        builder: (context, update, _) => update != null
            ? _UpdateButton(update: update, expanded: true)
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const FluxerVersionLabel(version: fluxerVersion, prefix: 'FluxerPlayer ', color: Colors.white),
                    if (fluxerIsBeta(fluxerVersion)) ...[const SizedBox(width: 14), const FluxerBetaNotice(expanded: true)],
                  ],
                ),
              ),
      );

  Widget _version(BuildContext context) {
    return ValueListenableBuilder<DesktopUpdateInfo?>(
      valueListenable: fluxerKnownUpdate,
      builder: (context, update, _) {
        if (update != null) {
          return _UpdateButton(update: update, expanded: expanded);
        }
        if (onlyNotices) return const SizedBox.shrink();
        // Oculta con la barra cerrada pero con su hueco: si no, los iconos
        // se mueven al abrirla.
        return Visibility(
          visible: expanded,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 2),
            child: Center(
              heightFactor: 1,
              child: const FluxerVersionLabel(version: fluxerVersion, prefix: 'FluxerPlayer ', color: Colors.white),
            ),
          ),
        );
      },
    );
  }
}

/// Mientras dure el permiso de asistencia: un administrador está revisando
/// la app a distancia. Al pulsarlo, el usuario puede cortarlo.
class FluxerRemoteNotice extends StatelessWidget {
  const FluxerRemoteNotice({super.key, required this.expanded});

  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    const color = Color(0xFF1E88E5);
    const icon = Icon(Icons.support_agent_rounded, size: 20, color: Colors.white);
    return Tooltip(
      message: s.remoteNoticeText,
      child: _tappable(Container(
        margin: EdgeInsets.symmetric(horizontal: expanded ? 10 : 6, vertical: 4),
        padding: EdgeInsets.symmetric(horizontal: expanded ? 12 : 8, vertical: 10),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 10)],
        ),
        child: expanded
            ? Row(
                children: [
                  icon,
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          s.remoteNoticeTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        Text(
                          s.remoteNoticeText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.9)),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : const Center(child: icon),
      )),
    );
  }

  Widget _tappable(Widget child) => Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () async {
            if (await FluxerAssistDialogs.confirmClose()) {
              await FluxerRemote.instance.endGrant('closed');
            }
          },
          child: child,
        ),
      );
}

class _UpdateButton extends StatefulWidget {
  const _UpdateButton({required this.update, required this.expanded});

  final DesktopUpdateInfo update;
  final bool expanded;

  @override
  State<_UpdateButton> createState() => _UpdateButtonState();
}

class _UpdateButtonState extends State<_UpdateButton> {
  bool _focused = false;
  bool _hovered = false;

  // Android: instala lo descargado directamente, sin ventanas.
  Future<void> _open() async {
    if (!fluxerAndroidInAppUpdate) return fluxerStartUpdate(context, widget.update);
    // Aún descargándose: la ventana con cómo va (y al acabar, instala).
    if (FluxerBackgroundUpdate.ready.value?.version != widget.update.version &&
        FluxerBackgroundUpdate.supports(widget.update)) {
      if (await fluxerConfirmUpdateSpace(context, widget.update) && mounted) {
        if (await fluxerInstallWithDialog(context, widget.update)) return;
      }
      if (!mounted) return;
    }
    if (await fluxerConfirmUpdateSpace(context, widget.update)) await FluxerBackgroundUpdate.installNow(widget.update);
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final active = _focused || _hovered;
    final accent = AppColorScheme.accent;
    final version = widget.update.version.replaceFirst(RegExp('^[vV]'), '');
    return Focus(
      onFocusChange: (f) => setState(() => _focused = f),
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.select ||
                event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter ||
                event.logicalKey == LogicalKeyboardKey.gameButtonA)) {
          _open();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _open,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            margin: EdgeInsets.symmetric(horizontal: widget.expanded ? 10 : 6, vertical: 4),
            padding: EdgeInsets.symmetric(horizontal: widget.expanded ? 12 : 8, vertical: 10),
            decoration: BoxDecoration(
              color: Color.alphaBlend(Colors.white.withValues(alpha: active ? 0.15 : 0), accent),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: active ? 1 : 0.35), width: active ? 2 : 1),
              boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.55), blurRadius: active ? 16 : 10)],
            ),
            child: widget.expanded
                ? Row(
                    children: [
                      const FluxerUpdateDot(size: 10, child: Icon(Icons.system_update_alt_rounded, size: 20, color: Colors.white)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Ya descargada: «Reiniciar para actualizar».
                            ValueListenableBuilder<DesktopUpdateInfo?>(
                              valueListenable: FluxerBackgroundUpdate.ready,
                              builder: (context, ready, _) => Text(
                                ready?.version == widget.update.version ? s.restartToUpdate : s.sidebarUpdateTitle(version),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                            ),
                            // Mientras se descarga, cuánto lleva.
                            AnimatedBuilder(
                              animation: Listenable.merge([FluxerBackgroundUpdate.downloading, FluxerBackgroundUpdate.progress]),
                              builder: (context, _) {
                                final progress = FluxerBackgroundUpdate.progress.value;
                                final downloading = FluxerBackgroundUpdate.downloading.value == widget.update.version;
                                return Text(
                                  downloading && progress != null ? s.updateDownloadingPercent((progress * 100).round()) : s.updateToRelease(version),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.9)),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : const Center(child: FluxerUpdateDot(size: 10, child: Icon(Icons.system_update_alt_rounded, size: 20, color: Colors.white))),
          ),
        ),
      ),
    );
  }
}

/// El punto rojo sobre el icono de perfil cuando hay versión nueva (barra
/// arriba o abajo; con la barra a la izquierda ya sale el aviso abajo).
class FluxerUpdateDot extends StatelessWidget {
  const FluxerUpdateDot({super.key, required this.child, this.size = 12});

  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DesktopUpdateInfo?>(
      valueListenable: fluxerKnownUpdate,
      builder: (context, update, child) {
        if (update == null) return child!;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            child!,
            Positioned(
              top: -1,
              right: -1,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: const Color(0xFFFF3B30),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 4)],
                ),
              ),
            ),
          ],
        );
      },
      child: child,
    );
  }
}
