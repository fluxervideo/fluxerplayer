// FluxerPlayer: el asistente del principio. Sale una vez a todos (también a
// quien ya usaba la app) y otra vez cuando sube [_version]. Cada paso es
// opcional, nada cambia si no se toca, y todo está después en Ajustes.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../auth/repositories/session_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/media_bar_style.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../preview/preview_mode.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/screens/setup/setup_wizard_previews.dart';
import '../../ui/widgets/navigation_layout.dart';
import '../../ui/widgets/seasonal/seasonal_effects.dart';
import '../../util/app_distribution.dart';
import '../../util/device_performance.dart';
import '../../util/platform_detection.dart';
import '../ads/fluxer_banners.dart';
import '../fluxer_locks.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming.dart';
import '../screensaver/fluxer_screensaver.dart';
import '../screensaver/fluxer_screensaver_videos.dart';
import '../theme/fluxer_theme_picker.dart';
import '../theme/fluxer_themes.dart';
import '../update/fluxer_auto_install.dart';
import '../update/fluxer_background_update.dart';
import '../update/fluxer_beta_channel.dart';
import '../update/fluxer_update_gate.dart';
import '../widgets/fluxer_wizard_button.dart';
import 'fluxer_setup_timeline.dart';

const String fluxerSetupPath = '/fluxer-setup';

/// Se sube solo cuando hay algo grande que preguntar: vuelve a salir a todos,
/// una vez. 1-3: elegir tema. 4: modo Gaming y los demás pasos. 5: temas Fluxer.
const _version = 5;
final _shownPref = Preference<int>(key: 'fluxer_theme_picker_version', defaultValue: 0);

/// Sin animación: sale en cuanto se pide, y lo que falte se carga ya dentro.
final GoRoute fluxerSetupRoute = GoRoute(
  path: fluxerSetupPath,
  pageBuilder: (context, state) => NoTransitionPage<void>(key: state.pageKey, name: fluxerSetupPath, child: const FluxerSetupScreen()),
);

void openFluxerSetup(BuildContext context) => context.navigateTopLevel(fluxerSetupPath);

/// Al ir al inicio por primera vez, el asistente.
String? fluxerSetupRedirect(String path) {
  if (path != Destinations.home || PreviewMode.active) return null;
  try {
    if (GetIt.instance<UserPreferences>().get(_shownPref) >= _version) return null;
  } catch (_) {
    return null;
  }
  return fluxerSetupPath;
}

enum _Step { intro, mode, theme, highlights, effects, screensaver, updates }

/// Los salvapantallas que se ofrecen aquí; en Ajustes están todos. Un vídeo
/// que ya no esté en el Hub no sale.
typedef _Saver = ({String image, FluxerScreensaver style, String? video});

const _savers = <_Saver>[
  (image: 'moonfin', style: FluxerScreensaver.moonfin, video: null),
  (image: 'digital_clock', style: FluxerScreensaver.digitalClock, video: null),
  (image: 'hoguera', style: FluxerScreensaver.videos, video: '54cSgCCPblM'),
  (image: 'gargantua', style: FluxerScreensaver.videos, video: '784dsKVrdjQ'),
  (image: 'lineas', style: FluxerScreensaver.videos, video: 'Cz5tfnCSZtc'),
  (image: 'natura', style: FluxerScreensaver.videos, video: 'HHi8qOtHnhE'),
  (image: 'carta', style: FluxerScreensaver.videos, video: 'ESanQKqE2WU'),
  (image: 'garden', style: FluxerScreensaver.videos, video: 'DS5fcM72f-o'),
];

String _asset(String name) => 'assets/fluxer/setup/$name.webp';

class FluxerSetupScreen extends StatefulWidget {
  const FluxerSetupScreen({super.key});

  @override
  State<FluxerSetupScreen> createState() => _FluxerSetupScreenState();
}

class _FluxerSetupScreenState extends State<FluxerSetupScreen> {
  final _prefs = GetIt.instance<UserPreferences>();
  final _positionFocus = FocusNode(debugLabel: 'fluxer_setup_position');
  late final List<_Step> _allSteps;

