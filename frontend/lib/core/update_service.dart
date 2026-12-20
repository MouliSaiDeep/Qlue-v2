import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Details of a newer release found on GitHub.
class UpdateInfo {
  final String version; // normalized, e.g. "1.0.4"
  final String downloadUrl; // browser_download_url of Qlue.apk
  final String releaseNotes; // release body (may be empty)
  final int sizeBytes; // apk asset size, 0 if unknown
  final DateTime? publishedAt;
  final String? sha256;

  const UpdateInfo({
    required this.version,
    required this.downloadUrl,
    required this.releaseNotes,
    required this.sizeBytes,
    this.publishedAt,
    this.sha256,
  });

  String get versionLabel => sizeBytes > 0
      ? 'Version $version (${updateMegabytes(sizeBytes)} MB)'
      : 'Version $version';
}

String updateMegabytes(int bytes) => (bytes / 1000000).toStringAsFixed(1);

/// Outcome of handing the downloaded APK to the OS installer.
enum InstallOutcome { launched, permissionDenied, failed }

enum UpdateDownloadStage { downloading, paused, ready, failed }

class UpdateDownload {
  UpdateDownload.fromMap(Map<Object?, Object?> data)
    : version = data['version'] as String,
      stage = UpdateDownloadStage.values.byName(data['state'] as String),
      received = data['received'] as int,
      total = data['total'] as int;

  final String version;
  final UpdateDownloadStage stage;
  final int received;
  final int total;

  bool get active =>
      stage == UpdateDownloadStage.downloading ||
      stage == UpdateDownloadStage.paused;
  double? get fraction =>
      total > 0 ? (received / total).clamp(0, 1).toDouble() : null;
}

/// Self-update against the app's own public GitHub Releases.
///
/// The app is distributed as an APK outside the Play Store, so updates are
/// installed through Android: read the latest release, compare its tag to
/// the running [PackageInfo.version], download the `Qlue.apk` asset, and hand
/// it to the Android package installer. Android still shows the system install
/// prompt — a normal (non-system) app cannot install silently.
class UpdateService {
  // The update source is the app's own public repo; there is nothing secret
  // here, so it is a constant rather than an env value.
  static const String _owner = 'MouliSaiDeep';
  static const String _repo = 'Qlue-v2';
  static const String _apkAssetName = 'qlue.apk'; // compared case-insensitively
  static const _checkInterval = Duration(minutes: 5);
  static const _checkTimeout = Duration(seconds: 15);
  static const _downloads = MethodChannel('qlue/update_download');

  static final shared = UpdateService();
  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  final Dio _dio;
  Future<UpdateInfo?>? _pendingCheck;
  DateTime? _lastCheckedAt;
  final _availableUpdate = ValueNotifier<UpdateInfo?>(null);
  ValueListenable<UpdateInfo?> get availableUpdate => _availableUpdate;
  final _download = ValueNotifier<UpdateDownload?>(null);
  ValueListenable<UpdateDownload?> get download => _download;
  Future<UpdateDownload?>? _pendingDownloadRead;
  Timer? _downloadPoll;

  UpdateService([Dio? dio])
    : _dio = dio ?? Dio(BaseOptions(connectTimeout: _checkTimeout));

  /// Returns [UpdateInfo] when the latest release is newer than the running
  /// build, otherwise null. Manual checks can bypass the automatic cache.
  Future<UpdateInfo?> checkForUpdate({bool force = false}) {
    final pendingCheck = _pendingCheck;
    if (pendingCheck != null) return pendingCheck;
    final lastCheckedAt = _lastCheckedAt;
    if (!force &&
        lastCheckedAt != null &&
        DateTime.now().difference(lastCheckedAt) < _checkInterval) {
      return Future.value(_availableUpdate.value);
    }

    return _pendingCheck = _fetchUpdate()
        .then((update) {
          _lastCheckedAt = DateTime.now();
          _availableUpdate.value = update;
          return update;
        })
        .whenComplete(() {
          _pendingCheck = null;
        });
  }

