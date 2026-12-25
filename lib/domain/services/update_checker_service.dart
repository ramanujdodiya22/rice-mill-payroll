import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';

class UpdateException implements Exception {
  final String message;
  final String? downloadedInstallerPath;
  final bool allowManualFallback;

  const UpdateException(
    this.message, {
    this.downloadedInstallerPath,
    this.allowManualFallback = true,
  });

  @override
  String toString() => message;
}

class AppUpdateInfo {
  final String latestVersion;
  final String currentVersion;
  final bool isUpdateAvailable;
  final String releaseUrl;
  final String? downloadExeUrl;
  final String? downloadSha256Url;
  final String? expectedSha256;
  final int? expectedSizeBytes;
  final String? releaseNotes;

  const AppUpdateInfo({
    required this.latestVersion,
    required this.currentVersion,
    required this.isUpdateAvailable,
    required this.releaseUrl,
    this.downloadExeUrl,
    this.downloadSha256Url,
    this.expectedSha256,
    this.expectedSizeBytes,
    this.releaseNotes,
  });
}

typedef InstallerProcessStarter = Future<Process> Function(
  String executable,
  List<String> arguments,
);

/// Optional manual update checker & Inno Setup installer-based self-updater.
/// Never runs automatically in the background so core mill operations remain
/// 100% offline.
class UpdateCheckerService {
  final http.Client Function() _clientFactory;
  final InstallerProcessStarter _processStarter;
  final void Function(int code) _exitApp;
  final Directory Function() _tempDirProvider;

  UpdateCheckerService({
    http.Client Function()? clientFactory,
    InstallerProcessStarter? processStarter,
    void Function(int code)? exitApp,
    Directory Function()? tempDirProvider,
  })  : _clientFactory = clientFactory ?? http.Client.new,
        _processStarter = processStarter ?? _defaultProcessStarter,
        _exitApp = exitApp ?? exit,
        _tempDirProvider = tempDirProvider ?? (() => Directory.systemTemp);

  static Future<Process> _defaultProcessStarter(
    String executable,
    List<String> arguments,
  ) {
    return Process.start(
      executable,
      arguments,
      mode: ProcessStartMode.detached,
    );
  }

  static bool isTrustedGithubDownloadUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.isEmpty) return false;
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    return host == 'github.com' ||
        host.endsWith('.github.com') ||
        host == 'githubusercontent.com' ||
        host.endsWith('.githubusercontent.com');
  }

  Future<AppUpdateInfo> checkForUpdates() async {
    final client = _clientFactory();
    try {
      final response = await client
          .get(
            Uri.parse(AppConstants.githubReleasesApiUrl),
            headers: {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 404) {
        return const AppUpdateInfo(
          latestVersion: AppConstants.appVersion,
          currentVersion: AppConstants.appVersion,
          isUpdateAvailable: false,
          releaseUrl: AppConstants.githubReleasesPageUrl,
          releaseNotes: 'No published releases found yet.',
        );
      }

      if (response.statusCode != 200) {
        throw UpdateException(
          'GitHub API returned HTTP ${response.statusCode}.',
        );
      }

      final jsonMap = jsonDecode(response.body) as Map<String, dynamic>;
      final tagName = (jsonMap['tag_name'] as String? ?? 'v1.0.0').trim();
      final latest = tagName.startsWith('v') ? tagName.substring(1) : tagName;
      final htmlUrl =
          jsonMap['html_url'] as String? ?? AppConstants.githubReleasesPageUrl;
      final notes = jsonMap['body'] as String?;

      String? exeUrl;
      String? shaUrl;
      String? assetDigestSha;
      int? expectedSize;

      final assets = jsonMap['assets'] as List<dynamic>? ?? const [];
      for (final asset in assets) {
        final a = asset as Map<String, dynamic>;
        final name = (a['name'] as String? ?? '').toLowerCase();
        final url = a['browser_download_url'] as String?;
        if (name == 'ricemillpayroll-setup.exe' ||
            (name.endsWith('.exe') && exeUrl == null)) {
          exeUrl = url;
          expectedSize = (a['size'] as num?)?.toInt();
          final digest = a['digest'] as String?;
          if (digest != null && digest.toLowerCase().startsWith('sha256:')) {
            assetDigestSha = digest.substring(7).trim().toLowerCase();
          }
        } else if (name.endsWith('.exe.sha256') || name == 'checksums.sha256') {
          shaUrl = url;
        }
      }

      final hasUpdate = _isNewerVersion(latest, AppConstants.appVersion);
      return AppUpdateInfo(
        latestVersion: latest,
        currentVersion: AppConstants.appVersion,
        isUpdateAvailable: hasUpdate,
        releaseUrl: htmlUrl,
        downloadExeUrl: exeUrl,
        downloadSha256Url: shaUrl,
        expectedSha256: assetDigestSha,
        expectedSizeBytes: expectedSize,
        releaseNotes: notes,
      );
    } finally {
      client.close();
    }
  }

  /// Downloads `RiceMillPayroll-Setup.exe` from GitHub, validates its origin,
  /// exact byte size, PE header (`MZ`), and SHA-256 digest before returning
  /// the verified local installer file.
  Future<File> downloadAndVerifyInstaller({
    required AppUpdateInfo info,
    void Function(double progress)? onProgress,
    void Function(String stage)? onStageChanged,
  }) async {
    final exeUrl = info.downloadExeUrl;
    if (!isTrustedGithubDownloadUrl(exeUrl)) {
      throw const UpdateException(
        'Installer download URL is missing or not from a trusted GitHub HTTPS origin.',
      );
    }

    onStageChanged?.call('Fetching installer checksum...');
    final expectedSha = await _resolveExpectedSha256(info);
    if (expectedSha == null || !RegExp(r'^[a-f0-9]{64}$').hasMatch(expectedSha)) {
      throw const UpdateException(
        'Release authenticity check failed: missing valid SHA-256 checksum for installer.',
      );
    }

    final workDir = Directory(
      p.join(_tempDirProvider().path, 'rice_mill_installer'),
    );
    if (!await workDir.exists()) {
      await workDir.create(recursive: true);
    }

    final partFile = File(p.join(workDir.path, 'RiceMillPayroll-Setup.exe.part'));
    final finalFile = File(p.join(workDir.path, 'RiceMillPayroll-Setup.exe'));
    if (await partFile.exists()) await partFile.delete();
    if (await finalFile.exists()) await finalFile.delete();

    onStageChanged?.call('Downloading RiceMillPayroll-Setup.exe...');
    final client = _clientFactory();
    try {
      final request = http.Request('GET', Uri.parse(exeUrl!));
      final streamed =
          await client.send(request).timeout(const Duration(seconds: 30));
      if (streamed.statusCode != 200) {
        throw UpdateException(
          'Installer download failed with HTTP ${streamed.statusCode}.',
        );
      }

      final contentLength = streamed.contentLength ?? info.expectedSizeBytes ?? 0;
      var receivedBytes = 0;
      final sink = partFile.openWrite();
      try {
        await for (final chunk in streamed.stream) {
          sink.add(chunk);
          receivedBytes += chunk.length;
          if (contentLength > 0 && onProgress != null) {
            onProgress((receivedBytes / contentLength).clamp(0.0, 1.0));
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (info.expectedSizeBytes != null &&
          info.expectedSizeBytes! > 0 &&
          receivedBytes != info.expectedSizeBytes!) {
        throw UpdateException(
          'Download interrupted: expected ${info.expectedSizeBytes} bytes, received $receivedBytes bytes.',
        );
      }
      if (receivedBytes < 1024) {
        throw const UpdateException(
          'Downloaded installer is unexpectedly small or corrupted.',
        );
      }

      onStageChanged?.call('Verifying installer integrity (SHA-256)...');
      final bytes = await partFile.readAsBytes();
      if (bytes.length < 2 || bytes[0] != 0x4D || bytes[1] != 0x5A) {
        throw const UpdateException(
          'Integrity check failed: downloaded file is not a valid Windows executable.',
        );
      }

      final actualSha = sha256.convert(bytes).toString().toLowerCase();
      if (actualSha != expectedSha) {
        throw UpdateException(
          'Integrity check failed: SHA-256 mismatch (expected $expectedSha, got $actualSha).',
        );
      }

      await partFile.rename(finalFile.path);
      return finalFile;
    } catch (e) {
      if (await partFile.exists()) {
        try {
          await partFile.delete();
        } catch (_) {}
      }
      if (e is UpdateException) rethrow;
      throw UpdateException('Download interrupted: $e');
    } finally {
      client.close();
    }
  }

  /// Creates a pre-update SQLite backup, flushes/closes the database cleanly,
  /// launches the verified Inno Setup installer silently with logging,
  /// verifies the installer started, and gracefully closes the app.
  Future<void> installVerifiedUpdate({
    required File verifiedInstaller,
    required Future<String> Function() createBackup,
    required Future<void> Function() prepareDatabaseForUpdate,
    required Future<void> Function() restoreDatabaseAfterFailure,
    void Function(String stage)? onStageChanged,
  }) async {
    if (!await verifiedInstaller.exists()) {
      throw const UpdateException('Verified installer file is missing.');
    }

    onStageChanged?.call('Creating pre-update SQLite backup...');
    try {
      await createBackup();
    } catch (e) {
      throw UpdateException(
        'Could not create the pre-update backup. No installer was launched. ($e)',
        allowManualFallback: false,
      );
    }

    final logPath = p.join(
      _tempDirProvider().path,
      'rice_mill_installer_update.log',
    );
    final args = <String>[
      '/SILENT',
      '/NORESTART',
      '/CLOSEAPPLICATIONS',
      '/LOG=$logPath',
    ];

    // Once preparation starts, any failure must recover database access.
    // Keep backup failures outside this block: the DB has not been closed yet.
    try {
      onStageChanged?.call('Flushing and closing database...');
      await prepareDatabaseForUpdate();

      onStageChanged?.call('Launching Inno Setup installer...');
      final process = await _processStarter(verifiedInstaller.path, args);
      if (process.pid <= 0) {
        throw StateError('Installer failed to start (invalid process ID).');
      }

      // A detached process exposes only its PID, not its exitCode or streams.
      // Successful Process.start plus a valid PID confirms launch, NOT install
      // completion. Exit promptly so Inno Setup can replace the running app.
    } catch (e) {
      try {
        await restoreDatabaseAfterFailure();
      } catch (recoveryError) {
        throw UpdateException(
          'Update could not start ($e). Database recovery failed '
          '($recoveryError). Please close and reopen the application before '
          'retrying. Your pre-update backup has been created.',
          allowManualFallback: false,
        );
      }
      throw UpdateException(
        'Could not start the update ($e). The database is available again. '
        'You can run the installer manually from ${verifiedInstaller.path}.',
        downloadedInstallerPath: verifiedInstaller.path,
      );
    }

    _exitApp(0);
  }

  Future<String?> _resolveExpectedSha256(AppUpdateInfo info) async {
    if (info.expectedSha256 != null &&
        RegExp(r'^[a-f0-9]{64}$').hasMatch(info.expectedSha256!)) {
      return info.expectedSha256!.toLowerCase();
    }
    if (!isTrustedGithubDownloadUrl(info.downloadSha256Url)) {
      return null;
    }
    final client = _clientFactory();
    try {
      final res = await client
          .get(Uri.parse(info.downloadSha256Url!))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final match =
          RegExp(r'([a-fA-F0-9]{64})').firstMatch(res.body.trim());
      return match?.group(1)?.toLowerCase();
    } finally {
      client.close();
    }
  }

  bool _isNewerVersion(String latest, String current) {
    final lParts = latest.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final cParts = current.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (var i = 0; i < 3; i++) {
      final l = i < lParts.length ? lParts[i] : 0;
      final c = i < cParts.length ? cParts[i] : 0;
      if (l > c) return true;
      if (l < c) return false;
    }
    return false;
  }
}
