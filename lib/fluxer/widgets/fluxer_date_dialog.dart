// FluxerPlayer: elegir una fecha con tres ruedas (día, mes, año). Se deslizan
// con el dedo o arrastrando con el ratón, y también giran con la rueda del
// ratón, con arriba y abajo y escribiendo el número.

import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../util/focus/dpad_keys.dart';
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
  final _saveFocus = FocusNode(debugLabel: 'fluxer_date_save');

  @override
  void dispose() {
    _saveFocus.dispose();
    super.dispose();
  }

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
                autofocus: !PlatformDetection.useMobileUi,
                onDone: _saveFocus.requestFocus,
                onExitRight: _saveFocus.requestFocus,
                onChanged: (date) => setState(() => _date = date),
              ),
              const SizedBox(height: 16),
              fluxerWizardButtonRow(
                secondary: [
                  FluxerWizardButton(label: s.cancel, onPressed: () => Navigator.pop(context)),
                  if (widget.canClear) FluxerWizardButton(label: s.dateClear, onPressed: () => Navigator.pop(context, (date: null))),
                ],
                primary: FluxerWizardButton(label: s.save, filled: true, focusNode: _saveFocus, onPressed: valid ? () => Navigator.pop(context, (date: _date)) : null),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Día, mes y año. Con el mando: arriba y abajo giran la rueda, OK pasa a la
/// siguiente y, después del año, llama a [onDone].
class FluxerDatePicker extends StatefulWidget {
  const FluxerDatePicker({
    super.key,
    required this.value,
    required this.first,
    required this.last,
    required this.onChanged,
    required this.color,
    this.accent,
    this.autofocus = false,
    this.onDone,
    this.onExitRight,
  });

  final DateTime value;
  final DateTime first;
  final DateTime last;
  final ValueChanged<DateTime> onChanged;
  final Color color;

  /// El borde de la rueda en la que se está; si no, el del tema.
  final Color? accent;
  final bool autofocus;
  final VoidCallback? onDone;
  final VoidCallback? onExitRight;

  @override
  State<FluxerDatePicker> createState() => _FluxerDatePickerState();
}

enum _Part { day, month, year }

class _FluxerDatePickerState extends State<FluxerDatePicker> {
  late int _day = widget.value.day;
  late int _month = widget.value.month;
  late int _year = widget.value.year.clamp(widget.first.year, widget.last.year);

  late final _wheels = {
    _Part.day: FixedExtentScrollController(initialItem: _day - 1),
    _Part.month: FixedExtentScrollController(initialItem: _month - 1),
    _Part.year: FixedExtentScrollController(initialItem: _year - widget.first.year),
  };
  final _nodes = {for (final part in _Part.values) part: FocusNode(debugLabel: 'fluxer_date_${part.name}')};

  /// Lo que se va escribiendo.
  String _typed = '';
  Timer? _typing;
  int _held = 0;
  bool _placing = false;

  static const _extent = 44.0;

  @override
  void initState() {
    super.initState();
    for (final node in _nodes.values) {
      node.addListener(_onFocus);
    }
  }

  @override
  void dispose() {
    _typing?.cancel();
    for (final wheel in _wheels.values) {
      wheel.dispose();
    }
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _onFocus() {
    _typed = '';
    if (mounted) setState(() {});
  }

  static int _daysIn(int year, int month) => DateTime(year, month + 1, 0).day;

  /// El día elegido se guarda: al pasar por febrero no se pierde el 31.
  DateTime get _date => DateTime(_year, _month, _day.clamp(1, _daysIn(_year, _month)));

  int _count(_Part part) => switch (part) {
        _Part.day => _daysIn(_year, _month),
        _Part.month => 12,
        _Part.year => widget.last.year - widget.first.year + 1,
      };

  void _picked(_Part part, int index) {
    if (_placing) return;
    final days = _daysIn(_year, _month);
    setState(() {
      switch (part) {
        case _Part.day:
          _day = index % days + 1;
        case _Part.month:
          _month = index % 12 + 1;
        case _Part.year:
          _year = widget.first.year + index;
      }
    });
    // Con otros días en el mes, la rueda de los días se queda en el que toca.
    if (part != _Part.day && _daysIn(_year, _month) != days) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _placing = true;
        _wheels[_Part.day]!.jumpToItem(_date.day - 1);
        _placing = false;
      });
    }
    widget.onChanged(_date);
  }

  /// Gira [part] tantos puestos. El año no da la vuelta.
  void _spin(_Part part, int by, {bool animate = true}) {
    final wheel = _wheels[part]!;
    if (!wheel.hasClients) return;
    var to = wheel.selectedItem + by;
    if (part == _Part.year) to = to.clamp(0, _count(part) - 1);
    if (to == wheel.selectedItem) return;
    if (animate) {
      unawaited(wheel.animateToItem(to, duration: const Duration(milliseconds: 130), curve: Curves.easeOut));
    } else {
      wheel.jumpToItem(to);
    }
  }

  /// Escribir el número: con la cifra completa pasa a la siguiente rueda.
  void _type(_Part part, String digit) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 1500), () => _typed = '');
    _typed += digit;
    final number = int.parse(_typed);
    final size = part == _Part.year ? 4 : 2;
    final min = part == _Part.year ? widget.first.year : 1;
    final count = _count(part);
    if (number >= min && number < min + count) _wheels[part]!.jumpToItem(number - min);
    if (_typed.length >= size || (part != _Part.year && number * 10 > count)) {
      _typed = '';
      if (part != _Part.year) _nodes[_Part.values[part.index + 1]]!.requestFocus();
    }
  }

  static final _digits = {
    for (final (i, key) in const [
      LogicalKeyboardKey.digit0, LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit3, LogicalKeyboardKey.digit4, //
      LogicalKeyboardKey.digit5, LogicalKeyboardKey.digit6, LogicalKeyboardKey.digit7, LogicalKeyboardKey.digit8, LogicalKeyboardKey.digit9,
      LogicalKeyboardKey.numpad0, LogicalKeyboardKey.numpad1, LogicalKeyboardKey.numpad2, LogicalKeyboardKey.numpad3, LogicalKeyboardKey.numpad4,
      LogicalKeyboardKey.numpad5, LogicalKeyboardKey.numpad6, LogicalKeyboardKey.numpad7, LogicalKeyboardKey.numpad8, LogicalKeyboardKey.numpad9,
    ].indexed)
      key: '${i % 10}',
  };

  KeyEventResult _onKey(_Part part, KeyEvent event) {
    final key = event.logicalKey;
    if (event is KeyUpEvent) {
      _held = 0;
      return KeyEventResult.ignored;
    }
    if (key.isUpKey || key.isDownKey) {
      _held = event is KeyRepeatEvent ? _held + 1 : 0;
      // Dejando pulsado, los años van de cinco en cinco.
      final step = part == _Part.year && _held > 4 ? 5 : 1;
      _spin(part, key.isDownKey ? step : -step, animate: _held == 0);
      return KeyEventResult.handled;
    }
    if (key.isLeftKey) {
      if (part != _Part.day) _nodes[_Part.values[part.index - 1]]!.requestFocus();
      return KeyEventResult.handled;
    }
    if (key.isRightKey) {
      part == _Part.year ? widget.onExitRight?.call() : _nodes[_Part.values[part.index + 1]]!.requestFocus();
      return KeyEventResult.handled;
    }
    if (key.isSelectKey) {
      if (event is! KeyDownEvent) return KeyEventResult.handled;
      part == _Part.year ? (widget.onDone ?? widget.onExitRight)?.call() : _nodes[_Part.values[part.index + 1]]!.requestFocus();
      return KeyEventResult.handled;
    }
    if (_digits[key] case final digit? when event is KeyDownEvent) {
      _type(part, digit);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _wheel(BuildContext context, _Part part, String title, String Function(int) label, {int flex = 1}) {
    final focused = _nodes[part]!.hasFocus;
    final font = DefaultTextStyle.of(context).style.fontFamily ?? Theme.of(context).textTheme.bodyLarge?.fontFamily;
    final phone = PlatformDetection.useMobileUi;
    final count = _count(part);
    final wheel = Listener(
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
        GestureBinding.instance.pointerSignalResolver.register(event, (_) => _spin(part, event.scrollDelta.dy > 0 ? 1 : -1));
      },
      child: ScrollConfiguration(
        // El ratón también arrastra.
        behavior: ScrollConfiguration.of(context).copyWith(dragDevices: PointerDeviceKind.values.toSet(), scrollbars: false),
        child: CupertinoPicker(
          key: ValueKey(part.name),
          scrollController: _wheels[part],
          itemExtent: _extent,
          looping: part != _Part.year,
          magnification: 1.1,
          useMagnifier: true,
          selectionOverlay: null,
          onSelectedItemChanged: (index) => _picked(part, index),
          children: [
            for (var i = 0; i < count; i++)
              Center(
                child: Text(
                  label(i),
                  maxLines: 1,
                  style: TextStyle(fontFamily: font, color: widget.color, fontSize: 20, fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
      ),
    );
    return Expanded(
      flex: flex,
      child: Semantics(
        label: title,
        value: label(switch (part) { _Part.day => _date.day - 1, _Part.month => _month - 1, _Part.year => _year - widget.first.year }),
        child: Focus(
          focusNode: _nodes[part],
          autofocus: widget.autofocus && part == _Part.day,
          canRequestFocus: !phone,
          onKeyEvent: (_, event) => _onKey(part, event),
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: LayoutBuilder(
              builder: (context, box) => GestureDetector(
                // Un clic en otro número lo trae al centro.
                onTapUp: (d) {
                  _nodes[part]!.requestFocus();
                  _spin(part, ((d.localPosition.dy - box.maxHeight / 2) / _extent).round());
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: widget.color.withValues(alpha: phone ? 0 : (focused ? 0.12 : 0.05)),
                    border: phone ? null : Border.all(color: focused ? (widget.accent ?? AppColorScheme.accent) : widget.color.withValues(alpha: 0.2), width: 2),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        height: _extent + 4,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: widget.color.withValues(alpha: focused ? 0.16 : 0.08),
                        ),
                      ),
                      wheel,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    Widget name(String text, {int flex = 1}) => Expanded(
          flex: flex,
          child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: widget.color.withValues(alpha: 0.75), fontSize: 14, fontWeight: FontWeight.w600)),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        ExcludeSemantics(child: Row(spacing: 10, children: [name(s.dateDay), name(s.dateMonth, flex: 2), name(s.dateYear)])),
        SizedBox(
          height: 208,
          child: Row(
            spacing: 10,
            children: [
              _wheel(context, _Part.day, s.dateDay, (i) => '${i + 1}'),
              _wheel(context, _Part.month, s.dateMonth, (i) => s.monthName(i + 1), flex: 2),
              _wheel(context, _Part.year, s.dateYear, (i) => '${widget.first.year + i}'),
            ],
          ),
        ),
      ],
    );
  }
}