  Future<UpdateInfo?> _fetchUpdate() async {
    final info = await PackageInfo.fromPlatform();

    final res = await _dio.get(
      'https://api.github.com/repos/$_owner/$_repo/releases/latest',
      options: Options(
        receiveTimeout: _checkTimeout,
        headers: {
          'Accept': 'application/vnd.github+json',
          // GitHub's API rejects requests without a User-Agent.
          'User-Agent': 'Qlue-App',
        },
      ),
    );

    final data = res.data as Map<String, dynamic>;
    final latest = _normalize((data['tag_name'] as String?) ?? '');
    if (latest.isEmpty || !_isNewer(latest, _normalize(info.version))) {
      return null;
    }

    final assets = (data['assets'] as List?) ?? const [];
    Map<String, dynamic>? apk;
    for (final a in assets) {
      final m = a as Map<String, dynamic>;
      if ((m['name'] as String?)?.toLowerCase() == _apkAssetName) {
        apk = m;
        break;
      }
    }
    final url = apk?['browser_download_url'] as String?;
    if (url == null) return null; // release exists but has no installable APK

    final publishedAt = data['published_at'];
    final digest = apk?['digest'];
    return UpdateInfo(
      version: latest,
      downloadUrl: url,
      releaseNotes: ((data['body'] as String?) ?? '').trim(),
      sizeBytes: (apk?['size'] as int?) ?? 0,
      sha256:
          digest is String && RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest)
          ? digest.substring(7)
          : null,
      publishedAt: publishedAt is String
          ? DateTime.tryParse(publishedAt)
          : null,
    );
  }

  Future<void> startDownload(UpdateInfo update) async {
    await _pendingDownloadRead;
    final data = await _downloads.invokeMethod<Map<Object?, Object?>>('start', {
      'url': update.downloadUrl,
      'version': update.version,
      'size': update.sizeBytes,
      'digest': update.sha256,
    });
    _publishDownload(data);
  }

  Future<UpdateDownload?> refreshDownload() {
    return _pendingDownloadRead ??= _readDownload().whenComplete(() {
      _pendingDownloadRead = null;
    });
  }

  Future<UpdateDownload?> _readDownload() async {
    _downloadPoll?.cancel();
    try {
      _publishDownload(
        await _downloads.invokeMethod<Map<Object?, Object?>>('status'),
      );
    } on PlatformException {
      _scheduleDownloadRead();
    }
    return _download.value;
  }

  void _publishDownload(Map<Object?, Object?>? data) {
    _download.value = data == null ? null : UpdateDownload.fromMap(data);
    _scheduleDownloadRead();
  }

  void _scheduleDownloadRead() {
    _downloadPoll?.cancel();
    if (_download.value?.active != true) return;
    _downloadPoll = Timer(const Duration(seconds: 1), () {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) {
        unawaited(refreshDownload());
      }
    });
  }

  Future<InstallOutcome> installDownloadedUpdate() async {
    final path = await _downloads.invokeMethod<String>('prepareInstall');
    if (path == null) return InstallOutcome.failed;
    final result = await OpenFilex.open(
      path,
      type: 'application/vnd.android.package-archive',
    );
    switch (result.type) {
      case ResultType.done:
        return InstallOutcome.launched;
      case ResultType.permissionDenied:
        return InstallOutcome.permissionDenied;
      default:
        return InstallOutcome.failed;
    }
  }

  /// Strips a leading `v` and any pre-release/build suffix: `v1.2.3-rc+7` -> `1.2.3`.
  String _normalize(String v) {
    var s = v.trim();
    if (s.startsWith('v') || s.startsWith('V')) s = s.substring(1);
    return s.split('+').first.split('-').first;
  }

  /// Numeric dotted-version compare: is [latest] strictly greater than [current]?
  bool _isNewer(String latest, String current) {
    final a = latest.split('.');
    final b = current.split('.');
    final len = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < len; i++) {
      final x = i < a.length ? (int.tryParse(a[i]) ?? 0) : 0;
      final y = i < b.length ? (int.tryParse(b[i]) ?? 0) : 0;
      if (x != y) return x > y;
    }
    return false;
  }
}
