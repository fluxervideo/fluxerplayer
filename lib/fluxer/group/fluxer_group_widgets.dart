// FluxerPlayer: las piezas que comparten las pantallas de «Ver en grupo». El
// aspecto se cambia aquí.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_silo/server_silo.dart' show SiloRoomMember;

import '../../data/models/aggregated_item.dart';
import '../../l10n/current_app_localizations.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../ui/widgets/user_avatar_image.dart';
import '../../util/platform_detection.dart';
import '../../watch_party/silo_watch_party_manager.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming_page.dart';
import '../gaming/quiz/fluxer_quiz_widgets.dart';
import '../server_message/fluxer_server_message.dart';
import '../sound/fluxer_sounds.dart';
import 'fluxer_group.dart';

abstract final class GroupColors {
  static const waiting = Color(0xFF1F8A4C);
  static const playing = Color(0xFFD9263F);
  static const full = Color(0xFF3A465F);
  static const ready = Color(0xFF3ECF7C);
  static const loading = Color(0xFFF3B73E);
}

/// Las medidas, según la pantalla: [tv] con sitio, [phone] sin él.
extension GroupSize on FluxerPageSize {
  double pick(double tv, double phone) => wide ? tv * s : phone;
}

/// Con el dedo no hace falta foco, y su borde sobra.
bool get groupFocuses => PlatformDetection.isTV || !PlatformDetection.isMobile;

TextStyle groupText(double size, {bool bold = false, double alpha = 1}) => quizText(size, bold: bold, alpha: alpha);

Color get _box => Color.alphaBlend(AppColorScheme.onBackground.withValues(alpha: 0.07), AppColorScheme.background);

/// El borde de lo que tiene el foco: blanco sobre oscuro, negro sobre claro.
Border _ring(bool focused, {Color? color}) => Border.all(color: focused ? AppColorScheme.onBackground : color ?? AppColorScheme.onBackground.withValues(alpha: 0.12), width: focused ? 3 : 2);

void groupFailed(BuildContext context, Object error) {
  if (!context.mounted) return;
  showFluxerServerMessage(text: FluxerStrings.of(context).groupError(GroupError.of(error).code), sound: FluxerSound.error);
}

/// Por qué se ha acabado la sala, una vez.
void groupEndedNotice(SiloWatchPartyManager party) {
  final reason = party.endedReason;
  if (reason == null) return;
  showFluxerServerMessage(text: FluxerStrings.forLanguage(currentAppLocalizations().localeName).groupEnded(reason));
  // Fuera del aviso que estén dando ahora.
  scheduleMicrotask(party.clearEndedReason);
}

/// Una caja con icono, título y explicación: los dos botones grandes, privada o
/// pública, un interruptor… Sin [onPressed], solo enseña.
class GroupBox extends StatelessWidget {
  const GroupBox({
    super.key,
    required this.size,
    required this.title,
    this.text,
    this.icon,
    this.trailing,
    this.onPressed,
    this.filled = false,
    this.selected = false,
    this.big = false,
    this.autofocus = false,
  });

  final FluxerPageSize size;
  final String title;
  final String? text;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onPressed;

  /// Con el color del tema.
  final bool filled;
  final bool selected;
  final bool big;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final ink = filled ? AppColorScheme.onAccent : AppColorScheme.onBackground;
    Widget box(bool focused, bool hovered) => Container(
          padding: EdgeInsets.symmetric(horizontal: size.pick(big ? 25 : 19, big ? 16 : 14), vertical: size.pick(big ? 22 : 12, big ? 13 : 11)),
          decoration: BoxDecoration(
            color: filled
                ? AppColorScheme.accent
                : selected
                    ? Color.alphaBlend(AppColorScheme.accent.withValues(alpha: 0.18), AppColorScheme.background)
                    : Color.alphaBlend(AppColorScheme.onBackground.withValues(alpha: hovered ? 0.06 : 0), _box),
            borderRadius: BorderRadius.circular(size.pick(15, 14)),
            border: _ring(focused, color: filled || selected ? AppColorScheme.accent : null),
          ),
          child: Row(
            spacing: size.pick(big ? 18 : 15, 13),
            children: [
              if (icon != null) Icon(icon, size: size.pick(big ? 42 : 24, big ? 32 : 24), color: ink),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: groupText(size.pick(big ? 22 : 17, big ? 17 : 15), bold: true).copyWith(color: ink)),
                    if (text case final text?) Text(text, style: groupText(size.pick(big ? 16 : 14.5, 13)).copyWith(color: ink.withValues(alpha: 0.78))),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        );
    final onPressed = this.onPressed;
    return onPressed == null ? box(false, false) : QuizPressable(onPressed: onPressed, selected: selected ? true : null, autofocus: autofocus && groupFocuses, builder: box);
  }
}

