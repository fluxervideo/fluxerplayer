// FluxerPlayer: La etiqueta «CAT», con las cuatro barras, de lo que está en
// una biblioteca en catalán (una carpeta acabada en `-catala`).

import 'package:flutter/widgets.dart';

import '../hub/fluxer_servers.dart';

class FluxerCatalanTag extends StatelessWidget {
  const FluxerCatalanTag({super.key, required this.height, this.outlined = false});

  final double height;

  /// Con borde, para que se vea sobre el amarillo del 4K.
  final bool outlined;

  static const _yellow = Color(0xFFFFC91F);
  static const _ink = Color(0xFF3A2500);
  static const _red = Color(0xFFDA121A);

  static bool isCatalan(Object? path) =>
      path is String &&
      path.toLowerCase().split(RegExp(r'[\\/]')).any((part) => part == 'catala' || part.endsWith('-catala'));

  /// Si la ficha de algo con esta ruta la lleva: solo con cuenta de Fluxer.
  static bool showsFor(Object? path) => isCatalan(path) && FluxerServers.activeIsFluxer;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Català',
        excludeSemantics: true,
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: height * 0.3),
          decoration: BoxDecoration(
            color: _yellow,
            borderRadius: BorderRadius.circular(height * 0.2),
            border: outlined ? Border.all(color: _ink, width: height * 0.06) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'CAT',
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: height * 0.62, height: 1, fontWeight: FontWeight.w900, color: _ink, decoration: TextDecoration.none),
              ),
              SizedBox(width: height * 0.2),
              SizedBox(
                width: height * 0.62,
                height: height * 0.5,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < 4; i++)
                      SizedBox(width: double.infinity, height: height * 0.075, child: const ColoredBox(color: _red)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
