import 'package:flutter/material.dart';

import '../core/notifications.dart';
import '../core/theme.dart';
import '../core/update_service.dart';

Future<bool> showUpdateDetails(BuildContext context, UpdateInfo update) async {
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Update available'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(update.versionLabel),
              if (update.releaseNotes.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(update.releaseNotes),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Later'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary500,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Update now'),
            ),
          ],
        ),
      ) ??
      false;
}

Future<void> startUpdateDownload(
  BuildContext context,
  UpdateService service,
  UpdateInfo update,
) async {
  try {
    await service.startDownload(update);
    if (context.mounted) await showUpdateDownload(context, service);
  } catch (_) {
    if (context.mounted) {
      Notify.error(context, 'Could not start the update download. Try again.');
    }
  }
}

Future<void> showUpdateDownload(BuildContext context, UpdateService service) =>
    showDialog<void>(
      context: context,
      builder: (context) => _UpdateDownloadDialog(service: service),
    );

class _UpdateDownloadDialog extends StatefulWidget {
  const _UpdateDownloadDialog({required this.service});

  final UpdateService service;

  @override
  State<_UpdateDownloadDialog> createState() => _UpdateDownloadDialogState();
}

class _UpdateDownloadDialogState extends State<_UpdateDownloadDialog> {
  late final AppLifecycleListener _lifecycle;
  bool _openingInstaller = false;
  String? _installError;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: widget.service.refreshDownload);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _install() async {
    setState(() {
      _openingInstaller = true;
      _installError = null;
    });
    InstallOutcome outcome;
    try {
      outcome = await widget.service.installDownloadedUpdate();
    } catch (_) {
      outcome = InstallOutcome.failed;
    }
    if (!mounted) return;
    if (outcome == InstallOutcome.launched) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _openingInstaller = false;
      _installError = outcome == InstallOutcome.permissionDenied
          ? 'Allow “Install unknown apps” for Qlue, then tap Install again.'
          : 'Could not open the installer. Try again from the dashboard.';
    });
    await widget.service.refreshDownload();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppThemeColors.of(context);

    return ValueListenableBuilder<UpdateDownload?>(
      valueListenable: widget.service.download,
      builder: (context, download, _) {
        final ready = download?.stage == UpdateDownloadStage.ready;
        final paused = download?.stage == UpdateDownloadStage.paused;
        final failed =
            download == null || download.stage == UpdateDownloadStage.failed;
        final progress = ready ? 1.0 : download?.fraction;
        final percentage = progress == null
            ? null
            : '${(progress * 100).round()}%';

        return AlertDialog(
          backgroundColor: colors.cardElevated,
          title: Text(
            ready
                ? 'Ready to install'
                : failed
                ? 'Download unavailable'
                : 'Downloading update',
          ),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!failed) ...[
                SizedBox.square(
                  dimension: 104,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: progress,
                        semanticsLabel: 'Update download progress',
                        strokeWidth: 5,
                        strokeCap: StrokeCap.round,
                        color: colors.isDark
                            ? colors.accentGreen
                            : AppColors.secondary600,
                        backgroundColor: colors.primaryMuted,
                      ),
                      if (percentage != null)
                        Center(
                          child: ExcludeSemantics(
                            child: Text(
                              percentage,
                              style: const TextStyle(
                                fontSize: 25,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  download.total > 0
                      ? '${updateMegabytes(download.received)} of ${updateMegabytes(download.total)} MB'
                      : '${updateMegabytes(download.received)} MB downloaded',
                  style: TextStyle(color: colors.textSecondary),
                ),
                const SizedBox(height: 8),
                Text(
                  ready
                      ? 'Version ${download.version}'
                      : paused
                      ? 'Waiting to resume the download.'
                      : 'You can close this window while it downloads.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textSecondary, fontSize: 12),
                ),
              ] else
                const Text('Start the download again from the dashboard.'),
              if (_installError case final error?) ...[
                const SizedBox(height: 12),
                Text(error, textAlign: TextAlign.center),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: _openingInstaller
                  ? null
                  : () => Navigator.of(context).pop(),
              child: Text(
                ready
                    ? 'Later'
                    : failed
                    ? 'Close'
                    : 'Run in background',
              ),
            ),
            if (ready)
              FilledButton(
                onPressed: _openingInstaller ? null : _install,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary500,
                  foregroundColor: Colors.white,
                ),
                child: Text(_openingInstaller ? 'Opening…' : 'Install'),
              ),
          ],
        );
      },
    );
  }
}