class GroupSwitch extends StatelessWidget {
  const GroupSwitch({super.key, required this.size, required this.on});

  final FluxerPageSize size;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final h = size.pick(28, 27);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: h * 1.8,
      height: h,
      padding: EdgeInsets.all(h * 0.14),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: on ? AppColorScheme.accent : AppColorScheme.onBackground.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(h),
      ),
      child: AspectRatio(
        aspectRatio: 1,
        child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: on ? AppColorScheme.onAccent : Colors.white)),
      ),
    );
  }
}

/// El botón de la pantalla; [quiet], los de al lado. Null en [onPressed]: aún no.
class GroupButton extends StatelessWidget {
  const GroupButton({super.key, required this.size, required this.label, required this.onPressed, this.icon, this.quiet = false, this.autofocus = false, this.busy = false});

  final FluxerPageSize size;
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool quiet, autofocus, busy;

  @override
  Widget build(BuildContext context) {
    final ink = quiet ? AppColorScheme.onBackground : AppColorScheme.onAccent;
    final text = size.pick(19, 16);
    return QuizPressable(
      onPressed: busy ? null : onPressed,
      autofocus: autofocus && groupFocuses,
      builder: (focused, hovered) => Container(
        padding: EdgeInsets.symmetric(horizontal: size.pick(28, 18), vertical: size.pick(13, 12)),
        decoration: BoxDecoration(
          color: quiet ? Color.alphaBlend(AppColorScheme.onBackground.withValues(alpha: hovered ? 0.1 : 0.05), _box) : Color.lerp(AppColorScheme.accent, Colors.white, hovered ? 0.1 : 0),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: focused ? AppColorScheme.onBackground : Colors.transparent, width: 3),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 8,
          children: [
            if (busy)
              SizedBox.square(dimension: text, child: CircularProgressIndicator(strokeWidth: 2, color: ink))
            else if (icon != null)
              Icon(icon, size: text * 1.3, color: ink),
            Flexible(
              child: Text(label, textAlign: TextAlign.center, style: groupText(text, bold: true).copyWith(color: ink)),
            ),
          ],
        ),
      ),
    );
  }
}

/// La imagen de un título, y su hueco si no la tiene o aún no se sabe.
class GroupImage extends StatelessWidget {
  const GroupImage({super.key, required this.item, required this.radius, this.ratio = 490 / 219});

  final AggregatedItem? item;
  final double radius;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    final url = item == null ? null : FluxerGroup.imageOf(item!);
    final empty = ColoredBox(
      color: _box,
      child: Center(child: Icon(Icons.movie_outlined, size: 40, color: AppColorScheme.onBackground.withValues(alpha: 0.3))),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(
        aspectRatio: ratio,
        child: url == null ? empty : BoundedNetworkImage(imageUrl: url, maxWidth: 1280, alignment: const Alignment(0, -0.5), errorBuilder: (_, _, _) => empty),
      ),
    );
  }
}

/// La imagen de lo que se ve en una sala, leída una vez.
class GroupContentImage extends StatefulWidget {
  const GroupContentImage({super.key, required this.content, required this.radius});

  final GroupContent? content;
  final double radius;

  @override
  State<GroupContentImage> createState() => _GroupContentImageState();
}

class _GroupContentImageState extends State<GroupContentImage> {
  late Future<AggregatedItem?> _item = _read();

  Future<AggregatedItem?> _read() => switch (widget.content) {
        final content? => FluxerGroup.item(content),
        null => Future.value(null),
      };

  @override
  void didUpdateWidget(GroupContentImage old) {
    super.didUpdateWidget(old);
    if (old.content?.itemId != widget.content?.itemId) _item = _read();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _item,
        builder: (context, item) => GroupImage(item: item.data, radius: widget.radius),
      );
}

class GroupAvatar extends StatelessWidget {
  const GroupAvatar({super.key, required this.member, required this.size});

  final SiloRoomMember member;
  final double size;

