// FluxerPlayer: el estilo de las primeras pantallas del asistente, y la
// bienvenida. Con los colores de Fluxer, sea cual sea el tema: se elige después.

import 'package:flutter/material.dart';

import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../widgets/fluxer_hover_focus.dart';

const fluxerSetupFont = 'Montserrat';

/// Los colores de Fluxer para lo que hay dentro (pasos, tarjetas, opciones).
class FluxerSetupBrand extends InheritedWidget {
  const FluxerSetupBrand({super.key, required this.scale, required super.child});

  static const accent = Color(0xFF00E5F5);
  static const muted = Color(0xFF7F8AA8);
  static const text = Color(0xFFD5D9E6);

  /// Las medidas son para 1280 × 720; en el móvil, 1.
  final double scale;

  static double scaleOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FluxerSetupBrand>()?.scale ?? 1;

  @override
  bool updateShouldNotify(FluxerSetupBrand oldWidget) => scale != oldWidget.scale;
}

/// El fondo, con los pasos arriba y lo demás debajo.
class FluxerSetupBrandPage extends StatelessWidget {
  const FluxerSetupBrandPage({super.key, required this.timeline, required this.builder});

  final Widget timeline;
  final Widget Function(BuildContext context, double scale, double pad) builder;

  @override
  Widget build(BuildContext context) {
    final phone = PlatformDetection.useMobileUi;
    return Scaffold(
      backgroundColor: const Color(0xFF00020F),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const RepaintBoundary(child: CustomPaint(painter: _WavesPainter())),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final scale = phone ? 1.0 : (box.biggest.shortestSide / 720).clamp(0.7, 1.6);
                final pad = phone ? 20.0 : 48.0 * scale;
                return FluxerSetupBrand(
                  scale: scale,
                  child: Column(
                    children: [
                      Padding(padding: EdgeInsets.fromLTRB(pad, 18 * scale, pad, 0), child: timeline),
                      Expanded(child: builder(context, scale, pad)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class FluxerSetupWelcome extends StatelessWidget {
  const FluxerSetupWelcome({super.key, required this.timeline, required this.ready, required this.returning, required this.onDefaults, required this.onCustomize});

  final Widget timeline;

  /// Aún cargando: un círculo en lugar de los botones.
  final bool ready;

  /// Ya hizo uno anterior: dejarlo no le cambia nada, y así se le dice.
  final bool returning;

  /// Lo principal: entrar ya, sin tocar nada.
  final VoidCallback? onDefaults;

  /// Para quien quiera, los pasos uno a uno.
  final VoidCallback? onCustomize;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    // En el móvil, los botones abajo, como en los demás pasos.
    if (PlatformDetection.useMobileUi) {
      return FluxerSetupBrandPage(
        timeline: timeline,
        builder: (context, scale, pad) => Padding(
          padding: EdgeInsets.fromLTRB(pad, 12, pad, 8),
          child: Column(
            children: [
              Expanded(
                child: Center(child: SingleChildScrollView(child: _intro(s, true, scale))),
              ),
              ..._buttons(s, true, scale),
            ],
          ),
        ),
      );
    }
    return FluxerSetupBrandPage(
      timeline: timeline,
      builder: (context, scale, pad) => Center(
        child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(pad, 12, pad, 12 + 56 * scale), child: _content(s, PlatformDetection.useMobileUi, scale)),
      ),
    );
  }

  Widget _content(FluxerStrings s, bool phone, double scale) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _intro(s, phone, scale),
      SizedBox(height: 32 * scale),
      ..._buttons(s, phone, scale),
    ],
  );

  Widget _intro(FluxerStrings s, bool phone, double scale) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Image.asset('assets/icons/app_icon.png', width: 128 * scale, height: 128 * scale, filterQuality: FilterQuality.medium),
      SizedBox(height: 22 * scale),
      // En una sola línea, también en el móvil.
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          s.setupTitle,
          style: TextStyle(fontFamily: fluxerSetupFont, color: Colors.white, fontSize: phone ? 30 : 48 * scale, height: 1.15, fontWeight: FontWeight.w800),
        ),
      ),
      SizedBox(height: 14 * scale),
      Text(
        s.setupSubtitle,
        textAlign: TextAlign.center,
        style: TextStyle(fontFamily: fluxerSetupFont, color: const Color(0xFFD5D9E6), fontSize: phone ? 15 : 20 * scale, height: 1.35, fontWeight: FontWeight.w500),
      ),
    ],
  );

  List<Widget> _buttons(FluxerStrings s, bool phone, double scale) {
    final buttonHeight = phone ? 56.0 : 64 * scale;
    return [
      ConstrainedBox(
        constraints: BoxConstraints(maxWidth: phone ? 420 : 424 * scale),
        child: SizedBox(
          height: buttonHeight,
          child: ready
              ? FluxerSetupButton(
                  autofocus: true,
                  onPressed: onDefaults,
                  builder: (focused) => AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0033FF),
                      borderRadius: BorderRadius.circular(14 * scale),
                      border: Border.all(color: focused || phone ? Colors.white : const Color(0x00FFFFFF), width: 2.5),
                      boxShadow: [BoxShadow(color: Color(focused || phone ? 0xB30A46FF : 0x400A46FF), blurRadius: 26 * scale, spreadRadius: 1)],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 18 * scale,
                      children: [
                        // Con la letra grande en un móvil estrecho, se encoge.
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              returning ? s.setupKeepMine : s.setupKeepDefaults,
                              style: TextStyle(fontFamily: fluxerSetupFont, color: Colors.white, fontSize: phone ? 20 : 26 * scale, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                        Icon(Icons.arrow_forward_rounded, color: Colors.white, size: phone ? 26 : 34 * scale),
                      ],
                    ),
                  ),
                )
              : const Center(child: CircularProgressIndicator(color: Color(0xFF00E5F5))),
        ),
      ),
      SizedBox(height: 14 * scale),
      // Ocupa su sitio desde el principio, para que nada se mueva.
      Visibility.maintain(
        visible: ready,
        child: FluxerSetupButton(
          onPressed: ready ? onCustomize : null,
          builder: (focused) => Container(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: phone ? 12 : 8 * scale),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: focused ? Colors.white : const Color(0x00FFFFFF), width: 2),
            ),
            child: Text(
              s.setupCustomize,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: fluxerSetupFont, color: focused ? Colors.white : const Color(0xFFC3C8D6), fontSize: phone ? 14 : 18 * scale, fontWeight: FontWeight.w500),
            ),
          ),
        ),
      ),
    ];
  }
}

