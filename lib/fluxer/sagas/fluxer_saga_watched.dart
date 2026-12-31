// FluxerPlayer: el menú de una saga en sus listados (la pantalla «Sagas», la
// fila de Inicio y los universos), con «Marcar como vistas»: antes enseña cuáles son y pregunta.

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/aggregated_item.dart';
import '../../data/repositories/item_mutation_repository.dart';
import '../../data/services/media_server_client_factory.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/widgets/focus/context_action.dart';
import '../../ui/widgets/focus/menu_action_row.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../util/focus/input_mode_tracker.dart';
import '../../util/focus/key_event_utils.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../widgets/fluxer_menu_line.dart';
import 'fluxer_sagas.dart';

/// [item] es una saga (y no una película suelta): lleva su propio menú.
bool isFluxerSaga(AggregatedItem item) => item.rawData['FluxerSaga'] == true && item.rawData['FluxerSagaId'] is num;

/// El menú de [saga], de las que da [FluxerHomeLayout].
Future<bool> showFluxerSagaItemMenu(
  BuildContext context,
  Map<String, dynamic> saga, {
  required VoidCallback onOpen,
  List<ItemContextAction> extra = const [],
}) =>
    showFluxerSagaMenu(
      context,
      name: saga['Name'] as String? ?? '',
      onOpen: onOpen,
      extra: extra,
      load: () async => (await FluxerSagas.loadById((saga['FluxerSagaId'] as num).toInt()))
          ?.parts
          .where((part) => part.available)
          .map((part) => part.item!)
          .toList(),
    );

