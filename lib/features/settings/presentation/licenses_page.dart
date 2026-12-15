import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// The licences of the app and the packages it is built with, gathered from
/// each package as the app is built: a list of packages beside the text of
/// the one picked, under an ordinary bar. (Flutter's own page doubles its
/// bar's height on a wide screen and floats the text on a card over it.) On
/// a phone the list fills the screen and a package opens on its own page.
class LicensesPage extends StatefulWidget {
  const LicensesPage({super.key});

  /// Below this width the list fills the screen.
  static const compactWidth = 700.0;

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const LicensesPage()));

  @override
  State<LicensesPage> createState() => _LicensesPageState();
}

class _LicensesPageState extends State<LicensesPage> {
  late final Future<Map<String, List<LicenseEntry>>> _licenses = _gather();

  String? _selected;

  static Future<Map<String, List<LicenseEntry>>> _gather() async {
    final byPackage = <String, List<LicenseEntry>>{};
    await for (final entry in LicenseRegistry.licenses) {
      for (final package in entry.packages) {
        (byPackage[package] ??= []).add(entry);
      }
    }
    final names = byPackage.keys.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return {for (final name in names) name: byPackage[name]!};
  }

  @override
  Widget build(BuildContext context) {
    final compact =
        MediaQuery.sizeOf(context).width < LicensesPage.compactWidth;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Licenses')),
      body: Column(
        children: [
          const Divider(height: 1),
          Expanded(
            child: FutureBuilder(
              future: _licenses,
              builder: (context, snapshot) {
                final licenses = snapshot.data;
                if (licenses == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (licenses.isEmpty) return const SizedBox.shrink();
                final list = _PackageList(
                  packages: licenses,
                  selected: compact ? null : _selected ?? licenses.keys.first,
                  onSelected: (package) {
                    if (compact) {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: Text(package)),
                            body: Column(
                              children: [
                                const Divider(height: 1),
                                Expanded(
                                  child: _LicenseText(
                                    package: package,
                                    entries: licenses[package]!,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    } else {
                      setState(() => _selected = package);
                    }
                  },
                );
                if (compact) return list;
                final package = _selected ?? licenses.keys.first;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: 300, child: list),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: ColoredBox(
                        color: colors.surfaceContainerLowest,
                        child: _LicenseText(
                          key: ValueKey(package),
                          package: package,
                          entries: licenses[package]!,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PackageList extends StatelessWidget {
  const _PackageList({
    required this.packages,
    required this.selected,
    required this.onSelected,
  });

  final Map<String, List<LicenseEntry>> packages;
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final names = packages.keys.toList();
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: names.length,
      itemBuilder: (context, index) {
        final name = names[index];
        final isSelected = name == selected;
        return ListTile(
          key: ValueKey(name),
          dense: true,
          leading: Icon(
            isSelected ? Icons.description : Icons.description_outlined,
            size: 20,
          ),
          title: Text(name),
          selected: isSelected,
          onTap: () => onSelected(name),
        );
      },
    );
  }
}

/// A package's licences as text, one after another, to read and copy.
class _LicenseText extends StatelessWidget {
  const _LicenseText({super.key, required this.package, required this.entries});

  final String package;
  final List<LicenseEntry> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        children: [
          Text(package, style: theme.textTheme.titleLarge),
          for (final (i, entry) in entries.indexed) ...[
            if (i > 0) ...[const SizedBox(height: 20), const Divider()],
            const SizedBox(height: 12),
            for (final paragraph in entry.paragraphs)
              Padding(
                padding: EdgeInsets.only(
                  top: 8,
                  left: paragraph.indent == LicenseParagraph.centeredIndent
                      ? 0
                      : 16.0 * paragraph.indent,
                ),
                child: Text(
                  paragraph.text,
                  textAlign: paragraph.indent == LicenseParagraph.centeredIndent
                      ? TextAlign.center
                      : TextAlign.start,
                  style: text,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
