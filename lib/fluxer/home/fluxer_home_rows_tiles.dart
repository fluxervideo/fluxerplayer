// FluxerPlayer: en Ajustes → Filas de inicio, lo del inicio que manda el Hub:
// restaurar una fila o el inicio entero, y avisar de lo que está fijado.

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../preference/home_section_config.dart';
import '../../ui/widgets/adaptive/adaptive_list_section.dart';
import '../fluxer_strings.dart';
import '../hub/fluxer_hub_rows.dart';
import '../widgets/fluxer_tile.dart';

/// «El estilo de esta fila lo fija Fluxer».
class FluxerRowLockedNote extends StatelessWidget {
  const FluxerRowLockedNote({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
        child: Row(
          children: [
            Icon(Icons.lock_outline, size: 16, color: AppColorScheme.onSurface.withValues(alpha: 0.7)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                FluxerStrings.of(context).rowStyleLocked,
                style: TextStyle(fontSize: 12, color: AppColorScheme.onSurface.withValues(alpha: 0.7)),
              ),
            ),
          ],
        ),
      );
}

/// Aviso al intentar quitar o mover una fila fijada.
void fluxerShowRowLocked(BuildContext context, {required bool move}) {
  final s = FluxerStrings.of(context);
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(move ? s.rowCantMove : s.rowCantRemove)));
}

/// «Restaurar esta fila»: vuelve a como viene por defecto y cierra la página.
class FluxerRestoreRowTile extends StatelessWidget {
  const FluxerRestoreRowTile({super.key, required this.section});

  final HomeSectionConfig section;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: adaptiveListSection(
        children: [
          FluxerTile(
            leading: const Icon(Icons.restart_alt),
            title: Text(s.restoreRow),
            subtitle: Text(s.restoreRowSubtitle),
            trailing: const SizedBox.shrink(),
            onTap: () async {
              final navigator = Navigator.of(context);
              await FluxerHubRows.restore(section);
              if (navigator.canPop()) navigator.pop();
            },
          ),
        ],
      ),
    );
  }
}

/// «Restaurar el inicio»: todo como viene por defecto. Cierra la pantalla de
/// filas, que se vuelve a abrir con lo nuevo.
class FluxerRestoreHomeTile extends StatelessWidget {
  const FluxerRestoreHomeTile({super.key});

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return adaptiveListSection(
      children: [
        FluxerTile(
          leading: const Icon(Icons.restart_alt),
          title: Text(s.restoreHome),
          subtitle: Text(s.restoreHomeSubtitle),
          trailing: const SizedBox.shrink(),
          onTap: () async {
            final navigator = Navigator.of(context);
            final ok = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: Text(s.restoreHome),
                content: Text(s.restoreHomeConfirm),
                actions: [
                  TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(s.cancel)),
                  FilledButton(autofocus: true, onPressed: () => Navigator.of(dialogContext).pop(true), child: Text(s.restore)),
                ],
              ),
            );
            if (ok != true) return;
            await FluxerHubRows.restore();
            if (navigator.canPop()) navigator.pop();
          },
        ),
      ],
    );
  }
}
