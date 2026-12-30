// FluxerPlayer: las barras de inicio propias funcionando: mando, ratón, dedo y
// paso solo a la siguiente. Lo que se ve, en fluxer_media_bar_view.dart y
// fluxer_slider_view.dart.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/media_bar_slide_item.dart';
import '../../data/models/media_bar_state.dart';
import '../../data/viewmodels/media_bar_view_model.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/util/error_message.dart';
import '../../ui/widgets/mediabar/media_bar_status_focus.dart';
import '../../ui/widgets/mediabar/mobile_chrome_insets.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/device_performance.dart';
import '../../util/platform_detection.dart';
import '../sound/fluxer_sounds.dart';
import '../home_new/fluxer_page_menu.dart';
import 'fluxer_media_bar_view.dart';
import 'fluxer_slider_view.dart';

class FluxerMediaBar extends StatefulWidget {
  const FluxerMediaBar({
    super.key,
    required this.viewModel,
    required this.prefs,
    required this.height,
    this.slider = false,
    this.externallyPaused = false,
    this.focusNode,
    this.onNavigateDown,
    this.onNavigateUp,
    this.onNavigateLeft,
  });

  final MediaBarViewModel viewModel;
  final UserPreferences prefs;
  final double height;

  /// El estilo con botones y puntos ([FluxerSliderView]).
  final bool slider;
  final bool externallyPaused;
  final FocusNode? focusNode;
  final Future<void> Function()? onNavigateDown;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateLeft;

  @override
  State<FluxerMediaBar> createState() => _FluxerMediaBarState();
}

class _FluxerMediaBarState extends State<FluxerMediaBar> {
  static const _longPress = Duration(milliseconds: 500);
  static const _dragStep = 90.0;

  Timer? _advance;
  Timer? _backdropWait;
  int _index = 0;
  int _lastMove = 0;
  String? _currentId;
  bool _focused = false;
  // Con el ratón encima no pasa sola (cambiaría lo que se está mirando).
  bool _pointerIn = false;
  DateTime? _selectDown;
  double _drag = 0;
  FluxerSliderSpot _spot = FluxerSliderSpot.posters;

  /// El fondo de antes y el de ahora (uno se funde sobre el otro).
  List<String> _backdrops = const [];

