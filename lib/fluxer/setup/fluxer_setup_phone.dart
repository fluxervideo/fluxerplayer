// FluxerPlayer: un paso del asistente en el móvil. Arriba la vista previa,
// debajo cómo cambiarlo, y abajo el botón para usarlo (de entrada, lo nuestro)
// y el de saltarlo sin cambiar nada. Elegir otra opción no pasa de paso.

import 'package:flutter/material.dart';

import '../fluxer_strings.dart';
import 'fluxer_setup_welcome.dart';

class FluxerSetupPhoneStep extends StatelessWidget {
  const FluxerSetupPhoneStep({
    super.key,
    required this.timeline,
    required this.title,
    this.preview,
    this.name,
    this.description,
    this.picker,
    this.body,
    required this.useLabel,
    required this.onUse,
    required this.onSkip,
    required this.onBack,
    this.skippable = true,
    this.skipLabel,
  });

  /// Por defecto, «Saltar y dejarlo por defecto».
  final String? skipLabel;

  final Widget timeline;
  final String title;

  /// Cómo queda lo elegido; se encoge si no cabe.
  final Widget? preview;
  final String? name;

  /// En lugar de la vista previa, el nombre y el selector (p. ej. interruptores).
  final Widget? body;
  final String? description;

  /// Un desplegable ([FluxerSetupDropdown]) o, con dos opciones, un
  /// [FluxerSetupSegments]. Puede ser una columna con varios.
  final Widget? picker;
  final String useLabel;
  final VoidCallback? onUse;
  final VoidCallback? onSkip;

  /// El último paso no se salta: solo «Volver» y el botón.
  final bool skippable;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    TextStyle style(double size, Color color, FontWeight weight) =>
        TextStyle(fontFamily: fluxerSetupFont, color: color, fontSize: size, height: 1.25, fontWeight: weight);
    return FluxerSetupBrandPage(
      timeline: timeline,
      builder: (context, scale, pad) => Padding(
        padding: EdgeInsets.fromLTRB(pad, 12, pad, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Todos los títulos del mismo tamaño; los largos, en dos líneas.
            Text(title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: style(28, Colors.white, FontWeight.w800).copyWith(height: 1.15)),
            const SizedBox(height: 14),
            if (body case final body?)
              Expanded(child: body)
            else ...[
              Flexible(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 300), child: preview),
                ),
              ),
              const SizedBox(height: 12),
              Text(name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: style(20, Colors.white, FontWeight.w800)),
              if (description case final description? when description.isNotEmpty)
                Text(description, maxLines: 3, overflow: TextOverflow.ellipsis, style: style(13, FluxerSetupBrand.text, FontWeight.w500)),
              const SizedBox(height: 14),
              ?picker,
              const Spacer(),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onUse,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0033FF),
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                textStyle: style(17, Colors.white, FontWeight.w700),
              ),
              child: Text(useLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(height: 6),
            Row(
              spacing: 6,
              children: [
                TextButton(onPressed: onBack, child: Text(s.back, style: style(15, FluxerSetupBrand.text, FontWeight.w600))),
                if (!skippable) const Spacer(),
                if (skippable) Expanded(
                  child: OutlinedButton(
                    onPressed: onSkip,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(46),
                      side: const BorderSide(color: Color(0xFF3A4A75), width: 2),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      textStyle: style(15, Colors.white, FontWeight.w600),
                    ),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text(skipLabel ?? s.skipKeepDefault, maxLines: 1)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Elegir una de varias opciones sin salir del paso.
class FluxerSetupDropdown<T> extends StatelessWidget {
  const FluxerSetupDropdown({super.key, required this.label, required this.value, required this.items, required this.onChanged});

  final String label;
  final T value;

  /// valor → nombre. Con valor null, un título de grupo (no se elige).
  final List<(T?, String)> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontFamily: fluxerSetupFont, color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600);
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontFamily: fluxerSetupFont, color: FluxerSetupBrand.text),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        filled: true,
        fillColor: const Color(0xFF0B1530),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF3A4A75), width: 2)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: FluxerSetupBrand.accent, width: 2)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          dropdownColor: const Color(0xFF0B1530),
          borderRadius: BorderRadius.circular(12),
          menuMaxHeight: MediaQuery.sizeOf(context).height * 0.6,
          iconEnabledColor: FluxerSetupBrand.accent,
          style: style,
          items: [
            for (final (value, name) in items)
              value == null
                  ? DropdownMenuItem<T>(
                      enabled: false,
                      child: Text(name, style: style.copyWith(color: FluxerSetupBrand.accent, fontSize: 13, fontWeight: FontWeight.w800)),
                    )
                  : DropdownMenuItem<T>(value: value, child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

/// Dos o tres opciones, como un interruptor de varias posiciones.
class FluxerSetupSegments<T> extends StatelessWidget {
  const FluxerSetupSegments({super.key, this.label, required this.value, required this.items, required this.onChanged});

  final String? label;
  final T value;
  final List<(T, String, Widget?)> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final segments = SegmentedButton<T>(
      showSelectedIcon: false,
      segments: [for (final (value, name, icon) in items) ButtonSegment<T>(value: value, label: Text(name), icon: icon)],
      selected: {value},
      onSelectionChanged: (set) => onChanged(set.first),
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size.fromHeight(46)),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontFamily: fluxerSetupFont, fontSize: 15, fontWeight: FontWeight.w700)),
        foregroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? const Color(0xFF00020F) : Colors.white),
        backgroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? FluxerSetupBrand.accent : const Color(0xFF0B1530)),
        side: const WidgetStatePropertyAll(BorderSide(color: Color(0xFF3A4A75), width: 2)),
      ),
    );
    if (label == null) return segments;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(label!, style: const TextStyle(fontFamily: fluxerSetupFont, color: FluxerSetupBrand.text, fontSize: 13, fontWeight: FontWeight.w600)),
        segments,
      ],
    );
  }
}
