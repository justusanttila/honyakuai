import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/beta.dart';
import 'app_update.dart';
import 'eula_dialog.dart';
import 'licenses_page.dart';
import 'report_problem.dart';

const honyakuaiDeveloper = 'Justus Anttila';
const honyakuaiSupportEmail = 'support@anttila.dev';

/// The HonyakuAI guide on anttila.dev.
final honyakuaiGuide = Uri.parse('https://anttila.dev/honyakuai/documentation');

/// Opens [AboutHonyakuAI] over Settings, from the info button in its app
/// bar, as Slugger and ChapterAI do.
Future<void> showAboutHonyakuAI(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const AboutHonyakuAI());

/// Opens the guide in the browser.
Future<void> openHonyakuaiGuide() async {
  try {
    await launchUrl(honyakuaiGuide, mode: LaunchMode.externalApplication);
  } on PlatformException {
    // No browser: nothing more to do.
  }
}

/// The version this is, who makes it and where to write, the guide,
/// Report a problem, the check for updates, and the licences of what it is
/// built with.
class AboutHonyakuAI extends StatefulWidget {
  const AboutHonyakuAI({super.key});

  @override
  State<AboutHonyakuAI> createState() => _AboutHonyakuAIState();
}

class _AboutHonyakuAIState extends State<AboutHonyakuAI> {
  final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  bool _copied = false;

  /// Shown when no mail app took the address, which is then copied.
  bool _mailCopied = false;

  Future<void> _copy(String version) async {
    await Clipboard.setData(ClipboardData(text: 'HonyakuAI $version'));
    if (mounted) setState(() => _copied = true);
  }

  Future<void> _mail(String? version) async {
    final uri = Uri(
      scheme: 'mailto',
      path: honyakuaiSupportEmail,
      query: version == null ? null : 'subject=HonyakuAI $version',
    );
    var opened = false;
    try {
      opened = await launchUrl(uri);
    } on PlatformException {
      opened = false;
    }
    if (opened) return;
    await Clipboard.setData(const ClipboardData(text: honyakuaiSupportEmail));
    if (mounted) setState(() => _mailCopied = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: FutureBuilder<PackageInfo>(
          future: _info,
          builder: (context, snapshot) {
            final info = snapshot.data;
            final version = info == null ? null : describeAppVersion(info);
            return SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 8, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        key: const Key('about-close'),
                        tooltip: 'Close',
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: const Image(
                              image: AssetImage('assets/honyakuai_mark.png'),
                              width: 72,
                              height: 72,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text('HonyakuAI', style: theme.textTheme.titleLarge),
                          const SizedBox(height: 4),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 40),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    version == null ? ' ' : 'Version $version',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: muted,
                                    ),
                                  ),
                                ),
                                if (version != null)
                                  IconButton(
                                    tooltip: _copied
                                        ? 'Copied'
                                        : 'Copy version',
                                    iconSize: 18,
                                    icon: Icon(
                                      _copied ? Icons.check : Icons.copy,
                                    ),
                                    onPressed: () => _copy(version),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text('Made by $honyakuaiDeveloper'),
                          const SizedBox(height: 2),
                          Text(
                            'Source available under FSL-1.1-ALv2',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                          TextButton(
                            onPressed: () => _mail(version),
                            child: const Text(honyakuaiSupportEmail),
                          ),
                          if (_mailCopied)
                            Text(
                              'No mail app opened; the address is copied.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: muted,
                              ),
                            ),
                          TextButton.icon(
                            key: const Key('about-guide'),
                            onPressed: openHonyakuaiGuide,
                            icon: const Icon(
                              Icons.menu_book_outlined,
                              size: 18,
                            ),
                            label: const Text('Guide'),
                          ),
                          TextButton.icon(
                            key: const Key('about-report-problem'),
                            onPressed: () => ReportProblemDialog.show(context),
                            icon: const Icon(
                              Icons.bug_report_outlined,
                              size: 18,
                            ),
                            label: const Text('Report a problem'),
                          ),
                          const SizedBox(height: 8),
                          const Divider(height: 1),
                          const UpdateTile(
                            key: Key('about-updates'),
                            showVersion: false,
                          ),
                          const SizedBox(height: 8),
                          const Divider(height: 1),
                          const SizedBox(height: 8),
                          TextButton(
                            key: const Key('about-eula'),
                            onPressed: () => EulaDialog.read(context),
                            child: const Text('License agreement'),
                          ),
                          TextButton(
                            key: const Key('about-licenses'),
                            onPressed: () => LicensesPage.open(context),
                            child: const Text('Licenses'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