class FluxerSetupButton extends StatefulWidget {
  const FluxerSetupButton({super.key, required this.onPressed, required this.builder, this.autofocus = false, this.focusNode});

  final VoidCallback? onPressed;
  final Widget Function(bool focused) builder;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  State<FluxerSetupButton> createState() => _ButtonState();
}

class _ButtonState extends State<FluxerSetupButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed;
    return Semantics(
      button: true,
      child: FluxerHoverFocus(
        child: Focus(
          autofocus: widget.autofocus,
          focusNode: widget.focusNode,
          canRequestFocus: onPressed != null,
          onFocusChange: (value) => setState(() => _focused = value),
          onKeyEvent: (node, event) {
            if (onPressed == null || !isActivateKey(event)) return KeyEventResult.ignored;
            onPressed();
            return KeyEventResult.handled;
          },
          child: MouseRegion(
            cursor: onPressed == null ? MouseCursor.defer : SystemMouseCursors.click,
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onPressed, child: widget.builder(_focused)),
          ),
        ),
      ),
    );
  }
}

/// Un botón de abajo: solo texto o, si es el principal, relleno.
class FluxerSetupTextButton extends StatelessWidget {
  const FluxerSetupTextButton({super.key, required this.label, required this.onPressed, this.filled = false, this.autofocus = false, this.focusNode});