  /// Con un tema Fluxer tal como viene, lo que ya pone él no se pregunta.
  bool _themeAsIs = false;
  List<_Step> get _steps => [
        for (final step in _allSteps)
          if (!_themeAsIs || !const {_Step.highlights, _Step.effects, _Step.screensaver}.contains(step)) step,
      ];
  int _index = 0;
  bool _busy = false;

  /// La primera pantalla espera a lo de las vistas previas, como mucho esto.
  static const _maxWait = Duration(seconds: 4);
  bool _ready = false;

  late bool _gaming = _prefs.get(FluxerGaming.preference);
  late NavbarPosition _navbar = FluxerGaming.classicNavbar;
  late String _mediaBar = UserPreferences.normalizeMediaBarMode(_prefs.get(UserPreferences.mediaBarMode));
  late String _effect = UserPreferences.normalizeSeasonalSurprise(_prefs.get(UserPreferences.seasonalSurprise));
  late _Saver? _saver = _currentSaver();
  late bool _autoInstall = FluxerAutoInstall.enabled;
  late bool _beta = FluxerBetaChannel.enabled;
  late bool _banners = FluxerBanners.enabled;

  /// La opción enfocada con el mando: solo para la vista previa.
  String? _peek;

  _Step get _step => _steps[_index];

  @override
  void initState() {
    super.initState();
    // Lo que fija el Hub no se pregunta.
    bool free(Preference<dynamic> pref) => !fluxerIsLocked(pref.key);
    _allSteps = [
      _Step.intro,
      if (FluxerGaming.offered) _Step.mode,
      _Step.theme,
      if (free(UserPreferences.mediaBarMode)) _Step.highlights,
      if (free(UserPreferences.seasonalSurprise)) _Step.effects,
      if (free(FluxerScreensaver.preference)) _Step.screensaver,
      _Step.updates,
    ];
    // Después de pintarse, para que cargar no retrase que aparezca.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_load()));
  }

  Future<void> _load() async {
    if (!mounted) return;
    for (final name in const ['mode_classic', 'mode_gaming']) {
      unawaited(precacheImage(AssetImage(_asset(name)), context, onError: (_, _) {}));
    }
    final loads = [
      SetupPreviewData.ensureLoaded(),
      // Los vídeos del salvapantallas, por si aún no han llegado del Hub.
      if (GetIt.instance.isRegistered<SessionRepository>()) FluxerScreensaverVideos.refresh().then((_) => FluxerThemes.refresh()),
    ];
    try {
      await Future.wait(loads).timeout(_maxWait);
    } catch (_) {
      // Lo que no llegue a tiempo sale luego, en su paso.
    }
    if (mounted) setState(() => _ready = true);
  }

  @override
  void dispose() {
    _positionFocus.dispose();
    super.dispose();
  }

  // ── Salvapantallas ────────────────────────────────────────────────────────

  static FluxerScreensaverCategory? _categoryOf(String? video) =>
      FluxerScreensaverVideos.categories.where((c) => c.videos.any((v) => v.youtubeId == video)).firstOrNull;

  List<_Saver> get _offeredSavers => [
        for (final saver in _savers)
          if (FluxerScreensaver.available.contains(saver.style) && (saver.video == null || _categoryOf(saver.video) != null)) saver,
      ];

  /// El que tiene, si es uno de los que se ofrecen.
  _Saver? _currentSaver() {
    final style = FluxerScreensaver.chosen(_prefs.get);
    final video = style == FluxerScreensaver.videos
        ? FluxerScreensaverVideos.video(_prefs.get(FluxerScreensaverVideos.categoryPreference), _prefs.get(FluxerScreensaverVideos.videoPreference))?.youtubeId
        : null;
    return _savers.where((o) => o.style == style && o.video == video).firstOrNull;
  }

  // ── Pasar de paso ─────────────────────────────────────────────────────────

