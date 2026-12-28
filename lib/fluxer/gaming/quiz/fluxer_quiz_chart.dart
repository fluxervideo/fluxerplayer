// FluxerPlayer: el gráfico de «Mis estadísticas», con los puntos del reto
// diario de los últimos días.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../util/focus/dpad_keys.dart';
import '../../fluxer_strings.dart';
import 'fluxer_quiz.dart';
import 'fluxer_quiz_widgets.dart';

/// Una barra por día. El día se elige tocando, con el ratón o con izquierda y
/// derecha en el mando.
class QuizChart extends StatefulWidget {
  const QuizChart(this.recent, {super.key});

  final QuizRecent recent;

  @override
  State<QuizChart> createState() => _QuizChartState();
}

class _QuizChartState extends State<QuizChart> {
  late int _picked = widget.recent.days.length - 1;

  void _pick(int day) {
    if (day != _picked) setState(() => _picked = day);
  }

  /// Con el mando se salta los días sin jugar. En la punta se queda, para que el
  /// foco no se vaya a otro sitio.
  KeyEventResult _key(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    if (!key.isLeftKey && !key.isRightKey) return KeyEventResult.ignored;
    if (event.isActionable) {
      final days = widget.recent.days;
      final step = key.isLeftKey ? -1 : 1;
      for (var i = _picked + step; i >= 0 && i < days.length; i += step) {
        // Hoy, aunque no haya jugado: es donde empieza.
        if (days[i].played || i == days.length - 1) {
          _pick(i);
          break;
        }
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final days = widget.recent.days;
    final day = days[_picked];
    final when = _picked == days.length - 1 ? s.quizToday : s.quizDay(day.date);
    final height = (MediaQuery.sizeOf(context).height * 0.35).clamp(150.0, 230.0);
    return Focus(
      onKeyEvent: _key,
      child: Builder(
        builder: (context) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          decoration: BoxDecoration(
            color: AppColorScheme.surfaceVariant.withValues(alpha: 0.6),
            borderRadius: AppRadius.circular(8),
            border: Border.all(color: Focus.of(context).hasFocus ? AppColorScheme.onBackground : Colors.transparent),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 4,
                children: [
                  Text(s.quizRecent(days.length), style: quizText(16, bold: true)),
                  Text(
                    day.played ? '$when: ${s.quizPoints(day.score)} · ${s.quizHits(day.correct, day.total)}' : '$when: ${s.quizNotPlayed}',
                    style: quizText(14, alpha: 0.75),
                  ),
                ],
              ),
              LayoutBuilder(
                builder: (context, box) {
                  final chart = _ChartPainter(
                    days: days,
                    picked: _picked,
                    dayLabel: (i) => i == days.length - 1 ? s.quizToday : s.quizDay(days[i].date),
                    bar: AppColorScheme.accent,
                    ink: AppColorScheme.onBackground,
                    font: DefaultTextStyle.of(context).style.fontFamily,
                    scaler: MediaQuery.textScalerOf(context),
                  );
                  void at(Offset p) => _pick(chart.dayAt(p.dx, box.maxWidth));
                  return MouseRegion(
                    onHover: (e) => at(e.localPosition),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (e) => at(e.localPosition),
                      onHorizontalDragUpdate: (e) => at(e.localPosition),
                      child: CustomPaint(size: Size(box.maxWidth, height), painter: chart),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cada cuánto va una línea: 1, 2 o 5 seguido de ceros, y como mucho cuatro
/// líneas. Queda sitio encima de [best] para su número.
@visibleForTesting
int quizChartStep(int best) {
  final top = best * 1.1;
  for (var zeros = 10; ; zeros *= 10) {
    for (final n in const [1, 2, 5]) {
      if (n * zeros * 4 >= top) return n * zeros;
    }
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({required this.days, required this.picked, required this.dayLabel, required this.bar, required this.ink, required this.font, required this.scaler}) {
    _best = days.fold(0, (best, d) => math.max(best, d.score));
    _step = quizChartStep(_best);
    _lines = math.max(1, (_best * 1.1 / _step).ceil());
    _left = _text('${_step * _lines}').width + 8;
  }

  final List<QuizDay> days;
  final int picked;
  final String Function(int day) dayLabel;
  final Color bar, ink;
  final String? font;
  final TextScaler scaler;
  late final int _best, _step, _lines;

  /// Lo que ocupan los números de la izquierda.
  late final double _left;

  int dayAt(double x, double width) => ((x - _left) / (width - _left) * days.length).floor().clamp(0, days.length - 1);

  TextPainter _text(String text, {bool strong = false}) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: ink.withValues(alpha: strong ? 1 : 0.7),
        fontSize: 12,
        fontFamily: font,
        fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final line = _text('0').height;
    final top = line / 2, bottom = size.height - line - 8;
    double y(num score) => bottom - (bottom - top) * score / (_step * _lines);

    for (var i = 0; i <= _lines; i++) {
      final at = y(_step * i);
      canvas.drawLine(Offset(_left, at), Offset(size.width, at), Paint()..color = ink.withValues(alpha: i == 0 ? 0.3 : 0.1));
      final label = _text('${_step * i}');
      label.paint(canvas, Offset(_left - 8 - label.width, at - label.height / 2));
    }

    final slot = (size.width - _left) / days.length;
    final width = slot < 14 ? math.max(2.0, slot - 2) : math.min(24.0, slot * 0.62);
    double center(int i) => _left + slot * (i + 0.5);
    void centered(TextPainter text, double x, double y) => text.paint(canvas, Offset((x - text.width / 2).clamp(0.0, math.max(0.0, size.width - text.width)), y));

    // Las fechas, desde hoy hacia atrás y sin que se toquen.
    final every = math.max(5, ((_text(dayLabel(0)).width + 14) / slot).ceil());
    for (var i = days.length - 1; i >= 0; i -= every) {
      centered(_text(dayLabel(i)), center(i), bottom + 8);
    }

    for (final (i, day) in days.indexed) {
      if (!day.played) continue;
      // Con cero puntos se ve una raya: jugó.
      final rect = Rect.fromLTRB(center(i) - width / 2, math.min(y(day.score), bottom - 2), center(i) + width / 2, bottom);
      final radius = Radius.circular(math.min(4, math.min(width, rect.height) / 2));
      canvas.drawRRect(RRect.fromRectAndCorners(rect, topLeft: radius, topRight: radius), Paint()..color = i == picked ? ink : bar);
    }
    final best = days.indexWhere((d) => d.score == _best);
    if (_best > 0) {
      final label = _text('$_best', strong: true);
      centered(label, center(best), y(_best) - label.height - 3);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.days != days || old.picked != picked || old.bar != bar || old.ink != ink || old.font != font || old.scaler != scaler || old.dayLabel(0) != dayLabel(0);
}
