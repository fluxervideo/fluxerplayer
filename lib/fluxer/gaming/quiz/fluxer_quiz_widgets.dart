// FluxerPlayer: las piezas que comparten las pantallas de Fluxer Quiz. El
// aspecto se cambia aquí.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../ui/navigation/destinations.dart';
import '../../../util/focus/dpad_keys.dart';
import '../../fluxer_strings.dart';
import '../../widgets/fluxer_wizard_button.dart';
import '../fluxer_gaming_page.dart';

abstract final class QuizColors {
  static const right = Color(0xFF2E9E5B);
  static const wrong = Color(0xFFC94040);
}

TextStyle quizText(double size, {bool bold = false, double alpha = 1}) => TextStyle(
      color: AppColorScheme.onBackground.withValues(alpha: alpha),
      fontSize: size,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    );

/// El icono de una categoría, por su nombre; sin categoría, el de todas.
IconData quizIcon(String? category) {
  if (category == null) return Icons.grid_view_rounded;
  final name = category.toLowerCase();
  bool has(List<String> words) => words.any(name.contains);
  if (has(['anime', 'manga'])) return Icons.bolt_rounded;
  if (has(['dibujos', 'animac', 'infantil'])) return Icons.animation_rounded;
  if (has(['telev', 'series'])) return Icons.live_tv_rounded;
  if (has(['cine', 'pel'])) return Icons.movie_outlined;
  if (has(['música', 'music', 'banda'])) return Icons.music_note_rounded;
  if (has(['juego'])) return Icons.sports_esports_outlined;
  return Icons.quiz_outlined;
}

/// Lo que se puede elegir con el mando, el ratón o el dedo.
class QuizPressable extends StatefulWidget {
  const QuizPressable({super.key, required this.onPressed, required this.builder, this.selected, this.autofocus = false});

  /// Null: no se puede elegir.
  final VoidCallback? onPressed;

  /// [focused], con el foco; [hovered], con el ratón encima.
  final Widget Function(bool focused, bool hovered) builder;
  final bool? selected;
  final bool autofocus;

  @override
  State<QuizPressable> createState() => _QuizPressableState();
}

class _QuizPressableState extends State<QuizPressable> {
  bool _focused = false;
  bool _hovered = false;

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
      child: MouseRegion(
        cursor: onPressed == null ? MouseCursor.defer : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: Semantics(
            button: true,
            selected: widget.selected,
            enabled: onPressed != null,
            child: Opacity(
              opacity: onPressed == null ? 0.35 : 1,
              child: widget.builder(_focused, _hovered && onPressed != null),
            ),
          ),
        ),
      ),
    );
  }
}

/// Un botón que se queda marcado: categoría, dificultad, periodo, sí o no.
class QuizChoice extends StatelessWidget {
  const QuizChoice({super.key, required this.label, required this.selected, required this.onPressed, this.autofocus = false, this.leading, this.option = false, this.scale = 1});

  final String label;
  final bool selected, autofocus;

  /// Delante del texto: un icono, o las barras de la dificultad.
  final Widget? leading;

  /// Una opción de algo que se lanza con otro botón: marcada, con borde y sin
  /// rellenar, para que no parezca ese botón.
  final bool option;
  final double scale;

  /// Null: no se puede elegir.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => QuizPressable(
        onPressed: onPressed,
        selected: selected,
        autofocus: autofocus,
        builder: (focused, hovered) {
          final on = AppColorScheme.onSurface;
          final accent = AppColorScheme.accent;
          final solid = selected && !option;
          return Container(
            padding: EdgeInsets.symmetric(horizontal: (option ? 12 : 14) * scale, vertical: (option ? 7 : 9) * scale),
            decoration: BoxDecoration(
              color: solid
                  ? accent
                  : selected
                  ? accent.withValues(alpha: 0.28)
                  : null,
              borderRadius: AppRadius.circular(20),
              border: Border.all(
                color: focused
                    ? on
                    : selected && option
                    ? accent
                    : on.withValues(alpha: hovered ? 0.5 : 0.25),
                width: 2,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 7,
              children: [
                if (selected && option) Icon(Icons.check_rounded, size: 16 * scale, color: on) else ?leading,
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(color: solid ? AppColorScheme.onAccent : on, fontSize: 14 * scale, fontWeight: selected && option ? FontWeight.w600 : null),
                  ),
                ),
              ],
            ),
          );
        },
      );
}

/// Tres barras: verde con una, ámbar con dos y rojo con tres.
class QuizLevel extends StatelessWidget {
  const QuizLevel(this.level, {super.key});

  final int level;

  @override
  Widget build(BuildContext context) {
    final on = const [Color(0xFF43C47A), Color(0xFFF0B429), Color(0xFFEF6A5E)][level - 1];
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 2,
      children: [
        for (var i = 1; i <= 3; i++)
          Container(
            width: 4,
            height: 4.0 + i * 3,
            decoration: BoxDecoration(color: i <= level ? on : on.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(1)),
          ),
      ],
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

/// Clasificación y estadísticas: título, contenido y volver. [header], a la
/// derecha del título; en el móvil, debajo.
class QuizSubpage extends StatelessWidget {
  const QuizSubpage({super.key, required this.title, required this.child, this.header});

  final String title;
  final Widget child;
  final Widget? header;

  @override
  Widget build(BuildContext context) => FluxerGamingPage(
        title: title,
        trailing: header == null ? null : (_) => header!,
        trailingAtEnd: true,
        onBack: () {
          final navigator = Navigator.of(context);
          navigator.canPop() ? navigator.pop() : context.go(Destinations.home);
        },
        builder: (_, size) => Padding(
          padding: EdgeInsets.fromLTRB(size.side, 12, size.side, 16),
          child: child,
        ),
      );
}
