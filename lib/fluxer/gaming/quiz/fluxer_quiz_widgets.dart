// FluxerPlayer: las piezas que comparten las pantallas de Fluxer Quiz. El
// aspecto se cambia aquí.

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../util/focus/dpad_keys.dart';
import '../../../util/platform_detection.dart';
import '../../fluxer_strings.dart';
import '../../widgets/fluxer_wizard_button.dart';

abstract final class QuizColors {
  static const right = Color(0xFF2E9E5B);
  static const wrong = Color(0xFFC94040);
}

TextStyle quizText(double size, {bool bold = false, double alpha = 1}) => TextStyle(
      color: AppColorScheme.onBackground.withValues(alpha: alpha),
      fontSize: size,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    );

/// Un recuadro con título.
class QuizPanel extends StatelessWidget {
  const QuizPanel({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColorScheme.surface,
          borderRadius: AppRadius.circular(16),
          border: Border.all(color: AppColorScheme.onSurface.withValues(alpha: 0.12)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [Text(title, style: quizText(18, bold: true)), ...children],
        ),
      );
}

/// Un botón que se queda marcado: categoría, dificultad, periodo, sí o no.
class QuizChoice extends StatefulWidget {
  const QuizChoice({super.key, required this.label, required this.selected, required this.onPressed, this.autofocus = false});

  final String label;
  final bool selected, autofocus;

  /// Null: no se puede elegir.
  final VoidCallback? onPressed;

  @override
  State<QuizChoice> createState() => _QuizChoiceState();
}

class _QuizChoiceState extends State<QuizChoice> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed;
    return Focus(
      canRequestFocus: onPressed != null,
      autofocus: widget.autofocus,
      onFocusChange: (v) => setState(() => _focused = v),
      onKeyEvent: (_, event) {
        if (onPressed == null || !isActivateKey(event)) return KeyEventResult.ignored;
        onPressed();
        return KeyEventResult.handled;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Semantics(
          button: true,
          selected: widget.selected,
          enabled: onPressed != null,
          child: Opacity(
            opacity: onPressed == null ? 0.35 : 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: widget.selected ? AppColorScheme.accent : null,
                borderRadius: AppRadius.circular(20),
                border: Border.all(
                  color: _focused ? AppColorScheme.onSurface : AppColorScheme.onSurface.withValues(alpha: 0.25),
                  width: 2,
                ),
              ),
              child: Text(
                widget.label,
                style: TextStyle(color: widget.selected ? AppColorScheme.onAccent : AppColorScheme.onSurface, fontSize: 14),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lo que se pide al Hub para una pantalla: cargando, fallo con reintentar, o lista.
class QuizLoader<T> extends StatelessWidget {
  const QuizLoader({super.key, required this.future, required this.onRetry, required this.builder});

  final Future<T> future;
  final VoidCallback onRetry;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final data = snapshot.data;
          if (data != null) return builder(data);
          final s = FluxerStrings.of(context);
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 16,
              children: [
                Text(s.quizFailed, style: quizText(16)),
                FluxerWizardButton(label: s.retry, filled: true, autofocus: true, onPressed: onRetry),
              ],
            ),
          );
        },
      );
}

/// Clasificación y estadísticas: título, contenido y volver.
class QuizSubpage extends StatelessWidget {
  const QuizSubpage({super.key, required this.title, required this.child, this.header});

  final String title;
  final Widget child;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final side = PlatformDetection.useMobileUi ? 16.0 : 48.0;
    return Scaffold(
      backgroundColor: AppColorScheme.background,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(side, 24, side, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              Row(
                children: [
                  Expanded(child: Text(title, style: quizText(24, bold: true))),
                  FluxerWizardButton(label: FluxerStrings.of(context).quizBack, onPressed: () => Navigator.of(context).pop()),
                ],
              ),
              ?header,
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}
