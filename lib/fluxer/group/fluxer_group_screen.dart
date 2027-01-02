// FluxerPlayer: «Ver en grupo»: entrar con un código, crear una sala y las que
// están abiertas a todos.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:server_silo/server_silo.dart' show SiloRoom;

import '../../data/models/aggregated_item.dart';
import '../../watch_party/silo_watch_party_manager.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming_page.dart';
import '../gaming/quiz/fluxer_quiz_widgets.dart';
import '../hub/fluxer_trouble.dart';
import 'fluxer_group.dart';
import 'fluxer_group_code_screen.dart';
import 'fluxer_group_new_screen.dart';
import 'fluxer_group_room_screen.dart';
import 'fluxer_group_widgets.dart';
import 'package:moonfin_design/moonfin_design.dart';

class FluxerGroupScreen extends StatefulWidget {
  const FluxerGroupScreen({super.key});

  static const route = '/fluxer/group';

  @override
  State<FluxerGroupScreen> createState() => _FluxerGroupScreenState();
}

class _FluxerGroupScreenState extends State<FluxerGroupScreen> {
  List<GroupSummary>? _rooms;
  bool _failed = false;
  bool _joining = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (ModalRoute.of(context)?.isCurrent ?? false) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Solo las de lo que esta cuenta puede ver.
  Future<void> _load() async {
    try {
      final rooms = await FluxerGroup.rooms();
      final items = await Future.wait<AggregatedItem?>([
        for (final r in rooms) r.content == null ? Future.value(null) : FluxerGroup.item(r.content!),
      ]);
      if (!mounted) return;
      setState(() {
        _failed = false;
        _rooms = [for (final (i, r) in rooms.indexed) if (r.mine || r.content == null || items[i] != null) r];
      });
    } catch (_) {
      if (mounted) setState(() => _failed = _rooms == null);
    }
  }

  Future<void> _open(String route) async {
    await context.push(route);
    if (mounted) unawaited(_load());
  }

  Future<void> _join(GroupSummary room) async {
    if (_joining) return;
    if (FluxerGroup.room?.roomId == room.id) return _open(FluxerGroupRoomScreen.route);
    _joining = true;
    try {
      await FluxerGroup.join(roomId: room.id);
      if (mounted) await _open(FluxerGroupRoomScreen.route);
    } catch (e) {
      if (mounted) groupFailed(context, e);
      unawaited(_load());
    } finally {
      _joining = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return FluxerGamingPage(
      title: s.group,
      home: true,
      builder: (context, size) => ListenableBuilder(
        listenable: FluxerGroup.manager ?? const AlwaysStoppedAnimation(0),
        builder: (context, _) => _body(context, s, size, FluxerGroup.room),
      ),
    );
  }

  Widget _body(BuildContext context, FluxerStrings s, FluxerPageSize size, SiloRoom? room) {
    final code = GroupBox(
      size: size,
      big: true,
      filled: room == null,
      autofocus: room == null,
      icon: Icons.dialpad_rounded,
      title: s.groupJoinCode,
      text: s.groupJoinCodeHint,
      onPressed: () => _open(FluxerGroupCodeScreen.route),
    );
    final create = GroupBox(
      size: size,
      big: true,
      icon: Icons.group_add_rounded,
      title: s.groupCreate,
      text: s.groupCreateHint,
      onPressed: () => _open(FluxerGroupNewScreen.route),
    );
    final rooms = _rooms;
    final public = [...?rooms?.where((r) => r.public)];
    final mine = [...?rooms?.where((r) => !r.public)];
    return ListView(
      padding: EdgeInsets.fromLTRB(size.side, size.pick(28, 12), size.side, 24),
      children: [
        if (room != null) ...[
          GroupBox(
            size: size,
            big: true,
            filled: true,
            autofocus: true,
            icon: Icons.groups_rounded,
            title: s.groupBack,
            text: [FluxerGroup.info?.name ?? '', FluxerGroup.info?.content?.heading ?? ''].where((t) => t.isNotEmpty).join(' · '),
            onPressed: () => _open(FluxerGroupRoomScreen.route),
          ),
          SizedBox(height: size.pick(18, 10)),
        ],
        if (size.wide)
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: size.pick(21, 0), children: [Expanded(child: code), Expanded(child: create)]),
          )
        else ...[
          code,
          const SizedBox(height: 10),
          create,
        ],
        if (mine.isNotEmpty) ..._section(s, size, s.groupMyRooms, mine),
        if (rooms != null) ..._section(s, size, s.groupPublicRooms, public),
        if (rooms == null)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: _failed ? FluxerTroubleView(other: s.groupError(null), onRetry: () => unawaited(_load()), color: Colors.white) : const Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }

  List<Widget> _section(FluxerStrings s, FluxerPageSize size, String title, List<GroupSummary> rooms) => [
        Padding(
          padding: EdgeInsets.only(top: size.pick(36, 20), bottom: size.pick(14, 10)),
          child: Text(title, style: groupText(size.pick(22, 18), bold: true)),
        ),
        if (rooms.isEmpty)
          Text(s.groupNoRooms, style: groupText(size.pick(16, 14), alpha: 0.7))
        else if (size.wide)
          LayoutBuilder(
            builder: (context, box) {
              final gap = size.pick(20, 0);
              final columns = (box.maxWidth / size.pick(270, 1)).floor().clamp(2, 4);
              final width = ((box.maxWidth - gap * (columns - 1)) / columns).floorToDouble();
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [for (final r in rooms) SizedBox(width: width, child: _GroupCard(key: ValueKey(r.id), room: r, size: size, onPressed: () => unawaited(_join(r))))],
              );
            },
          )
        else
          for (final r in rooms) Padding(padding: const EdgeInsets.only(bottom: 10), child: _GroupCard(key: ValueKey(r.id), room: r, size: size, onPressed: () => unawaited(_join(r)))),
      ];
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({super.key, required this.room, required this.size, required this.onPressed});

