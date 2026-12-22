import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:honyakuai/core/presentation/app_theme.dart';
import 'package:honyakuai/core/presentation/context_menu.dart';

import 'batch_status_badge.dart';
import 'chapter_run_marks.dart';
import 'chapter_selection_display_utils.dart';

class ChapterRowTile extends StatelessWidget {
  final ChapterSelectionDisplayItem item;
  final Set<int> translatedChapters;
  final Set<int> translatedBatches;
  final Set<int> failedBatches;
  final ValueNotifier<Set<int>> selectedChapters;
  final ValueNotifier<bool> selectedMetadata;
  final VoidCallback? onReset;

  /// Opens the chapter title editor; null hides the button.
  final VoidCallback? onEditTitle;

  /// The chapter's number in the book ("12", or "12–15" for a batch row),
  /// shown before the title; null shows none.
  final String? number;

  /// What the running translation and the queue will do with the row.
  final ChapterRunMarks runMarks;

  /// For the metadata row: whether some of it is translated already.
  final bool metadataStarted;

  const ChapterRowTile({
    super.key,
    required this.item,
    required this.translatedChapters,
    required this.translatedBatches,
    required this.failedBatches,
    required this.selectedChapters,
    required this.selectedMetadata,
    this.onReset,
    this.onEditTitle,
    this.number,
    this.runMarks = ChapterRunMarks.none,
    this.metadataStarted = false,
  });

  @override
  Widget build(BuildContext context) {
    if (item.isMetadata) {
      return _buildMetadataTile(context);
    }
    if (item.isBatchLevel) {
      return _buildBatchTile(context);
    }
    return _buildChapterTile(context);
  }

  Widget _buildBatchTile(BuildContext context) {
    final allTranslated = item.chapterIndices.every(
      translatedChapters.contains,
    );
    final anyTranslated = item.chapterIndices.any(translatedChapters.contains);
    final allSelected = item.chapterIndices.every(
      selectedChapters.value.contains,
    );
    final isFailed =
        item.batch != null && failedBatches.contains(item.batch!.id);
    final mark = runMarks.of(
      batches: item.batches.isNotEmpty
          ? item.batches
          : [if (item.batch != null) item.batch!],
      chapters: item.chapterIndices,
      translated: translatedChapters,
    );
    if (mark == ChapterRunMark.translating ||
        (mark == ChapterRunMark.queued && !isFailed && !allTranslated)) {
      return _buildBusyRow(
        mark!,
        number == null
            ? '(${item.chapterIndices.length} chapters) ${item.label}'
            : item.label,
      );
    }

    Color? chipColor;
    Color? backgroundColor;
    if (isFailed) {
      chipColor = Colors.white;
      backgroundColor = Colors.red;
    } else if (allTranslated) {
      chipColor = Colors.white;
      backgroundColor = Colors.green;
    } else if (anyTranslated) {
      chipColor = Colors.white;
      backgroundColor = Colors.orange;
    }

    return _buildFilterChipRow(
      label: number == null
          ? '(${item.chapterIndices.length} chapters) ${item.label}'
          : item.label,
      avatar: BatchStatusBadge(
        icon: isFailed
            ? Icons.error
            : (allTranslated ? Icons.check_circle : Icons.folder),
        color: chipColor,
      ),
      selected: allSelected,
      selectedColor: allTranslated ? Colors.green : backgroundColor,
      backgroundColor: anyTranslated
          ? backgroundColor?.withAlpha((0.2 * 255).round())
          : (isFailed ? Colors.red.withAlpha((0.2 * 255).round()) : null),
      disabledColor: backgroundColor?.withAlpha((0.3 * 255).round()),
      enabled: !(allTranslated || isFailed),
      onSelected: (selected) => _pick(item.chapterIndices, selected),
      showReset: anyTranslated || isFailed,
      resetTooltip: isFailed
          ? 'Batch failed; reset and retry'
          : 'Reset batch translations',
    );
  }

