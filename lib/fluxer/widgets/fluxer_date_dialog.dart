// FluxerPlayer: elegir una fecha. En el móvil, tres ruedas (día, mes, año)
// que se deslizan; con mando o ratón, botones de menos y más.

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../util/platform_detection.dart';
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
}) => showDialog<FluxerDateChoice>(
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
  late DateTime _date = widget.initial;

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
              FluxerDatePicker(
                value: _date,
                first: widget.first,
                last: widget.last,
                color: AppColorScheme.onSurface,
                onChanged: (date) => setState(() => _date = date),
              ),
              const SizedBox(height: 16),
              fluxerWizardButtonRow(
                secondary: [
                  FluxerWizardButton(label: s.cancel, onPressed: () => Navigator.pop(context)),
                  if (widget.canClear) FluxerWizardButton(label: s.dateClear, onPressed: () => Navigator.pop(context, (date: null))),
                ],
                primary: FluxerWizardButton(label: s.save, filled: true, onPressed: valid ? () => Navigator.pop(context, (date: _date)) : null),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Día, mes y año. Sin [wheels], en el móvil ruedas y si no, botones.
class FluxerDatePicker extends StatefulWidget {
  const FluxerDatePicker({super.key, required this.value, required this.first, required this.last, required this.onChanged, required this.color, this.wheels});

  final DateTime value;
  final DateTime first;
  final DateTime last;
  final ValueChanged<DateTime> onChanged;
  final Color color;
  final bool? wheels;

  @override
  State<FluxerDatePicker> createState() => _FluxerDatePickerState();
}

class _FluxerDatePickerState extends State<FluxerDatePicker> {
  late int _day = widget.value.day;
  late int _month = widget.value.month;
  late int _year = widget.value.year.clamp(widget.first.year, widget.last.year);

  static int _daysIn(int year, int month) => DateTime(year, month + 1, 0).day;

  /// El día elegido se guarda: al pasar por febrero no se pierde el 31.
  DateTime get _date => DateTime(_year, _month, _day.clamp(1, _daysIn(_year, _month)));

  void _set({int? day, int? month, int? year}) {
    setState(() {
      _day = day ?? _day;
      _month = month ?? _month;
      _year = year ?? _year;
    });
    widget.onChanged(_date);
  }

  void _change({int day = 0, int month = 0, int year = 0}) => _set(
    day: day == 0 ? null : (_date.day - 1 + day) % _daysIn(_year, _month) + 1,
    month: (_month - 1 + month) % 12 + 1,
    year: (_year + year).clamp(widget.first.year, widget.last.year),
  );

  @override
  Widget build(BuildContext context) => (widget.wheels ?? PlatformDetection.useMobileUi) ? _wheels(context) : _buttons(context);

  // ── Ruedas ──────────────────────────────────────────────────────────────────

  Widget _wheel({
    required Key key,
    required int count,
    required int selected,
    required String Function(int) label,
    required ValueChanged<int> onSelected,
    bool looping = false,
    int flex = 1,
  }) => Expanded(
    flex: flex,
    child: CupertinoPicker(
      key: key,
      scrollController: FixedExtentScrollController(initialItem: selected),
      itemExtent: 40,
      looping: looping,
      magnification: 1.1,
      useMagnifier: true,
      selectionOverlay: Container(
        decoration: BoxDecoration(
          border: Border.symmetric(horizontal: BorderSide(color: widget.color.withValues(alpha: 0.25), width: 1.5)),
        ),
      ),
      onSelectedItemChanged: onSelected,
      children: [
        for (var i = 0; i < count; i++)
          Center(
            child: Text(
              label(i),
              maxLines: 1,
              style: TextStyle(fontFamily: _font, color: widget.color, fontSize: 20, fontWeight: FontWeight.w600),
            ),
          ),
      ],
    ),
  );

  /// La letra de la app: la rueda trae la suya de iPhone.
  String? _font;

  Widget _wheels(BuildContext context) {
    final s = FluxerStrings.of(context);
    _font = DefaultTextStyle.of(context).style.fontFamily ?? Theme.of(context).textTheme.bodyLarge?.fontFamily;
    final days = _daysIn(_year, _month);
    final firstYear = widget.first.year;
    return SizedBox(
      height: 200,
      child: Row(
        children: [
          // Al cambiar los días del mes, la rueda se rehace en el día que queda.
          _wheel(
            key: ValueKey('day$days'),
            count: days,
            selected: _date.day - 1,
            label: (i) => '${i + 1}',
            onSelected: (i) => _set(day: i + 1),
            looping: true,
          ),
          _wheel(
            key: const ValueKey('month'),
            count: 12,
            selected: _month - 1,
            label: (i) => s.monthName(i + 1),
            onSelected: (i) => _set(month: i + 1),
            looping: true,
            flex: 2,
          ),
          _wheel(
            key: const ValueKey('year'),
            count: widget.last.year - firstYear + 1,
            selected: _year - firstYear,
            label: (i) => '${firstYear + i}',
            onSelected: (i) => _set(year: firstYear + i),
          ),
        ],
      ),
    );
  }

  // ── Botones, con mando o ratón ──────────────────────────────────────────────

  Widget _button(String label, VoidCallback onPressed) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 2),
    child: OutlinedButton(
      style: ButtonStyle(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const WidgetStatePropertyAll(Size(42, 42)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6)),
        foregroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.focused) ? AppColorScheme.onAccent : widget.color),
        backgroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.focused) ? AppColorScheme.accent : null),
      ),
      onPressed: onPressed,
      child: Text(label),
    ),
  );

  Widget _row(String label, String value, void Function(int) change, {bool tens = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        SizedBox(
          width: 36,
          child: Text(label, style: TextStyle(color: widget.color)),
        ),
        if (tens) _button('−10', () => change(-10)),
        _button('−', () => change(-1)),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.center,
            maxLines: 1,
            style: TextStyle(color: widget.color, fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        _button('+', () => change(1)),
        if (tens) _button('+10', () => change(10)),
      ],
    ),
  );

  Widget _buttons(BuildContext context) {
    final s = FluxerStrings.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _row(s.dateDay, '${_date.day}', (n) => _change(day: n)),
        _row(s.dateMonth, s.monthName(_month), (n) => _change(month: n)),
        _row(s.dateYear, '$_year', (n) => _change(year: n), tens: true),
      ],
    );
  }
}
