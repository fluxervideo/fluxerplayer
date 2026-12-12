// FluxerPlayer: el selector de arriba de la barra lateral, entre el menú de
// siempre («Películas y series») y el de «Logros».

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../util/focus/input_mode_tracker.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';

class FluxerSidebarSwitch extends StatelessWidget {
  const FluxerSidebarSwitch({
    super.key,
    required this.moviesFocus,
    required this.achievementsFocus,
    required this.showLabels,
    required this.onUp,
    required this.onDown,
  });

  /// Si está elegido «Logros». Común a todas las pantallas: cada una tiene su barra.
  static final achievements = ValueNotifier<bool>(false);

  final FocusNode moviesFocus;
  final FocusNode achievementsFocus;
  final bool showLabels;
  final VoidCallback onUp;
  final VoidCallback onDown;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return Container(
      height: 36,
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      decoration: BoxDecoration(
        color: showLabels ? Colors.white.withValues(alpha: 0.08) : Colors.transparent,
        borderRadius: AppRadius.circular(18),
      ),
      // Con la barra cerrada, solo el hueco: así los iconos no se mueven al abrirla.
      child: !showLabels
          ? null
          : ValueListenableBuilder<bool>(
              valueListenable: achievements,
              builder: (context, selected, _) => Row(
                children: [
                  Expanded(flex: 3, child: _segment(Icons.movie_rounded, s.moviesAndSeries, false, selected)),
                  Expanded(flex: 2, child: _segment(Icons.emoji_events_rounded, s.achievements, true, selected)),
                ],
              ),
            ),
    );
  }

  Widget _segment(IconData icon, String label, bool value, bool selected) => _Segment(
        icon: icon,
        label: label,
        selected: value == selected,
        last: value,
        focusNode: value ? achievementsFocus : moviesFocus,
        onOther: () {
          achievements.value = !value;
          (value ? moviesFocus : achievementsFocus).requestFocus();
        },
        onPressed: () => achievements.value = value,
        onUp: onUp,
        onDown: onDown,
      );
}

class _Segment extends StatefulWidget {
  const _Segment({
    required this.icon,
    required this.label,
    required this.selected,
    required this.last,
    required this.focusNode,
    required this.onOther,
    required this.onPressed,
    required this.onUp,
    required this.onDown,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool last;
  final FocusNode focusNode;
  /// A la otra opción, que queda elegida.
  final VoidCallback onOther;
  final VoidCallback onPressed;
  final VoidCallback onUp;
  final VoidCallback onDown;

  @override
  State<_Segment> createState() => _SegmentState();
}

class _SegmentState extends State<_Segment> {
  bool _focused = false;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.gameButtonA) {
      widget.onPressed();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      widget.onUp();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      widget.onDown();
      return KeyEventResult.handled;
    }
    // A un lado se cambia de opción sin pulsar OK; sin más opciones, lo de siempre (salir de la barra).
    if (key == LogicalKeyboardKey.arrowRight && !widget.last) {
      widget.onOther();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft && widget.last) {
      widget.onOther();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final focused = InputModeTracker.showFocusVisuals(context, _focused);
    final tvFocused = focused && PlatformDetection.isTV;
    final color = tvFocused ? Colors.black : Colors.white.withValues(alpha: widget.selected || focused ? 1 : 0.7);
    return Semantics(
      button: true,
      selected: widget.selected,
      child: Focus(
        focusNode: widget.focusNode,
        onFocusChange: (f) => setState(() => _focused = f),
        onKeyEvent: _onKey,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: tvFocused
                    ? Colors.white
                    : widget.selected
                    ? AppColorScheme.accent
                    : Colors.transparent,
                borderRadius: AppRadius.circular(18),
                border: Border.all(color: focused ? Colors.white : Colors.transparent, width: 1.5),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(widget.icon, size: 16, color: color),
                    const SizedBox(width: 6),
                    Text(widget.label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
