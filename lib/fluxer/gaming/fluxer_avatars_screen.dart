// FluxerPlayer: «Mis avatares» del modo Gaming: una fila por pack. En pantallas
// anchas, al lado el elegido; en el móvil, el elegido se abre desde abajo.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:moonfin_design/moonfin_design.dart';

import '../../ui/widgets/offline_aware_image.dart';
import '../../ui/widgets/overlay_sheet.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../app_login/fluxer_profile_panel.dart' show fluxerSheetColor;
import '../fluxer_strings.dart';
import '../widgets/fluxer_wizard_button.dart';
import 'fluxer_gaming_page.dart';
import 'fluxer_rewards.dart';
import 'fluxer_rewards_loader.dart';
import 'quiz/fluxer_quiz_widgets.dart' show QuizChoice;

enum _Show { all, owned, pending, secret }

/// Los que le faltan que se ven de cada pack antes de resumir.
const _missingShown = 2;

const _secretColors = [Color(0xFF8B5CF6), Color(0xFF4C1D95)];

class FluxerAvatarsScreen extends StatefulWidget {
  const FluxerAvatarsScreen({super.key, this.selected});

  /// Desde «Recompensas»: se abre con este a la vista, y se vuelve allí.
  final int? selected;

  static const route = '/fluxer/achievements/avatars';

  @override
  State<FluxerAvatarsScreen> createState() => _FluxerAvatarsScreenState();
}

class _FluxerAvatarsScreenState extends State<FluxerAvatarsScreen> with FluxerRewardsLoader {
  final _wearFocus = FocusNode(debugLabel: 'FluxerAvatarWear');

  _Show _show = _Show.all;
  late int? _selected = widget.selected;
  final _rowsScroll = ScrollController();
  bool _shownSelected = false;

  /// Los packs con todo lo que falta a la vista, y por cuál sigue el foco al abrirlos.
  final _opened = <String>{};
  late int? _focusNext = widget.selected;

  /// El avatar desde el que se fue al botón, para volver a él.
  FocusNode? _cameFrom;

  @override
  void dispose() {
    _wearFocus.dispose();
    _rowsScroll.dispose();
    super.dispose();
  }

  bool _matches(FluxerRewardAvatar a) => switch (_show) {
    _Show.all => true,
    _Show.owned => a.owned,
    _Show.pending => !a.owned && !a.secret,
    _Show.secret => a.secret,
  };