  final GroupSummary room;
  final FluxerPageSize size;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final content = room.content;
    final (label, color) = room.full
        ? (s.groupFull, GroupColors.full)
        : room.playing
            ? (s.groupPlaying(SiloWatchPartyManager.formatSeconds(room.position.inSeconds.toDouble())), GroupColors.playing)
            : (s.groupWaiting, GroupColors.waiting);
    final image = Stack(
      children: [
        GroupContentImage(content: content, radius: size.pick(10, 10)),
        Positioned(
          left: size.pick(8, 6),
          top: size.pick(8, 6),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: size.pick(9, 8), vertical: 2),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99)),
            child: Text(label, style: TextStyle(color: Colors.white, fontSize: size.pick(13, 11), fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(room.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: groupText(size.pick(17.5, 15), bold: true)),
        if (content != null)
          Text(
            [content.heading, if (content.season != null && content.episode != null) s.groupEpisode(content.season!, content.episode!)].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: groupText(size.pick(14.5, 13), alpha: 0.72),
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            Icon(Icons.group, size: size.pick(18, 16), color: AppColorScheme.onBackground),
            Text(s.groupCount(room.members, room.max), style: groupText(size.pick(14.5, 13))),
          ],
        ),
      ],
    );
    return QuizPressable(
      onPressed: onPressed,
      builder: (focused, hovered) => Container(
        padding: EdgeInsets.all(size.pick(6, 5)),
        decoration: BoxDecoration(
          color: AppColorScheme.onBackground.withValues(alpha: focused || hovered ? 0.08 : 0),
          borderRadius: BorderRadius.circular(size.pick(14, 14)),
          border: Border.all(color: focused ? AppColorScheme.onBackground : Colors.transparent, width: 3),
        ),
        child: size.wide
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: size.pick(9, 0), children: [image, Padding(padding: EdgeInsets.only(left: size.pick(4, 0)), child: texts)])
            : Row(spacing: 12, children: [SizedBox(width: 150, child: image), Expanded(child: texts)]),
      ),
    );
  }
}