  /// Guarda lo de este paso, y solo si ha cambiado: lo que no se toca sigue
  /// con el valor por defecto.
  Future<void> _save() async {
    Future<void> put<T>(Preference<T> pref, T value) async {
      if (_prefs.get(pref) != value) await _prefs.set(pref, value);
    }

    switch (_step) {
      case _Step.intro || _Step.theme:
        break;
      case _Step.mode:
        await put(FluxerGaming.preference, _gaming);
        if (!_gaming) {
          if (!fluxerIsLocked(UserPreferences.navbarPosition.key)) await put(UserPreferences.navbarPosition, _navbar);
        }
        NavigationLayout.positionNotifier.value =
            NavigationLayout.sanitizeNavbarPosition(_prefs.get(UserPreferences.navbarPosition));
      case _Step.highlights:
        await put(UserPreferences.mediaBarMode, _mediaBar);
      case _Step.effects:
        await put(UserPreferences.seasonalSurprise, _effect);
      case _Step.screensaver:
        final saver = _saver;
        if (saver == null || saver == _currentSaver()) break;
        await put(UserPreferences.screensaverEnabled, true);
        if (saver.video case final video?) {
          await put(FluxerScreensaverVideos.categoryPreference, _categoryOf(video)!.id);
          await put(FluxerScreensaverVideos.videoPreference, video);
        }
        await put(FluxerScreensaver.preference, saver.style);
      case _Step.updates:
        if (_autoInstall != FluxerAutoInstall.enabled) await FluxerAutoInstall.setEnabled(_autoInstall);
        if (_beta != FluxerBetaChannel.enabled) {
          await FluxerBetaChannel.setEnabled(_beta);
          fluxerForgetUpdate();
        }
        await put(FluxerBanners.preference, _banners);
    }
  }

  Future<void> _next() async {
    if (_busy) return;
    setState(() => _busy = true);
    await _save();
    if (!mounted) return;
    if (_index == _steps.length - 1) return _leave();
    setState(() {
      _busy = false;
      _peek = null;
      _index++;
    });
  }

  /// Los pasos que siguen parten de lo que trae el tema.
  void _themeChosen(bool asIs) {
    setState(() {
      _themeAsIs = asIs;
      _navbar = FluxerGaming.classicNavbar;
      _mediaBar = UserPreferences.normalizeMediaBarMode(_prefs.get(UserPreferences.mediaBarMode));
      _effect = UserPreferences.normalizeSeasonalSurprise(_prefs.get(UserPreferences.seasonalSurprise));
      _saver = _currentSaver();
    });
    unawaited(_next());
  }

  void _back() {
    if (_busy) return;
    if (_index == 0) {
      unawaited(_leave());
      return;
    }
    setState(() {
      _peek = null;
      _index--;
    });
  }

  Future<void> _leave() async {
    await _prefs.set(_shownPref, _version);
    if (mounted) context.go(Destinations.home);
  }

  // ── Dibujo ────────────────────────────────────────────────────────────────

