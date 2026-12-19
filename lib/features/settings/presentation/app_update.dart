import 'dart:async';
import 'dart:io';

import 'package:anttila_updater/anttila_updater.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/beta.dart';

/// HonyakuAI's update feed, which its Release workflow writes on anttila.dev.
const honyakuUpdateFeed =
    'https://anttila.dev/releases/honyakuai/update-feed.json';

/// The feed of builds with the beta features (see `core/beta.dart`). A beta
/// build reads it instead, so an update never swaps it for a build without
/// them.
const honyakuBetaUpdateFeed =
    'https://anttila.dev/releases/honyakuai/update-feed-beta.json';

/// The feed this build looks for new versions in.
String get honyakuFeedForThisBuild =>
    isBetaBuild ? honyakuBetaUpdateFeed : honyakuUpdateFeed;

/// HonyakuAI's ids in the stores. A build from a store asks that store for
/// updates instead of the feed. The store builds get the App Store's and
/// Microsoft Store's numbers from the repository's variables (see the Build
/// workflow), for their links.
const honyakuStore = StoreListing(
  appId: 'dev.anttila.honyakuai',
  appleAppId: String.fromEnvironment('APPLE_APP_ID'),
  microsoftProductId: String.fromEnvironment('MS_STORE_PRODUCT_ID'),
  snapName: 'honyakuai',
);

/// Checks for a version newer than this build: in the feed, or in the
/// store this build came from. Null when it couldn't tell (no network, no
/// feed yet), and for a store that updates the app on its own.
Future<UpdateInfo?> checkForUpdate({UpdateChecker? checker}) async {
  final package = await PackageInfo.fromPlatform();
  final platform = UpdatePlatform.current;
  final updates =
      checker ??
      UpdateChecker(feedUrl: honyakuFeedForThisBuild, store: honyakuStore);
  return updates.check(
    currentVersion: package.version,
    // The "+N" the build was made with, so a rebuild of the same version
    // with a fix is offered too.
    currentBuild: int.tryParse(package.buildNumber),
    platform: platform,
    arch: UpdatePlatform.buildArch,
    packageType: platform == 'linux' && !updates.distribution.isStore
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

/// The label of the button that gets [info]'s update. Google Play shows its
/// own update screen, so its update is "Update now" too.
String updateButtonLabel(UpdateInfo info) =>
    canInstallUpdate(info) || info.distribution == Distribution.googlePlay
    ? 'Update now'
    : info.distribution.isStore
    ? 'Open ${info.distribution.storeName}'
    : 'Download';

/// Gets [info]'s update: installs it in a progress dialog when it can, or
/// else hands it to the store this build came from or opens its download
/// link.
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

Future<void> _openDownload(UpdateInfo info) =>
    UpdateInstaller().openDownload(info);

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
          child: Text(updateButtonLabel(info)),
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

/// The About dialog's Updates row: a check for a newer version, which then
/// offers it. A build that a store keeps up to date names the store
/// instead.
class UpdateTile extends StatefulWidget {
  const UpdateTile({
    super.key,
    this.checker,
    this.distribution,
    this.showVersion = true,
  });

  /// Whether the row names the version this is; the About dialog shows it
  /// above already.
  final bool showVersion;

  /// The feed to read; HonyakuAI's own when null. For tests.
  final UpdateChecker? checker;

  /// Where this build came from; the running build's when null. For tests.
  final Distribution? distribution;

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
    final distribution = widget.distribution ?? Distribution.current;
    final storePage = Uri.tryParse(honyakuStore.pageUrl(distribution) ?? '');
    return FutureBuilder<PackageInfo>(
      future: _package,
      builder: (context, snapshot) {
        final package = snapshot.data;
        final version = package == null ? '' : describeAppVersion(package);
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.system_update_alt),
          title: Text(widget.showVersion ? 'HonyakuAI $version' : 'Updates'),
          subtitle: !distribution.canCheck
              ? Text(
                  'HonyakuAI gets its updates from '
                  '${distribution.storeName}.',
                )
              : !_checked
              ? null
              : Text(
                  info == null
                      ? "Couldn't check for updates right now."
                      : newer
                      ? 'Version ${info.latestLabel} is out.'
                      : 'HonyakuAI is up to date.',
                ),
          trailing: !distribution.canCheck
              ? storePage == null || !storePage.hasScheme
                    ? null
                    : TextButton(
                        onPressed: () => launchUrl(
                          storePage,
                          mode: LaunchMode.externalApplication,
                        ),
                        child: Text('Open ${distribution.storeName}'),
                      )
              : newer
              ? FilledButton(
                  onPressed: () => getUpdate(context, info),
                  child: Text(updateButtonLabel(info)),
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