  @override
  Widget build(BuildContext context) {
    const colors = [Color(0xFF7038CC), Color(0xFF1E6FD9), Color(0xFFC23A72), Color(0xFF1F8A4C), Color(0xFFC75A0C)];
    final name = member.displayName;
    return UserAvatarImage(
      url: FluxerGroup.manager?.avatarUrlFor(member.profileId),
      size: size,
      fallback: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: colors[name.hashCode.abs() % colors.length]),
        child: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: TextStyle(color: Colors.white, fontSize: size * 0.44, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// Quién está en la sala, y cómo va. El anfitrión puede pulsar a los demás.
class GroupMembers extends StatelessWidget {
  const GroupMembers({super.key, required this.size});

  final FluxerPageSize size;

  Future<void> _manage(BuildContext context, SiloRoomMember member) async {
    final s = FluxerStrings.of(context);
    final action = await showGroupActions<bool>(context, title: member.displayName, actions: [
      (true, Icons.workspace_premium_rounded, s.groupMakeHost),
      (false, Icons.person_remove_alt_1_rounded, s.groupRemove),
    ]);
    final party = FluxerGroup.manager;
    if (action == null || party == null) return;
    final done = action ? await party.makeHost(member.profileId) : await party.removeMember(member.profileId);
    if (!done && context.mounted) groupFailed(context, GroupError(party.errorCode));
  }

  @override
  Widget build(BuildContext context) {
    final room = FluxerGroup.room;
    if (room == null) return const SizedBox.shrink();
    final s = FluxerStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: size.pick(9, 8),
      children: [
        for (final m in room.members)
          _row(
            m,
            s.groupStatus(host: m.isHost, connected: m.connected, playing: room.isPlaying, status: m.status),
            onPressed: room.isHost && !m.isSelf ? () => _manage(context, m) : null,
          ),
      ],
    );
  }

  Widget _row(SiloRoomMember m, String status, {VoidCallback? onPressed}) {
    final ready = m.connected && m.status != 'joining' && m.status != 'catching_up' && m.status != 'not_watching';
    Widget row(bool focused, bool hovered) => Container(
          padding: EdgeInsets.symmetric(horizontal: size.pick(15, 14), vertical: size.pick(7, 7)),
          decoration: BoxDecoration(
            color: Color.alphaBlend(AppColorScheme.onBackground.withValues(alpha: hovered ? 0.06 : 0), _box),
            borderRadius: BorderRadius.circular(size.pick(13, 14)),
            border: _ring(focused),
          ),
          child: Opacity(
            opacity: m.connected ? 1 : 0.5,
            child: Row(
              spacing: size.pick(14, 12),
              children: [
                GroupAvatar(member: m, size: size.pick(42, 38)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: groupText(size.pick(17, 15), bold: true)),
                      Text(status, maxLines: 1, overflow: TextOverflow.ellipsis, style: groupText(size.pick(14, 13), alpha: 0.72)),
                    ],
                  ),
                ),
                Icon(
                  ready ? Icons.check_circle : Icons.hourglass_top,
                  size: size.pick(23, 21),
                  color: ready ? GroupColors.ready : GroupColors.loading,
                ),
              ],
            ),
          ),
        );
    return onPressed == null ? row(false, false) : QuizPressable(key: ValueKey(m.profileId), onPressed: onPressed, builder: row);
  }
}

/// Elegir qué hacer, con el foco en lo primero. Null si se cierra.
Future<T?> showGroupActions<T>(BuildContext context, {required String title, String? text, required List<(T, IconData, String)> actions}) => showFocusRestoringDialog<T>(
      context: context,
      builder: (context) {
        final ink = AppColorScheme.onSurface;
        return Dialog(
          backgroundColor: AppColorScheme.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 2, 24, 10),
                    child: Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: ink)),
                  ),
                  if (text != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                      child: Text(text, style: TextStyle(fontSize: 15, color: ink.withValues(alpha: 0.75))),
                    ),
                  for (final (i, (value, icon, label)) in actions.indexed)
                    InkWell(
                      autofocus: i == 0,
                      onTap: () => Navigator.of(context).pop(value),
                      focusColor: AppColorScheme.accent.withValues(alpha: 0.3),
                      hoverColor: AppColorScheme.accent.withValues(alpha: 0.2),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
                        child: Row(
                          spacing: 14,
                          children: [
                            Icon(icon, size: 22, color: ink),
                            Expanded(child: Text(label, style: TextStyle(fontSize: 16, color: ink))),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );

/// Elegir en qué aparato suyo seguir. Null si no hay ninguno o se cierra.
Future<GroupDevice?> pickGroupDevice(BuildContext context) async {
  final s = FluxerStrings.of(context);
  final List<GroupDevice> devices;
  try {
    devices = await FluxerGroup.devices();
  } catch (e) {
    if (context.mounted) groupFailed(context, e);
    return null;
  }
  if (!context.mounted) return null;
  if (devices.isEmpty) {
    showFluxerServerMessage(text: s.groupNoTv);
    return null;
  }
  if (devices.length == 1) return devices.single;
  return showGroupActions<GroupDevice>(context, title: s.groupWhichTv, actions: [for (final d in devices) (d, Icons.tv_rounded, d.name)]);
}
