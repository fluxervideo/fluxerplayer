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
import '../update/fluxer_auto_install.dart';
import '../update/fluxer_background_update.dart';
import '../update/fluxer_beta_channel.dart';
import '../update/fluxer_update_gate.dart';
import '../widgets/fluxer_wizard_button.dart';

const String fluxerSetupPath = '/fluxer-setup';

/// Se sube solo cuando hay algo grande que preguntar: vuelve a salir a todos,
/// una vez. 1-3: elegir tema. 4: modo Gaming y los demás pasos.
const _version = 4;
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
  final _continueFocus = FocusNode(debugLabel: 'fluxer_setup_continue');
  late final List<_Step> _steps;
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
    _steps = [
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
      if (GetIt.instance.isRegistered<SessionRepository>()) FluxerScreensaverVideos.refresh(),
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
    _continueFocus.dispose();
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
      return FluxerThemePickerScreen(step: s.setupStepOf(_index, _steps.length - 1), onDone: () => unawaited(_next()), onBack: _back);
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

  Widget _intro(FluxerStrings s) => Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(_phone ? 20 : 48),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/icons/app_icon.png', width: 72, height: 72),
                const SizedBox(height: 16),
                Text(
                  s.setupTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColorScheme.onBackground, fontSize: _phone ? 22 : 28, fontWeight: FontWeight.w800),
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
                  fluxerWizardButtonRow(
                    secondary: [FluxerWizardButton(label: s.skip, onPressed: _busy ? null : () => unawaited(_leave()))],
                    primary: FluxerWizardButton(label: s.setupStart, filled: true, autofocus: true, onPressed: _busy ? null : () => unawaited(_next())),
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
      padding: EdgeInsets.fromLTRB(pad, pad * 0.7, pad, pad * 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.setupStepOf(_index, _steps.length - 1),
            style: TextStyle(color: AppColorScheme.accent, fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(title, style: TextStyle(color: AppColorScheme.onBackground, fontSize: _phone ? 24 : 30, fontWeight: FontWeight.w800)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(color: AppColorScheme.onBackground.withValues(alpha: 0.7), fontSize: 14)),
          ],
          const SizedBox(height: 16),
          Expanded(child: child),
          const SizedBox(height: 12),
          fluxerWizardButtonRow(
            secondary: [FluxerWizardButton(label: s.back, onPressed: _busy ? null : _back)],
            primary: FluxerWizardButton(
              label: last ? s.setupFinish : s.continueLabel,
              filled: true,
              focusNode: _continueFocus,
              onPressed: _busy ? null : () => unawaited(_next()),
            ),
          ),
        ],
      ),
    );
  }

  /// Elegir con OK deja el foco en «Continuar», como al elegir tema.
  void _pick(VoidCallback change) {
    setState(change);
    if (PlatformDetection.isTV) _continueFocus.requestFocus();
  }

  Widget _mode(FluxerStrings s) {
    Widget card(bool gaming) => FluxerSetupCard(
          image: _asset(gaming ? 'mode_gaming' : 'mode_classic'),
          aspect: 1.57,
          label: gaming ? s.gamingMode : s.classicMode,
          hint: gaming ? s.gamingModeHint : s.classicModeHint,
          selected: _gaming == gaming,
          autofocus: _gaming == gaming,
          onTap: () => gaming ? _pick(() => _gaming = true) : setState(() => _gaming = false),
        );
    final positions = !_gaming && !FluxerGaming.classic(() => fluxerIsLocked(UserPreferences.navbarPosition.key));
    final names = {NavbarPosition.left: s.menuLeft, NavbarPosition.top: s.menuTop, NavbarPosition.bottom: s.menuBottom};
    const icons = {
      NavbarPosition.left: Icons.view_sidebar_outlined,
      NavbarPosition.top: Icons.web_asset_rounded,
      NavbarPosition.bottom: Icons.call_to_action_outlined,
    };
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
                // Que quepa entero, con la posición del menú debajo.
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).height * (PlatformDetection.isTV ? 1 : 1.15)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 24,
                  children: [Expanded(child: card(false)), Expanded(child: card(true))],
                ),
              ),
            ),
          if (positions) ...[
            const SizedBox(height: 20),
            Text(s.menuPosition, style: TextStyle(color: AppColorScheme.onBackground, fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final position in NavigationLayout.availableNavbarPositions)
                  SizedBox(
                    width: _phone ? double.infinity : 240,
                    child: FluxerSetupOption(
                      icon: icons[position],
                      label: names[position]!,
                      selected: _navbar == position,
                      onTap: () => _pick(() => _navbar = position),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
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
              onTap: () => _pick(() {
                _peek = value;
                onPick(value);
              }),
            ),
        ],
      ),
    );
    final shown = ExcludeSemantics(
      child: ExcludeFocus(
        child: IgnorePointer(
          child: AspectRatio(
            aspectRatio: setupPreviewSize().aspectRatio,
            child: SetupPreview(child: preview(_peek ?? selected)),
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
        maxCrossAxisExtent: _phone ? 220 : 320,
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
          onTap: () => _pick(() => _saver = saver),
        );
      },
    );
  }

  Widget _updates(FluxerStrings s) => SingleChildScrollView(
        child: Column(
          spacing: 12,
          children: [
            if (FluxerBackgroundUpdate.supported)
              FluxerSetupOption(
                label: s.autoInstallUpdates,
                hint: s.autoInstallUpdatesSubtitle,
                selected: _autoInstall,
                toggle: true,
                autofocus: true,
                onTap: () => setState(() => _autoInstall = !_autoInstall),
              ),
            if (AppDistribution.supportsInAppUpdates)
              FluxerSetupOption(
                label: s.betaUpdates,
                hint: s.betaUpdatesSubtitle,
                selected: _beta,
                toggle: true,
                onTap: () => setState(() => _beta = !_beta),
              ),
            FluxerSetupOption(
              label: s.banners,
              hint: s.bannersHint,
              selected: _banners,
              toggle: true,
              autofocus: !FluxerBackgroundUpdate.supported,
              onTap: () => setState(() => _banners = !_banners),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: AnimatedOpacity(
                opacity: _banners ? 1 : 0.35,
                duration: const Duration(milliseconds: 200),
                child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.asset(_asset('banners'))),
              ),
            ),
          ],
        ),
      );
}

