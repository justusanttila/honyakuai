import 'dart:async';
import 'dart:io';

import 'package:anttila_updater/anttila_updater.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// HonyakuAI's update feed, which its Release workflow writes on anttila.dev.
const honyakuUpdateFeed =
    'https://anttila.dev/releases/honyakuai/update-feed.json';

/// Checks the feed for a version newer than this build. Null when it
/// couldn't tell (no network, no feed yet).
Future<UpdateInfo?> checkForUpdate({UpdateChecker? checker}) async {
  final package = await PackageInfo.fromPlatform();
  final platform = UpdatePlatform.current;
  return (checker ?? UpdateChecker(feedUrl: honyakuUpdateFeed)).check(
    currentVersion: package.version,
    // The "+N" the build was made with, so a rebuild of the same version
    // with a fix is offered too.
    currentBuild: int.tryParse(package.buildNumber),
    platform: platform,
    arch: UpdatePlatform.buildArch,
    packageType: platform == 'linux'
        ? await UpdatePlatform.linuxPackageType()
        : null,
  );
}

const _dismissedKey = 'update_dismissed_version';

/// Offers a newer version once a launch, and not again for a version the
/// user put off with Later.
Future<void> offerUpdate(BuildContext context) async {
  final info = await checkForUpdate();
  if (info == null || !info.updateAvailable || !context.mounted) return;
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getString(_dismissedKey) == info.dismissKey) return;
  if (!context.mounted) return;
  final later = await showDialog<bool>(
    context: context,
    builder: (_) => UpdateAvailableDialog(info: info),
  );
  if (later ?? false) await prefs.setString(_dismissedKey, info.dismissKey);
}

/// Whether [info]'s update installs from inside the app: a signed feed with
/// this build's file. Linux tarballs always get the download.
bool canInstallUpdate(UpdateInfo info) => UpdateInstaller().canInstall(info);

/// Gets [info]'s update: installs it in a progress dialog when it can, or
/// else opens its download link.
Future<void> getUpdate(BuildContext context, UpdateInfo info) async {
  if (!canInstallUpdate(info)) {
    await _openDownload(info);
    return;
  }
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => UpdateInstallDialog(info: info),
  );
}

Future<void> _openDownload(UpdateInfo info) async {
  final url = Uri.tryParse(info.downloadUrl ?? '');
  if (url != null) await launchUrl(url, mode: LaunchMode.externalApplication);
}

/// Release notes as the feed has them (Markdown), as plain lines.
String plainNotes(String notes) => notes
    .split('\n')
    .map(
      (line) => line.replaceFirst(RegExp(r'^#+\s*'), '').replaceAll('**', ''),
    )
    .join('\n')
    .trim();

/// Tells of a newer version and its notes. Pops true for Later.
class UpdateAvailableDialog extends StatelessWidget {
  const UpdateAvailableDialog({super.key, required this.info});

  final UpdateInfo info;

  @override
  Widget build(BuildContext context) {
    final notes = plainNotes(info.releaseNotes ?? '');
    return AlertDialog(
      title: const Text('Update available'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'HonyakuAI ${info.latestLabel} is out. '
                'You have ${info.currentLabel}.',
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                SelectableText(
                  notes,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Later'),
        ),
        FilledButton(
          onPressed: () async {
            // The install dialog takes this one's place, shown from the
            // navigator since this dialog's context goes with it.
            final navigator = Navigator.of(context);
            navigator.pop(false);
            await getUpdate(navigator.context, info);
          },
          child: Text(canInstallUpdate(info) ? 'Update now' : 'Download'),
        ),
      ],
    );
  }
}

enum _Stage { downloading, installing, restart, failed }

/// Downloads the update with a progress bar, checks it against the feed and
/// starts the installer. A failure offers the download link instead.
class UpdateInstallDialog extends StatefulWidget {
  const UpdateInstallDialog({super.key, required this.info});

  final UpdateInfo info;

  @override
  State<UpdateInstallDialog> createState() => _UpdateInstallDialogState();
}

class _UpdateInstallDialogState extends State<UpdateInstallDialog> {
  final _installer = UpdateInstaller();
  final _cancel = CancelToken();
  var _stage = _Stage.downloading;
  double? _progress;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  @override
  void dispose() {
    if (!_cancel.isCancelled) _cancel.cancel();
    super.dispose();
  }

