import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../core/constants/app_constants.dart';

class AppUpdateInfo {
  final String latestVersion;
  final String currentVersion;
  final bool isUpdateAvailable;
  final String releaseUrl;
  final String? downloadExeUrl;
  final String? releaseNotes;

  const AppUpdateInfo({
    required this.latestVersion,
    required this.currentVersion,
    required this.isUpdateAvailable,
    required this.releaseUrl,
    this.downloadExeUrl,
    this.releaseNotes,
  });
}

/// Optional manual update checker against the public GitHub repository.
/// Never runs in the background so core mill operations remain 100% offline.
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
    final assets = jsonMap['assets'] as List<dynamic>? ?? const [];
    for (final asset in assets) {
      final a = asset as Map<String, dynamic>;
      final name = (a['name'] as String? ?? '').toLowerCase();
      if (name.endsWith('.exe') || name.endsWith('.zip')) {
        exeUrl = a['browser_download_url'] as String?;
        if (name.endsWith('.exe')) break;
      }
    }

    final hasUpdate = _isNewerVersion(latest, AppConstants.appVersion);
    return AppUpdateInfo(
      latestVersion: latest,
      currentVersion: AppConstants.appVersion,
      isUpdateAvailable: hasUpdate,
      releaseUrl: htmlUrl,
      downloadExeUrl: exeUrl,
      releaseNotes: notes,
    );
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
