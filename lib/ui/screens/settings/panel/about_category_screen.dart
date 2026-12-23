part of '../settings_side_panel.dart';

class _AboutCategoryScreen extends StatelessWidget {
  const _AboutCategoryScreen();

  @override
  Widget build(BuildContext context) {
    final appVersion = AppBeta.label(GetIt.instance<DeviceInfo>().appVersion);
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: buildSettingsAppBar(context, Text(l10n.aboutTitle)),
      body: ListView(
        children: [
          const SizedBox(height: 24),
          Center(
            child: const FluxerThemeLogo(height: 72) /* FLUXER: el del tema */,
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              l10n.versionValue(appVersion),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          // FLUXER: base de Moonfin y código fuente como enlace, bajo la versión.
          if (!FluxerFeatures.moonfinAboutTiles) ...[
            const SizedBox(height: 2),
            Center(
              child: Text(
                FluxerStrings.of(context).basedOnMoonfin(fluxerMoonfinBase),
                style: TextStyle(fontSize: 12, color: AppColorScheme.onSurface.withValues(alpha: 0.5)),
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: FluxerLink(
                icon: Icons.code,
                label: l10n.sourceCode,
                onTap: () => showQrOrLaunch(context, url: l10n.sourceCodeUrl, title: l10n.sourceCode),
              ),
            ),
          ],
          const SizedBox(height: 16),
          const Divider(),
          _SectionHeader(l10n.settingsAppInfo),
          adaptiveListSection(
            children: [
              if (FluxerFeatures.moonfinAboutTiles) // FLUXER: la versión ya va arriba
              _TvSettingsListTile(
                autofocus: true,
                leading: const Icon(Icons.info_outline),
                title: Text(l10n.version),
                subtitle: Text(FluxerStrings.of(context).versionWithBase(fluxerVersion, fluxerMoonfinBase)), // FLUXER:
                trailing: const SizedBox.shrink(),
                onTap: () {
                  if (FluxerFeatures.games) AfterHoursTrigger.press(context); // FLUXER:
                },
              ),
              if (AppDistribution.supportsInAppUpdates)
                const _CheckForUpdatesTile(),
              if (FluxerBackgroundUpdate.supported) // FLUXER:
                const _FluxerAutoInstallTile(),
              if (AppDistribution.supportsInAppUpdates) // FLUXER:
                const _FluxerBetaUpdatesTile(),
              if (FluxerFeatures.moonfinAboutTiles) // FLUXER: enlace bajo la versión
              _TvSettingsListTile(
                leading: const Icon(Icons.code),
                title: Text(l10n.sourceCode),
                subtitle: Text(l10n.sourceCodeUrl),
                onTap: () => showQrOrLaunch(
                  context,
                  url: 'https://github.com/Moonfin-Client/Moonfin-Core',
                  title: l10n.sourceCode,
                ),
              ),
              if (FluxerFeatures.moonfinCommunityLinks) // FLUXER:
              _TvSettingsListTile(
                leading: const Icon(Icons.bug_report),
                title: Text(l10n.settingsReportAnIssue),
                subtitle: Text(l10n.settingsReportAnIssueSubtitle),
                onTap: () => showQrOrLaunch(
                  context,
                  url: 'https://github.com/Moonfin-Client/Moonfin-Core/issues',
                  title: l10n.settingsReportAnIssue,
                ),
              ),
              _TvSettingsListTile(
                leading: const Icon(Icons.troubleshoot),
                title: const Text('Diagnostics & Logging'),
                subtitle: const Text(
                  'Capture media, login and network logs and send them to the '
                  'server as a report',
                ),
                onTap: () => context.pushSettingsScreen(
                  const DiagnosticsSettingsScreen(),
                ),
              ),
              if (PlatformDetection.useDesktopUi)
                _TvSettingsListTile(
                  leading: const Icon(Icons.keyboard_outlined),
                  title: Text(l10n.keyboardShortcutsTitle),
                  subtitle: Text(l10n.keyboardShortcutsSubtitle),
                  onTap: () => context.pushSettingsScreen(
                    const _KeyboardShortcutsScreen(),
                  ),
                ),
              if (FluxerFeatures.setupWizard) // FLUXER:
              _TvSettingsListTile(
                leading: const Icon(Icons.auto_awesome),
                title: Text(l10n.runSetupAgain),
                // Asking again on purpose says more than the stored answers do,
                // so a deliberate re-run offers every question back.
                onTap: () {
                  GetIt.instance<SetupWizardGate>().beginRerun();
                  context.navigateTopLevel(Destinations.setup);
                },
              ),
              if (FluxerFeatures.moonfinCommunityLinks) // FLUXER:
              _TvSettingsListTile(
                leading: const Icon(Icons.forum),
                title: Text(l10n.settingsJoinDiscord),
                subtitle: Text(l10n.settingsJoinDiscordSubtitle),
                onTap: () => showQrOrLaunch(
                  context,
                  url: 'https://discord.gg/moonfin',
                  title: l10n.settingsJoinTheDiscord,
                ),
              ),
              if (FluxerFeatures.moonfinCommunityLinks) // FLUXER:
              _TvSettingsListTile(
                leading: const Icon(Icons.favorite),
                title: Text(l10n.settingsSupportMoonfin),
                subtitle: Text(l10n.settingsSupportMoonfinSubtitle),
                onTap: () => showSupportDialog(context),
              ),
            ],
          ),
          _SectionHeader(l10n.settingsLegal),
          adaptiveListSection(
            children: [
              _TvSettingsListTile(
                leading: const Icon(Icons.description),
                title: Text(l10n.settingsLicenses),
                subtitle: Text(l10n.settingsOpenSourceLicenseNotices),
                onTap: () => showQrOrLaunch(
                  context,
                  url:
                      'https://github.com/Moonfin-Client/Moonfin-Core/blob/main/LICENSE',
                  title: l10n.settingsLicenses,
                ),
              ),
              if (FluxerFeatures.moonfinCommunityLinks) // FLUXER:
              _TvSettingsListTile(
                leading: const Icon(Icons.privacy_tip),
                title: Text(l10n.settingsPrivacyPolicy),
                subtitle: Text(l10n.settingsPrivacyPolicySubtitle),
                onTap: () => showQrOrLaunch(
                  context,
                  url: 'https://moonfin.io/privacy',
                  title: l10n.settingsPrivacyPolicy,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CheckForUpdatesTile extends StatefulWidget {
  const _CheckForUpdatesTile();

  @override
  State<_CheckForUpdatesTile> createState() => _CheckForUpdatesTileState();
}

class _CheckForUpdatesTileState extends State<_CheckForUpdatesTile> {
  bool _checking = false;

  Future<void> _check() async {
    setState(() => _checking = true);
    await checkAndShowUpdateResult(context);
    if (!mounted) return;
    setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    // FLUXER: si al abrir la app se vio una versión nueva, «Actualizar a la
    // versión X» directamente; si no, «Buscar actualizaciones».
    return ValueListenableBuilder<DesktopUpdateInfo?>(
      valueListenable: fluxerKnownUpdate,
      builder: (context, known, _) {
        final s = FluxerStrings.of(context);
        if (known != null) {
          return _TvSettingsListTile(
            autofocus: true,
            leading: Icon(Icons.system_update_alt, color: AppColorScheme.accent),
            title: Text(s.updateToRelease(known.version.replaceFirst(RegExp('^[vV]'), ''))),
            subtitle: AnimatedBuilder(
              animation: Listenable.merge([FluxerBackgroundUpdate.downloading, FluxerBackgroundUpdate.progress, FluxerBackgroundUpdate.ready]),
              builder: (context, _) {
                final progress = FluxerBackgroundUpdate.progress.value;
                if (FluxerBackgroundUpdate.downloading.value == known.version && progress != null) {
                  return Text(s.updateDownloadingPercent((progress * 100).round()));
                }
                return Text(FluxerBackgroundUpdate.ready.value?.version == known.version ? s.updateInstallSubtitle : s.updateToVersionSubtitle);
              },
            ),
            onTap: () => fluxerStartUpdate(context, known, visible: true), // FLUXER: el instalador de Android, el que funciona en todos
          );
        }
        return _TvSettingsListTile(
          autofocus: true,
          leading: _checking
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.system_update_alt),
          title: Text(AppLocalizations.of(context).settingsCheckForUpdates),
          subtitle: Text(s.checkUpdatesSubtitle),
          onTap: _checking ? null : _check,
        );
      },
    );
  }
}

// FLUXER: «Siempre actualizado» o «Actualizar yo» (fluxer_auto_install.dart).
class _FluxerAutoInstallTile extends StatefulWidget {
  const _FluxerAutoInstallTile();

  @override
  State<_FluxerAutoInstallTile> createState() => _FluxerAutoInstallTileState();
}

class _FluxerAutoInstallTileState extends State<_FluxerAutoInstallTile> {
  bool _always = FluxerAutoInstall.enabled;

  Future<void> _choose() async {
    final s = FluxerStrings.of(context);
    Widget option(BuildContext dialogContext, bool always) => ListTile(
          autofocus: always == _always,
          leading: Icon(always == _always ? Icons.radio_button_checked : Icons.radio_button_unchecked),
          title: Text(always ? s.updateModeAlways : s.updateModeManual),
          subtitle: Text(always ? s.updateModeAlwaysHint : s.updateModeManualHint),
          onTap: () => Navigator.of(dialogContext).pop(always),
        );
    final chosen = await showFocusRestoringDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.updateModeTitle),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [option(dialogContext, true), option(dialogContext, false)],
            ),
          ),
        ),
      ),
    );
    if (chosen == null || chosen == _always || !mounted) return;
    setState(() => _always = chosen);
    await FluxerAutoInstall.setEnabled(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return _TvSettingsListTile(
      leading: const Icon(Icons.update),
      title: Text(s.updateModeTitle),
      subtitle: Text(_always ? s.updateModeAlways : s.updateModeManual),
      onTap: _choose,
    );
  }
}

// FLUXER: «Recibir versiones beta».
class _FluxerBetaUpdatesTile extends StatefulWidget {
  const _FluxerBetaUpdatesTile();

  @override
  State<_FluxerBetaUpdatesTile> createState() => _FluxerBetaUpdatesTileState();
}

class _FluxerBetaUpdatesTileState extends State<_FluxerBetaUpdatesTile> {
  bool _on = FluxerBetaChannel.enabled;

  void _toggle() {
    setState(() => _on = !_on);
    unawaited(FluxerBetaChannel.setEnabled(_on).then((_) => fluxerForgetUpdate()));
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return _TvSettingsListTile(
      leading: const Icon(Icons.science_outlined),
      title: Text(s.betaUpdates),
      subtitle: Text(s.betaUpdatesSubtitle),
      trailing: IgnorePointer(
        child: Switch.adaptive(value: _on, onChanged: (_) {}),
      ),
      onTap: _toggle,
    );
  }
}
