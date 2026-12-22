import 'dart:convert';
import 'dart:io';

import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../fluxer/fluxer_build_info.dart'; // FLUXER:
import '../../fluxer/update/fluxer_apk_asset.dart'; // FLUXER:
import '../../fluxer/update/fluxer_beta_channel.dart'; // FLUXER:
import '../../preference/user_preferences.dart';
import '../../util/app_distribution.dart';

enum DesktopUpdateCheckStatus {
  updateAvailable,
  upToDate,
  checkFailed,
  unsupportedPlatform,
  managedByStore,
  disabledByPreference,
  rateLimited,
  alreadyNotified,
}

class DesktopUpdateCheckResult {
  final DesktopUpdateCheckStatus status;
  final DesktopUpdateInfo? update;

  const DesktopUpdateCheckResult({
    required this.status,
    this.update,
  });
}

class DesktopUpdateInfo {
  final String version;

  /// Direct download link for the matching release asset, or the releases page
  /// when there is no single asset to pick (e.g. Linux).
  final Uri downloadUri;
  final String releaseNotesUrl;

  // FLUXER: tamaño y SHA-256 del archivo, para comprobar la descarga.
  final int? fluxerSize;
  final String? fluxerSha256;
  // FLUXER: diferencias desde otras versiones, por los 16 primeros caracteres
  // del SHA-256 del APK instalado (fluxer_apk_patch.dart).
  final Map<String, FluxerPatchAsset> fluxerPatches;
  // FLUXER: la «base» de Android de la versión (fluxer/runtime_base.sh): si es
  // la del APK instalado, se aplica sin reinstalar. Null si no la publica.
  final String? fluxerRuntimeBase;

  const DesktopUpdateInfo({
    this.fluxerPatches = const {}, // FLUXER:
    this.fluxerRuntimeBase, // FLUXER:
    this.fluxerSize, // FLUXER:
    this.fluxerSha256, // FLUXER:
    required this.version,
    required this.downloadUri,
    required this.releaseNotesUrl,
  });
}

class AppUpdateService {
  AppUpdateService(this._store, this._userPreferences);

  static const _latestReleaseHost = 'api.github.com';
  static const _latestReleasePath = '/repos/Moonfin-Client/Moonfin-Core/releases/latest';
  static const _checkCooldown = Duration(hours: 24);

  static const _lastCheckMsKey = 'app_update_last_check_ms';
  static const _lastNotifiedVersionKey = 'app_update_last_notified_version';

  /// Installers that deliver their own updates. The distribution channel only
  /// records which artifact a build came from, and stores that redistribute the
  /// sideload APK unchanged (the Amazon Appstore does) would otherwise offer a
  /// GitHub download they can never install.
  static const _storeInstallerPackages = <String>{
    'com.android.vending',
    'com.amazon.venezia',
    'com.sec.android.app.samsungapps',
    'com.huawei.appmarket',
    'com.xiaomi.mipicks',
    'org.fdroid.fdroid',
    'org.fdroid.basic',
    'com.looker.droidify',
    'com.machiav3lli.fdroid',
  };

  static bool isStoreInstaller(String? installer) {
    return _storeInstallerPackages.contains(
      installer?.trim().toLowerCase() ?? '',
    );
  }

  final PreferenceStore _store;
  final UserPreferences _userPreferences;

  Future<DesktopUpdateInfo?> checkForUpdateIfDue() async {
    final result = await _checkForUpdate(
      enforceCooldown: true,
      respectNotificationPreference: true,
      suppressIfAlreadyNotified: true,
    );
    return result.update;
  }

  // FLUXER: al abrir la app se busca siempre, aunque ya se haya buscado o
  // descartado el aviso de esa versión (respeta el interruptor de avisos).
  Future<DesktopUpdateInfo?> fluxerCheckOnLaunch() async {
    final result = await _checkForUpdate(
      enforceCooldown: false,
      respectNotificationPreference: true,
      suppressIfAlreadyNotified: false,
    );
    return result.update;
  }

  Future<DesktopUpdateInfo?> checkForUpdateNow() async {
    final result = await checkForUpdateNowDetailed();
    return result.update;
  }

