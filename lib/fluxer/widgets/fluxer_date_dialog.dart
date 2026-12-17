// FluxerPlayer: elegir una fecha también con el mando: día, mes y año con
// botones de menos y más (dejándolos pulsados, siguen).

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../fluxer_strings.dart';
import 'fluxer_wizard_button.dart';

/// Lo elegido: la fecha, o null dentro para quitarla. Null fuera si se sale.
typedef FluxerDateChoice = ({DateTime? date});

Future<FluxerDateChoice?> showFluxerDateDialog(
  BuildContext context, {
  required String title,
  required DateTime initial,
  required DateTime first,
  required DateTime last,
  required bool canClear,
}) =>
    showDialog<FluxerDateChoice>(
      context: context,
      builder: (_) => _DateDialog(title: title, initial: initial, first: first, last: last, canClear: canClear),
    );

class _DateDialog extends StatefulWidget {
  const _DateDialog({required this.title, required this.initial, required this.first, required this.last, required this.canClear});

  final String title;
  final DateTime initial;
  final DateTime first;
  final DateTime last;
  final bool canClear;

  @override
  State<_DateDialog> createState() => _DateDialogState();
}

class _DateDialogState extends State<_DateDialog> {
  late int _day = widget.initial.day;
  late int _month = widget.initial.month;
  late int _year = widget.initial.year;

  static int _daysIn(int year, int month) => DateTime(year, month + 1, 0).day;

  /// El día elegido se guarda: al pasar por febrero no se pierde el 31.
  DateTime get _date => DateTime(_year, _month, _day.clamp(1, _daysIn(_year, _month)));

  void _change({int day = 0, int month = 0, int year = 0}) => setState(() {
        final days = _daysIn(_year, _month);
        if (day != 0) _day = (_date.day - 1 + day) % days + 1;
        _month = (_month - 1 + month) % 12 + 1;
        _year = (_year + year).clamp(widget.first.year, widget.last.year);
      });

  Widget _button(String label, VoidCallback onPressed) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: OutlinedButton(
          style: ButtonStyle(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            minimumSize: const WidgetStatePropertyAll(Size(42, 42)),
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6)),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused) ? AppColorScheme.onAccent : AppColorScheme.onSurface,
            ),
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused) ? AppColorScheme.accent : null,
            ),
          ),
          onPressed: onPressed,
          child: Text(label),
        ),
      );

  Widget _row(String label, String value, void Function(int) change, {bool tens = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox(width: 36, child: Text(label)),
            if (tens) _button('−10', () => change(-10)),
            _button('−', () => change(-1)),
            Expanded(
              child: Text(value, textAlign: TextAlign.center, maxLines: 1, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            _button('+', () => change(1)),
            if (tens) _button('+10', () => change(10)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final valid = !_date.isBefore(widget.first) && !_date.isAfter(widget.last);
    return AlertDialog(
      backgroundColor: AppColorScheme.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _row(s.dateDay, '${_date.day}', (n) => _change(day: n)),
              _row(s.dateMonth, s.monthName(_month), (n) => _change(month: n)),
              _row(s.dateYear, '$_year', (n) => _change(year: n), tens: true),
              const SizedBox(height: 16),
              fluxerWizardButtonRow(
                secondary: [
                  FluxerWizardButton(label: s.cancel, onPressed: () => Navigator.pop(context)),
                  if (widget.canClear) FluxerWizardButton(label: s.dateClear, onPressed: () => Navigator.pop(context, (date: null))),
                ],
                primary: FluxerWizardButton(
                  label: s.save,
                  filled: true,
                  onPressed: valid ? () => Navigator.pop(context, (date: _date)) : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