  Widget _buildChapterTile(BuildContext context) {
    final chapterIndex = item.chapterIndices.first;
    final isTranslated = translatedChapters.contains(chapterIndex);
    final isSelected = selectedChapters.value.contains(chapterIndex);

    final chapterBatchIndices = item.batches.map((b) => b.id).toSet();
    final translatedChapterBatches = chapterBatchIndices.intersection(
      translatedBatches,
    );
    final anyBatchTranslated = translatedChapterBatches.isNotEmpty;
    final anyBatchFailed = item.batches.any(
      (b) => failedBatches.contains(b.id),
    );
    final mark = runMarks.of(
      batches: item.batches,
      chapters: item.chapterIndices,
      translated: translatedChapters,
    );
    if (mark == ChapterRunMark.translating ||
        (mark == ChapterRunMark.queued && !anyBatchFailed && !isTranslated)) {
      return _buildBusyRow(
        mark!,
        item.batches.length > 1
            ? '(${item.batches.length} parts) ${item.label}'
            : item.label,
      );
    }

    Color? chipColor;
    Color? backgroundColor;
    if (anyBatchFailed) {
      chipColor = Colors.white;
      backgroundColor = Colors.red;
    } else if (isTranslated) {
      chipColor = Colors.white;
      backgroundColor = Colors.green;
    } else if (anyBatchTranslated) {
      chipColor = Colors.white;
      backgroundColor = Colors.orange;
    }

    return _buildFilterChipRow(
      label: item.batches.length > 1
          ? '(${item.batches.length} parts) ${item.label}'
          : item.label,
      avatar: BatchStatusBadge(
        icon: anyBatchFailed
            ? Icons.error
            : (isTranslated ? Icons.check_circle : Icons.article),
        color: chipColor,
      ),
      selected: isSelected,
      selectedColor: isTranslated ? Colors.green : backgroundColor,
      backgroundColor: anyBatchTranslated
          ? backgroundColor?.withAlpha((0.2 * 255).round())
          : (anyBatchFailed ? Colors.red.withAlpha((0.2 * 255).round()) : null),
      disabledColor: backgroundColor?.withAlpha((0.3 * 255).round()),
      enabled: !(isTranslated || anyBatchFailed),
      onSelected: (selected) => _pick([chapterIndex], selected),
      showReset: anyBatchTranslated || anyBatchFailed,
      resetTooltip: anyBatchFailed
          ? 'Chapter failed; reset and retry'
          : 'Reset translation',
    );
  }

  Widget _buildMetadataTile(BuildContext context) {
    final batch = item.batch!;
    final isTranslated = translatedBatches.contains(batch.id);
    final isFailed = failedBatches.contains(batch.id);
    final isSelected = selectedMetadata.value;
    final mark = runMarks.ofMetadata(batch, translated: isTranslated);
    if (mark == ChapterRunMark.translating ||
        (mark == ChapterRunMark.queued && !isFailed)) {
      return _buildBusyRow(
        mark!,
        'Book Metadata (titles, synopsis, tags)',
      );
    }

    return _buildFilterChipRow(
      label: 'Book Metadata (titles, synopsis, tags)',
      avatar: BatchStatusBadge(
        icon: isFailed
            ? Icons.error
            : (isTranslated ? Icons.check_circle : Icons.info),
        color: (isTranslated || isFailed) ? Colors.white : null,
      ),
      selected: isSelected,
      selectedColor: isFailed
          ? Colors.red
          : (isTranslated ? Colors.green : null),
      backgroundColor: isFailed
          ? Colors.red.withAlpha((0.2 * 255).round())
          : (isTranslated ? Colors.green.withAlpha((0.2 * 255).round()) : null),
      disabledColor: (isFailed ? Colors.red : Colors.green).withAlpha(
        (0.3 * 255).round(),
      ),
      enabled: !(isTranslated || isFailed),
      onSelected: (selected) {
        selectedMetadata.value = selected;
      },
      // Also with part of it translated (Translate book details does the
      // first titles), so that part can be deleted without the rest.
      showReset: isTranslated || isFailed || metadataStarted,
      resetTooltip: isFailed
          ? 'Metadata failed; reset and retry'
          : 'Reset metadata translation',
    );
  }