  Future<DesktopUpdateCheckResult> checkForUpdateNowDetailed() {
    return _checkForUpdate(
      enforceCooldown: false,
      respectNotificationPreference: false,
      suppressIfAlreadyNotified: false,
    );
  }

  Future<DesktopUpdateCheckResult> _checkForUpdate({
    required bool enforceCooldown,
    required bool respectNotificationPreference,
    required bool suppressIfAlreadyNotified,
  }) async {
    if (!AppDistribution.supportsInAppUpdates) {
      return const DesktopUpdateCheckResult(
        status: DesktopUpdateCheckStatus.unsupportedPlatform,
      );
    }

    if (await _isStoreInstalled()) {
      return const DesktopUpdateCheckResult(
        status: DesktopUpdateCheckStatus.managedByStore,
      );
    }

    if (respectNotificationPreference) {
      final notificationsEnabled = _userPreferences.get(UserPreferences.updateNotificationsEnabled);
      if (!notificationsEnabled) {
        return const DesktopUpdateCheckResult(
          status: DesktopUpdateCheckStatus.disabledByPreference,
        );
      }
    }

    final now = DateTime.now().toUtc();
    final lastCheckMs = _store.getInt(_lastCheckMsKey);
    if (enforceCooldown && lastCheckMs != null && lastCheckMs > 0) {
      final lastCheckAt = DateTime.fromMillisecondsSinceEpoch(lastCheckMs, isUtc: true);
      if (now.difference(lastCheckAt) < _checkCooldown) {
        return const DesktopUpdateCheckResult(
          status: DesktopUpdateCheckStatus.rateLimited,
        );
      }
    }

    await _store.setInt(_lastCheckMsKey, now.millisecondsSinceEpoch);

    final release = await _fetchLatestRelease();
    if (release == null) {
      return const DesktopUpdateCheckResult(
        status: DesktopUpdateCheckStatus.checkFailed,
      );
    }

    final currentVersion = await _currentAppVersion();
    if (!_isNewerVersion(release.version, currentVersion)) {
      return const DesktopUpdateCheckResult(
        status: DesktopUpdateCheckStatus.upToDate,
      );
    }

    final lastNotified = _store.getString(_lastNotifiedVersionKey);
    if (suppressIfAlreadyNotified &&
        _normalizeVersion(lastNotified) == _normalizeVersion(release.version)) {
      return const DesktopUpdateCheckResult(
        status: DesktopUpdateCheckStatus.alreadyNotified,
      );
    }

    await _store.setString(_lastNotifiedVersionKey, release.version);

    final asset = _selectAsset(release.assets);
    return DesktopUpdateCheckResult(
      status: DesktopUpdateCheckStatus.updateAvailable,
      update: DesktopUpdateInfo(
        version: release.version,
        downloadUri: asset != null
            ? Uri.parse(asset.downloadUrl)
            : Uri.parse(release.releaseNotesUrl),
        fluxerSize: asset?.size, // FLUXER:
        fluxerSha256: asset?.sha256, // FLUXER:
        fluxerPatches: _fluxerPatches(release.assets, asset), // FLUXER:
        fluxerRuntimeBase: _fluxerRuntimeBase(release.assets), // FLUXER:
        releaseNotesUrl: release.releaseNotesUrl,
      ),
    );
  }

  /// Whether a store installed this copy. Only the Android APK channel can end
  /// up store-installed while still carrying the in-app updater.
  Future<bool> _isStoreInstalled() async {
    if (AppDistribution.channel != DistributionChannel.apk) return false;

    try {
      final packageInfo = await PackageInfo.fromPlatform();
      return isStoreInstaller(packageInfo.installerStore);
    } catch (_) {
      return false;
    }
  }

