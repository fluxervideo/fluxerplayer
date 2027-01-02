// FluxerPlayer: elegir una opción de una lista y escribir qué buscar, en la
// pantalla de una plataforma.

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../ui/widgets/overlay_sheet.dart';

Widget _frame(BuildContext context, {required String title, required Widget child}) => Dialog(
      backgroundColor: AppColorScheme.surface.withValues(alpha: 0.95),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.circular(20), side: ThemeRegistry.active.borders.chipBorder),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
              child: Text(
                title,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: AppColorScheme.onSurface),
              ),
            ),
            Flexible(child: child),
          ],
        ),
      ),
    );

/// [options]: valor, nombre y, si se quiere, cuántos hay. Null si se cierra.
Future<T?> showFluxerOptions<T>(
  BuildContext context, {
  required String title,
  required T selected,
  required List<(T, String, int?)> options,
}) =>
    showFocusRestoringDialog<T>(
      context: context,
      builder: (context) => _frame(
        context,
        title: title,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            children: [
              for (final (value, label, count) in options)
                _Option(
                  label: label,
                  count: count,
                  selected: value == selected,
                  onTap: () => Navigator.of(context).pop(value),
                ),
            ],
          ),
        ),
      ),
    );

class _Option extends StatelessWidget {
  const _Option({required this.label, required this.count, required this.selected, required this.onTap});

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = AppColorScheme.onSurface;
    return InkWell(
      autofocus: selected,
      onTap: onTap,
      focusColor: AppColorScheme.accent.withValues(alpha: 0.28),
      hoverColor: AppColorScheme.accent.withValues(alpha: 0.28),
      // Con muchas opciones, la enfocada siempre a la vista.
      onFocusChange: (focused) {
        if (focused) Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 120));
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: Row(
          spacing: 12,
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              size: 20,
              color: selected ? AppColorScheme.accent : ink.withValues(alpha: 0.5),
            ),
            Expanded(
              child: Text(label, style: TextStyle(fontSize: 15, color: ink.withValues(alpha: selected ? 1 : 0.8))),
            ),
            if (count != null) Text('$count', style: TextStyle(fontSize: 13, color: ink.withValues(alpha: 0.55))),
          ],
        ),
      ),
    );
  }
}

/// Lo escrito ('' para quitar la búsqueda), o null si se cierra.
Future<String?> showFluxerTextSearch(BuildContext context, {required String title, required String text}) =>
    showFocusRestoringDialog<String>(context: context, builder: (_) => _TextSearch(title: title, text: text));

/// Escribir un nombre, con [action] en el botón.
Future<String?> showFluxerTextInput(BuildContext context, {required String title, required String text, required String action, int? maxLength}) =>
    showFocusRestoringDialog<String>(context: context, builder: (_) => _TextSearch(title: title, text: text, action: action, maxLength: maxLength));

class _TextSearch extends StatefulWidget {
  const _TextSearch({required this.title, required this.text, this.action, this.maxLength});

  final String title;
  final String text;

  /// Null: se busca.
  final String? action;
  final int? maxLength;

  @override
  State<_TextSearch> createState() => _TextSearchState();
}

class _TextSearchState extends State<_TextSearch> {
  late final _text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done(String text) => Navigator.of(context).pop(text.trim());

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _frame(
      context,
      title: widget.title,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            TextField(
              controller: _text,
              autofocus: true,
              maxLength: widget.maxLength,
              textInputAction: widget.action == null ? TextInputAction.search : TextInputAction.done,
              onSubmitted: _done,
              style: TextStyle(color: AppColorScheme.onSurface),
              decoration: InputDecoration(prefixIcon: Icon(widget.action == null ? Icons.search_rounded : Icons.edit_outlined), counterText: ''),
            ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                if (widget.text.isNotEmpty) TextButton(onPressed: () => _done(''), child: Text(l10n.clear)),
                FilledButton(onPressed: () => _done(_text.text), child: Text(widget.action ?? l10n.search)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
