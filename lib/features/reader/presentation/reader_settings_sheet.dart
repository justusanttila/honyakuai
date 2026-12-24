import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/platform/volume_keys.dart';
import 'next_chapter.dart';
import 'reader_settings.dart';

/// Font size, spacing, margins, theme and font of the reader.
class ReaderSettingsSheet extends ConsumerWidget {
  const ReaderSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(readerSettingsProvider);
    final notifier = ref.read(readerSettingsProvider.notifier);
    final theme = Theme.of(context);

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Text(text, style: theme.textTheme.labelLarge),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Reading', style: theme.textTheme.titleMedium),
          label('Text size'),
          Row(
            children: [
              IconButton(
                tooltip: 'Smaller',
                icon: const Icon(Icons.text_decrease),
                onPressed: () => notifier.update(
                  (s) => s.copyWith(fontSize: s.fontSize - 1),
                ),
              ),
              Expanded(
                child: Slider(
                  value: settings.fontSize,
                  min: ReaderSettings.minFontSize,
                  max: ReaderSettings.maxFontSize,
                  divisions:
                      (ReaderSettings.maxFontSize - ReaderSettings.minFontSize)
                          .round(),
                  label: settings.fontSize.round().toString(),
                  onChanged: (v) => notifier.update(
                    (s) => s.copyWith(fontSize: v.roundToDouble()),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Larger',
                icon: const Icon(Icons.text_increase),
                onPressed: () => notifier.update(
                  (s) => s.copyWith(fontSize: s.fontSize + 1),
                ),
              ),
            ],
          ),
          label('Line spacing'),
          Slider(
            value: settings.lineHeight,
            min: 1.2,
            max: 2.2,
            divisions: 10,
            label: settings.lineHeight.toStringAsFixed(1),
            onChanged: (v) => notifier.update(
              (s) => s.copyWith(lineHeight: (v * 10).round() / 10),
            ),
          ),
          label('Margins'),
          Slider(
            value: settings.margin,
            min: ReaderSettings.minMargin,
            max: ReaderSettings.maxMargin,
            divisions: 22,
            label: settings.margin.round().toString(),
            onChanged: (v) =>
                notifier.update((s) => s.copyWith(margin: v.roundToDouble())),
          ),
          label('Theme'),
          SegmentedButton<ReaderTheme>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: ReaderTheme.system, label: Text('Auto')),
              ButtonSegment(value: ReaderTheme.light, label: Text('Light')),
              ButtonSegment(value: ReaderTheme.sepia, label: Text('Sepia')),
              ButtonSegment(value: ReaderTheme.dark, label: Text('Dark')),
              ButtonSegment(value: ReaderTheme.black, label: Text('Black')),
            ],
            selected: {settings.theme},
            onSelectionChanged: (v) =>
                notifier.update((s) => s.copyWith(theme: v.first)),
          ),
          label('Font'),
          SegmentedButton<ReaderFont>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: ReaderFont.merriweather,
                label: Text(
                  'Merriweather',
                  style: TextStyle(fontFamily: merriweather),
                ),
              ),
              ButtonSegment(value: ReaderFont.system, label: Text('System')),
            ],
            selected: {settings.font},
            onSelectionChanged: (v) =>
                notifier.update((s) => s.copyWith(font: v.first)),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Justify text'),
            value: settings.justify,
            onChanged: (v) => notifier.update((s) => s.copyWith(justify: v)),
          ),
          const ReadsOnSwitch(),
          if (VolumeKeys.supported) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Turn pages with volume buttons'),
              subtitle: const Text('In the full view'),
              value: settings.volumeKeys,
              onChanged: (v) =>
                  notifier.update((s) => s.copyWith(volumeKeys: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Volume up turns forward'),
              subtitle: const Text('Normally volume down turns forward'),
              value: settings.volumeKeysSwapped,
              onChanged: settings.volumeKeys
                  ? (v) =>
                        notifier.update((s) => s.copyWith(volumeKeysSwapped: v))
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}
