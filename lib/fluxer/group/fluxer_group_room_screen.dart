// FluxerPlayer: la sala de «Ver en grupo» antes de empezar (o sin el vídeo
// delante): cómo invitar, quién está y empezar.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:server_silo/server_silo.dart' show SiloRoom;
import 'package:url_launcher/url_launcher.dart';

import '../../util/platform_detection.dart';
import '../../watch_party/silo_watch_party_manager.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming_page.dart';
import '../server_message/fluxer_server_message.dart';
import 'fluxer_group.dart';
import 'fluxer_group_pick_screen.dart';
import 'fluxer_group_screen.dart';
import 'fluxer_group_widgets.dart';

class FluxerGroupRoomScreen extends StatefulWidget {
  const FluxerGroupRoomScreen({super.key, this.code});

  static const route = '/fluxer/group/room';

  /// Entra en esta al abrirse (mandada desde el móvil).
  final String? code;

  @override
  State<FluxerGroupRoomScreen> createState() => _FluxerGroupRoomScreenState();
}

class _FluxerGroupRoomScreenState extends State<FluxerGroupRoomScreen> {
  final SiloWatchPartyManager? _party = FluxerGroup.manager;
  StreamSubscription<WatchPartyToast>? _toasts;
  bool _busy = false;
  bool _closed = false;
  late bool _joining = widget.code != null && FluxerGroup.room?.code != widget.code;