  final String label;
  final VoidCallback? onPressed;
  final bool filled;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final phone = PlatformDetection.useMobileUi;
    final scale = FluxerSetupBrand.scaleOf(context);
    // En la tele y el ordenador, grandes y con borde: que se vean como botones.
    return FluxerSetupButton(
      onPressed: onPressed,
      autofocus: autofocus,
      focusNode: focusNode,
      builder: (focused) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(horizontal: (phone ? 14 : 26) * scale, vertical: (phone ? 10 : 12) * scale),
        decoration: BoxDecoration(
          color: filled ? const Color(0xFF0033FF) : (phone ? null : const Color(0xCC0B1530)),
          borderRadius: BorderRadius.circular(12 * scale),
          border: Border.all(
            color: focused ? Colors.white : (phone || filled ? const Color(0x00FFFFFF) : const Color(0xFF3A4A75)),
            width: phone ? 2 : 2.5,
          ),
          boxShadow: [if (focused && !phone) BoxShadow(color: FluxerSetupBrand.accent.withValues(alpha: 0.45), blurRadius: 16)],
        ),
        child: Text(
          label,
          style: TextStyle(fontFamily: fluxerSetupFont, color: Colors.white, fontSize: (phone ? 16 : 20) * scale, fontWeight: phone ? FontWeight.w500 : FontWeight.w700),
        ),
      ),
    );
  }
}

/// El título de un paso, en una línea.
class FluxerSetupTitle extends StatelessWidget {
  const FluxerSetupTitle(this.text, {super.key, this.pick = false});

  final String text;

  /// En la tele y el ordenador, debajo, cómo se elige.
  final bool pick;

  @override
  Widget build(BuildContext context) {
    final scale = FluxerSetupBrand.scaleOf(context);
    final title = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        style: TextStyle(fontFamily: fluxerSetupFont, color: Colors.white, fontSize: 38 * scale, height: 1.15, fontWeight: FontWeight.w800),
      ),
    );
    if (!pick || PlatformDetection.useMobileUi) return title;
    final s = FluxerStrings.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        title,
        SizedBox(height: 4 * scale),
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8 * scale,
          children: [
            Icon(PlatformDetection.isTV ? Icons.settings_remote_outlined : Icons.mouse_outlined, color: FluxerSetupBrand.accent, size: 22 * scale),
            Text(
              PlatformDetection.isTV ? s.setupPickTv : s.setupPickMouse,
              style: TextStyle(fontFamily: fluxerSetupFont, color: FluxerSetupBrand.accent, fontSize: 17 * scale, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ],
    );
  }
}

/// La fila de abajo: el aviso y los botones.
class FluxerSetupFooter extends StatelessWidget {
  const FluxerSetupFooter({super.key, required this.buttons});

  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) {
    final scale = FluxerSetupBrand.scaleOf(context);
    final phone = PlatformDetection.useMobileUi;
    return Padding(
      padding: EdgeInsets.fromLTRB((phone ? 12 : 29) * scale, 8 * scale, (phone ? 12 : 29) * scale, 10 * scale),
      child: phone
          ? SizedBox(
              width: double.infinity,
              child: Wrap(alignment: buttons.length == 2 ? WrapAlignment.spaceBetween : WrapAlignment.center, spacing: 8, runSpacing: 4, children: buttons),
            )
          : Row(
              spacing: 12 * scale,
              children: [
                Expanded(
                  child: Text(
                    FluxerStrings.of(context).setupLater,
                    style: TextStyle(fontFamily: fluxerSetupFont, color: FluxerSetupBrand.text, fontSize: 16 * scale, fontWeight: FontWeight.w500),
                  ),
                ),
                ...buttons,
              ],
            ),
    );
  }
}

/// El panel de las opciones, con su barra al lado. En el móvil, sin marco.
class FluxerSetupPanel extends StatefulWidget {
  const FluxerSetupPanel({super.key, required this.child});

  final Widget child;

  @override
  State<FluxerSetupPanel> createState() => _FluxerSetupPanelState();
}

