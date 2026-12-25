import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rice_mill_payroll/domain/services/update_checker_service.dart';

class _FakeHttpClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest request)
      handler;

  _FakeHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);
}

class _FakeProcess implements Process {
  @override
  final int pid;
  _FakeProcess(this.pid);

  // Exactly like a real detached process: accessing exitCode is unsupported.
  @override
  Future<int> get exitCode =>
      throw StateError('Detached process has no exit code');

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) => true;

  @override
  Stream<List<int>> get stderr => const Stream.empty();

  @override
  IOSink get stdin => throw UnimplementedError();

  @override
  Stream<List<int>> get stdout => const Stream.empty();
}

void main() {
  Uint8List makeValidFakeExeBytes() {
    final bytes = Uint8List(2048);
    bytes[0] = 0x4D; // 'M'
    bytes[1] = 0x5A; // 'Z'
    for (var i = 2; i < bytes.length; i++) {
      bytes[i] = i % 251;
    }
    return bytes;
  }

  test('checkForUpdates parses setup exe, sha256 asset, and size', () async {
    final releaseJson = jsonEncode({
      'tag_name': 'v9.9.9',
      'html_url': 'https://github.com/ramanujdodiya22/rice-mill-payroll/releases/tag/v9.9.9',
      'body': 'Release notes',
      'assets': [
        {
          'name': 'RiceMillPayroll-Setup.exe',
          'size': 2048,
          'browser_download_url':
              'https://github.com/ramanujdodiya22/rice-mill-payroll/releases/download/v9.9.9/RiceMillPayroll-Setup.exe',
        },
        {
          'name': 'RiceMillPayroll-Setup.exe.sha256',
          'size': 64,
          'browser_download_url':
              'https://github.com/ramanujdodiya22/rice-mill-payroll/releases/download/v9.9.9/RiceMillPayroll-Setup.exe.sha256',
        },
      ],
    });

    final service = UpdateCheckerService(
      clientFactory: () => _FakeHttpClient((req) async {
        return http.StreamedResponse(
          Stream.value(utf8.encode(releaseJson)),
          200,
        );
      }),
    );

    final info = await service.checkForUpdates();
    expect(info.isUpdateAvailable, isTrue);
    expect(info.latestVersion, '9.9.9');
    expect(info.expectedSizeBytes, 2048);
    expect(info.downloadExeUrl, endsWith('RiceMillPayroll-Setup.exe'));
    expect(info.downloadSha256Url, endsWith('RiceMillPayroll-Setup.exe.sha256'));
  });

  test('downloadAndVerifyInstaller rejects untrusted URLs, bad SHA, bad MZ, truncated stream',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('upd_test_');
    addTearDown(() => tempDir.delete(recursive: true));

    final validBytes = makeValidFakeExeBytes();
    final validSha = sha256.convert(validBytes).toString();

    final service = UpdateCheckerService(
      tempDirProvider: () => tempDir,
      clientFactory: () => _FakeHttpClient((req) async {
        if (req.url.toString().endsWith('.sha256')) {
          return http.StreamedResponse(Stream.value(utf8.encode(validSha)), 200);
        }
        if (req.url.toString().contains('truncated')) {
          return http.StreamedResponse(
            Stream.value(validBytes.sublist(0, 1200)),
            200,
            contentLength: validBytes.length,
          );
        }
        if (req.url.toString().contains('badmz')) {
          final bad = Uint8List.fromList(validBytes);
          bad[0] = 0x00;
          return http.StreamedResponse(
            Stream.value(bad),
            200,
            contentLength: bad.length,
          );
        }
        return http.StreamedResponse(
          Stream.value(validBytes),
          200,
          contentLength: validBytes.length,
        );
      }),
    );

    // 1. Untrusted origin
    await expectLater(
      service.downloadAndVerifyInstaller(
        info: AppUpdateInfo(
          latestVersion: '9.9.9',
          currentVersion: '1.1.6',
          isUpdateAvailable: true,
          releaseUrl: 'https://github.com/test',
          downloadExeUrl: 'https://evil.example.com/Setup.exe',
          expectedSha256: validSha,
          expectedSizeBytes: validBytes.length,
        ),
      ),
      throwsA(isA<UpdateException>()),
    );

    // 2. Truncated download
    await expectLater(
      service.downloadAndVerifyInstaller(
        info: AppUpdateInfo(
          latestVersion: '9.9.9',
          currentVersion: '1.1.6',
          isUpdateAvailable: true,
          releaseUrl: 'https://github.com/test',
          downloadExeUrl: 'https://github.com/truncated/Setup.exe',
          expectedSha256: validSha,
          expectedSizeBytes: validBytes.length,
        ),
      ),
      throwsA(isA<UpdateException>()),
    );

    // 3. Invalid MZ header
    await expectLater(
      service.downloadAndVerifyInstaller(
        info: AppUpdateInfo(
          latestVersion: '9.9.9',
          currentVersion: '1.1.6',
          isUpdateAvailable: true,
          releaseUrl: 'https://github.com/test',
          downloadExeUrl: 'https://github.com/badmz/Setup.exe',
          expectedSha256: sha256
              .convert(Uint8List.fromList(validBytes)..[0] = 0x00)
              .toString(),
          expectedSizeBytes: validBytes.length,
        ),
      ),
      throwsA(isA<UpdateException>()),
    );

    // 4. SHA-256 mismatch
    await expectLater(
      service.downloadAndVerifyInstaller(
        info: AppUpdateInfo(
          latestVersion: '9.9.9',
          currentVersion: '1.1.6',
          isUpdateAvailable: true,
          releaseUrl: 'https://github.com/test',
          downloadExeUrl: 'https://github.com/good/Setup.exe',
          expectedSha256: '0' * 64,
          expectedSizeBytes: validBytes.length,
        ),
      ),
      throwsA(isA<UpdateException>()),
    );

    // 5. Valid download + SHA-256 from .sha256 endpoint
    final file = await service.downloadAndVerifyInstaller(
      info: AppUpdateInfo(
        latestVersion: '9.9.9',
        currentVersion: '1.1.6',
        isUpdateAvailable: true,
        releaseUrl: 'https://github.com/test',
        downloadExeUrl: 'https://github.com/good/RiceMillPayroll-Setup.exe',
        downloadSha256Url:
            'https://github.com/good/RiceMillPayroll-Setup.exe.sha256',
        expectedSizeBytes: validBytes.length,
      ),
    );
    expect(await file.exists(), isTrue);
    expect(await file.length(), validBytes.length);
  });

  test('installVerifiedUpdate backs up DB, closes DB, launches installer silently, and recovers on error',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('upd_inst_');
    addTearDown(() => tempDir.delete(recursive: true));
    final installerFile = File('${tempDir.path}/RiceMillPayroll-Setup.exe');
    await installerFile.writeAsBytes(makeValidFakeExeBytes());

    final events = <String>[];
    String? launchedExe;
    List<String>? launchedArgs;
    int? exitCodePassed;

    final service = UpdateCheckerService(
      tempDirProvider: () => tempDir,
      processStarter: (exe, args) async {
        events.add('launch');
        launchedExe = exe;
        launchedArgs = args;
        return _FakeProcess(4242);
      },
      exitApp: (code) {
        events.add('exit');
        exitCodePassed = code;
      },
    );

    await service.installVerifiedUpdate(
      verifiedInstaller: installerFile,
      createBackup: () async {
        events.add('backup');
        return '${tempDir.path}/backup.sqlite';
      },
      prepareDatabaseForUpdate: () async {
        events.add('close_db');
      },
      restoreDatabaseAfterFailure: () async {
        events.add('restore_db');
      },
    );

    expect(events, ['backup', 'close_db', 'launch', 'exit']);
    expect(launchedExe, installerFile.path);
    expect(launchedArgs, contains('/SILENT'));
    expect(launchedArgs, contains('/NORESTART'));
    expect(launchedArgs, contains('/CLOSEAPPLICATIONS'));
    expect(launchedArgs!.any((a) => a.startsWith('/LOG=')), isTrue);
    expect(exitCodePassed, 0);

    // Permission / launch error restores DB and keeps manual fallback path
    final failingEvents = <String>[];
    final failingService = UpdateCheckerService(
      tempDirProvider: () => tempDir,
      processStarter: (exe, args) async {
        throw const ProcessException('Setup.exe', [], 'Access is denied', 5);
      },
      exitApp: (_) => failingEvents.add('exit'),
    );

    try {
      await failingService.installVerifiedUpdate(
        verifiedInstaller: installerFile,
        createBackup: () async {
          failingEvents.add('backup');
          return '${tempDir.path}/backup.sqlite';
        },
        prepareDatabaseForUpdate: () async => failingEvents.add('close_db'),
        restoreDatabaseAfterFailure: () async =>
            failingEvents.add('restore_db'),
      );
      fail('Expected UpdateException');
    } on UpdateException catch (e) {
      expect(e.downloadedInstallerPath, installerFile.path);
      expect(e.allowManualFallback, isTrue);
      expect(failingEvents, ['backup', 'close_db', 'restore_db']);
    }
  });

  test('backup failure does not close DB, launch installer, or exit',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('upd_backup_fail_');
    addTearDown(() => tempDir.delete(recursive: true));
    final installer = File('${tempDir.path}/Setup.exe');
    await installer.writeAsBytes(makeValidFakeExeBytes());
    final events = <String>[];

    final service = UpdateCheckerService(
      tempDirProvider: () => tempDir,
      processStarter: (_, __) async {
        events.add('launch');
        return _FakeProcess(4242);
      },
      exitApp: (_) => events.add('exit'),
    );

    await expectLater(
      service.installVerifiedUpdate(
        verifiedInstaller: installer,
        createBackup: () async {
          events.add('backup');
          throw FileSystemException('Backup drive unavailable');
        },
        prepareDatabaseForUpdate: () async => events.add('close'),
        restoreDatabaseAfterFailure: () async => events.add('recover'),
      ),
      throwsA(isA<UpdateException>()
          .having((e) => e.allowManualFallback, 'manual fallback', isFalse)),
    );
    expect(events, ['backup']);
  });

  test('DB preparation failure recovers without launching or exiting',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('upd_db_fail_');
    addTearDown(() => tempDir.delete(recursive: true));
    final installer = File('${tempDir.path}/Setup.exe');
    await installer.writeAsBytes(makeValidFakeExeBytes());
    final events = <String>[];

    final service = UpdateCheckerService(
      tempDirProvider: () => tempDir,
      processStarter: (_, __) async {
        events.add('launch');
        return _FakeProcess(4242);
      },
      exitApp: (_) => events.add('exit'),
    );

    await expectLater(
      service.installVerifiedUpdate(
        verifiedInstaller: installer,
        createBackup: () async {
          events.add('backup');
          return '${tempDir.path}/backup.sqlite';
        },
        prepareDatabaseForUpdate: () async {
          events.add('close');
          throw StateError('Database close failed');
        },
        restoreDatabaseAfterFailure: () async => events.add('recover'),
      ),
      throwsA(isA<UpdateException>()),
    );
    expect(events, ['backup', 'close', 'recover']);
  });

  test('invalid installer PID recovers the DB rather than exiting', () async {
    final tempDir = await Directory.systemTemp.createTemp('upd_pid_fail_');
    addTearDown(() => tempDir.delete(recursive: true));
    final installer = File('${tempDir.path}/Setup.exe');
    await installer.writeAsBytes(makeValidFakeExeBytes());
    final events = <String>[];

    final service = UpdateCheckerService(
      tempDirProvider: () => tempDir,
      processStarter: (_, __) async => _FakeProcess(0),
      exitApp: (_) => events.add('exit'),
    );

    await expectLater(
      service.installVerifiedUpdate(
        verifiedInstaller: installer,
        createBackup: () async => '${tempDir.path}/backup.sqlite',
        prepareDatabaseForUpdate: () async => events.add('close'),
        restoreDatabaseAfterFailure: () async => events.add('recover'),
      ),
      throwsA(isA<UpdateException>()
          .having((e) => e.downloadedInstallerPath, 'installer', installer.path)),
    );
    expect(events, ['close', 'recover']);
  });

  test('recovery failure tells the user to restart and retains the backup',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('upd_recover_fail_');
    addTearDown(() => tempDir.delete(recursive: true));
    final installer = File('${tempDir.path}/Setup.exe');
    await installer.writeAsBytes(makeValidFakeExeBytes());
    final service = UpdateCheckerService(
      tempDirProvider: () => tempDir,
      processStarter: (_, __) async => throw StateError('Launch failed'),
      exitApp: (_) => fail('Do not exit after failed launch'),
    );

    await expectLater(
      service.installVerifiedUpdate(
        verifiedInstaller: installer,
        createBackup: () async => '${tempDir.path}/backup.sqlite',
        prepareDatabaseForUpdate: () async {},
        restoreDatabaseAfterFailure: () async =>
            throw StateError('Reopen failed'),
      ),
      throwsA(isA<UpdateException>()
          .having((e) => e.message, 'message', contains('close and reopen'))
          .having((e) => e.allowManualFallback, 'manual fallback', isFalse)),
    );
  });

}