  /// La primera vez con datos, baja hasta el pack del que se pidió ver; en el
  /// móvil, además, lo abre.
  void _showSelected(int row, int rows, FluxerRewardAvatar avatar, String pack, bool wide) {
    if (_shownSelected) return;
    _shownSelected = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_rowsScroll.hasClients) {
        // Todas las filas miden lo mismo.
        final p = _rowsScroll.position;
        _rowsScroll.jumpTo(((p.maxScrollExtent + p.viewportDimension) * row / rows).clamp(0.0, p.maxScrollExtent));
      }
      if (!wide) unawaited(_openSheet(avatar, pack));
    });
  }

  Future<void> _wear(FluxerRewardAvatar avatar) {
    final worn = rewards?.equipped.avatarId == avatar.id;
    return equipReward({'avatar_id': worn ? null : avatar.id}, picture: true);
  }

  Future<void> _openSheet(FluxerRewardAvatar avatar, String pack) async {
    final worn = rewards?.equipped.avatarId == avatar.id;
    final wear = await showFocusRestoringModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: fluxerSheetColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _AvatarInfo(avatar, pack: pack, size: 150),
            if (avatar.owned) ...[const SizedBox(height: 20), _WearButton(worn: worn, onPressed: () => Navigator.pop(context, true))],
          ],
        ),
      ),
    );
    if (wear == true && mounted) await _wear(avatar);
  }

  @override
  Widget build(BuildContext context) {
    final data = rewards;
    final s = FluxerStrings.of(context);
    final all = [
      if (data != null)
        for (final p in data.packs) ...p.avatars,
    ];
    final owned = all.where((a) => a.owned).length;
    return FluxerGamingPage(
      title: s.myAvatars,
      onBack: widget.selected == null ? null : () => Navigator.of(context).pop(),
      ready: data != null || rewardsFailed,
      trailing: data == null
          ? null
          : (size) => FluxerGamingCount(
              label: data.syncing ? s.rewardsSyncing : s.rewardsCount(owned, all.length),
              part: data.syncing || all.isEmpty ? null : owned / all.length,
              scale: size.s,
            ),
      builder: (context, size) => data == null ? rewardsWaiting(s) : _content(data, s, all, size),
    );
  }

  /// Los que tiene, los que le faltan y los secretos. En «Todos», si le faltan
  /// más de dos, los demás se resumen en [hidden] hasta abrirlos.
  ({List<FluxerRewardAvatar> avatars, int hidden}) _rowOf(String pack, List<FluxerRewardAvatar> avatars) {
    final row = [...avatars.where((a) => a.owned), ...avatars.where((a) => !a.owned && !a.secret), ...avatars.where((a) => a.secret)];
    final missing = avatars.where((a) => !a.owned).length;
    if (_show != _Show.all || missing <= _missingShown || _opened.contains(pack)) {
      return (avatars: [...row.where(_matches)], hidden: 0);
    }
    final hidden = missing - _missingShown;
    return (avatars: row.sublist(0, row.length - hidden), hidden: hidden);
  }

  Widget _content(FluxerRewardsData data, FluxerStrings s, List<FluxerRewardAvatar> all, FluxerPageSize size) {
    final wide = size.wide;
    final k = size.s;
    if (_show == _Show.secret && !all.any((a) => a.secret)) _show = _Show.all;
    final rows = [for (final p in data.packs) (pack: p, row: _rowOf(p.name, p.avatars))]
      ..removeWhere((r) => r.row.avatars.isEmpty);

    final shown = [for (final r in rows) ...r.row.avatars.map((a) => (avatar: a, pack: r.pack.name))];
    final wanted = _selected ?? data.equipped.avatarId;
    final selected = shown.where((e) => e.avatar.id == wanted).firstOrNull ?? shown.firstOrNull;
    final circle = wide ? 88 * k : 76.0;
    final gap = wide ? 10 * k : 12.0;
    if (widget.selected != null && selected != null && selected.avatar.id == widget.selected) {
      final row = rows.indexWhere((r) => r.row.avatars.contains(selected.avatar));
      _showSelected(row, rows.length, selected.avatar, selected.pack, wide);
    }

    final tabs = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(size.side, 10 * k, size.side, 6 * k),
      child: Row(
        spacing: 8,
        children: [
          for (final (show, label) in [
            (_Show.all, s.avatarsAll),
            (_Show.owned, s.avatarsOwned),
            (_Show.pending, s.avatarsPending),
            if (all.any((a) => a.secret)) (_Show.secret, s.avatarsSecret),
          ])
            QuizChoice(label: label, selected: _show == show, onPressed: () => setState(() => _show = show)),
        ],
      ),
    );

    final list = rows.isEmpty
        ? Padding(
            padding: EdgeInsets.fromLTRB(size.side, 24, size.side, 0),
            child: Text(s.avatarsNone, style: _text(15, alpha: 0.7)),
          )
        : ListView.builder(
            controller: _rowsScroll,
            // Con el mando hay que tener hecha la fila a la que se baja.
            scrollCacheExtent: const ScrollCacheExtent.pixels(500),
            padding: EdgeInsets.only(bottom: 40 * k),
            itemCount: rows.length,
            itemBuilder: (context, r) {
              final (:pack, :row) = rows[r];
              final last = row.avatars.length - 1;
              return _PackRow(
                key: ValueKey('pack-${pack.name}'),
                name: pack.name,
                count: pack.count,
                description: pack.description,
                size: size,
                height: circle + (wide ? 0 : 20),
                gap: gap,
                initialOffset: math.max(0, row.avatars.indexWhere((a) => a.id == widget.selected) - 2) * (circle + gap),
                itemCount: row.avatars.length + (row.hidden > 0 ? 1 : 0),
                itemBuilder: (context, i) {
                  if (i > last) {
                    return _MoreCard(
                      label: s.avatarsMore(row.hidden),
                      size: circle,
                      onRight: wide ? _toButton : null,
                      onPressed: () => setState(() {
                        _opened.add(pack.name);
                        _focusNext = _rowOf(pack.name, pack.avatars).avatars[last + 1].id;
                      }),
                    );
                  }
                  final avatar = row.avatars[i];
                  final worn = data.equipped.avatarId == avatar.id;
                  return SizedBox(
                    width: circle,
                    child: _AvatarTile(
                      key: ValueKey('avatar-${avatar.id}'),
                      avatar,
                      worn: worn,
                      selected: wide && selected?.avatar.id == avatar.id,
                      label: !wide,
                      autofocus: PlatformDetection.isTV && r == 0 && i == 0,
                      focusNow: avatar.id == _focusNext,
                      onFocus: () => setState(() {
                        _focusNext = null;
                        _selected = avatar.id;
                      }),
                      // Con el mando, OK se lo pone; si ya lo lleva, va al botón.
                      onActivate: () {
                        if (!wide) {
                          unawaited(_openSheet(avatar, pack.name));
                        } else if (worn) {
                          _toButton();
                        } else if (avatar.owned) {
                          unawaited(_wear(avatar));
                        }
                      },
                      onTap: () => wide ? setState(() => _selected = avatar.id) : unawaited(_openSheet(avatar, pack.name)),
                      onRight: wide && i == last && row.hidden == 0 ? _toButton : null,
                    ),
                  );
                },
              );
            },
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tabs,
        Expanded(
          child: !wide
              ? list
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: list),
                    Padding(
                      padding: EdgeInsets.fromLTRB(20 * k, 10 * k, size.side, 24 * k),
                      child: SizedBox(width: 274 * k, child: selected == null ? null : _panel(data, selected.avatar, selected.pack, k)),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  void _toButton() {
    final from = FocusManager.instance.primaryFocus;
    if (_wearFocus.context == null) return;
    _cameFrom = from;
    _wearFocus.requestFocus();
  }

  Widget _panel(FluxerRewardsData data, FluxerRewardAvatar avatar, String pack, double k) {
    final tint = avatar.secret ? _secretColors.first : AppColorScheme.accent;
    return Container(
      decoration: BoxDecoration(
        borderRadius: AppRadius.circular(16 * k),
        border: Border.all(color: tint.withValues(alpha: 0.4)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.alphaBlend(tint.withValues(alpha: 0.32), AppColorScheme.background),
            Color.alphaBlend(tint.withValues(alpha: 0.07), AppColorScheme.background),
          ],
          stops: const [0, 0.6],
        ),
      ),
      padding: EdgeInsets.all(16 * k),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: _AvatarInfo(avatar, pack: pack, size: 176 * k, scale: k),
            ),
          ),
          if (avatar.owned) ...[
            SizedBox(height: 14 * k),
            Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: (_, event) {
                if (!event.isActionable || !event.logicalKey.isLeftKey) return KeyEventResult.ignored;
                final from = _cameFrom;
                if (from?.context == null) return KeyEventResult.ignored;
                from!.requestFocus();
                return KeyEventResult.handled;
              },
              child: _WearButton(focusNode: _wearFocus, worn: data.equipped.avatarId == avatar.id, onPressed: () => unawaited(_wear(avatar))),
            ),
          ],
        ],
      ),
    );
  }
}