  bool get _phone => PlatformDetection.useMobileUi;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final l10n = AppLocalizations.of(context);
    if (_step == _Step.theme) {
      return FluxerThemePickerScreen(timeline: _timeline(s), onDone: _themeChosen, onBack: _back);
    }
    final body = switch (_step) {
      _Step.intro => _intro(s),
      _Step.mode => _page(s, s.setupMode, null, _mode(s)),
      _Step.highlights => _page(s, s.setupHighlights, s.setupHighlightsHint, _highlights(l10n)),
      _Step.effects => _page(s, l10n.seasonalEffects, s.setupEffectsHint, _effects(l10n)),
      _Step.screensaver => _page(s, s.setupScreensaver, s.setupScreensaverHint, _screensaver(s)),
      _Step.updates || _Step.theme => _page(s, s.setupUpdates, null, _updates(s)),
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: AppColorScheme.background,
        // Cada paso empieza con su propio foco.
        body: SafeArea(child: FocusScope(key: ValueKey(_step), autofocus: true, child: body)),
      ),
    );
  }

  Widget _timeline(FluxerStrings s) => FluxerSetupTimeline(
        current: _index - 1,
        steps: [
          for (final step in _steps.skip(1))
            switch (step) {
              _Step.mode => s.setupStepMode,
              _Step.theme || _Step.intro => s.setupStepTheme,
              _Step.highlights => s.setupStepHighlights,
              _Step.effects => s.setupStepEffects,
              _Step.screensaver => s.setupScreensaver,
              _Step.updates => s.setupStepUpdates,
            },
        ],
      );

  Widget _intro(FluxerStrings s) {
    final pad = PlatformDetection.isTV ? 48.0 : 20.0;
    return Column(
      children: [
        Padding(padding: EdgeInsets.fromLTRB(pad, PlatformDetection.isTV ? 24 : 18, pad, 0), child: _timeline(s)),
        Expanded(child: _welcome(s)),
      ],
    );
  }

  Widget _welcome(FluxerStrings s) => Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(_phone ? 20 : 48),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/icons/app_icon.png', width: 104, height: 104),
                const SizedBox(height: 16),
                Text(
                  s.setupTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColorScheme.onBackground, fontSize: _phone ? 26 : 34, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Text(
                  s.setupSubtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColorScheme.onBackground.withValues(alpha: 0.75), fontSize: 15),
                ),
                const SizedBox(height: 24),
                if (!_ready)
                  SizedBox(
                    height: 48,
                    child: Center(child: CircularProgressIndicator(color: AppColorScheme.accent)),
                  )
                else
                  SizedBox(
                    width: 280,
                    child: Column(
                      spacing: 12,
                      children: [
                        FluxerWizardButton(label: s.setupStart, filled: true, autofocus: true, expand: true, onPressed: _busy ? null : () => unawaited(_next())),
                        FluxerWizardButton(label: s.skip, onPressed: _busy ? null : () => unawaited(_leave())),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

  Widget _page(FluxerStrings s, String title, String? subtitle, Widget child) {
    final pad = PlatformDetection.isTV ? 48.0 : 20.0;
    final last = _index == _steps.length - 1;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, PlatformDetection.isTV ? 24 : 18, pad, pad * 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _timeline(s),
          const SizedBox(height: 10),
          Text(title, style: TextStyle(color: AppColorScheme.onBackground, fontSize: _phone ? 24 : 26, fontWeight: FontWeight.w800)),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(color: AppColorScheme.onBackground.withValues(alpha: 0.7), fontSize: 14)),
          ],
          const SizedBox(height: 12),
          Expanded(child: child),
          const SizedBox(height: 12),
          _footer(s, fluxerWizardButtonRow(
            secondary: [FluxerWizardButton(label: s.back, onPressed: _busy ? null : _back)],
            // Elegir ya pasa al siguiente: aquí solo se deja como está.
            primary: FluxerWizardButton(
              label: last
                  ? s.setupFinish
                  : _step == _Step.mode && !_gaming
                  ? s.continueLabel
                  : s.skip,
              filled: last,
              onPressed: _busy ? null : () => unawaited(_next()),
            ),
          )),
        ],
      ),
    );
  }

  Widget _footer(FluxerStrings s, Widget buttons) => _phone
      ? buttons
      : Row(
          children: [
            Text(s.setupLater, style: TextStyle(color: AppColorScheme.onBackground.withValues(alpha: 0.7), fontSize: 13)),
            Expanded(child: buttons),
          ],
        );

  /// Elegir una opción la guarda y pasa al siguiente paso, después de verla
  /// marcada. En el móvil, sin foco ni ratón, la vista previa sale entonces.
  Future<void> _accept(VoidCallback change, {bool preview = false}) async {
    if (_busy) return;
    setState(() {
      change();
      _busy = true;
    });
    await Future<void>.delayed(Duration(milliseconds: preview && _phone ? 1200 : 250));
    if (!mounted) return;
    _busy = false;
    await _next();
  }

  /// En el modo clásico falta elegir dónde va el menú, si se puede.
  void _classic() {
    if (FluxerGaming.classic(() => fluxerIsLocked(UserPreferences.navbarPosition.key))) {
      unawaited(_accept(() => _gaming = false));
      return;
    }
    setState(() => _gaming = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _positionFocus.context != null) _positionFocus.requestFocus();
    });
  }

  Widget _mode(FluxerStrings s) {
    Widget card(bool gaming, {bool beside = false}) => FluxerSetupCard(
          beside: beside,
          image: _asset(gaming ? 'mode_gaming' : 'mode_classic'),
          aspect: 1.57,
          label: gaming ? s.gamingMode : s.classicMode,
          hint: gaming ? s.gamingModeHint : s.classicModeHint,
          selected: _gaming == gaming,
          autofocus: _gaming == gaming,
          onTap: () => gaming ? unawaited(_accept(() => _gaming = true)) : _classic(),
        );
    final positions = !_gaming && !FluxerGaming.classic(() => fluxerIsLocked(UserPreferences.navbarPosition.key));
    final names = {NavbarPosition.left: s.menuLeft, NavbarPosition.top: s.menuTop, NavbarPosition.bottom: s.menuBottom};
    final options = [
      for (final position in NavigationLayout.availableNavbarPositions)
        FluxerSetupOption(
          leading: _MenuSketch(position),
          label: names[position]!,
          selected: _navbar == position,
          focusNode: _navbar == position ? _positionFocus : null,
          onTap: () => unawaited(_accept(() => _navbar = position)),
        ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        // Las dos tarjetas tan grandes como quepan, con el menú debajo.
        final height = box.maxHeight - (positions ? 136 : 0) - 78;
        // En una pantalla baja, con el texto al lado de la imagen.
        final beside = !_phone && height < 170;
        final width = beside ? 1240.0 : (height * 1.57 * 2 + 72).clamp(440.0, 1240.0);
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_phone) ...[
                card(false),
                const SizedBox(height: 16),
                card(true),
              ] else
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: width),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 24,
                      children: [Expanded(child: card(false, beside: beside)), Expanded(child: card(true, beside: beside))],
                    ),
                  ),
                ),
              if (positions) ...[
                const SizedBox(height: 14),
                Divider(height: 1, color: AppColorScheme.onBackground.withValues(alpha: 0.15)),
                const SizedBox(height: 12),
                Text(s.menuPosition, style: TextStyle(color: AppColorScheme.onBackground, fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                if (_phone)
                  Column(spacing: 10, children: options)
                else
                  Row(spacing: 16, children: [for (final option in options) Expanded(child: option)]),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _highlights(AppLocalizations l10n) => _withPreview(
        options: {for (final style in MediaBarStyle.values) style.name: style.label(l10n)},
        selected: _mediaBar,
        onPick: (value) => _mediaBar = value,
        preview: mediaBarPreview,
      );

  Widget _effects(AppLocalizations l10n) => _withPreview(
        options: {
          UserPreferences.seasonalNone: l10n.none,
          UserPreferences.seasonalSnow: l10n.snow,
          UserPreferences.seasonalChristmas: l10n.seasonalChristmas,
          UserPreferences.seasonalFireworks: l10n.fireworks,
          UserPreferences.seasonalConfetti: l10n.confetti,
          UserPreferences.seasonalPetals: l10n.seasonalPetals,
          UserPreferences.seasonalSakura: 'Sakura',
          UserPreferences.seasonalFireflies: l10n.seasonalFireflies,
          UserPreferences.seasonalLeaves: l10n.fallingLeaves,
          UserPreferences.seasonalHalloween: l10n.seasonalHalloween,
          UserPreferences.seasonalValentines: l10n.holidayValentines,
          UserPreferences.seasonalEaster: l10n.holidayEaster,
          UserPreferences.seasonalPride: l10n.holidayPride,
          UserPreferences.seasonalLunar: l10n.holidayLunarNewYear,
          UserPreferences.seasonalDiwali: l10n.holidayDiwali,
        },
        selected: _effect,
        onPick: (value) => _effect = value,
        preview: (effect) => Stack(
            fit: StackFit.expand,
            children: [
              settingsHomePreview(),
              ClipRect(
                child: FittedBox(
                  fit: BoxFit.fill,
                  child: SizedBox.fromSize(
                    size: setupPreviewSize(),
                    child: SeasonalEffectsHost(
                      key: ValueKey(effect),
                      effect: effect,
                      density: _prefs.get(UserPreferences.seasonalDensity),
                      reducedFrameRate: _prefs.resolveDevicePerformanceTier() == DevicePerformanceTier.reduced,
                    ),
                  ),
                ),
              ),
            ],
          ),
      );

  /// Las opciones en una lista y, al lado (en el móvil, encima), cómo queda la
  /// enfocada o la elegida.
  Widget _withPreview({
    required Map<String, String> options,
    required String selected,
    required ValueChanged<String> onPick,
    required Widget Function(String value) preview,
  }) {
    final list = SingleChildScrollView(
      child: Column(
        spacing: 8,
        children: [
          for (final MapEntry(key: value, value: label) in options.entries)
            FluxerSetupOption(
              key: ValueKey(value),
              label: label,
              selected: value == selected,
              autofocus: value == selected,
              onFocus: () => setState(() => _peek = value),
              onTap: () => unawaited(_accept(preview: true, () {
                _peek = value;
                onPick(value);
              })),
            ),
        ],
      ),
    );
    final shown = ExcludeSemantics(
      child: ExcludeFocus(
        child: IgnorePointer(
          child: AspectRatio(
            aspectRatio: setupPreviewSize().aspectRatio,
            child: Container(
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColorScheme.accent.withValues(alpha: 0.6), width: 2),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SetupPreview(child: preview(_peek ?? selected)),
              ),
            ),
          ),
        ),
      ),
    );
    if (_phone) {
      return Column(
        children: [
          SizedBox(height: MediaQuery.sizeOf(context).height * 0.34, child: Center(child: shown)),
          const SizedBox(height: 12),
          Expanded(child: list),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 32,
      children: [
        SizedBox(width: 300, child: list),
        Expanded(child: Align(alignment: Alignment.topCenter, child: shown)),
      ],
    );
  }

  Widget _screensaver(FluxerStrings s) {
    final savers = _offeredSavers;
    final selected = _saver ?? savers.first;
    return GridView.builder(
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: _phone ? 220 : PlatformDetection.isTV ? 240 : 320,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 1.38,
      ),
      itemCount: savers.length,
      itemBuilder: (context, i) {
        final saver = savers[i];
        return FluxerSetupCard(
          key: ValueKey(saver.image),
          image: _asset('screensaver_${saver.image}'),
          label: s.screensaverName(saver.image),
          selected: _saver == saver,
          autofocus: saver == selected,
          onTap: () => unawaited(_accept(() => _saver = saver)),
        );
      },
    );
  }

  Widget _updates(FluxerStrings s) {
    final picture = AnimatedOpacity(
      opacity: _banners ? 1 : 0.35,
      duration: const Duration(milliseconds: 200),
      child: Container(
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColorScheme.onSurface.withValues(alpha: 0.2)),
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.asset(_asset('banners'))),
      ),
    );
    final rows = [
      if (FluxerBackgroundUpdate.supported)
        _SwitchRow(
          label: s.setupAutoUpdates,
          hint: s.setupAutoUpdatesHint,
          value: _autoInstall,
          autofocus: true,
          onTap: () => setState(() => _autoInstall = !_autoInstall),
        ),
      if (AppDistribution.supportsInAppUpdates)
        _SwitchRow(
          label: s.betaUpdates,
          hint: s.betaUpdatesSubtitle,
          value: _beta,
          autofocus: !FluxerBackgroundUpdate.supported,
          onTap: () => setState(() => _beta = !_beta),
        ),
      _SwitchRow(
        label: s.banners,
        hint: s.bannersHint,
        value: _banners,
        picture: picture,
        autofocus: !FluxerBackgroundUpdate.supported && !AppDistribution.supportsInAppUpdates,
        onTap: () => setState(() => _banners = !_banners),
      ),
    ];
    final line = Divider(height: 1, color: AppColorScheme.onBackground.withValues(alpha: 0.15));
    return SingleChildScrollView(
      child: Column(children: [for (final row in rows) ...[row, line]]),
    );
  }
}

