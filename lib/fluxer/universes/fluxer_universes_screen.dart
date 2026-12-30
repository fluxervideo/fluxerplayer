// FluxerPlayer: pantalla «Universos» del menú: una tarjeta grande por cada uno.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../l10n/app_localizations.dart';
import '../../preference/user_preferences.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../../ui/widgets/focus/focusable_toolbar_button.dart';
import '../../ui/widgets/focus/request_initial_focus.dart';
import '../fluxer_strings.dart';
import '../widgets/fluxer_first_screen.dart';
import '../widgets/fluxer_poster_page.dart';
import 'fluxer_universe_screen.dart';
import 'fluxer_universes.dart';

class FluxerUniversesScreen extends StatefulWidget {
  const FluxerUniversesScreen({super.key});

  static const route = '/fluxer/universes';

  @override
  State<FluxerUniversesScreen> createState() => _FluxerUniversesScreenState();
}

class _FluxerUniversesScreenState extends State<FluxerUniversesScreen> {
  bool _loading = true;
  List<FluxerUniverse>? _universes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<FluxerUniverse>? universes;
    try {
      universes = await FluxerUniverses.all();
    } catch (_) {
      // Sin conexión: se ofrece reintentar.
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _universes = universes;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColorScheme.background,
        body: FluxerUniversesView(
          universes: _universes,
          loading: _loading,
          scale: GetIt.instance<UserPreferences>().get(UserPreferences.desktopUiScale).scaleFactor,
          onBack: () => context.canPop() ? context.pop() : context.go(Destinations.home),
          onRetry: () {
            setState(() => _loading = true);
            _load();
          },
          onOpen: (universe) => context.push(FluxerUniverseScreen.location(universe.id)),
        ),
      );
}

class FluxerUniversesView extends StatefulWidget {
  const FluxerUniversesView({
    super.key,
    required this.universes,
    required this.loading,
    required this.onBack,
    required this.onRetry,
    required this.onOpen,
    this.scale = 1,
  });

  /// Null si no se han podido leer.
  final List<FluxerUniverse>? universes;
  final bool loading;
  final double scale;
  final VoidCallback onBack;
  final VoidCallback onRetry;
  final ValueChanged<FluxerUniverse> onOpen;

  @override
  State<FluxerUniversesView> createState() => _FluxerUniversesViewState();
}

class _FluxerUniversesViewState extends State<FluxerUniversesView> {
  final _first = FocusNode(debugLabel: 'fluxerUniversesFirst');

  @override
  void dispose() {
    _first.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final FluxerUniversesView(:universes, :loading, :scale, :onBack, :onRetry, :onOpen) = widget;
          final s = FluxerStrings.of(context);
          final wide = box.maxWidth >= 700;
          final k = wide ? math.min(box.maxHeight / 720, box.maxWidth / 1280).clamp(0.72, 1.6) * scale : 1.0;
          final side = wide ? 52 * k : 16.0;
          final gap = wide ? 22 * k : 14.0;
          final columns = wide ? math.max(2, ((box.maxWidth - side * 2 + gap) / (340 * k + gap)).floor()) : 1;
          final list = universes ?? const <FluxerUniverse>[];
          final first = fluxerFirstScreen(context);
          return RequestInitialFocus(
            targetNode: list.isEmpty ? null : _first,
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side - 8, MediaQuery.paddingOf(context).top + (wide ? 16 * k : 8), side, 8 * k),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      spacing: 10 * k,
                      children: [
                        FocusableToolbarButton(
                          icon: fluxerBackIcon(context),
                          size: 42 * k,
                          iconSize: 24 * k,
                          tooltip: first ? AppLocalizations.of(context).home : s.back,
                          onTap: onBack,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.universes,
                                style: TextStyle(fontSize: wide ? 30 * k : 25, fontWeight: FontWeight.w800, color: AppColorScheme.onBackground),
                              ),
                              Text(
                                s.universesHint,
                                style: TextStyle(fontSize: wide ? 15 * k : 13.5, color: AppColorScheme.onBackground.withValues(alpha: 0.75)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (loading || list.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: loading
                          ? const CircularProgressIndicator()
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 12,
                              children: [
                                Text(
                                  universes == null ? s.universesLoadFailed : s.noUniverses,
                                  style: TextStyle(color: AppColorScheme.onBackground),
                                ),
                                FilledButton(autofocus: true, onPressed: onRetry, child: Text(s.retry)),
                              ],
                            ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 16 * k, side, 40 + MediaQuery.paddingOf(context).bottom),
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: gap,
                        mainAxisSpacing: gap,
                        childAspectRatio: 16 / 9,
                      ),
                      itemCount: list.length,
                      itemBuilder: (context, i) => _UniverseCard(
                        universe: list[i],
                        focusNode: i == 0 ? _first : null,
                        onTap: () => onOpen(list[i]),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      );
}

class _UniverseCard extends StatefulWidget {
  const _UniverseCard({required this.universe, required this.onTap, this.focusNode});

  final FluxerUniverse universe;
  final FocusNode? focusNode;
  final VoidCallback onTap;

  @override
  State<_UniverseCard> createState() => _UniverseCardState();
}

class _UniverseCardState extends State<_UniverseCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final universe = widget.universe;
          final radius = BorderRadius.circular(16);
          final accent = AppColorScheme.accent;
          final plain = ColoredBox(color: Color.alphaBlend(accent.withValues(alpha: 0.3), AppColorScheme.background));
          final width = box.maxWidth;
          return AnimatedScale(
            scale: _focused ? 1.03 : 1,
            duration: const Duration(milliseconds: 150),
            child: DecoratedBox(
              decoration: BoxDecoration(borderRadius: radius, boxShadow: fluxerGlow(_focused)),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(borderRadius: radius),
                foregroundDecoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: AppColorScheme.onBackground.withValues(alpha: _focused ? 1 : 0.12),
                    width: _focused ? 3 : 1,
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (universe.cardImage case final image?)
                      BoundedNetworkImage(imageUrl: image, minWidth: 320, maxWidth: 780, errorBuilder: (_, _, _) => plain)
                    else
                      plain,
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Color(0xE6000000), Color(0x00000000)],
                          stops: [0, 0.75],
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: Padding(
                        padding: EdgeInsets.all(width * 0.05),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              universe.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: width * 0.075, height: 1.15, fontWeight: FontWeight.w800, color: Colors.white),
                            ),
                            Text(
                              FluxerStrings.of(context).universeCounts(universe.movies, universe.series),
                              style: TextStyle(fontSize: width * 0.042, color: Colors.white.withValues(alpha: 0.85)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        focusNode: widget.focusNode,
                        focusColor: Colors.transparent,
                        onTap: widget.onTap,
                        onFocusChange: (focused) {
                          setState(() => _focused = focused && FocusManager.instance.highlightMode == FocusHighlightMode.traditional);
                          if (_focused) {
                            Scrollable.ensureVisible(this.context, alignment: 0.5, duration: const Duration(milliseconds: 200));
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
}