  Future<String> _currentAppVersion() async {
    // FLUXER: la versión completa (con -beta.N); en Windows el .exe no la guarda.
    if (fluxerVersion.isNotEmpty) return fluxerVersion;
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final version = packageInfo.version.trim();
      if (version.isNotEmpty) {
        return version;
      }
    } catch (_) {}
    return '0.0.0';
  }

  Future<_LatestRelease?> _fetchLatestRelease() async {
    final client = HttpClient()
      ..userAgent = 'MoonfinUpdateChecker/1.0'
      ..connectionTimeout = const Duration(seconds: 10);

    try {
      // FLUXER: con «Recibir versiones beta», la más alta de la lista
      // (también las pre-release); sin él, la última estable.
      final beta = FluxerBetaChannel.enabled;
      final path = beta
          ? _latestReleasePath.replaceFirst(RegExp(r'/latest$'), '')
          : _latestReleasePath;
      final request = await client.getUrl(
        Uri.https(_latestReleaseHost, path, beta ? const {'per_page': '30'} : null),
      );
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');

      final response = await request.close().timeout(const Duration(seconds: 10));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        return null;
      }

      final body = await response.transform(utf8.decoder).join();
      var decoded = jsonDecode(body);
      if (beta && decoded is List) decoded = _fluxerHighestRelease(decoded); // FLUXER:
      if (decoded is! Map<String, dynamic>) {
        return null;
      }

      final tagName = decoded['tag_name']?.toString();
      if (tagName == null || tagName.trim().isEmpty) {
        return null;
      }

      final htmlUrl = decoded['html_url']?.toString() ??
          'https://github.com/Moonfin-Client/Moonfin-Core/releases/latest';

      final assetsJson = decoded['assets'];
      final assets = <_ReleaseAsset>[];
      if (assetsJson is List) {
        for (final asset in assetsJson) {
          if (asset is! Map) {
            continue;
          }
          final name = asset['name']?.toString();
          final downloadUrl = asset['browser_download_url']?.toString();
          if (name == null || name.isEmpty || downloadUrl == null || downloadUrl.isEmpty) {
            continue;
          }
          final digest = asset['digest']?.toString() ?? ''; // FLUXER:
          assets.add(_ReleaseAsset(
            name: name,
            downloadUrl: downloadUrl,
            size: (asset['size'] as num?)?.toInt(), // FLUXER:
            sha256: digest.startsWith('sha256:') ? digest.substring(7) : null, // FLUXER:
          ));
        }
      }

      return _LatestRelease(version: tagName, assets: assets, releaseNotesUrl: htmlUrl);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Asset to download for this build's channel, or null when there is no
  /// single asset to pick (Linux) or none matched.
  _ReleaseAsset? _selectAsset(List<_ReleaseAsset> assets) {
    if (assets.isEmpty) return null;

    switch (AppDistribution.channel) {
      case DistributionChannel.apk:
        return _firstByExtension(assets, [?fluxerApkSuffix(), '.apk']); // FLUXER: el de este procesador, o el completo
      case DistributionChannel.macosDmg:
        return _firstByExtension(assets, const ['.dmg']);
      case DistributionChannel.windows:
        final isArm64 = Platform.version.toLowerCase().contains('windows_arm64');
        if (isArm64) {
          return _firstWhere(assets, '.exe', requireSubstring: 'arm64') ??
              _firstByExtension(assets, const ['.exe']);
        } else {
          return _firstWhere(assets, '.exe', excludeSubstring: 'arm64') ??
              _firstByExtension(assets, const ['.exe']);
        }
      default:
        return null;
    }
  }

  // FLUXER: «FluxerPlayer_Android_arm64-v8a_<huella>.patch», solo si se baja
  // el de este procesador (los hace fluxer/make_patch.py).
  Map<String, FluxerPatchAsset> _fluxerPatches(List<_ReleaseAsset> assets, _ReleaseAsset? chosen) {
    final suffix = fluxerApkSuffix();
    if (AppDistribution.channel != DistributionChannel.apk || suffix == null || chosen == null) return const {};
    if (!chosen.name.toLowerCase().endsWith(suffix)) return const {};
    final pattern = RegExp('${RegExp.escape(suffix.replaceFirst('.update', ''))}_([0-9a-f]{16})\\.patch\$');
    return {
      for (final a in assets)
        if (pattern.firstMatch(a.name.toLowerCase()) case final m?)
          m.group(1)!: FluxerPatchAsset(Uri.parse(a.downloadUrl), a.size),
    };
  }

  // FLUXER: «FluxerPlayer_Android_base_<base>.txt» (fluxer-release.yml).
  String? _fluxerRuntimeBase(List<_ReleaseAsset> assets) {
    final pattern = RegExp(r'^fluxerplayer_android_base_(b[0-9a-f]{16})\.txt$');
    for (final a in assets) {
      if (pattern.firstMatch(a.name.toLowerCase()) case final m?) return m.group(1);
    }
    return null;
  }

  _ReleaseAsset? _firstWhere(
    List<_ReleaseAsset> assets,
    String extension, {
    String? requireSubstring,
    String? excludeSubstring,
  }) {
    for (final asset in assets) {
      final lower = asset.name.toLowerCase();
      if (!lower.endsWith(extension)) continue;
      if (requireSubstring != null && !lower.contains(requireSubstring)) continue;
      if (excludeSubstring != null && lower.contains(excludeSubstring)) continue;
      return asset;
    }
    return null;
  }

  _ReleaseAsset? _firstByExtension(List<_ReleaseAsset> assets, List<String> preferredExtensions) {
    for (final extension in preferredExtensions) {
      for (final asset in assets) {
        if (asset.name.toLowerCase().endsWith(extension)) {
          return asset;
        }
      }
    }
    return null;
  }

  // FLUXER: la versión más alta que no sea borrador y traiga archivo para esta plataforma.
  Map<String, dynamic>? _fluxerHighestRelease(List<dynamic> releases) {
    Map<String, dynamic>? best;
    for (final r in releases) {
      if (r is! Map<String, dynamic> || r['draft'] == true) continue;
      final tag = r['tag_name']?.toString();
      if (tag == null || tag.trim().isEmpty) continue;
      // Sin archivo para esta plataforma (p. ej. una beta solo con el APK), no.
      final files = [
        for (final f in (r['assets'] as List?) ?? const [])
          if (f is Map && f['name'] != null)
            _ReleaseAsset(name: f['name'].toString(), downloadUrl: f['browser_download_url']?.toString() ?? ''),
      ];
      const withFile = {DistributionChannel.apk, DistributionChannel.windows, DistributionChannel.macosDmg};
      if (withFile.contains(AppDistribution.channel) && _selectAsset(files) == null) continue;
      if (best == null || fluxerCompareVersions(tag, best['tag_name'].toString()) > 0) best = r;
    }
    return best;
  }

  bool _isNewerVersion(String candidate, String current) {
    // FLUXER: tiene en cuenta -beta.N (1.2.0-beta.1 < 1.2.0).
    return fluxerCompareVersions(candidate, current) > 0;
  }

  // ignore: unused_element
  bool _moonfinIsNewerVersion(String candidate, String current) {
    final candidateParts = _parseSemverCore(candidate);
    final currentParts = _parseSemverCore(current);
    final maxLength = candidateParts.length > currentParts.length
        ? candidateParts.length
        : currentParts.length;

    for (var i = 0; i < maxLength; i++) {
      final left = i < candidateParts.length ? candidateParts[i] : 0;
      final right = i < currentParts.length ? currentParts[i] : 0;
      if (left > right) {
        return true;
      }
      if (left < right) {
        return false;
      }
    }
    return false;
  }

  List<int> _parseSemverCore(String raw) {
    final normalized = _normalizeVersion(raw);
    if (normalized.isEmpty) {
      return const [0, 0, 0];
    }

    final core = normalized.split('-').first.split('+').first;
    final pieces = core.split('.');
    final numbers = <int>[];
    for (final piece in pieces) {
      final value = int.tryParse(piece.replaceAll(RegExp(r'[^0-9]'), ''));
      numbers.add(value ?? 0);
    }
    while (numbers.length < 3) {
      numbers.add(0);
    }
    return numbers;
  }

  String _normalizeVersion(String? raw) {
    if (raw == null) {
      return '';
    }
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
      return trimmed.substring(1);
    }
    return trimmed;
  }
}

class _LatestRelease {
  final String version;
  final List<_ReleaseAsset> assets;
  final String releaseNotesUrl;

  const _LatestRelease({
    required this.version,
    required this.assets,
    required this.releaseNotesUrl,
  });
}

// FLUXER: un fichero de diferencias de la versión.
class FluxerPatchAsset {
  final Uri uri;
  final int? size;
  const FluxerPatchAsset(this.uri, this.size);
}

class _ReleaseAsset {
  final String name;
  final String downloadUrl;
  final int? size; // FLUXER:
  final String? sha256; // FLUXER:

  const _ReleaseAsset({required this.name, required this.downloadUrl, this.size, this.sha256});
}
