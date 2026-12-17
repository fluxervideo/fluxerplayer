// FluxerPlayer: Ajustes → «Mi cuenta Fluxer» en tele y ordenador: el panel de
// la derecha (donde las demás categorías tienen la vista previa) con la
// suscripción, o «Entrar con Fluxer» si la app no está vinculada.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../util/focus/dpad_keys.dart';
import '../fluxer_routes.dart';
import '../fluxer_strings.dart';
import '../theme/fluxer_decoration.dart';
import 'fluxer_hub_client.dart';
import 'fluxer_subscription_card.dart';

/// Lleva el foco al primer botón del panel. Falso si aún no hay ninguno.
bool fluxerEnterPane(FocusScopeNode scope) {
  final first = scope.traversalDescendants.where((n) => n is! FocusScopeNode && n.context != null).firstOrNull;
  if (first == null) return false;
  first.requestFocus();
  Scrollable.ensureVisible(first.context!, alignment: 0.5, duration: const Duration(milliseconds: 150));
  return true;
}

/// El mando dentro del panel: desde el borde, izquierda vuelve a la lista y
/// arriba, a las categorías.
class FluxerPaneFocus extends StatelessWidget {
  const FluxerPaneFocus({super.key, required this.scope, required this.onLeft, required this.onUp, required this.child});

  final FocusScopeNode scope;
  final VoidCallback onLeft;
  final VoidCallback onUp;
  final Widget child;

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (!event.isActionable) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final direction = key.isUpKey
        ? TraversalDirection.up
        : key.isDownKey
        ? TraversalDirection.down
        : key.isLeftKey
        ? TraversalDirection.left
        : key.isRightKey
        ? TraversalDirection.right
        : null;
    final primary = FocusManager.instance.primaryFocus;
    if (direction == null || primary == null) return KeyEventResult.ignored;
    if (primary.focusInDirection(direction)) return KeyEventResult.handled;
    if (direction == TraversalDirection.left) onLeft();
    if (direction == TraversalDirection.up) onUp();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => FocusScope(node: scope, onKeyEvent: _onKey, child: child);
}

class FluxerSettingsPane extends StatefulWidget {
  const FluxerSettingsPane({super.key});

  @override
  State<FluxerSettingsPane> createState() => _FluxerSettingsPaneState();
}

class _FluxerSettingsPaneState extends State<FluxerSettingsPane> {
  final _client = FluxerHubClient.instance;
  bool? _linked;

  @override
  void initState() {
    super.initState();
    _client.linkChanges.addListener(_check);
    _check();
  }

  @override
  void dispose() {
    _client.linkChanges.removeListener(_check);
    super.dispose();
  }

  Future<void> _check() async {
    final linked = await _client.isLinked;
    if (mounted && linked != _linked) setState(() => _linked = linked);
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final linked = _linked;
    final Widget content;
    if (linked == null) {
      content = const CircularProgressIndicator();
    } else if (linked) {
      content = SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: FluxerSubscriptionCard(fill: true),
        ),
      );
    } else {
      content = SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset('assets/icons/app_icon.png', width: 56, height: 56),
              const SizedBox(height: 16),
              Text(s.fluxerAccountUnlinked, textAlign: TextAlign.center),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => context.go('$fluxerLoginPath?add=1'),
                icon: const Icon(Icons.qr_code_2),
                label: Text(s.signInWithFluxer),
              ),
            ],
          ),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        // Con decoración se ve el fondo del tema; la tarjeta tiene el suyo.
        color: FluxerDecoration.inSettings == null ? AppColorScheme.surface : null,
        borderRadius: AppRadius.circular(18),
      ),
      child: Center(child: content),
    );
  }
}