  /// A row the running translation or the queue will get to: it can't be
  /// chosen, and its colour says which (blue: being translated now,
  /// purple: queued).
  Widget _buildBusyRow(ChapterRunMark mark, String label) {
    final translating = mark == ChapterRunMark.translating;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: _WrappingChip(
        key: Key(translating ? 'chapter-translating' : 'chapter-queued'),
        avatar: BatchStatusBadge(
          icon: isMetadata
              ? Icons.info
              : (isBatch ? Icons.folder : Icons.article),
        ),
        number: isMetadata ? null : number,
        label: label,
        selected: false,
        selectedColor: null,
        backgroundColor: null,
        disabledColor: translating ? translatingColor : queuedColor,
        dimDisabled: false,
        onSelected: null,
        trailing: [
          if (onEditTitle != null && !isMetadata)
            _rowButton(
              key: const Key('edit-chapter-title'),
              icon: Icons.edit_outlined,
              tooltip: isBatch ? 'Edit chapter titles' : 'Edit chapter title',
              onPressed: onEditTitle,
            ),
        ],
      ),
    );
  }

  /// The colour of a row being translated now: the app's coral.
  static final translatingColor = AppTheme.coralLight.withAlpha(
    (0.35 * 255).round(),
  );

  /// The colour of a queued row: a paler coral than the one being
  /// translated.
  static final queuedColor = AppTheme.coralLight.withAlpha(
    (0.14 * 255).round(),
  );

  /// The row each chapter list's last click chose or cleared, where a
  /// Shift+click range starts.
  static final _anchors = Expando<int>('chapter range anchor');

  /// Chooses (or clears) [chapters], or with Shift held, every chapter
  /// from the last clicked row to these, as file lists do on desktop.
  /// Translated chapters are never chosen.
  void _pick(List<int> chapters, bool selected) {
    if (chapters.isEmpty) return;
    final anchor = _anchors[selectedChapters];
    Iterable<int> picked = chapters;
    if (anchor != null && HardwareKeyboard.instance.isShiftPressed) {
      final from = [anchor, ...chapters].reduce(math.min);
      final to = [anchor, ...chapters].reduce(math.max);
      picked = [for (var i = from; i <= to; i++) i];
    }
    final next = Set<int>.from(selectedChapters.value);
    if (selected) {
      next.addAll(picked.where((i) => !translatedChapters.contains(i)));
    } else {
      next.removeAll(picked);
    }
    _anchors[selectedChapters] = chapters.first;
    selectedChapters.value = next;
  }

  bool get isMetadata => item.isMetadata;
  bool get isBatch => item.isBatchLevel;

  Widget _rowButton({
    Key? key,
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      key: key,
      icon: Icon(icon, size: 18),
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      // Without this the button takes a 48 px tap target, making rows with
      // a button taller than rows without one.
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: onPressed,
    );
  }

  Widget _buildFilterChipRow({
    required String label,
    required Widget avatar,
    required bool selected,
    required Color? selectedColor,
    required Color? backgroundColor,
    required Color? disabledColor,
    required bool enabled,
    required ValueChanged<bool> onSelected,
    required bool showReset,
    required String resetTooltip,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: _WrappingChip(
        avatar: avatar,
        number: isMetadata ? null : number,
        label: label,
        selected: selected,
        selectedColor: selectedColor,
        backgroundColor: backgroundColor,
        disabledColor: disabledColor,
        onSelected: enabled ? onSelected : null,
        menu: [
          if (enabled)
            _MenuEntry(
              selected ? 'Deselect' : 'Select',
              () => onSelected(!selected),
            ),
          if (onEditTitle != null && !isMetadata)
            _MenuEntry(
              isBatch ? 'Edit chapter titles…' : 'Edit chapter title…',
              onEditTitle!,
            ),
          if (showReset && onReset != null) _MenuEntry(resetTooltip, onReset!),
        ],
        trailing: [
          if (onEditTitle != null && !isMetadata)
            _rowButton(
              key: const Key('edit-chapter-title'),
              icon: Icons.edit_outlined,
              tooltip: isBatch ? 'Edit chapter titles' : 'Edit chapter title',
              onPressed: onEditTitle,
            ),
          if (showReset)
            _rowButton(
              icon: Icons.refresh,
              tooltip: resetTooltip,
              onPressed: onReset,
            ),
        ],
      ),
    );
  }
}

