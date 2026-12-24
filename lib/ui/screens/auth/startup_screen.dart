import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:server_core/server_core.dart';

import '../../../auth/repositories/server_repository.dart';
import '../../../auth/repositories/session_repository.dart';
import '../../../auth/store/authentication_preferences.dart';
import '../../../auth/store/credential_store.dart';
import '../../../data/services/connectivity_service.dart';
import '../../../fluxer/home/fluxer_startup_preload.dart'; // FLUXER:
import '../../../fluxer/home/fluxer_startup_times.dart'; // FLUXER:
import '../../../fluxer/hub/fluxer_server_startup_list.dart'; // FLUXER:
import '../../../fluxer/update/fluxer_startup_update.dart'; // FLUXER:
import '../../../l10n/app_localizations.dart';
import '../../../util/pin_code_util.dart';
import '../../../preference/preference_constants.dart';
import '../../../preview/preview_mode.dart';
import '../../../preview/preview_session.dart';
import '../../navigation/destinations.dart';
import '../../widgets/adaptive/adaptive_dialog.dart';
import '../../widgets/overlay_sheet.dart';
import '../../widgets/pin_entry_dialog.dart';
import '../../widgets/focus/request_initial_focus.dart';
import '../../../fluxer/theme/fluxer_decoration.dart'; // FLUXER:

class StartupScreen extends StatefulWidget {
  final bool bootstrapActiveSession;