class _FluxerSetupPanelState extends State<FluxerSetupPanel> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = FluxerSetupBrand.scaleOf(context);
    final phone = PlatformDetection.useMobileUi;
    final content = SingleChildScrollView(
      controller: _scroll,
      padding: phone ? const EdgeInsets.only(bottom: 4) : EdgeInsets.fromLTRB(16 * scale, 14 * scale, 24 * scale, 16 * scale),
      child: widget.child,
    );
    if (phone) return content;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xCC050D24),
        borderRadius: BorderRadius.circular(16 * scale),
        border: Border.all(color: const Color(0xFF3A4A75), width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14 * scale),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
            child: RawScrollbar(
              controller: _scroll,
              thumbVisibility: true,
              thumbColor: const Color(0xFF8D99BD),
              thickness: 6 * scale,
              radius: const Radius.circular(4),
              padding: EdgeInsets.all(8 * scale),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

/// El nombre, qué es y cómo queda.
class FluxerSetupDetail extends StatelessWidget {
  const FluxerSetupDetail({super.key, required this.name, required this.description, this.note, required this.preview});

  final String name;
  final String description;
  final String? note;
  final Widget preview;

  @override
  Widget build(BuildContext context) {
    final scale = FluxerSetupBrand.scaleOf(context);
    final phone = PlatformDetection.useMobileUi;
    TextStyle style(double size, Color color, FontWeight weight) => TextStyle(fontFamily: fluxerSetupFont, color: color, fontSize: size * scale, height: 1.25, fontWeight: weight);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(name, maxLines: phone ? 2 : 1, overflow: TextOverflow.ellipsis, style: style(phone ? 20 : 28, Colors.white, FontWeight.w800)),
        SizedBox(height: 4 * scale),
        Text(description, maxLines: phone ? 5 : 2, overflow: TextOverflow.ellipsis, style: style(phone ? 13 : 16, FluxerSetupBrand.text, FontWeight.w500)),
        if (note case final note?) ...[
          SizedBox(height: 4 * scale),
          Text(note, maxLines: phone ? 4 : 1, overflow: TextOverflow.ellipsis, style: style(phone ? 12 : 15, FluxerSetupBrand.accent, FontWeight.w500)),
        ],
      ],
    );
    if (phone) {
      return Row(
        spacing: 14,
        children: [
          preview,
          Expanded(child: text),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Siempre el mismo alto, para que la vista previa no salte.
        SizedBox(height: (note == null ? 82 : 110) * scale, child: text),
        SizedBox(height: 8 * scale),
        Expanded(
          child: Align(alignment: Alignment.topLeft, child: preview),
        ),
      ],
    );
  }
}

/// Las cintas de luz de abajo y el resplandor del centro.
class _WavesPainter extends CustomPainter {
  const _WavesPainter();