/// A full-width selectable row whose label wraps onto more lines, so a long
/// chapter title can always be read, with its buttons ([trailing]) at the
/// end. Every row lines up whatever its title's length.
class _WrappingChip extends StatelessWidget {
  const _WrappingChip({
    super.key,
    required this.avatar,
    this.number,
    required this.label,
    required this.selected,
    required this.selectedColor,
    required this.backgroundColor,
    required this.disabledColor,
    required this.onSelected,
    this.trailing = const [],
    this.dimDisabled = true,
    this.menu = const [],
  });

  /// What a right click on the row offers.
  final List<_MenuEntry> menu;

  /// Whether a row that can't be chosen shows its text faded.
  final bool dimDisabled;

  final Widget avatar;
  final String? number;
  final String label;
  final bool selected;
  final Color? selectedColor;
  final Color? backgroundColor;
  final Color? disabledColor;
  final ValueChanged<bool>? onSelected;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onSelected != null;
    final Color color;
    if (!enabled) {
      color = disabledColor ?? backgroundColor ?? Colors.transparent;
    } else if (selected) {
      color = selectedColor ?? scheme.secondaryContainer;
    } else {
      color = backgroundColor ?? Colors.transparent;
    }
    final textColor = enabled || !dimDisabled
        ? scheme.onSurface
        : scheme.onSurface.withAlpha((0.6 * 255).round());
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: selected && enabled
              ? BorderSide.none
              : BorderSide(color: scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? () => onSelected!(!selected) : null,
          onSecondaryTapUp: menu.isEmpty
              ? null
              : (details) => _showMenu(context, details.globalPosition),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              // A 32 px button fits the 40 px row with no extra height.
              padding: EdgeInsets.fromLTRB(12, 4, trailing.isEmpty ? 12 : 4, 4),
              child: Row(
                children: [
                  if (selected && enabled)
                    Icon(Icons.check, size: 18, color: scheme.onSurface)
                  else
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: Center(child: avatar),
                    ),
                  const SizedBox(width: 8),
                  if (number != null) ...[
                    // Wide enough for three digits, so titles line up.
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 28),
                      child: Text(
                        number!,
                        key: const Key('chapter-number'),
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: enabled || !dimDisabled
                              ? scheme.onSurfaceVariant
                              : textColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      label,
                      softWrap: true,
                      style: Theme.of(
                        context,
                      ).textTheme.labelLarge?.copyWith(color: textColor),
                    ),
                  ),
                  for (final button in trailing) ...[
                    const SizedBox(width: 4),
                    button,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showMenu(BuildContext context, Offset at) async {
    final chosen = await showMenuAt<int>(context, at, [
      for (var i = 0; i < menu.length; i++)
        PopupMenuItem(value: i, child: Text(menu[i].label)),
    ]);
    if (chosen != null) menu[chosen].onSelected();
  }
}

/// One line of a row's right-click menu.
class _MenuEntry {
  const _MenuEntry(this.label, this.onSelected);

  final String label;
  final VoidCallback onSelected;
}
