// FluxerPlayer: crear una sala de «Ver en grupo»: qué se ve, cómo se llama y
// quién puede entrar.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../data/models/aggregated_item.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming_page.dart';
import '../platforms/fluxer_platform_dialogs.dart';
import 'fluxer_group.dart';
import 'fluxer_group_pick_screen.dart';
import 'fluxer_group_room_screen.dart';
import 'fluxer_group_widgets.dart';

class FluxerGroupNewScreen extends StatefulWidget {
  const FluxerGroupNewScreen({super.key, this.itemId, this.serverId});

  static const route = '/fluxer/group/new';

  static String routeFor(AggregatedItem item) => '$route?item=${Uri.encodeQueryComponent(item.id)}&server=${Uri.encodeQueryComponent(item.serverId)}';

  /// Desde la ficha de un título. Sin él, se elige primero.
  final String? itemId;
  final String? serverId;

  @override
  State<FluxerGroupNewScreen> createState() => _FluxerGroupNewScreenState();
}

class _FluxerGroupNewScreenState extends State<FluxerGroupNewScreen> {
  AggregatedItem? _item;
  String _name = '';
  bool _public = false;
  bool _othersPause = false;
  bool _busy = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(widget.itemId == null ? _pick() : _load()));
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final url = FluxerGroup.serverUrl(widget.serverId ?? '');
    final item = url == null ? null : await FluxerGroup.item(GroupContent(serverUrl: url, itemId: widget.itemId!, title: ''));
    final playable = item == null ? null : await FluxerGroup.playable(item);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _item = playable;
    });
    if (playable == null) groupFailed(context, GroupError(item == null ? null : 'no_episode'));
  }

  Future<void> _pick() async {
    final item = await pickGroupTitle(context);
    if (!mounted) return;
    if (item != null) {
      setState(() => _item = item);
    } else if (_item == null) {
      // Sin elegir nada, de vuelta.
      Navigator.of(context).canPop() ? Navigator.of(context).pop() : context.go('/home');
    }
  }

  Future<void> _rename(FluxerStrings s) async {
    final name = await showFluxerTextInput(context, title: s.groupName, text: _name, action: s.groupSave, maxLength: 50);
    if (name != null && mounted) setState(() => _name = name);
  }

  Future<void> _create() async {
    final item = _item;
    if (item == null || _busy) return;
    setState(() => _busy = true);
    try {
      await FluxerGroup.create(name: _name, public: _public, othersPause: _othersPause, content: GroupContent.ofItem(item));
      if (mounted) context.pushReplacement(FluxerGroupRoomScreen.route);
    } catch (e) {
      if (!mounted) return;
      groupFailed(context, e);
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return FluxerGamingPage(
      title: s.groupCreate,
      home: true,
      ready: !_loading,
      builder: (context, size) {
        if (_loading) return const Center(child: CircularProgressIndicator());
        final image = GroupImage(item: _item, radius: size.pick(15, 16));
        final options = _options(s, size);
        if (!size.wide) {
          return ListView(
            padding: EdgeInsets.fromLTRB(size.side, 10, size.side, 24),
            children: [image, const SizedBox(height: 14), ...options],
          );
        }
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(size.side, size.pick(26, 0), size.side, 24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: size.pick(52, 0),
            children: [
              Expanded(flex: 46, child: image),
              Expanded(flex: 54, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: options)),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _options(FluxerStrings s, FluxerPageSize size) {
    final item = _item;
    final content = item == null ? null : GroupContent.ofItem(item);
    final gap = SizedBox(height: size.pick(11, 10));
    final ink = AppColorScheme.onBackground;
    Widget radio(bool on) => Icon(on ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: size.pick(23, 22), color: on ? AppColorScheme.accent : ink.withValues(alpha: 0.6));
    return [
      Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(content?.heading ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: groupText(size.pick(27, 20), bold: true)),
                Text(content?.subtitle(s) ?? '${item?.rawData['ProductionYear'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: groupText(size.pick(17, 15), alpha: 0.72)),
              ],
            ),
          ),
          GroupButton(size: size, quiet: true, label: s.groupChange, onPressed: _pick),
        ],
      ),
      SizedBox(height: size.pick(16, 12)),
      GroupBox(
        size: size,
        title: _name.isEmpty ? s.groupNameNone : _name,
        text: s.groupName,
        trailing: Icon(Icons.edit_outlined, size: size.pick(23, 20), color: ink),
        onPressed: () => unawaited(_rename(s)),
      ),
      if (FluxerGroup.canCreatePublic) ...[
        Padding(
          padding: EdgeInsets.only(top: size.pick(18, 18), bottom: size.pick(10, 10)),
          child: Text(s.groupWho, style: groupText(size.pick(19, 18), bold: true)),
        ),
        GroupBox(size: size, icon: Icons.lock_outline_rounded, title: s.groupPrivate, text: s.groupPrivateHint, selected: !_public, trailing: radio(!_public), onPressed: () => setState(() => _public = false)),
        gap,
        GroupBox(size: size, icon: Icons.public_rounded, title: s.groupPublic, text: s.groupPublicHint, selected: _public, trailing: radio(_public), onPressed: () => setState(() => _public = true)),
      ] else ...[
        gap,
        GroupBox(size: size, icon: Icons.lock_outline_rounded, title: s.groupPrivateRoom, text: s.groupPrivateHint),
      ],
      SizedBox(height: size.pick(16, 10)),
      GroupBox(
        size: size,
        title: s.groupOthersPause,
        text: s.groupOthersPauseHint,
        selected: false,
        trailing: GroupSwitch(size: size, on: _othersPause),
        onPressed: () => setState(() => _othersPause = !_othersPause),
      ),
      SizedBox(height: size.pick(20, 14)),
      Align(
        alignment: size.wide ? Alignment.centerLeft : Alignment.center,
        child: SizedBox(
          width: size.wide ? null : double.infinity,
          child: GroupButton(key: ValueKey(item?.id), size: size, autofocus: true, label: s.groupCreate, busy: _busy, onPressed: item == null ? null : _create),
        ),
      ),
    ];
  }
}