  // De fuera hacia el centro, sobre un dibujo de 1672 × 941.
  static const _left = [
    [Offset(0, 350), Offset(110, 500), Offset(230, 693), Offset(390, 850), Offset(600, 890), Offset(836, 898)],
    [Offset(0, 563), Offset(110, 632), Offset(230, 693), Offset(420, 765), Offset(620, 845), Offset(836, 898)],
    [Offset(0, 575), Offset(90, 690), Offset(210, 815), Offset(350, 900), Offset(520, 926), Offset(836, 898)],
    [Offset(0, 785), Offset(150, 806), Offset(300, 846), Offset(430, 905), Offset(560, 925), Offset(836, 898)],
  ];
  static const _right = [
    [Offset(1672, 360), Offset(1560, 520), Offset(1435, 675), Offset(1290, 830), Offset(1120, 915), Offset(836, 898)],
    [Offset(1672, 560), Offset(1560, 607), Offset(1435, 675), Offset(1240, 790), Offset(1050, 868), Offset(836, 898)],
    [Offset(1672, 735), Offset(1540, 750), Offset(1400, 800), Offset(1260, 880), Offset(1120, 926), Offset(836, 898)],
    [Offset(1672, 825), Offset(1530, 862), Offset(1400, 900), Offset(1230, 930), Offset(1060, 922), Offset(836, 898)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.35),
          radius: 0.75,
          colors: [Color(0xFF00194A), Color(0xFF000A26), Color(0xFF00020F)],
          stops: [0, 0.5, 1],
        ).createShader(Offset.zero & size),
    );
    // En vertical, más bajas para no pasar por detrás del texto.
    final tall = size.height > size.width;
    final sx = size.width / 1672;
    final sy = tall ? size.height * 0.5 / 941 : size.height / 941;
    Offset at(Offset p) => Offset(p.dx * sx, size.height - (941 - p.dy) * sy);

    final unit = (size.shortestSide / 941).clamp(0.45, 2.0);
    final center = at(const Offset(836, 898));
    canvas.drawOval(
      Rect.fromCenter(center: center, width: size.width * 0.7, height: 240 * sy),
      Paint()
        ..color = const Color(0x660046FF)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 70 * unit),
    );

    for (final side in [_left, _right]) {
      final curves = [
        for (final line in side) _curve([for (final p in line) at(p)]),
      ];
      final edge = side.first.first.dx * sx;
      final fade = Rect.fromLTRB(0, at(const Offset(0, 350)).dy, size.width, size.height);
      void ribbon(int a, int b, List<Color> colors) {
        canvas.drawPath(
          _between(curves[a], curves[b]),
          Paint()..shader = LinearGradient(begin: edge == 0 ? Alignment.centerLeft : Alignment.centerRight, end: Alignment.center, colors: colors).createShader(fade),
        );
      }

      ribbon(2, 3, const [Color(0x660A1EB4), Color(0xB3002BFF), Color(0x66005CFF)]);
      ribbon(1, 3, const [Color(0x40001A8C), Color(0x8C0030FF), Color(0x400078FF)]);
      ribbon(0, 1, const [Color(0x73004DE6), Color(0x800A5BFF), Color(0x26008CFF)]);

      void light(int i, List<Color> colors, double width) {
        final shader = LinearGradient(begin: edge == 0 ? Alignment.centerLeft : Alignment.centerRight, end: Alignment.center, colors: colors).createShader(fade);
        for (final (w, blur) in [(width * 5, 9.0), (width, 0.6)]) {
          canvas.drawPath(
            _path(curves[i]),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = w * unit
              ..strokeCap = StrokeCap.round
              ..shader = shader
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur * unit)
              ..color = Color.fromRGBO(0, 0, 0, w == width ? 1 : 0.45),
          );
        }
      }

      light(3, const [Color(0x800038FF), Color(0xFF1450FF), Color(0xFF00B4FF)], 2);
      light(2, const [Color(0x00003CFF), Color(0x990050FF), Color(0xCC00A0FF)], 1.5);
      light(0, const [Color(0x990050FF), Color(0xFF00A0FF), Color(0xFF00C8FF)], 2);
      light(1, const [Color(0xFF00D2FF), Color(0xFF00DCFF), Color(0xFF28F0FF)], 3);
    }
  }

  static Path _between(List<Offset> a, List<Offset> b) => _path(a)
    ..extendWithPath(_path(b.reversed.toList()), Offset.zero)
    ..close();

  static Path _path(List<Offset> points) => Path()..addPolygon(points, false);

  /// Una curva suave que pasa por todos los puntos (Catmull-Rom).
  static List<Offset> _curve(List<Offset> p) {
    Offset point(int i) => p[i.clamp(0, p.length - 1)];
    return [
      for (var i = 0; i < p.length - 1; i++)
        for (var k = 0; k < 24; k++)
          () {
            final t = k / 24;
            final (a, b, c, d) = (point(i - 1), point(i), point(i + 1), point(i + 2));
            return (b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * (t * t) + (b * 3 - a - c * 3 + d) * (t * t * t)) * 0.5;
          }(),
      p.last,
    ];
  }

  @override
  bool shouldRepaint(_WavesPainter oldDelegate) => false;
}