  @override
  void initState() {
    super.initState();
    _party?.roomScreenOpened();
    _party?.addListener(_onParty);
    _toasts = _party?.toasts.listen((toast) {
      // Lo demás ya se ve en la sala, o encima del vídeo.
      if (toast.kind == WatchPartyToastKind.noAccess && mounted) groupFailed(context, const GroupError('no_access'));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _joining ? unawaited(_join()) : _onParty());
  }

  @override
  void dispose() {
    _party?.roomScreenClosed();
    _party?.removeListener(_onParty);
    _toasts?.cancel();
    super.dispose();
  }

  Future<void> _join() async {
    try {
      await FluxerGroup.join(code: widget.code);
    } catch (e) {
      if (mounted) groupFailed(context, e);
    }
    if (!mounted) return;
    setState(() => _joining = false);
    _onParty();
  }

  void _onParty() {
    if (!mounted || _joining || _closed) return;
    if (FluxerGroup.inRoom) {
      setState(() {});
      return;
    }
    // Cerrada o fuera de ella.
    _closed = true;
    if (_party case final party?) groupEndedNotice(party);
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    if (route == null) return;
    if (!navigator.canPop()) {
      context.go(FluxerGroupScreen.route);
    } else if (route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  Future<void> _run(Future<bool> Function(SiloWatchPartyManager party) action) async {
    final party = _party;
    if (party == null || _busy) return;
    setState(() => _busy = true);
    final done = await action(party);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!done && FluxerGroup.inRoom) groupFailed(context, GroupError(party.errorCode));
  }

  Future<void> _change() async {
    final item = await pickGroupTitle(context);
    if (item == null || !mounted) return;
    try {
      await FluxerGroup.choose(item);
    } catch (e) {
      if (mounted) groupFailed(context, e);
    }
  }

  Future<void> _end(FluxerStrings s) async {
    final sure = await showGroupActions<bool>(context, title: s.groupClose, text: s.groupCloseAsk, actions: [(true, Icons.close_rounded, s.groupClose)]);
    if (sure == true) await _party?.end();
  }

  Future<void> _invite(FluxerStrings s) async {
    final link = _party?.inviteUri?.toString();
    if (link == null) return;
    final text = '${s.groupInviteText(FluxerGroup.info?.content?.heading ?? '')}\n$link';
    final how = await showGroupActions<String>(context, title: s.groupInvite, actions: [
      ('copy', Icons.link_rounded, s.groupCopyLink),
      ('whatsapp', Icons.chat_rounded, 'WhatsApp'),
      ('telegram', Icons.send_rounded, 'Telegram'),
    ]);
    switch (how) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: link));
        showFluxerServerMessage(text: s.groupCopied);
      case 'whatsapp':
        await _launch(Uri.https('wa.me', '/', {'text': text}));
      case 'telegram':
        await _launch(Uri.https('t.me', '/share/url', {'url': link, 'text': s.groupInviteText(FluxerGroup.info?.content?.heading ?? '')}));
    }
  }

  Future<void> _launch(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (mounted) groupFailed(context, const GroupError(null));
  }

  Future<void> _toTv(FluxerStrings s) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final device = await pickGroupDevice(context);
      if (device == null) return;
      final moved = await FluxerGroup.moveTo(device);
      showFluxerServerMessage(text: moved ? s.groupSent(device.name) : s.groupSentSlow(device.name));
    } catch (e) {
      if (mounted) groupFailed(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final room = FluxerGroup.room;
    return FluxerGamingPage(
      title: s.groupRoom,
      home: true,
      ready: room != null,
      builder: (context, size) => room == null ? const Center(child: CircularProgressIndicator()) : _body(s, size, room),
    );
  }

  Widget _body(FluxerStrings s, FluxerPageSize size, SiloRoom room) {
    final info = FluxerGroup.info;
    final content = info?.content;
    final image = GroupContentImage(content: content, radius: size.pick(15, 16));
    final invite = _inviteBox(s, size, room);
    final head = [
      Text(content?.heading ?? s.groupPickShort, maxLines: 2, overflow: TextOverflow.ellipsis, style: groupText(size.pick(27, 20), bold: true)),
      if (content?.subtitle(s) case final episode?) Text(episode, maxLines: 1, overflow: TextOverflow.ellipsis, style: groupText(size.pick(17, 15), alpha: 0.85)),
      Row(
        spacing: 7,
        children: [
          Icon(info?.public == true ? Icons.public_rounded : Icons.lock_outline_rounded, size: size.pick(20, 18), color: AppColorScheme.onBackground.withValues(alpha: 0.72)),
          Expanded(
            child: Text(
              '${info?.name ?? ''} · ${s.groupPeople(room.members.where((m) => m.connected).length, info?.max ?? 0)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: groupText(size.pick(17, 15), alpha: 0.72),
            ),
          ),
        ],
      ),
      if (_party?.connected != true)
        Text(s.groupReconnecting, style: groupText(size.pick(15, 14), bold: true).copyWith(color: GroupColors.loading)),
    ];
    final actions = _actions(s, size, room);
    final members = GroupMembers(size: size);
    final pause = room.isHost ? _pause(s, size, room) : null;
    if (!size.wide) {
      return ListView(
        padding: EdgeInsets.fromLTRB(size.side, 10, size.side, 24),
        children: [
          image,
          const SizedBox(height: 12),
          ...head,
          const SizedBox(height: 12),
          invite,
          const SizedBox(height: 12),
          members,
          const SizedBox(height: 14),
          for (final a in actions) Padding(padding: const EdgeInsets.only(bottom: 10), child: SizedBox(width: double.infinity, child: a)),
          ?pause,
        ],
      );
    }
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(size.side, size.pick(26, 0), size.side, 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: size.pick(52, 0),
        children: [
          Expanded(
            flex: 46,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [image, SizedBox(height: size.pick(20, 0)), invite]),
          ),
          Expanded(
            flex: 54,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...head,
                SizedBox(height: size.pick(18, 0)),
                Wrap(spacing: size.pick(14, 0), runSpacing: size.pick(10, 0), children: actions),
                SizedBox(height: size.pick(18, 0)),
                members,
                if (pause != null) ...[SizedBox(height: size.pick(14, 0)), pause],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pause(FluxerStrings s, FluxerPageSize size, SiloRoom room) {
    final on = room.guestControlPolicy != 'host_only';
    return GroupBox(
      size: size,
      title: s.groupOthersPause,
      text: s.groupOthersPauseHint,
      trailing: GroupSwitch(size: size, on: on),
      onPressed: () => unawaited(_run((party) => party.setGuestsCanPause(!on))),
    );
  }

  List<Widget> _actions(FluxerStrings s, FluxerPageSize size, SiloRoom room) {
    final staged = room.selectedContentId != null;
    final phone = PlatformDetection.isMobile && !PlatformDetection.isTV;
    return [
      if (room.isPlaying)
        GroupButton(size: size, key: const ValueKey('watch'), autofocus: true, icon: Icons.play_arrow_rounded, label: s.groupWatch, onPressed: () => unawaited(_party?.openPlayer()))
      else if (room.isHost && staged)
        GroupButton(size: size, key: const ValueKey('start'), autofocus: true, icon: Icons.play_arrow_rounded, label: s.groupStart, busy: _busy, onPressed: () => unawaited(_run((party) => party.startPlayback())))
      else if (!room.isHost)
        Padding(
          padding: EdgeInsets.symmetric(vertical: size.pick(14, 6)),
          child: Text(s.groupWaitHost, style: groupText(size.pick(17, 15), alpha: 0.85)),
        ),
      if (room.isHost)
        GroupButton(size: size, key: const ValueKey('change'), quiet: staged, autofocus: !staged, icon: Icons.movie_outlined, label: staged ? s.groupChange : s.groupPickShort, onPressed: _busy ? null : _change),
      if (phone) GroupButton(size: size, key: const ValueKey('tv'), quiet: true, icon: Icons.tv_rounded, label: s.groupOnTv, onPressed: _busy ? null : () => _toTv(s)),
      if (room.isHost && room.isPlaying)
        GroupButton(size: size, key: const ValueKey('stop'), quiet: true, label: s.groupStop, onPressed: _busy ? null : () => unawaited(_run((party) => party.stopPlayback()))),
      room.isHost
          ? GroupButton(size: size, key: const ValueKey('end'), quiet: true, label: s.groupClose, onPressed: () => unawaited(_end(s)))
          : GroupButton(size: size, key: const ValueKey('leave'), quiet: true, autofocus: !room.isPlaying, label: s.groupLeave, onPressed: () => _party?.leave()),
    ];
  }

  Widget _inviteBox(FluxerStrings s, FluxerPageSize size, SiloRoom room) {
    final link = _party?.inviteUri;
    final code = room.code.length == 6 ? '${room.code.substring(0, 3)} ${room.code.substring(3)}' : room.code;
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(s.groupCode, style: groupText(size.pick(16, 14), alpha: 0.75)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(code, style: groupText(size.pick(48, 32), bold: true).copyWith(letterSpacing: 2, height: 1.15)),
        ),
        if (size.wide && link != null) Text(s.groupScan, style: groupText(size.pick(15, 13), alpha: 0.75)),
        if (size.wide && link != null && !PlatformDetection.isTV)
          Padding(
            padding: EdgeInsets.only(top: size.pick(12, 0)),
            child: GroupButton(size: size, quiet: true, icon: Icons.share_rounded, label: s.groupInvite, onPressed: () => unawaited(_invite(s))),
          ),
      ],
    );
    return Container(
      padding: EdgeInsets.symmetric(horizontal: size.pick(18, 16), vertical: size.pick(18, 12)),
      decoration: BoxDecoration(
        color: AppColorScheme.onBackground.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(size.pick(15, 16)),
      ),
      child: Row(
        spacing: size.pick(22, 12),
        children: [
          if (size.wide && link != null)
            Container(
              padding: EdgeInsets.all(size.pick(8, 0)),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size.pick(9, 0))),
              child: QrImageView(data: link.toString(), size: size.pick(132, 0), padding: EdgeInsets.zero),
            ),
          Expanded(child: texts),
          if (!size.wide && link != null) GroupButton(size: size, icon: Icons.share_rounded, label: s.groupInvite, onPressed: () => unawaited(_invite(s))),
        ],
      ),
    );
  }
}