/// Una fila de encender y apagar. Con el foco, fondo suave y una raya a la
/// izquierda.
class _SwitchRow extends StatefulWidget {
  const _SwitchRow({required this.label, required this.hint, required this.value, this.picture, this.autofocus = false, required this.onTap});

  final String label;
  final String hint;
  final bool value;

  /// Al lado del texto; en el móvil, debajo.
  final Widget? picture;
  final bool autofocus;
  final VoidCallback onTap;

  @override
  State<_SwitchRow> createState() => _SwitchRowState();
}

class _SwitchRowState extends State<_SwitchRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final phone = PlatformDetection.useMobileUi;
    final picture = widget.picture;
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: TextStyle(color: AppColorScheme.onBackground, fontSize: phone ? 16 : 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 3),
        Text(widget.hint, style: TextStyle(color: AppColorScheme.onBackground.withValues(alpha: 0.7), fontSize: 14)),
      ],
    );
    final row = Row(
      children: [
        Expanded(flex: 4, child: text),
        if (picture != null && !phone) ...[const SizedBox(width: 24), Expanded(flex: 5, child: picture)],
        const SizedBox(width: 24),
        ExcludeFocus(
          child: IgnorePointer(
            child: Switch(
              value: widget.value,
              onChanged: (_) {},
              activeThumbColor: AppColorScheme.onAccent,
              activeTrackColor: AppColorScheme.accent,
            ),
          ),
        ),
      ],
    );
    return MergeSemantics(
      child: InkWell(
        autofocus: widget.autofocus,
        onFocusChange: (f) {
          setState(() => _focused = f);
          if (f) unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150)));
        },
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.fromLTRB(phone ? 12 : 20, 14, phone ? 4 : 16, 14),
          decoration: BoxDecoration(
            color: AppColorScheme.accent.withValues(alpha: _focused ? 0.14 : 0),
            border: Border(left: BorderSide(color: AppColorScheme.accent.withValues(alpha: _focused ? 1 : 0), width: 4)),
          ),
          child: picture != null && phone
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [row, picture])
              : row,
        ),
      ),
    );
  }
}

