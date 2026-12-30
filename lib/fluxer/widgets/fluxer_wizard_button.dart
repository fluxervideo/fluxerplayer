// FluxerPlayer: los botones del asistente de Moonfin (setup_wizard_screen.dart),
// para las pantallas de elegir tema. En el móvil, altos y con borde; en TV y
// ordenador, el principal relleno y los demás como texto.

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';

class FluxerWizardButton extends StatefulWidget {
  const FluxerWizardButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.filled = false,
    this.focusNode,
    this.autofocus = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool filled;
  final FocusNode? focusNode;
  final bool autofocus;

  /// A todo el ancho.
  final bool expand;

  @override
  State<FluxerWizardButton> createState() => _FluxerWizardButtonState();
}

class _FluxerWizardButtonState extends State<FluxerWizardButton> {
  bool _focused = false;
  bool _hovered = false;

  /// Con el mando o con el ratón, se ve igual.
  bool get _lit => _focused || _hovered;

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed;
    return Focus(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onFocusChange: (value) => setState(() => _focused = value),
      onKeyEvent: (node, event) {
        if (onPressed == null || !isActivateKey(event)) return KeyEventResult.ignored;
        onPressed();
        return KeyEventResult.handled;
      },
      child: MouseRegion(
        cursor: onPressed == null ? MouseCursor.defer : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = onPressed != null),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: Opacity(
            opacity: onPressed == null ? 0.5 : 1,
            child: PlatformDetection.useMobileUi ? _phone() : _large(),
          ),
        ),
      ),
    );
  }

  Widget _phone() {
    final onSurface = AppColorScheme.onSurface;
    final filled = widget.filled;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? AppColorScheme.accent : null,
        borderRadius: AppRadius.circular(12),
        border: Border.all(
          color: filled
              ? (_lit ? onSurface : Colors.transparent)
              : onSurface.withValues(alpha: _lit ? 0.7 : 0.28),
          width: filled ? 2 : 1,
        ),
      ),
      child: Text(
        widget.label,
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: filled ? AppColorScheme.onAccent : onSurface,
          fontSize: AppTypography.fontSizeMd,
          fontWeight: filled ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    );
  }

  Widget _large() {
    if (!widget.filled) {
      return Container(
        width: widget.expand ? double.infinity : null,
        alignment: widget.expand ? Alignment.center : null,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.spaceSm, vertical: AppSpacing.spaceXs),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: _lit ? AppColorScheme.onSurface : Colors.transparent),
          ),
        ),
        child: Text(
          widget.label,
          style: TextStyle(
            color: AppColorScheme.onSurface.withValues(alpha: _lit ? 1 : 0.62),
            fontSize: AppTypography.fontSizeSm,
          ),
        ),
      );
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: widget.expand ? double.infinity : null,
      alignment: widget.expand ? Alignment.center : null,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.spaceXl, vertical: AppSpacing.spaceSm),
      decoration: BoxDecoration(
        color: AppColorScheme.accent,
        borderRadius: AppRadius.circular(8),
        boxShadow: _lit
            ? [BoxShadow(color: AppColorScheme.accent.withValues(alpha: 0.5), blurRadius: 18, spreadRadius: 1)]
            : null,
        border: Border.all(color: _lit ? AppColorScheme.onSurface : Colors.transparent, width: 2),
      ),
      child: Text(
        widget.label,
        style: TextStyle(
          color: AppColorScheme.onAccent,
          fontSize: AppTypography.fontSizeSm,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Como el asistente de Moonfin: en el móvil, los secundarios en fila y el
/// principal debajo a todo el ancho; en TV y ordenador, todo a la derecha.
Widget fluxerWizardButtonRow({required List<Widget> secondary, required Widget primary}) {
  if (PlatformDetection.useMobileUi) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 12,
          children: [for (final b in secondary) Expanded(child: b)],
        ),
        const SizedBox(height: 12),
        primary,
      ],
    );
  }
  return Row(
    mainAxisAlignment: MainAxisAlignment.end,
    spacing: 16,
    children: [...secondary, primary],
  );
}
