// FluxerPlayer: entrar en una sala con sus 6 números: con el mando en los
// números de la pantalla, o escribiendo. En el móvil se puede mandar a la tele.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming_page.dart';
import '../gaming/quiz/fluxer_quiz_widgets.dart';
import '../server_message/fluxer_server_message.dart';
import 'fluxer_group.dart';
import 'fluxer_group_room_screen.dart';
import 'fluxer_group_widgets.dart';

class FluxerGroupCodeScreen extends StatefulWidget {
  const FluxerGroupCodeScreen({super.key, this.code});

  static const route = '/fluxer/group/code';

  /// El de un enlace.
  final String? code;

  @override
  State<FluxerGroupCodeScreen> createState() => _FluxerGroupCodeScreenState();
}

class _FluxerGroupCodeScreenState extends State<FluxerGroupCodeScreen> {
  static const _length = 6;

  final _text = TextEditingController();
  final _field = FocusNode();
  GroupSummary? _room;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(_onText);
    final code = (widget.code ?? '').replaceAll(RegExp(r'\D'), '');
    if (code.length == _length) WidgetsBinding.instance.addPostFrameCallback((_) => _text.text = code);
  }

  @override
  void dispose() {
    _text.dispose();
    _field.dispose();
    super.dispose();
  }

  String _last = '';

  void _onText() {
    if (_text.text == _last) return;
    _last = _text.text;
    setState(() {
      _room = null;
      _error = null;
    });
    if (_last.length == _length) unawaited(_find(_last));
  }

  void _type(String digit) {
    if (_text.text.length < _length && !_busy) _text.text += digit;
  }

  void _erase() {
    if (_text.text.isNotEmpty && !_busy) _text.text = _text.text.substring(0, _text.text.length - 1);
  }

  Future<void> _find(String code) async {
    setState(() => _busy = true);
    try {
      final room = await FluxerGroup.find(code);
      if (!mounted) return;
      _field.unfocus();
      setState(() => _room = room);
    } catch (e) {
      if (mounted) setState(() => _error = FluxerStrings.of(context).groupError(GroupError.of(e).code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enter() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await FluxerGroup.join(code: _text.text);
      if (mounted) context.pushReplacement(FluxerGroupRoomScreen.route);
    } catch (e) {
      if (mounted) {
        groupFailed(context, e);
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _toTv() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final device = await pickGroupDevice(context);
      if (device == null || !mounted) return;
      await FluxerGroup.sendTo(device, _text.text);
      if (mounted) showFluxerServerMessage(text: FluxerStrings.of(context).groupSent(device.name));
    } catch (e) {
      if (mounted) groupFailed(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Los números de un teclado o del mando.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent || _room != null || _field.hasFocus) return KeyEventResult.ignored;
    final digit = event.character ?? '';
    if (RegExp(r'^\d$').hasMatch(digit)) {
      _type(digit);
      return KeyEventResult.handled;
    }
    final id = event.logicalKey.keyId - LogicalKeyboardKey.digit0.keyId;
    if (id >= 0 && id <= 9) {
      _type('$id');
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace && _text.text.isNotEmpty) {
      _erase();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: FluxerGamingPage(
        title: s.groupJoinCode,
        home: true,
        builder: (context, size) => size.wide ? _wide(s, size) : _narrow(s, size),
      ),
    );
  }

  Widget _wide(FluxerStrings s, FluxerPageSize size) {
    final room = _room;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: size.side, vertical: 16),
        child: Row(
          spacing: size.pick(70, 0),
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.groupWriteCode, style: groupText(size.pick(20, 15), alpha: 0.85)),
                  SizedBox(height: size.pick(22, 0)),
                  _boxes(size),
                  _message(size),
                  SizedBox(height: size.pick(22, 0)),
                  if (PlatformDetection.isTV) Text(s.groupLinkHint, style: groupText(size.pick(16, 13), alpha: 0.7)),
                ],
              ),
            ),
            SizedBox(width: size.pick(360, 0), child: room == null ? _pad(s, size) : _found(s, size, room)),
          ],
        ),
      ),
    );
  }

  Widget _narrow(FluxerStrings s, FluxerPageSize size) => ListView(
        padding: EdgeInsets.fromLTRB(size.side, 12, size.side, 24),
        children: [
          Text(s.groupWriteCode, style: groupText(15, alpha: 0.85)),
          const SizedBox(height: 14),
          Stack(
            children: [
              _boxes(size),
              // El teclado de números del móvil; también se puede pegar.
              Positioned.fill(
                child: Opacity(
                  opacity: 0,
                  child: TextField(
                    controller: _text,
                    focusNode: _field,
                    autofocus: widget.code == null,
                    keyboardType: TextInputType.number,
                    showCursor: false,
                    enableInteractiveSelection: true,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(_length)],
                  ),
                ),
              ),
            ],
          ),
          _message(size),
          if (_room case final room?) Padding(padding: const EdgeInsets.only(top: 22), child: _found(s, size, room)),
        ],
      );

  Widget _boxes(FluxerPageSize size) => FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: size.wide ? null : size.width - size.side * 2,
          child: Row(
            mainAxisSize: size.wide ? MainAxisSize.min : MainAxisSize.max,
            spacing: size.pick(12, 8),
            children: [
              for (var i = 0; i < _length; i++)
                if (size.wide) _digit(size, i) else Expanded(child: _digit(size, i)),
            ],
          ),
        ),
      );

  Widget _digit(FluxerPageSize size, int i) {
    final text = _text.text;
    return Container(
      width: size.wide ? size.pick(80, 0) : null,
      height: size.pick(100, 62),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Color.alphaBlend(AppColorScheme.onBackground.withValues(alpha: 0.07), AppColorScheme.background),
        borderRadius: BorderRadius.circular(size.pick(13, 12)),
        border: Border.all(color: i <= text.length - (text.length == _length ? 1 : 0) ? AppColorScheme.accent : AppColorScheme.onBackground.withValues(alpha: 0.2), width: 2.5),
      ),
      child: Text(i < text.length ? text[i] : '', style: groupText(size.pick(48, 30), bold: true)),
    );
  }

  Widget _message(FluxerPageSize size) => Padding(
        padding: EdgeInsets.only(top: size.pick(14, 12)),
        child: _error != null
            ? Text(_error!, style: groupText(size.pick(17, 14), bold: true).copyWith(color: GroupColors.loading))
            : _busy && _room == null
                ? const Align(alignment: Alignment.centerLeft, child: SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 3)))
                : const SizedBox.shrink(),
      );

  Widget _pad(FluxerStrings s, FluxerPageSize size) {
    Widget key(Widget child, VoidCallback onPressed, {bool autofocus = false, String? label}) => Expanded(
          child: Semantics(
            label: label,
            child: QuizPressable(
              autofocus: autofocus,
              onPressed: onPressed,
              builder: (focused, hovered) => Container(
                height: size.pick(74, 56),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: focused ? AppColorScheme.accent : Color.alphaBlend(AppColorScheme.onBackground.withValues(alpha: hovered ? 0.16 : 0.09), AppColorScheme.background),
                  borderRadius: BorderRadius.circular(size.pick(13, 12)),
                  border: Border.all(color: focused ? AppColorScheme.onBackground : Colors.transparent, width: 3),
                ),
                child: child,
              ),
            ),
          ),
        );
    Widget number(String n) => key(Text(n, style: groupText(size.pick(30, 24), bold: true)), () => _type(n), autofocus: n == '5');
    return Column(
      spacing: size.pick(12, 8),
      children: [
        for (final row in const ['123', '456', '789']) Row(spacing: size.pick(12, 8), children: [for (final n in row.split('')) number(n)]),
        Row(
          spacing: size.pick(12, 8),
          children: [
            const Spacer(),
            number('0'),
            key(Icon(Icons.backspace_outlined, size: size.pick(28, 22), color: AppColorScheme.onBackground), _erase, label: s.groupErase),
          ],
        ),
      ],
    );
  }

  Widget _found(FluxerStrings s, FluxerPageSize size, GroupSummary room) {
    final content = room.content;
    final phone = PlatformDetection.isMobile && !PlatformDetection.isTV;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupContentImage(content: content, radius: size.pick(15, 16)),
        SizedBox(height: size.pick(12, 14)),
        Text(room.name, style: groupText(size.pick(24, 20), bold: true)),
        if (content != null) Text([content.heading, ?content.subtitle(s)].join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis, style: groupText(size.pick(16, 15), alpha: 0.85)),
        Text('${s.groupHost(room.hostName)} · ${s.groupPeople(room.members, room.max)}', style: groupText(size.pick(15, 14), alpha: 0.7)),
        SizedBox(height: size.pick(18, 14)),
        GroupButton(size: size, autofocus: true, icon: phone ? Icons.smartphone_rounded : Icons.login_rounded, label: phone ? s.groupHere : s.groupEnter, busy: _busy, onPressed: _enter),
        const SizedBox(height: 10),
        if (phone) ...[
          GroupButton(size: size, quiet: true, icon: Icons.tv_rounded, label: s.groupOnTv, onPressed: _busy ? null : _toTv),
          const SizedBox(height: 10),
        ],
        if (size.wide) GroupButton(size: size, quiet: true, label: s.groupOtherCode, onPressed: _busy ? null : _text.clear),
      ],
    );
  }
}