  Future<void> _run() async {
    final artifact = widget.info.artifact!;
    try {
      final file = await _installer.download(
        artifact,
        cancelToken: _cancel,
        onProgress: (received, total) {
          if (mounted) {
            setState(() => _progress = total > 0 ? received / total : null);
          }
        },
      );
      if (!mounted) return;
      setState(() => _stage = _Stage.installing);
      final outcome = await _installer.install(file, artifact);
      if (!mounted) return;
      switch (outcome) {
        case InstallOutcome.quitToFinish:
          // The setup waits for the app to close before replacing it, and
          // starts it again when it's done.
          await Future<void>.delayed(const Duration(seconds: 1));
          exit(0);
        case InstallOutcome.restartToFinish:
          setState(() => _stage = _Stage.restart);
        case InstallOutcome.installerShown:
        case InstallOutcome.installerOpened:
          Navigator.of(context).pop();
      }
    } on DioException catch (e) {
      if (CancelToken.isCancel(e) || !mounted) return;
      _fail("The update couldn't be downloaded. Check the connection.");
    } on Object catch (e) {
      if (mounted) _fail(e is UpdateDownloadException ? e.message : '$e');
    }
  }

  void _fail(String message) => setState(() {
    _stage = _Stage.failed;
    _error = message;
  });

  @override
  Widget build(BuildContext context) {
    final version = widget.info.latestLabel;
    return AlertDialog(
      title: Text(switch (_stage) {
        _Stage.downloading => 'Downloading $version',
        _Stage.installing => 'Installing $version',
        _Stage.restart => 'Update installed',
        _Stage.failed => 'Update failed',
      }),
      content: SizedBox(
        width: 320,
        child: switch (_stage) {
          _Stage.downloading => LinearProgressIndicator(value: _progress),
          _Stage.installing => Text(
            Platform.isWindows
                ? 'HonyakuAI closes now and opens again once the update is in.'
                : 'Finish the update in the installer.',
          ),
          _Stage.restart => Text('Restart HonyakuAI to use version $version.'),
          _Stage.failed => Text(_error ?? ''),
        },
      ),
      actions: switch (_stage) {
        _Stage.downloading => [
          TextButton(
            onPressed: () {
              _cancel.cancel();
              Navigator.of(context).pop();
            },
            child: const Text('Cancel'),
          ),
        ],
        _Stage.installing => const <Widget>[],
        _Stage.restart => [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: _installer.relaunch,
            child: const Text('Restart'),
          ),
        ],
        _Stage.failed => [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () async {
              await _openDownload(widget.info);
              if (context.mounted) Navigator.of(context).pop();
            },
            child: const Text('Download instead'),
          ),
        ],
      },
    );
  }
}

/// Settings' Updates row: the version this is and a check for a newer one,
/// which then offers it.
class UpdateTile extends StatefulWidget {
  const UpdateTile({super.key, this.checker});

  /// The feed to read; HonyakuAI's own when null. For tests.
  final UpdateChecker? checker;

  @override
  State<UpdateTile> createState() => _UpdateTileState();
}

class _UpdateTileState extends State<UpdateTile> {
  final Future<PackageInfo> _package = PackageInfo.fromPlatform();
  bool _checking = false;
  bool _checked = false;
  UpdateInfo? _info;

  Future<void> _check() async {
    setState(() => _checking = true);
    final info = await checkForUpdate(checker: widget.checker);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _checked = true;
      _info = info;
    });
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final newer = info != null && info.updateAvailable;
    return FutureBuilder<PackageInfo>(
      future: _package,
      builder: (context, snapshot) {
        final package = snapshot.data;
        final version = package == null
            ? ''
            : package.buildNumber.isEmpty
            ? package.version
            : '${package.version} (build ${package.buildNumber})';
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.system_update_alt),
          title: Text('HonyakuAI $version'),
          subtitle: !_checked
              ? null
              : Text(
                  info == null
                      ? "Couldn't check for updates right now."
                      : newer
                      ? 'Version ${info.latestLabel} is out.'
                      : 'HonyakuAI is up to date.',
                ),
          trailing: newer
              ? FilledButton(
                  onPressed: () => getUpdate(context, info),
                  child: Text(
                    canInstallUpdate(info) ? 'Update now' : 'Download',
                  ),
                )
              : TextButton(
                  onPressed: _checking ? null : _check,
                  child: Text(_checking ? 'Checking…' : 'Check for updates'),
                ),
        );
      },
    );
  }
}
