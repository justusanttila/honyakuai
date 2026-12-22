import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:honyakuai/core/presentation/app_theme.dart';
import 'package:honyakuai/core/presentation/context_menu.dart';

import '../../../data/models/translation_batch.dart';
import 'batch_status_badge.dart';
import 'chapter_run_marks.dart';
import 'chapter_selection_display_utils.dart';

class ChapterRowTile extends StatelessWidget {
  final ChapterListItem item;

  /// For the metadata row: whether all of it is translated.
  final bool metadataTranslated;

  /// Chapters that failed in the latest run.
  final Set<int> failedChapters;
  final ValueNotifier<Set<int>> selectedChapters;
  final ValueNotifier<bool> selectedMetadata;
  final VoidCallback? onReset;

  /// Opens the chapter title editor; null hides the button.
  final VoidCallback? onEditTitle;

  /// The chapter's number in the book ("12"), shown before the
  /// title; null shows none.
  final String? number;

  /// What the running translation and the queue will do with the row.
  final ChapterRunMarks runMarks;

  /// For the metadata row: whether some of it is translated already.
  final bool metadataStarted;

  const ChapterRowTile({
    super.key,
    required this.item,
    this.metadataTranslated = false,
    required this.failedChapters,
    required this.selectedChapters,
    required this.selectedMetadata,
    this.onReset,
    this.onEditTitle,
    this.number,
    this.runMarks = ChapterRunMarks.none,
    this.metadataStarted = false,
  });

  @override
  Widget build(BuildContext context) =>
      isMetadata ? _buildMetadataTile(context) : _buildChapterTile(context);

  Widget _buildChapterTile(BuildContext context) {
    final chapter = item.chapter!;
    final index = chapter.chapterIndex;
    final isTranslated = chapter.isTranslated;
    final isPartly = chapter.isPartlyTranslated;
    final isFailed = failedChapters.contains(index);
    final mark = runMarks.of(index, translated: isTranslated);
    if (mark == ChapterRunMark.translating ||
        (mark == ChapterRunMark.queued && !isFailed)) {
      return _buildBusyRow(mark!, item.label);
    }

    final Color? color = isFailed
        ? Colors.red
        : isTranslated
        ? Colors.green
        : isPartly
        ? Colors.orange
        : null;
    return _buildFilterChipRow(
      label: item.label,
      avatar: BatchStatusBadge(
        icon: isFailed
            ? Icons.error
            : (isTranslated ? Icons.check_circle : Icons.article),
        color: color == null ? null : Colors.white,
      ),
      selected: selectedChapters.value.contains(index),
      selectedColor: color,
      backgroundColor: color?.withAlpha((0.2 * 255).round()),
      disabledColor: color?.withAlpha((0.3 * 255).round()),
      // Of a chapter translated in part, also one that failed, a run
      // translates what is missing.
      enabled: !isTranslated,
      onSelected: (selected) => _pick(index, selected),
      showReset: chapter.hasText || isFailed,
      resetTooltip: 'Reset translation',
    );
  }

  Widget _buildMetadataTile(BuildContext context) {
    final isTranslated = metadataTranslated;
    final isFailed = failedChapters.contains(bookDetailsIndex);
    final isSelected = selectedMetadata.value;
    final mark = runMarks.ofMetadata(translated: isTranslated);
    if (mark == ChapterRunMark.translating ||
        (mark == ChapterRunMark.queued && !isFailed)) {
      return _buildBusyRow(mark!, item.label);
    }

    return _buildFilterChipRow(
      label: item.label,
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
      enabled: !isTranslated,
      onSelected: (selected) {
        selectedMetadata.value = selected;
      },
      // Also with part of it translated (Translate book details does the
      // first titles), so that part can be deleted without the rest.
      showReset: isTranslated || isFailed || metadataStarted,
      resetTooltip: 'Reset metadata translation',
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
        avatar: BatchStatusBadge(icon: isMetadata ? Icons.info : Icons.article),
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
              tooltip: 'Edit chapter title',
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

  /// Chooses (or clears) chapter [index], or with Shift held, every chapter
  /// from the last clicked row to it, as file lists do on desktop.
  void _pick(int index, bool selected) {
    final anchor = _anchors[selectedChapters];
    var from = index;
    var to = index;
    if (anchor != null && HardwareKeyboard.instance.isShiftPressed) {
      from = math.min(anchor, index);
      to = math.max(anchor, index);
    }
    final picked = [for (var i = from; i <= to; i++) i];
    final next = Set<int>.from(selectedChapters.value);
    selected ? next.addAll(picked) : next.removeAll(picked);
    _anchors[selectedChapters] = index;
    // A translated chapter in the range leaves the selection again: the
    // list that owns it drops those.
    selectedChapters.value = next;
  }

  bool get isMetadata => item.isMetadata;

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
            _MenuEntry('Edit chapter title…', onEditTitle!),
          if (showReset && onReset != null) _MenuEntry(resetTooltip, onReset!),
        ],
        trailing: [
          if (onEditTitle != null && !isMetadata)
            _rowButton(
              key: const Key('edit-chapter-title'),
              icon: Icons.edit_outlined,
              tooltip: 'Edit chapter title',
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