/// Una opción con imagen.
class FluxerSetupCard extends StatelessWidget {
  const FluxerSetupCard({
    super.key,
    required this.image,
    required this.label,
    this.hint,
    this.aspect,
    required this.selected,
    this.autofocus = false,
    required this.onTap,
  });

  final String image;
  final String label;
  final String? hint;

  /// Ancho entre alto de la imagen; sin él, llena lo que quede.
  final double? aspect;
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
      child: Column(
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

/// Una opción de texto, de elegir una o ([toggle]) de encender y apagar.
class FluxerSetupOption extends StatelessWidget {
  const FluxerSetupOption({
    super.key,
    this.icon,
    required this.label,
    this.hint,
    required this.selected,
    this.toggle = false,
    this.autofocus = false,
    this.onFocus,
    required this.onTap,
  });

  final IconData? icon;
  final String label;
  final String? hint;
  final bool selected;
  final bool toggle;
  final bool autofocus;
  final VoidCallback? onFocus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Choice(
        selected: selected && !toggle,
        autofocus: autofocus,
        onFocus: onFocus,
        onTap: onTap,
        child: _OptionText(
          icon: icon,
          label: label,
          hint: hint,
          trailing: toggle ? ExcludeFocus(child: IgnorePointer(child: Switch.adaptive(value: selected, onChanged: (_) {}))) : _Mark(selected),
        ),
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
  const _OptionText({this.icon, required this.label, this.hint, required this.trailing});

  final IconData? icon;
  final String label;
  final String? hint;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          if (icon != null) ...[Icon(icon, color: AppColorScheme.onSurface), const SizedBox(width: 12)],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: AppColorScheme.onSurface, fontSize: 15, fontWeight: FontWeight.w700)),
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
  const _Choice({required this.selected, required this.autofocus, this.onFocus, required this.onTap, required this.child});

  final bool selected;
  final bool autofocus;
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
        borderRadius: BorderRadius.circular(14),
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
            color: AppColorScheme.surface,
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
