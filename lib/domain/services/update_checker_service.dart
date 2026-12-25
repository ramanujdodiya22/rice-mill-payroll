import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';

class AppUpdateInfo {
  final String latestVersion;
  final String currentVersion;
  final bool isUpdateAvailable;
  final String releaseUrl;
  final String? downloadExeUrl;
  final String? downloadPortableZipUrl;
  final String? releaseNotes;

  const AppUpdateInfo({
    required this.latestVersion,
    required this.currentVersion,
    required this.isUpdateAvailable,
    required this.releaseUrl,
    this.downloadExeUrl,
    this.downloadPortableZipUrl,
    this.releaseNotes,
  });
}

/// Optional manual update checker & in-app self-updater against the public
/// GitHub repository. Never runs automatically in the background so core mill
/// operations remain 100% offline.
class UpdateCheckerService {
  Future<AppUpdateInfo> checkForUpdates() async {
    final response = await http
        .get(
          Uri.parse(AppConstants.githubReleasesApiUrl),
          headers: {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 10));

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
      throw Exception('GitHub API returned HTTP ${response.statusCode}');
    }

    final jsonMap = jsonDecode(response.body) as Map<String, dynamic>;
    final tagName = (jsonMap['tag_name'] as String? ?? 'v1.0.0').trim();
    final latest = tagName.startsWith('v') ? tagName.substring(1) : tagName;
    final htmlUrl =
        jsonMap['html_url'] as String? ?? AppConstants.githubReleasesPageUrl;
    final notes = jsonMap['body'] as String?;

    String? exeUrl;
    String? zipUrl;
    final assets = jsonMap['assets'] as List<dynamic>? ?? const [];
    for (final asset in assets) {
      final a = asset as Map<String, dynamic>;
      final name = (a['name'] as String? ?? '').toLowerCase();
      final url = a['browser_download_url'] as String?;
      if (name.endsWith('.exe')) {
        exeUrl = url;
      } else if (name.endsWith('.zip')) {
        zipUrl = url;
      }
    }

    final hasUpdate = _isNewerVersion(latest, AppConstants.appVersion);
    return AppUpdateInfo(
      latestVersion: latest,
      currentVersion: AppConstants.appVersion,
      isUpdateAvailable: hasUpdate,
      releaseUrl: htmlUrl,
      downloadExeUrl: exeUrl,
      downloadPortableZipUrl: zipUrl,
      releaseNotes: notes,
    );
  }

  /// Downloads the portable ZIP update, stages a Windows PowerShell updater
  /// that waits for this process to exit, replaces app binaries (preserving
  /// the SQLite database in AppData), and relaunches the app automatically.
  Future<void> downloadAndApplyUpdate({
    required String zipUrl,
    void Function(double progress)? onProgress,
  }) async {
    if (!Platform.isWindows) {
      throw UnsupportedError('In-app self-update is only supported on Windows.');
    }

    final tempRoot = Directory(p.join(Directory.systemTemp.path, 'rice_mill_update'));
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
    await tempRoot.create(recursive: true);

    final zipFile = File(p.join(tempRoot.path, 'update.zip'));
    final extractDir = p.join(tempRoot.path, 'extracted');

    // Stream download with progress
    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(zipUrl));
      final streamed = await client.send(request);
      if (streamed.statusCode != 200) {
        throw Exception('Failed to download update (HTTP ${streamed.statusCode})');
      }
      final totalBytes = streamed.contentLength ?? 0;
      var receivedBytes = 0;
      final sink = zipFile.openWrite();
      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (totalBytes > 0 && onProgress != null) {
          onProgress(receivedBytes / totalBytes);
        }
      }
      await sink.close();
    } finally {
      client.close();
    }

    final exePath = Platform.resolvedExecutable;
    final installDir = File(exePath).parent.path;
    final needsElevation = !(await _isDirectoryWritable(installDir));
    final logFile = p.join(Directory.systemTemp.path, 'rice_mill_update.log');

    String psEscape(String s) => s.replaceAll("'", "''");

    final scriptFile = File(p.join(tempRoot.path, 'apply_update.ps1'));
    await scriptFile.writeAsString('''
\$ErrorActionPreference = 'Stop'
\$log = '${psEscape(logFile)}'
try {
  "Starting update for PID $pid" | Out-File -FilePath \$log -Encoding utf8
  Wait-Process -Id $pid -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 800

  \$zip = '${psEscape(zipFile.path)}'
  \$extract = '${psEscape(extractDir)}'
  \$dest = '${psEscape(installDir)}'
  \$exe = '${psEscape(exePath)}'

  if (Test-Path \$extract) { Remove-Item -Recurse -Force \$extract }
  Expand-Archive -Path \$zip -DestinationPath \$extract -Force

  \$copied = \$false
  for (\$i = 0; \$i -lt 10; \$i++) {
    try {
      Copy-Item -Path "\$extract\\*" -Destination \$dest -Recurse -Force
      \$copied = \$true
      break
    } catch {
      Start-Sleep -Milliseconds 500
    }
  }
  if (-not \$copied) { throw "Failed to copy updated files into \$dest" }

  "Update applied successfully, launching \$exe" | Out-File -FilePath \$log -Append -Encoding utf8
  Start-Process -FilePath \$exe -WorkingDirectory \$dest
  Remove-Item -Recurse -Force '${psEscape(tempRoot.path)}' -ErrorAction SilentlyContinue
} catch {
  \$_ | Out-File -FilePath \$log -Append -Encoding utf8
}
''');

    if (needsElevation) {
      await Process.start(
        'powershell.exe',
        [
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          "Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-File','${psEscape(scriptFile.path)}'",
        ],
        mode: ProcessStartMode.detached,
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
    } else {
      await Process.start(
        'powershell.exe',
        [
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-WindowStyle',
          'Hidden',
          '-File',
          scriptFile.path,
        ],
        mode: ProcessStartMode.detached,
      );
    }

    exit(0);
  }

  Future<bool> _isDirectoryWritable(String dirPath) async {
    try {
      final probe = File(p.join(dirPath, '.update_write_test'));
      await probe.writeAsString('ok');
      await probe.delete();
      return true;
    } catch (_) {
      return false;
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