/// [load]: lo que puede abrir de la saga; null si no se ha podido leer. True si
/// ha marcado algo.
Future<bool> showFluxerSagaMenu(
  BuildContext context, {
  required String name,
  required VoidCallback onOpen,
  required Future<List<AggregatedItem>?> Function() load,
  List<ItemContextAction> extra = const [],
}) async {
  final s = FluxerStrings.of(context);
  var marked = false;
  final actions = [
    ItemContextAction(icon: Icons.format_list_numbered_rounded, label: s.sagaOpen, onSelect: () async => onOpen()),
    ItemContextAction(
      icon: Icons.visibility_outlined,
      label: s.sagaMarkWatched,
      onSelect: () async => marked = await showFocusRestoringDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (_) => FluxerSagaWatchedDialog(name: name, load: load),
          ) ??
          false,
    ),
    ...extra,
  ];
  // Null: cerrado sin elegir.
  final chosen = await OverlaySheetController.show<ItemContextAction>(
    context,
    anchor: PlatformDetection.useDesktopUi ? InputModeTracker.lastPointerDownPosition : null,
    builder: (sheet) {
      final theme = Theme.of(sheet);
      return Material(
        type: MaterialType.transparency,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 360),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: AppRadius.circular(12),
            boxShadow: [BoxShadow(color: AppColorScheme.scrim.withValues(alpha: 0.4), blurRadius: 24, offset: const Offset(0, 8))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
              ),
              for (final (i, action) in actions.indexed) ...[
                if (i > 0 && i == actions.length - extra.length) const FluxerMenuLine(),
                MenuActionRow(
                  icon: action.icon,
                  label: action.label,
                  autofocus: i == 0,
                  onPressed: () => OverlaySheetController.closeAdaptive<ItemContextAction>(sheet, result: action),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
  if (chosen == null || !context.mounted) return false;
  await chosen.onSelect();
  return marked;
}

class FluxerSagaWatchedDialog extends StatefulWidget {
  const FluxerSagaWatchedDialog({super.key, required this.name, required this.load, this.mark});

  final String name;
  final Future<List<AggregatedItem>?> Function() load;

  /// Para las pruebas.
  final Future<void> Function(AggregatedItem item)? mark;

  @override
  State<FluxerSagaWatchedDialog> createState() => _FluxerSagaWatchedDialogState();
}

class _FluxerSagaWatchedDialogState extends State<FluxerSagaWatchedDialog> {
  final _scroll = ScrollController();

  bool _loading = true;

  /// Las que faltan por marcar; null si no se han podido leer.
  List<AggregatedItem>? _pending;
  bool _marking = false;
  int _done = 0;
  int _failed = 0;

  FluxerStrings get _s => FluxerStrings.of(context);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    List<AggregatedItem>? items;
    try {
      items = await widget.load();
    } catch (_) {
      // Se dice que no se ha podido.
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _pending = items?.where((item) => !item.isPlayed).toList();
    });
  }

  Future<void> _markOne(AggregatedItem item) =>
      widget.mark?.call(item) ??
      ItemMutationRepository(GetIt.instance<MediaServerClientFactory>().clientForServerOrActive(item.serverId))
          .setPlayed(item.id, isPlayed: true);

  Future<void> _mark() async {
    final all = _pending!;
    setState(() {
      _marking = true;
      _done = 0;
      _failed = 0;
    });
    final failed = <AggregatedItem>[];
    final queue = all.iterator;
    // De cuatro en cuatro, para no agobiar al servidor.
    await Future.wait([
      for (var i = 0; i < 4; i++)
        () async {
          while (queue.moveNext()) {
            final item = queue.current;
            try {
              await _markOne(item).timeout(const Duration(seconds: 30));
            } catch (_) {
              failed.add(item);
            }
            if (mounted) setState(() => _done++);
          }
        }(),
    ]);
    FluxerSagas.forget();
    if (!mounted) return;
    if (failed.isEmpty) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      final text = _s.sagaMarked(all.length);
      Navigator.pop(context, true);
      messenger?.showSnackBar(SnackBar(content: Text(text)));
      return;
    }
    setState(() {
      _marking = false;
      _failed = failed.length;
      _pending = all.where(failed.contains).toList();
      _some = _some || failed.length < all.length;
    });
  }

  /// Ha marcado alguna, aunque otras hayan fallado.
  bool _some = false;

  @override
  Widget build(BuildContext context) {
    final pending = _pending ?? const <AggregatedItem>[];
    final series = pending.where((item) => item.type == 'Series').length;
    final theme = Theme.of(context);
    final question = switch ((_loading, _pending)) {
      (true, _) => null,
      (_, null) => _s.sagaLoadFailed,
      (_, []) => _s.sagaAllWatched,
      _ when _failed > 0 => _s.sagaMarkFailed(_failed),
      _ => _s.sagaMarkQuestion(pending.length - series, series),
    };
    final ready = pending.isNotEmpty;
    return PopScope(
      canPop: !_marking,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        // Con el mando, arriba y abajo mueven la lista.
        onKeyEvent: arrowScrollHandler(_scroll),
        child: AlertDialog(
          title: Text(widget.name),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (question == null)
                  const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
                else
                  Text(question, style: theme.textTheme.titleMedium),
                if (ready) ...[
                  const SizedBox(height: 14),
                  Flexible(
                    child: Scrollbar(
                      controller: _scroll,
                      thumbVisibility: true,
                      child: ListView.builder(
                        controller: _scroll,
                        shrinkWrap: true,
                        padding: const EdgeInsets.only(right: 14),
                        itemCount: pending.length,
                        itemBuilder: (context, i) => _line(pending[i], theme),
                      ),
                    ),
                  ),
                  if (series > 0) ...[
                    const SizedBox(height: 12),
                    Text(_s.sagaMarkEpisodes, style: theme.textTheme.bodySmall),
                  ],
                ],
                if (_marking) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(value: pending.isEmpty ? null : _done / pending.length),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: _marking ? null : () => Navigator.pop(context, _some),
              child: Text(ready ? AppLocalizations.of(context).cancel : _s.back),
            ),
            if (ready)
              FilledButton(
                onPressed: _marking ? null : _mark,
                child: Text(_marking ? _s.sagaMarking(_done, pending.length) : _s.sagaMarkYes),
              ),
          ],
        ),
      ),
    );
  }

  Widget _line(AggregatedItem item, ThemeData theme) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Text.rich(
          TextSpan(
            text: item.name,
            children: [
              TextSpan(
                text: [
                  if (item.productionYear case final year?) ' ($year)',
                  if (item.type == 'Series') ' · ${_s.posterSeries}',
                ].join(),
                style: TextStyle(color: theme.colorScheme.onSurface.withValues(alpha: 0.65)),
              ),
            ],
          ),
          style: theme.textTheme.bodyLarge,
        ),
      );
}