  List<MediaBarSlideItem> get _items => widget.viewModel.items;

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_onItems);
    widget.prefs.addListener(_onPrefs);
    _syncItems();
    _startAdvance();
  }

  @override
  void didUpdateWidget(FluxerMediaBar old) {
    super.didUpdateWidget(old);
    if (widget.viewModel != old.viewModel) {
      old.viewModel.removeListener(_onItems);
      widget.viewModel.addListener(_onItems);
      _syncItems();
    }
    if (widget.externallyPaused != old.externallyPaused) _startAdvance();
  }

  @override
  void dispose() {
    _advance?.cancel();
    _backdropWait?.cancel();
    widget.viewModel.removeListener(_onItems);
    widget.prefs.removeListener(_onPrefs);
    super.dispose();
  }

  void _onItems() {
    if (mounted) setState(_syncItems);
  }

  bool? _lastAuto;
  int? _lastInterval;

  void _onPrefs() {
    if (!mounted) return;
    setState(() {});
    if (widget.prefs.get(UserPreferences.mediaBarAutoAdvance) != _lastAuto ||
        widget.prefs.get(UserPreferences.mediaBarIntervalMs) != _lastInterval) {
      _startAdvance();
    }
  }

  /// Con otra lista, sigue en el mismo título si continúa en ella.
  void _syncItems() {
    final items = _items;
    if (items.isEmpty) return;
    final found = items.indexWhere((i) => i.itemId == _currentId);
    final next = found >= 0 ? found : 0;
    if (next != _index || found < 0) _lastMove = 0;
    _index = next;
    _currentId = items[next].itemId;
    _showBackdrop();
  }

  void _showBackdrop() {
    if (_index >= _items.length) return;
    final url = _items[_index].backdropUrl ?? '';
    if (_backdrops.lastOrNull == url) return;
    _backdrops = [if (_backdrops.isNotEmpty) _backdrops.last, url];
  }

  void _startAdvance() {
    _advance?.cancel();
    final auto = widget.prefs.get(UserPreferences.mediaBarAutoAdvance);
    final interval = widget.prefs.get(UserPreferences.mediaBarIntervalMs);
    _lastAuto = auto;
    _lastInterval = interval;
    // En los botones no cambia sola: se abriría otra.
    if (widget.externallyPaused || _pointerIn || !auto || _spot != FluxerSliderSpot.posters) return;
    _advance = Timer.periodic(Duration(milliseconds: interval), (_) => _step(1));
  }

  void _step(int delta) {
    final items = _items;
    if (!mounted || items.length < 2) return;
    setState(() {
      _lastMove = delta;
      _index = (_index + delta) % items.length;
      _currentId = items[_index].itemId;
    });
    // Pasando rápido no se carga el fondo de cada una.
    _backdropWait?.cancel();
    final slow = widget.prefs.resolveDevicePerformanceTier() == DevicePerformanceTier.reduced;
    _backdropWait = Timer(Duration(milliseconds: slow ? 400 : 220), () {
      if (mounted) setState(_showBackdrop);
    });
  }

  void _move(int delta) {
    _step(delta);
    if (_items.length > 1) FluxerMenuSounds.moved();
    _startAdvance();
  }

  void _select(int index) {
    final delta = index - _index;
    if (delta != 0) _move(delta);
  }

  void _setSpot(FluxerSliderSpot spot) {
    if (_spot == spot) return;
    if (spot != _spot) FluxerMenuSounds.moved();
    setState(() => _spot = spot);
    _startAdvance();
  }

  /// Arriba, de los pósteres a los botones; abajo, al revés. False: no era
  /// para los botones.
  bool _onButtonsKey(KeyEvent event) {
    final key = event.logicalKey;
    final external = _index < _items.length && _items[_index].isExternal;
    if (_spot == FluxerSliderSpot.posters) {
      if (!key.isUpKey || event is! KeyDownEvent) return false;
      _setSpot(external ? FluxerSliderSpot.info : FluxerSliderSpot.play);
      return true;
    }
    if (key.isUpKey) return false;
    if (event is! KeyDownEvent) return true;
    if (key.isDownKey) {
      _setSpot(FluxerSliderSpot.posters);
    } else if (key.isRightKey) {
      _setSpot(FluxerSliderSpot.info);
    } else if (_spot == FluxerSliderSpot.info && !external) {
      _setSpot(FluxerSliderSpot.play);
    } else {
      widget.onNavigateLeft?.call();
    }
    return true;
  }

  void _open(MediaBarSlideItem item, {bool play = false}) => context.push(
        item.isExternal
            ? Destinations.seerrMedia(
                item.tmdbId ?? item.itemId,
                mediaType: item.itemType == 'Series' ? 'tv' : 'movie',
                title: item.title,
              )
            : Destinations.item(item.itemId, serverId: item.serverId, autoPlay: play),
      );

  KeyEventResult _onKey(KeyEvent event) {
    final key = event.logicalKey;
    if (key.isSelectKey) {
      if (event is KeyDownEvent) {
        _selectDown = DateTime.now();
      } else if (event is KeyUpEvent) {
        final down = _selectDown;
        _selectDown = null;
        if (down != null && _index < _items.length) {
          // Mantener OK: reproducir.
          final held = _spot != FluxerSliderSpot.info && DateTime.now().difference(down) >= _longPress;
          _open(_items[_index], play: held || _spot == FluxerSliderSpot.play);
        }
      }
      return KeyEventResult.handled;
    }
    final arrow = key.isLeftKey || key.isRightKey || key.isUpKey || key.isDownKey;
    if (!arrow || event is KeyUpEvent) return KeyEventResult.ignored;
    if (widget.slider && _onButtonsKey(event)) return KeyEventResult.handled;
    if (key.isRightKey) {
      _move(1);
    } else if (key.isLeftKey) {
      if (_index > 0 || widget.onNavigateLeft == null) {
        _move(-1);
      } else if (event is KeyDownEvent) {
        widget.onNavigateLeft!();
      }
    } else if (event is KeyDownEvent) {
      if (key == LogicalKeyboardKey.arrowDown) {
        unawaited(widget.onNavigateDown?.call());
      } else {
        widget.onNavigateUp?.call();
      }
    }
    return KeyEventResult.handled;
  }

  void _onDrag(DragUpdateDetails details) {
    _drag += details.primaryDelta ?? 0;
    if (_drag.abs() < _dragStep) return;
    final delta = _drag < 0 ? 1 : -1;
    _drag += delta * _dragStep;
    _move(delta);
  }

  Widget _status(MediaBarState state) {
    final retry = state is MediaBarError ? () => widget.viewModel.load(context: context, force: true) : null;
    return SizedBox(
      height: widget.height,
      child: MediaBarStatusFocus(
        focusNode: widget.focusNode,
        onNavigateUp: widget.onNavigateUp,
        onNavigateDown: widget.onNavigateDown,
        onNavigateLeft: widget.onNavigateLeft,
        onSelect: retry,
        child: Center(
          child: state is MediaBarError
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(describeError(state.error, AppLocalizations.of(context)), textAlign: TextAlign.center),
                    IconButton(onPressed: retry, icon: const Icon(Icons.refresh)),
                  ],
                )
              : const CircularProgressIndicator(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items.isEmpty) {
      final state = widget.viewModel.state;
      return state is MediaBarLoading || state is MediaBarError ? _status(state) : const SizedBox.shrink();
    }
    final sidebar = !PlatformDetection.useMobileUi &&
        FluxerPageMenu.homeOr(widget.prefs.get(UserPreferences.navbarPosition)) == NavbarPosition.left;
    return MouseRegion(
      onEnter: (_) {
        _pointerIn = true;
        _startAdvance();
      },
      onExit: (_) {
        _pointerIn = false;
        _startAdvance();
      },
      child: SizedBox(
      height: widget.height,
      child: Focus(
        focusNode: widget.focusNode,
        autofocus: widget.focusNode == null && PlatformDetection.useLeanbackUi,
        onFocusChange: (focused) {
          _selectDown = null;
          if (!mounted) return;
          setState(() => _focused = focused);
          if (!focused) _setSpot(FluxerSliderSpot.posters);
        },
        onKeyEvent: (_, event) => _onKey(event),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _open(items[_index.clamp(0, items.length - 1)]),
          onHorizontalDragStart: (_) => _drag = 0,
          onHorizontalDragUpdate: _onDrag,
          onHorizontalDragEnd: (details) {
            // Un gesto corto y rápido también pasa una.
            final speed = details.primaryVelocity ?? 0;
            if (speed.abs() > 300 && _drag.abs() > 15 && speed.sign == _drag.sign) _move(speed < 0 ? 1 : -1);
          },
          child: widget.slider
              ? FluxerSliderView(
                  items: items,
                  index: _index.clamp(0, items.length - 1),
                  backdrops: _backdrops,
                  focused: _focused,
                  spot: _spot,
                  leftInset: sidebar ? 56 : MediaQuery.paddingOf(context).left,
                  bottomInset: mobileChromeInsets(context, widget.prefs, widget.height).bottom,
                  onOpen: _open,
                  onPlay: (item) => _open(item, play: true),
                  onSelect: _select,
                )
              : FluxerMediaBarView(
            items: items,
            index: _index.clamp(0, items.length - 1),
            lastMove: _lastMove,
            backdrops: _backdrops,
            focused: _focused,
            // El menú lateral va encima.
            leftInset: sidebar ? 56 : MediaQuery.paddingOf(context).left,
            bottomInset: mobileChromeInsets(context, widget.prefs, widget.height).bottom,
            onOpen: _open,
            onMove: _move,
          ),
        ),
      ),
      ),
    );
  }
}
