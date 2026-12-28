// FluxerPlayer: Reportar un problema con un título.

import 'package:flutter/material.dart';

import 'package:get_it/get_it.dart';

import '../../data/models/aggregated_item.dart';
import '../../data/services/log_service.dart';
import '../../ui/widgets/settings/preference_tiles.dart';
import '../../util/platform_detection.dart';
import '../widgets/fluxer_tile.dart';
import '../fluxer_strings.dart';
import '../../auth/repositories/server_repository.dart';
import 'fluxer_companions.dart';
import 'fluxer_hub_client.dart';
import 'fluxer_portal.dart';
import 'fluxer_report_playback.dart';
import 'fluxer_speed_test.dart';
import '../sound/fluxer_sounds.dart';

/// Solo para lo que se reproduce (películas, capítulos, vídeos).
bool fluxerCanReport(AggregatedItem item) =>
    const {'Movie', 'Episode', 'Video', 'MusicVideo', 'Series', 'Season'}.contains(item.type);

/// Opciones de la lista: (clave, síntoma que acepta el Hub). Las dos de
/// idioma y título equivocado van al Hub como «Otra cosa» con su texto en el
/// comentario (el Hub solo acepta los seis síntomas de la cuenta de Fluxer).
const _options = [
  ('wont_start', 'wont_start'),
  ('buffering', 'buffering'),
  ('cuts', 'cuts'),
  ('bad_quality', 'bad_quality'),
  ('audio', 'audio'),
  ('lang_missing', 'other'),
  ('wrong_item', 'other'),
  ('other', 'other'),
];

/// Con estas se ofrece antes el test de velocidad.
const fluxerSpeedSymptoms = {'wont_start', 'buffering', 'cuts'};

/// [playback]: el vídeo que se está viendo, si se reporta desde el reproductor.
Future<void> showFluxerReportDialog(BuildContext context, AggregatedItem item, {FluxerReportPlayback? playback}) async {
  final s = FluxerStrings.of(context);
  if (!await FluxerHubClient.instance.isLinked) {
    if (!context.mounted) return;
    final open = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.reportProblem),
        content: Text(s.reportNeedsFluxerLogin),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.back)),
          FilledButton(autofocus: true, onPressed: () => Navigator.pop(ctx, true), child: Text(s.openSupport)),
        ],
      ),
    );
    if (open == true) {
      if (context.mounted) await openFluxerPortal(context, 'support', title: s.openSupport);
    }
    return;
  }
  if (!context.mounted) return;
  try {
    await showDialog<void>(context: context, builder: (_) => _ReportDialog(item: item, playback: playback));
  } finally {
    await playback?.restore();
  }
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.item, this.playback});

  final AggregatedItem item;
  final FluxerReportPlayback? playback;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

enum _Step { form, offer, testing, result, failed }

class _ReportDialogState extends State<_ReportDialog> {
  String _option = 'wont_start';
  // Solo si el cliente tiene activado «Grabar diagnóstico» (Mi cuenta Fluxer).
  final bool _canAttach = GetIt.instance<LogService>().isEnabled;
  bool _attachDiagnostic = true;
  bool _sending = false;
  String? _error;

  /// Lo escrito en «Otra cosa»; se envía al pulsar «Enviar».
  String? _comment;
  final _sendFocus = FocusNode(debugLabel: 'fluxer_report_send');

  // El test de velocidad.
  _Step _step = _Step.form;
  final _stepFocus = FocusNode(debugLabel: 'fluxer_report_step');
  FluxerSpeedTest? _test;
  Map<String, dynamic>? _testResult;
  String? _testError;
  double? _fraction;
  double? _mbps;

  @override
  void dispose() {
    _test?.cancel();
    _stepFocus.dispose();
    _sendFocus.dispose();
    super.dispose();
  }

  /// «Serie · T2E5 · Título» o «Película (2021)».
  String _title() {
    final item = widget.item;
    final year = item.productionYear;
    if (item.type == 'Episode') {
      final se = [
        if (item.parentIndexNumber != null) 'T${item.parentIndexNumber}',
        if (item.indexNumber != null) 'E${item.indexNumber}',
      ].join();
      return [item.seriesName, se, item.name].where((p) => p != null && p.isNotEmpty).join(' · ');
    }
    return year != null ? '${item.name} ($year)' : item.name;
  }

