// FluxerPlayer: la sala desde el reproductor: reaccionar, quién está y, el
// anfitrión, mandar. También los avisos que salen encima del vídeo.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../ui/widgets/watch_party/watch_party_player_overlay.dart';
import '../../watch_party/silo_watch_party_manager.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming_page.dart';
import '../gaming/quiz/fluxer_quiz_widgets.dart';
import 'fluxer_group.dart';
import 'fluxer_group_widgets.dart';

/// Lo que ha pasado en la sala, en una línea.
String groupToastText(FluxerStrings s, WatchPartyToast toast, String? policy) {
  final name = toast.name ?? '';
  return switch (toast.kind) {
    WatchPartyToastKind.paused => s.groupPaused(name),
    WatchPartyToastKind.resumed => s.groupResumed(name),
    WatchPartyToastKind.skipped => s.groupSkipped(name, toast.detail ?? ''),
    WatchPartyToastKind.joined => s.groupJoined(name),
    WatchPartyToastKind.left => s.groupLeft(name),
    WatchPartyToastKind.youAreHost => s.groupYouHost,
    WatchPartyToastKind.newHost => s.groupNewHost(name),
    WatchPartyToastKind.policyChanged => policy == 'host_only' ? s.groupCannotPause : s.groupCanPause,
    WatchPartyToastKind.switched => s.groupSwitched(name, toast.detail ?? ''),
    WatchPartyToastKind.noAccess => s.groupError('no_access'),
    WatchPartyToastKind.reconnecting => s.groupReconnecting,
    WatchPartyToastKind.reconnected => s.groupReconnected,
    WatchPartyToastKind.ended => s.groupEnded('closed'),
    WatchPartyToastKind.hostOnly => s.groupHostOnly,
  };
}

/// A la derecha con sitio; en el móvil de pie, desde abajo.
Future<void> showFluxerGroupPanel(BuildContext context) {
  final screen = MediaQuery.sizeOf(context);
  if (screen.width < 600) {
    return showFocusRestoringModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColorScheme.background,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: screen.height * 0.8),
          child: const _Panel(wide: false),
        ),
      ),
    );
  }
  return showFocusRestoringDialog<void>(
    context: context,
    builder: (context) => Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Material(
          color: AppColorScheme.background.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(width: (screen.width * 0.34).clamp(340.0, 560.0), height: double.infinity, child: const _Panel(wide: true)),
        ),
      ),
    ),
  );
}

class _Panel extends StatefulWidget {
  const _Panel({required this.wide});

  final bool wide;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  final SiloWatchPartyManager? _party = FluxerGroup.manager;

  @override
  void initState() {
    super.initState();
    _party?.addListener(_onParty);
  }

  @override
  void dispose() {
    _party?.removeListener(_onParty);
    super.dispose();
  }

  void _onParty() {
    if (!mounted) return;
    // Parada o cerrada: el reproductor se va, y esto antes.
    if (_party?.controlsPlayback == true) {
      setState(() {});
      return;
    }
    _party?.removeListener(_onParty);
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) Navigator.of(context).removeRoute(route);
  }

  Future<void> _ask(String title, String text, FutureOr<void> Function() action) async {
    final sure = await showGroupActions<bool>(context, title: title, text: text, actions: [(true, Icons.check_rounded, title)]);
    if (sure == true) await action();
  }

  Future<void> _check(Future<bool> done) async {
    if (!await done && mounted) groupFailed(context, GroupError(_party?.errorCode));
  }

  @override
  Widget build(BuildContext context) {
    final room = FluxerGroup.room;
    final party = _party;
    if (room == null || party == null) return const SizedBox.shrink();
    final s = FluxerStrings.of(context);
    final l10n = AppLocalizations.of(context);
    final screen = MediaQuery.sizeOf(context);
    final FluxerPageSize size = (s: (screen.height / 720).clamp(0.8, 1.5), side: 16, wide: widget.wide, width: screen.width, height: screen.height);
    final info = FluxerGroup.info;
    final others = room.guestControlPolicy != 'host_only';
    final gap = SizedBox(height: size.pick(14, 12));
    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.all(size.pick(20, 16)),
      children: [
        Text(info?.name ?? s.group, maxLines: 1, overflow: TextOverflow.ellipsis, style: groupText(size.pick(21, 19), bold: true)),
        Text(
          '${s.groupPeople(room.members.where((m) => m.connected).length, info?.max ?? 0)} · ${s.groupCode} ${room.code}',
          style: groupText(size.pick(14, 13), alpha: 0.72),
        ),
        if (!party.connected) Text(s.groupReconnecting, style: groupText(size.pick(14, 13), bold: true).copyWith(color: GroupColors.loading)),
        gap,
        Text(s.groupReactions, style: groupText(size.pick(16, 15), bold: true)),
        const SizedBox(height: 6),
        Row(
          spacing: size.pick(6, 6),
          children: [
            for (final (i, kind) in WatchPartyReaction.kinds.indexed)
              Expanded(
                child: Semantics(
                  label: watchPartyReactionName(l10n, kind),
                  child: QuizPressable(
                    autofocus: i == 0 && groupFocuses,
                    onPressed: () => party.sendReaction(kind),
                    builder: (focused, hovered) => Container(
                      padding: EdgeInsets.symmetric(vertical: size.pick(7, 8)),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColorScheme.onBackground.withValues(alpha: focused || hovered ? 0.18 : 0.07),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: focused ? AppColorScheme.onBackground : Colors.transparent, width: 2.5),
                      ),
                      child: WatchPartyReactionGlyph(kind, size: size.pick(30, 30)),
                    ),
                  ),
                ),
              ),
          ],
        ),
        gap,
        GroupMembers(size: size),
        gap,
        if (room.isHost) ...[
          GroupBox(
            size: size,
            title: s.groupOthersPause,
            text: s.groupOthersPauseHint,
            trailing: GroupSwitch(size: size, on: others),
            onPressed: () => unawaited(_check(party.setGuestsCanPause(!others))),
          ),
          gap,
          GroupButton(size: size, quiet: true, label: s.groupStop, onPressed: () => unawaited(_check(party.stopPlayback()))),
          const SizedBox(height: 8),
          GroupButton(size: size, quiet: true, label: s.groupClose, onPressed: () => unawaited(_ask(s.groupClose, s.groupCloseAsk, party.end))),
        ] else
          GroupButton(size: size, quiet: true, label: s.groupLeave, onPressed: party.leave),
      ],
    );
  }
}