/// Una pantalla con el menú dibujado en su sitio.
class _MenuSketch extends StatelessWidget {
  const _MenuSketch(this.position);

  final NavbarPosition position;

  @override
  Widget build(BuildContext context) {
    final color = AppColorScheme.onSurface;
    final left = position == NavbarPosition.left;
    final dashes = [
      for (var i = 0; i < 4; i++)
        Container(
          width: left ? 6 : 7,
          height: 2.5,
          decoration: BoxDecoration(color: AppColorScheme.accent, borderRadius: BorderRadius.circular(2)),
        ),
    ];
    final side = BorderSide(color: color.withValues(alpha: 0.5));
    return Container(
      width: 58,
      height: 36,
      alignment: switch (position) {
        NavbarPosition.left => Alignment.centerLeft,
        NavbarPosition.top => Alignment.topCenter,
        _ => Alignment.bottomCenter,
      },
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.8), width: 2),
      ),
      child: Container(
        width: left ? 14 : double.infinity,
        height: left ? double.infinity : 10,
        decoration: BoxDecoration(
          color: AppColorScheme.accent.withValues(alpha: 0.15),
          border: switch (position) {
            NavbarPosition.left => Border(right: side),
            NavbarPosition.top => Border(bottom: side),
            _ => Border(top: side),
          },
        ),
        child: left
            ? Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: dashes)
            : Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: dashes),
      ),
    );
  }
}

