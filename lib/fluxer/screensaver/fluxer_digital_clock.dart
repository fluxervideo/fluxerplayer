// FluxerPlayer: salvapantallas de reloj digital: números grandes y oscuros que
// se mueven despacio sobre fondo negro.

import 'dart:async';

import 'package:flutter/material.dart';

import '../../ui/screensaver/bouncing_box.dart';

class FluxerDigitalClock extends StatelessWidget {
  const FluxerDigitalClock({super.key, required this.dimming, required this.use24Hour});

  /// De 0 a 90: a más atenuación, números más oscuros.
  final int dimming;
  final bool use24Hour;

  static Color colorFor(int dimming) =>
      Color.lerp(Colors.black, const Color(0xFF7B6BFF), 0.75 - dimming.clamp(0, 90) / 90 * 0.57)!;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth * 0.6;
          return BouncingBox(
            childWidth: width,
            childHeight: width * 0.2,
            speedMultiplier: 0.35,
            child: RepaintBoundary(
              child: _Digits(color: colorFor(dimming), use24Hour: use24Hour),
            ),
          );
        },
      ),
    );
  }
}

class _Digits extends StatefulWidget {
  const _Digits({required this.color, required this.use24Hour});

  final Color color;
  final bool use24Hour;

  @override
  State<_Digits> createState() => _DigitsState();
}

class _DigitsState extends State<_Digits> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _scheduleTick();
  }

  /// Justo al cambiar el segundo, para que no se salte ninguno.
  void _scheduleTick() {
    _timer = Timer(Duration(milliseconds: 1000 - DateTime.now().millisecond), () {
      setState(() {});
      _scheduleTick();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final hour = widget.use24Hour ? two(now.hour) : '${(now.hour + 11) % 12 + 1}'.padLeft(2);
    final text = '$hour:${two(now.minute)}:${two(now.second)}';

    // Cada carácter en un hueco fijo, para que la hora no baile al cambiar.
    Widget cell(String char, double width, {double size = 100}) => SizedBox(
          width: width,
          child: Text(
            // El cero de esta letra va tachado; la O es igual sin tachar.
            char == '0' ? 'O' : char,
            textAlign: TextAlign.center,
            textScaler: TextScaler.noScaling,
            softWrap: false,
            overflow: TextOverflow.visible,
            style: TextStyle(
              inherit: false,
              color: widget.color,
              fontFamily: 'NeonPulseDisplay',
              fontSize: size,
              fontWeight: FontWeight.w700,
            ),
          ),
        );

    return FittedBox(
      child: Row(
        textDirection: TextDirection.ltr,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          for (final char in text.split('')) cell(char, char == ':' ? 45 : 92),
          if (!widget.use24Hour) cell(now.hour < 12 ? 'AM' : 'PM', 90, size: 40),
        ],
      ),
    );
  }
}