  const StartupScreen({
    super.key,
    this.bootstrapActiveSession = false,
  });

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeIn,
    );
    _fadeController.forward();
    FluxerStartupTimes.onLoadingScreen(); // FLUXER:
    FluxerStartupLog.begin(); // FLUXER:
    _initialize();
  }

  @override
  void dispose() {
    FluxerStartupUpdate.leave(); // FLUXER:
    FluxerStartupLog.end(); // FLUXER:
    _fadeController.dispose();
    super.dispose();
  }

  /// On a cold boot the app can win the race against Wi-Fi association and
  /// see the device as offline for a few seconds. Waiting here keeps the
  /// splash up briefly instead of bouncing the user to the offline fallback.
  /// Once online, also settle server reachability (the boot-time check runs
  /// before a client exists) so home loads in the right online/offline mode.
  Future<void> _waitForNetworkSettle() async {
    final connectivity = GetIt.instance<ConnectivityService>();
    var cameOnline = false;
    if (!connectivity.isOnline) {
      cameOnline = await connectivity.waitForOnline(const Duration(seconds: 2));
    }
    // FLUXER: lo del Hub (diseño de Inicio y tema), a la vez que los servidores.
    if (connectivity.isOnline) FluxerStartupPreload.prepare();
    // A server that just left the token check's ping unanswered is already
    // marked down and retried in the background, so asking again would only
    // hold the splash. A network that only now came up still gets its check.
    if (connectivity.isOnline &&
        (cameOnline || connectivity.serverReachable) &&
        GetIt.instance.isRegistered<MediaServerClient>()) {
      try {
        await connectivity.recheckNow(budget: const Duration(seconds: 2));
      } catch (_) {}
    }
    // FLUXER: los demás servidores de la sesión; el que no contesta, apartado.
    if (connectivity.isOnline) await FluxerServerStartupList.check();
    FluxerStartupTimes.mark(FluxerStartupPart.servers); // FLUXER:
    // FLUXER: Inicio, cargado antes de entrar, mientras se mira la actualización.
    await Future.wait([
      if (connectivity.isOnline && mounted) FluxerStartupPreload.run(context),
      FluxerStartupUpdate.wait(), // FLUXER: actualizar antes de entrar
    ]);
    FluxerStartupTimes.mark(FluxerStartupPart.update); // FLUXER:
    // FLUXER: «Abriendo Inicio…» pintado antes de montar Inicio, que tarda.
    FluxerStartupLog.stage.value = FluxerStartupStage.opening;
    await WidgetsBinding.instance.endOfFrame;
  }

  Future<void> _initialize() async {
    unawaited(FluxerStartupUpdate.start()); // FLUXER: «Siempre actualizado»
    final session = GetIt.instance<SessionRepository>();
    final serverRepo = GetIt.instance<ServerRepository>();
    final credentialStore = GetIt.instance<CredentialStore>();
    final authPrefs = GetIt.instance<AuthenticationPreferences>();

    if (session.state != SessionState.ready) {
      // Never wait here forever. A session that cannot finish restoring would
      // otherwise hold the splash with nothing on screen to say why.
      await session.stateStream
          .firstWhere((s) => s == SessionState.ready)
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () => SessionState.ready,
          );
    }

    await serverRepo.loadStoredServers();

    if (PreviewMode.active) {
      await startPreviewSession();
      return;
    }

    if (widget.bootstrapActiveSession && session.activeUserId != null) {
      await _waitForNetworkSettle();
      if (mounted) context.go(Destinations.home);
      return;
    }

    final behavior = authPrefs.loginBehavior;
    String? targetUserId;

    // Always start with the last-used server as a universal fallback so that
    // any edge case where a behavior-specific ID is not set still lands on
    // the correct server's user-select page rather than the Add Server screen.
    String? targetServerId = authPrefs.savedLastServerId.isNotEmpty
        ? authPrefs.savedLastServerId
        : null;

    if (behavior == UserSelectBehavior.lastUser) {
      targetUserId = authPrefs.savedLastUserId;
    } else if (behavior == UserSelectBehavior.currentUser) {
      final autoServerId = authPrefs.savedAutoLoginServerId;
      if (autoServerId.isNotEmpty) targetServerId = autoServerId;
      targetUserId = authPrefs.savedAutoLoginUserId;
    }

    bool pinEnabledForAutoLoginUser = false;
    if (targetUserId != null && targetUserId.isNotEmpty) {
      final store = GetIt.instance<PreferenceStore>();
      final pinUtil = PinCodeUtil(store, targetUserId);
      pinEnabledForAutoLoginUser = pinUtil.isPinEnabled;
    }

    final restored = (authPrefs.shouldAlwaysAuthenticate || pinEnabledForAutoLoginUser)
        ? false
        : await session.restoreSession();

    if (!mounted) return;

    // Read the flag either way so a one-off failure doesn't carry over to the
    // next launch, but only warn when it cost the user something. A session
    // that came back has the token it needs and the warning is just noise.
    final storageFailed = credentialStore.consumeSecureStorageUnavailable();
    if (storageFailed && !(restored && session.activeUserId != null)) {
      await _showSecureStorageWarning();
      if (!mounted) return;
    }

    if (restored && session.activeUserId != null) {
      final store = GetIt.instance<PreferenceStore>();
      final pinUtil = PinCodeUtil(store, session.activeUserId!);

      if (pinUtil.isPinEnabled) {
        FluxerStartupTimes.pause(); // FLUXER:
        final verified = await PinEntryDialog.show(
          context,
          mode: PinEntryMode.verify,
          onVerify: pinUtil.verifyPin,
          onForgotPin: () {
            if (mounted) context.go(Destinations.serverSelect);
          },
        );

        FluxerStartupTimes.resume(); // FLUXER:
        if (!verified) {
          if (mounted) context.go(Destinations.serverSelect);
          return;
        }
      }

      FluxerStartupTimes.mark(FluxerStartupPart.session); // FLUXER:
      await _waitForNetworkSettle();
      FluxerStartupTimes.entering(); // FLUXER:
      if (mounted) context.go(Destinations.home);
    } else {
      if (mounted) {
        if (targetServerId != null && targetServerId.isNotEmpty) {
          // A previously-used server is known — go straight to user selection
          // for that server rather than the Add Server page.
          context.go('${Destinations.server}?serverId=$targetServerId');
        } else {
          context.go(Destinations.serverSelect);
        }
      }
    }
  }

  Future<void> _showSecureStorageWarning() async {
    final l10n = AppLocalizations.of(context);
    await showFocusRestoringDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (context) => AlertDialog.adaptive(
        title: Text(l10n.secureStorageUnavailable),
        content: Text(
          l10n.secureStorageUnavailableMessage,
        ),
        actions: [
          adaptiveDialogAction(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.ok),
          ),
        ],
      ),
    );
  }

  bool get _isLargeScreen {
    final platform = defaultTargetPlatform;
    return platform == TargetPlatform.linux ||
        platform == TargetPlatform.macOS ||
        platform == TargetPlatform.windows;
  }

  @override
  Widget build(BuildContext context) =>
      RequestInitialFocus(child: _buildContent(context));

  Widget _buildContent(BuildContext context) {
    final gradientColors = [
      AppColorScheme.background,
      AppColorScheme.surfaceVariant,
      AppColorScheme.surface,
    ];
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradientColors,
          ),
        ),
        child: Stack(children: [ // FLUXER: con las conexiones abajo
        Center(
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FluxerThemeLogo(height: _isLargeScreen ? 80 : 56), // FLUXER: el del tema
                const SizedBox(height: 32),
                SizedBox(
                  height: 24,
                  width: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColorScheme.accent.withValues(alpha: 0.7),
                  ),
                ),
                const FluxerStartupUpdateStatus(), // FLUXER:
                const FluxerServerStartupList(), // FLUXER:
              ],
            ),
          ),
        ),
        // FLUXER: el Hub y cada servidor, abajo a la izquierda.
        Positioned(
          left: 32,
          right: 32,
          bottom: 28,
          child: SafeArea(
            top: false,
            child: FadeTransition(opacity: _fadeAnimation, child: const FluxerStartupConnections()),
          ),
        ),
        ]),
      ),
    );
  }
}