/// Una opción con imagen.
class FluxerSetupCard extends StatelessWidget {
  const FluxerSetupCard({
    super.key,
    required this.image,
    required this.label,
    this.hint,
    this.aspect,
    this.beside = false,
    required this.selected,
    this.autofocus = false,
    required this.onTap,
  });

  final String image;
  final String label;
  final String? hint;

  /// Ancho entre alto de la imagen; sin él, llena lo que quede.
  final double? aspect;

  /// El texto, al lado de la imagen en vez de debajo.
  final bool beside;
  final bool selected;
  final bool autofocus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final picture = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.asset(image, fit: BoxFit.cover, width: double.infinity),
    );
    return _Choice(
      selected: selected,
      autofocus: autofocus,
      onTap: onTap,
      child: beside
          ? Row(
              spacing: 14,
              children: [
                Expanded(child: AspectRatio(aspectRatio: aspect!, child: picture)),
                Expanded(child: _OptionText(label: label, hint: hint, trailing: _Mark(selected))),
              ],
            )
          : Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (aspect != null) AspectRatio(aspectRatio: aspect!, child: picture) else Expanded(child: picture),
          const SizedBox(height: 8),
          _OptionText(label: label, hint: hint, trailing: _Mark(selected)),
        ],
      ),
    );
  }
}