TextStyle _text(double size, {FontWeight weight = FontWeight.w400, double alpha = 1}) => TextStyle(
  color: AppColorScheme.onBackground.withValues(alpha: alpha),
  fontSize: size,
  fontWeight: weight,
);

class _WearButton extends StatelessWidget {
  const _WearButton({required this.worn, required this.onPressed, this.focusNode});

  final bool worn;
  final VoidCallback onPressed;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return FluxerWizardButton(focusNode: focusNode, label: worn ? s.avatarTakeOff : s.avatarWear, filled: !worn, expand: true, onPressed: onPressed);
  }
}

/// Un pack: su nombre con la línea y los avatares, que se mueven de lado.
class _PackRow extends StatefulWidget {
  const _PackRow({
    super.key,
    required this.name,
    required this.count,
    required this.description,
    required this.size,
    required this.height,
    required this.gap,
    required this.initialOffset,
    required this.itemCount,
    required this.itemBuilder,
  });

  final String name, count;
  final String? description;
  final FluxerPageSize size;
  final double height, gap;

  /// Por dónde empieza, de lado.
  final double initialOffset;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  State<_PackRow> createState() => _PackRowState();
}

class _PackRowState extends State<_PackRow> {
  late final _scroll = ScrollController(initialScrollOffset: widget.initialOffset);
  bool _before = false, _after = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool _onMetrics(ScrollMetrics m) {
    final before = m.extentBefore > 1, after = m.extentAfter > 1;
    if (before != _before || after != _after) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _before = before;
          _after = after;
        });
      });
    }
    return false;
  }

  void _move(int by) {
    final p = _scroll.position;
    unawaited(
      _scroll.animateTo(
        (p.pixels + by * p.viewportDimension * 0.8).clamp(0.0, p.maxScrollExtent),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.size.s;
    final wide = widget.size.wide;
    final side = widget.size.side;
    final description = widget.description ?? '';
    // Para que no se corte el brillo del que tiene el foco.
    final pad = 8 * k;
    Widget arrow(IconData icon, int by) => Center(
      child: ExcludeFocus(
        child: IconButton(
          onPressed: () => _move(by),
          iconSize: 26 * k,
          style: IconButton.styleFrom(
            backgroundColor: AppColorScheme.background.withValues(alpha: 0.75),
            foregroundColor: AppColorScheme.onBackground,
          ),
          icon: Icon(icon),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(side, 6 * k, wide ? 0 : side, 0),
          child: LayoutBuilder(
            builder: (context, box) => Row(
              spacing: 10 * k,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * 0.8),
                  child: Text.rich(
                    TextSpan(
                      text: widget.name,
                      style: _text(math.max(14, 19 * k), weight: FontWeight.w700),
                      children: [
                        TextSpan(text: '   ${widget.count}', style: _text(math.max(12, 14 * k), alpha: 0.75)),
                        if (wide && description.isNotEmpty) TextSpan(text: '   $description', style: _text(math.max(12, 13 * k), alpha: 0.55)),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Expanded(child: Divider(height: 1, color: AppColorScheme.onBackground.withValues(alpha: 0.25))),
              ],
            ),
          ),
        ),
        SizedBox(
          height: widget.height + pad * 2,
          child: Stack(
            children: [
              NotificationListener<ScrollMetricsNotification>(
                onNotification: (n) => _onMetrics(n.metrics),
                child: NotificationListener<ScrollUpdateNotification>(
                  onNotification: (n) => _onMetrics(n.metrics),
                  child: ListView.separated(
                    controller: _scroll,
                    scrollDirection: Axis.horizontal,
                    scrollCacheExtent: const ScrollCacheExtent.pixels(400),
                    padding: EdgeInsets.fromLTRB(side, pad, wide ? pad : side, pad),
                    itemCount: widget.itemCount,
                    separatorBuilder: (_, _) => SizedBox(width: widget.gap),
                    itemBuilder: widget.itemBuilder,
                  ),
                ),
              ),
              if (wide && _before) Positioned(left: 0, top: 0, bottom: 0, child: arrow(Icons.chevron_left_rounded, -1)),
              if (wide && _after) Positioned(right: 0, top: 0, bottom: 0, child: arrow(Icons.chevron_right_rounded, 1)),
            ],
          ),
        ),
      ],
    );
  }
}

/// «6 avatares más sin conseguir»: al pulsarlo salen.
class _MoreCard extends StatefulWidget {
  const _MoreCard({required this.label, required this.size, required this.onPressed, required this.onRight});

  final String label;
  final double size;
  final VoidCallback onPressed;
  final VoidCallback? onRight;

  @override
  State<_MoreCard> createState() => _MoreCardState();
}

class _MoreCardState extends State<_MoreCard> {
  bool _focused = false;
  bool _hovered = false;

  /// Con el mando o con el ratón, se ve igual.
  bool get _lit => _focused || _hovered;

  @override
  Widget build(BuildContext context) {
    final accent = AppColorScheme.accent;
    final text = math.max(13.0, widget.size * 0.17);
    return Focus(
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        if (focused) unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 200)));
      },
      onKeyEvent: (_, event) {
        if (isActivateKey(event)) {
          widget.onPressed();
          return KeyEventResult.handled;
        }
        final onRight = widget.onRight;
        if (onRight == null || !event.isActionable || !event.logicalKey.isRightKey) return KeyEventResult.ignored;
        onRight();
        return KeyEventResult.handled;
      },
      child: Semantics(
        button: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTap: widget.onPressed,
            child: Align(
              alignment: Alignment.topLeft,
              heightFactor: 1,
              child: Container(
                height: widget.size * 0.7,
                margin: EdgeInsets.only(top: widget.size * 0.15, left: 4),
                padding: EdgeInsets.symmetric(horizontal: text * 1.1),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(accent.withValues(alpha: _lit ? 0.25 : 0.1), AppColorScheme.background),
                  borderRadius: AppRadius.circular(widget.size * 0.14),
                  border: Border.all(
                    color: accent.withValues(alpha: _lit ? 1 : 0.35),
                    width: _lit ? 2.5 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: text * 0.7,
                  children: [
                    Text(widget.label, style: _text(text, weight: FontWeight.w600)),
                    Icon(Icons.chevron_right_rounded, size: text * 1.6, color: AppColorScheme.onBackground),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lo que se cuenta de un avatar, al lado de las filas o desde abajo.
class _AvatarInfo extends StatelessWidget {
  const _AvatarInfo(this.avatar, {required this.pack, required this.size, this.scale = 1});

  final FluxerRewardAvatar avatar;
  final String pack;
  final double size, scale;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final earnedAt = avatar.earnedAt;
    final how = switch (avatar) {
      _ when avatar.secret => s.secretAchievementHint,
      _ when !avatar.owned => avatar.how ?? s.rewardNotByWatching,
      _ when avatar.source == 'gift' => s.avatarFromGift,
      _ when avatar.source == 'admin' => s.avatarFromFluxer,
      _ => avatar.how,
    };
    final small = math.max(12.0, 14 * scale);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(child: _AvatarImage(avatar, size: size)),
        SizedBox(height: 12 * scale),
        Text(avatar.secret ? s.avatarSecret : avatar.name, style: _text(22 * scale, weight: FontWeight.w800)),
        SizedBox(height: 2 * scale),
        Text(s.avatarPack(pack), style: _text(small, alpha: 0.8)),
        if (how != null) ...[
          Divider(height: 22 * scale, color: AppColorScheme.onBackground.withValues(alpha: 0.3)),
          if (!avatar.secret)
            Text(avatar.owned ? s.avatarHowEarned : s.avatarHowToEarn, style: _text(math.max(12.5, 15 * scale), weight: FontWeight.w700)),
          SizedBox(height: 2 * scale),
          Text(how, style: _text(small, alpha: 0.9)),
        ],
        if (avatar.owned && earnedAt != null) ...[
          SizedBox(height: 8 * scale),
          Row(
            spacing: 8,
            children: [
              Icon(Icons.calendar_month_outlined, size: small * 1.3, color: AppColorScheme.onBackground.withValues(alpha: 0.8)),
              Text(MaterialLocalizations.of(context).formatShortDate(earnedAt), style: _text(small, alpha: 0.8)),
            ],
          ),
        ],
        if (!avatar.owned && avatar.progress != null) ...[SizedBox(height: 12 * scale), FluxerRewardProgress(avatar)],
      ],
    );
  }
}

class _AvatarTile extends StatefulWidget {
  const _AvatarTile(
    this.avatar, {
    super.key,
    required this.worn,
    required this.selected,
    required this.label,
    required this.autofocus,
    required this.focusNow,
    required this.onFocus,
    required this.onActivate,
    required this.onTap,
    required this.onRight,
  });

  final FluxerRewardAvatar avatar;
  final bool worn, selected, autofocus;

  /// Coge el foco al aparecer: el primero de los que se abren.
  final bool focusNow;

  /// Con el nombre debajo.
  final bool label;
  final VoidCallback onFocus, onActivate, onTap;

  /// A la derecha del último.
  final VoidCallback? onRight;

  @override
  State<_AvatarTile> createState() => _AvatarTileState();
}

class _AvatarTileState extends State<_AvatarTile> {
  final _node = FocusNode(debugLabel: 'FluxerAvatar');
  bool _focused = false;
  bool _hovered = false;

  /// Con el mando o con el ratón, se ve igual.
  bool get _lit => _focused || _hovered;

  @override
  void initState() {
    super.initState();
    if (!widget.focusNow) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _node.requestFocus();
    });
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (isActivateKey(event)) {
      widget.onActivate();
      return KeyEventResult.handled;
    }
    final onRight = widget.onRight;
    if (onRight != null && event.isActionable && event.logicalKey.isRightKey) {
      onRight();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final avatar = widget.avatar;
    final s = FluxerStrings.of(context);
    final name = avatar.secret ? s.avatarSecret : avatar.name;
    final accent = AppColorScheme.accent;
    final circle = AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, size) {
          final badge = math.max(20.0, size.maxWidth * 0.26);
          return Stack(
            clipBehavior: Clip.none,
            fit: StackFit.expand,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    width: 3,
                    color: _lit
                        ? accent
                        : widget.selected
                        ? accent.withValues(alpha: 0.55)
                        : Colors.transparent,
                  ),
                  boxShadow: [if (_lit) BoxShadow(color: accent.withValues(alpha: 0.55), blurRadius: 16, spreadRadius: 1)],
                ),
                child: _AvatarImage(avatar),
              ),
              if (widget.worn)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: _Mark(Icons.check_rounded, size: badge, color: accent, iconColor: AppColorScheme.onAccent),
                )
              else if (!avatar.owned && !avatar.secret)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: _Mark(Icons.lock_rounded, size: badge, color: AppColorScheme.surfaceVariant, iconColor: AppColorScheme.onSurface),
                ),
              if (avatar.isNew)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(10)),
                    child: Text(
                      s.rewardNew,
                      style: TextStyle(color: AppColorScheme.onAccent, fontSize: 10, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
    return Focus(
      focusNode: _node,
      autofocus: widget.autofocus,
      onKeyEvent: _onKey,
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        if (!focused) return;
        widget.onFocus();
        unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 200)));
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Semantics(
            button: true,
            selected: widget.worn,
            label: widget.label ? null : name,
            child: !widget.label
                ? circle
                : Column(
                    children: [
                      circle,
                      const SizedBox(height: 4),
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: _text(11.5, weight: FontWeight.w600, alpha: avatar.owned ? 1 : 0.65).copyWith(height: 1.15),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark(this.icon, {required this.size, required this.color, required this.iconColor});

  final IconData icon;
  final double size;
  final Color color, iconColor;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      border: Border.all(color: AppColorScheme.background, width: 2),
    ),
    child: Icon(icon, size: size * 0.55, color: iconColor),
  );
}

/// El avatar en círculo: en gris sin conseguir, y con «?» si es secreto.
class _AvatarImage extends StatelessWidget {
  const _AvatarImage(this.avatar, {this.size});

  final FluxerRewardAvatar avatar;

  /// Null: lo que haya.
  final double? size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: ClipOval(
      child: LayoutBuilder(
        builder: (context, box) {
          if (avatar.secret) {
            return DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: _secretColors),
              ),
              child: Center(
                child: Icon(Icons.question_mark_rounded, color: Colors.white, size: box.maxWidth * 0.5),
              ),
            );
          }
          final placeholder = ColoredBox(
            color: AppColorScheme.surfaceVariant,
            child: Center(
              child: Icon(Icons.person, size: box.maxWidth * 0.5, color: Colors.white54),
            ),
          );
          return fluxerFaded(
            avatar,
            avatar.imageUrl.isEmpty
                ? placeholder
                : OfflineAwareImage(imageUrl: avatar.imageUrl, fit: BoxFit.cover, errorWidget: (_, _, _) => placeholder),
          );
        },
      ),
    ),
  );
}