  /// «Otra cosa»: ventana con una caja de texto. Al aceptarla se vuelve aquí
  /// con lo escrito a la vista, y se envía con «Enviar».
  Future<void> _askOther() async {
    final text = await showDialog<String>(context: context, builder: (_) => _OtherDialog(initial: _comment));
    if (text == null || !mounted) return;
    setState(() {
      _option = 'other';
      _comment = text;
    });
    // Para revisar y pulsar «Enviar» (en la tele, con el mando ya encima).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sendFocus.requestFocus();
    });
  }

  String? get _companionUrl => FluxerCompanions.isCompanionServer(widget.item.serverId)
      ? GetIt.instance<ServerRepository>().getServer(widget.item.serverId)?.address
      : null;

  void _goTo(_Step step) {
    setState(() {
      _step = step;
      _error = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _stepFocus.requestFocus();
    });
  }

  Future<void> _runTest() async {
    final s = FluxerStrings.of(context);
    _fraction = null;
    _mbps = null;
    _testResult = null;
    _testError = null;
    _goTo(_Step.testing);
    final test = _test = FluxerSpeedTest(
      onPhase: (phase) {
        if (mounted && phase == FluxerSpeedPhase.sending) setState(() => _fraction = null);
      },
      onProgress: (fraction, mbps) {
        if (!mounted) return;
        setState(() {
          _fraction = fraction;
          _mbps = mbps;
        });
      },
    );
    Map<String, dynamic>? result;
    String? error;
    try {
      await widget.playback?.stopForTest();
      if (!mounted) return;
      result = await test.run(reported: FluxerSpeedReported(itemId: widget.item.id, serverUrl: _companionUrl));
    } on FluxerHubMessage catch (e) {
      error = e.message;
    } catch (_) {}
    if (!mounted) return;
    // También el que no pudo medir: va con el reporte.
    _testResult = result;
    _testError = error ?? (result?['error'] as String?) ?? s.speedTestUnavailable;
    _goTo(result?['status'] == 'done' ? _Step.result : _Step.failed);
  }

  Future<void> _send({String? comment}) async {
    final s = FluxerStrings.of(context);
    setState(() {
      _sending = true;
      _error = null;
    });
    final item = widget.item;
    try {
      final id = await FluxerHubClient.instance.report(
        type: 'technical_issue',
        title: _title(),
        symptom: _options.firstWhere((o) => o.$1 == _option).$2,
        // Las opciones que el Hub no tiene, en español para quien lo revisa.
        comment: comment ?? FluxerStrings.reportCommentFor(_option),
        embyItemId: item.id,
        embyItemType: item.type,
        seasonNumber: item.type == 'Episode' ? item.parentIndexNumber : null,
        episodeNumber: item.type == 'Episode' ? item.indexNumber : null,
        // Si el título es de un servidor acompañante, cuál (el Hub lo apunta ahí).
        serverUrl: _companionUrl,
        connectionTestId: (_testResult?['id'] as num?)?.toInt(),
        player: widget.playback?.player,
      );
      if (id != null && id > 0 && _canAttach && _attachDiagnostic) {
        try {
          await FluxerHubClient.instance.diagnostics(
            GetIt.instance<LogService>().exportText(maxEntries: 5000),
            reportId: id,
          );
        } catch (_) {
          // El reporte ya llegó; sin diagnóstico no se pierde nada importante.
        }
      }
      if (!mounted) return;
      if (id == null) {
        setState(() {
          _sending = false;
          _error = s.reportNeedsFluxerLogin;
        });
        return;
      }
      Navigator.pop(context);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(s.reportSent)));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = s.reportFailed;
      });
      FluxerSounds.play(FluxerSound.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    if (_step != _Step.form) return _stepDialog(s);
    return AlertDialog(
      title: Text(s.reportProblem),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_title(), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              Text(s.reportWhatHappens),
              // Opciones de Ajustes (SettingsPickerOption), no RadioListTile:
              // en la tele el grupo de radios se quedaba con ↑/↓ y el botón
              // central no elegía, así que no se llegaba al comentario ni a Enviar.
              for (final (i, (key, _)) in _options.indexed)
                SettingsPickerOption(
                  autofocus: i == 0,
                  label: s.symptom(key),
                  selected: _option == key,
                  onTap: _sending
                      ? () {}
                      : key == 'other'
                          ? _askOther
                          : () => setState(() => _option = key),
                ),
              if (_option == 'other' && _comment != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Text(
                    '«$_comment»',
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontStyle: FontStyle.italic, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8)),
                  ),
                ),
              const SizedBox(height: 8),
              if (_canAttach)
                FluxerTile(
                  leading: Icon(_attachDiagnostic ? Icons.check_box : Icons.check_box_outline_blank),
                  title: Text(s.attachDiagnostic),
                  trailing: const SizedBox.shrink(),
                  onTap: () => setState(() => _attachDiagnostic = !_attachDiagnostic),
                ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _sending ? null : () => Navigator.pop(context), child: Text(s.back)),
        FilledButton(
          focusNode: _sendFocus,
          onPressed: _sending
              ? null
              : () => _option == 'other'
                  ? (_comment == null ? _askOther() : _send(comment: _comment))
                  : fluxerSpeedSymptoms.contains(_option)
                      ? _goTo(_Step.offer)
                      : _send(),
          child: _sending
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(s.send),
        ),
      ],
    );
  }

  static String _speed(num v) => '${v.toStringAsFixed(v < 10 ? 1 : 0)} Mbps';

  /// Ofrecer el test, hacerlo y su resultado. Siempre se puede enviar.
  Widget _stepDialog(FluxerStrings s) {
    final r = _testResult ?? const <String, dynamic>{};
    final verdict = r['verdict'] as String?;
    final low = verdict == 'insufficient' || verdict == 'tight';
    final average = r['avg_mbps'] as num?;
    final needed = r['needed_mbps'] as num?;
    final (String title, List<String> lines) = switch (_step) {
      _Step.offer => (s.reportTestOffer, [s.reportTestOfferHelp]),
      _Step.testing => (s.speedTest, const []),
      _Step.result => (
          verdict == 'insufficient' ? s.reportTestLow : low ? s.reportTestTight : s.reportTestGood,
          [
            if (average != null)
              s.reportTestNumbers(
                _speed(average),
                needed == null ? null : _speed(needed),
                sample: r['is_sample_video'] == true,
              ),
            low ? s.reportTestAdvice : s.reportTestGoodHelp,
          ],
        ),
      _ => (s.speedTestFailed, [?_testError, s.reportTestFailedHelp]),
    };
    final spinner = const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2));
    void exit() => Navigator.pop(context);

    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_step == _Step.testing) ...[
              Text(_mbps == null ? '—' : _speed(_mbps!), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: _fraction, minHeight: 8),
              const SizedBox(height: 12),
              Text(s.speedTestDontLeave),
            ],
            for (final (i, line) in lines.indexed) ...[if (i > 0) const SizedBox(height: 8), Text(line)],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: switch (_step) {
        _Step.offer => [
            TextButton(onPressed: _sending ? null : _send, child: _sending ? spinner : Text(s.reportTestSkip)),
            FilledButton(focusNode: _stepFocus, onPressed: _sending ? null : _runTest, child: Text(s.reportTestRun)),
          ],
        _Step.testing => [TextButton(focusNode: _stepFocus, onPressed: exit, child: Text(s.reportTestExit))],
        _ => [
            TextButton(onPressed: _sending ? null : exit, child: Text(s.reportTestExit)),
            if (low || _step == _Step.failed)
              TextButton(onPressed: _sending ? null : _runTest, child: Text(s.reportTestRepeat)),
            FilledButton(
              focusNode: _stepFocus,
              onPressed: _sending ? null : _send,
              child: _sending ? spinner : Text(low || _step == _Step.failed ? s.reportSendAnyway : s.send),
            ),
          ],
      },
    );
  }
}

/// «Otra cosa»: caja de texto con el foco puesto. Enter (o «Aceptar» del
/// teclado) vuelve a la lista con lo escrito, sin enviar; en la tele, ↑/↓
/// saltan entre la caja y los botones.
class _OtherDialog extends StatefulWidget {
  const _OtherDialog({this.initial});

  final String? initial;

  @override
  State<_OtherDialog> createState() => _OtherDialogState();
}

class _OtherDialogState extends State<_OtherDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _hasText => _controller.text.trim().isNotEmpty;

  void _submit() {
    if (_hasText) Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return AlertDialog(
      title: Text(s.reportOtherTitle),
      content: SizedBox(
        width: 520,
        child: FluxerTvTextFieldEscape(
          enabled: PlatformDetection.isTV,
          child: TextField(
            controller: _controller,
            autofocus: true,
            minLines: 3,
            maxLines: 5,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: s.reportOtherHint,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.back)),
        FilledButton(onPressed: _hasText ? _submit : null, child: Text(s.accept)),
      ],
    );
  }
}