/// Una opción de texto.
class FluxerSetupOption extends StatelessWidget {
  const FluxerSetupOption({
    super.key,
    this.leading,
    required this.label,
    required this.selected,
    this.autofocus = false,
    this.focusNode,
    this.onFocus,
    required this.onTap,
  });

  final Widget? leading;
  final String label;
  final bool selected;
  final bool autofocus;
  final FocusNode? focusNode;

  /// También al pasar el ratón por encima.
  final VoidCallback? onFocus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Choice(
        selected: selected,
        autofocus: autofocus,
        focusNode: focusNode,
        onFocus: onFocus,
        onTap: onTap,
        child: _OptionText(leading: leading, label: label, trailing: _Mark(selected)),
      );
}

class _Mark extends StatelessWidget {
  const _Mark(this.selected);

  final bool selected;

  @override
  Widget build(BuildContext context) => Icon(
        selected ? Icons.check_circle : Icons.circle_outlined,
        size: 22,
        color: selected ? AppColorScheme.accent : AppColorScheme.onSurface.withValues(alpha: 0.4),
      );
}

class _OptionText extends StatelessWidget {
  const _OptionText({this.leading, required this.label, this.hint, required this.trailing});

  final Widget? leading;
  final String label;
  final String? hint;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          if (leading case final leading?) ...[leading, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: AppColorScheme.onSurface, fontSize: hint == null ? 15 : 18, fontWeight: FontWeight.w700)),
                if (hint != null) Text(hint!, style: TextStyle(color: AppColorScheme.onSurface.withValues(alpha: 0.7), fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          trailing,
        ],
      );
}

class _Choice extends StatefulWidget {
  const _Choice({required this.selected, required this.autofocus, this.focusNode, this.onFocus, required this.onTap, required this.child});

  final bool selected;
  final bool autofocus;
  final FocusNode? focusNode;
  final VoidCallback? onFocus;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final ring = _focused || widget.selected;
    return Semantics(
      button: true,
      selected: widget.selected,
      child: InkWell(
        autofocus: widget.autofocus,
        focusNode: widget.focusNode,
        borderRadius: BorderRadius.circular(14),
        onHover: (h) {
          if (h) widget.onFocus?.call();
        },
        onFocusChange: (f) {
          setState(() => _focused = f);
          if (!f) return;
          widget.onFocus?.call();
          unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150)));
        },
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: widget.selected
                ? Color.alphaBlend(AppColorScheme.accent.withValues(alpha: 0.12), AppColorScheme.surface)
                : AppColorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _focused
                  ? AppColorScheme.onSurface
                  : ring
                      ? AppColorScheme.accent
                      : AppColorScheme.onSurface.withValues(alpha: 0.12),
              width: ring ? 2.5 : 1,
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
