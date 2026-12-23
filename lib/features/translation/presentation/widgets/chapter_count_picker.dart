import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// How many chapters to load, as picked in a [ChapterCountPicker].
class ChapterCount {
  /// The next (or first) [limit] chapters; null when none is typed in yet.
  const ChapterCount.of(this.limit) : all = false;

  /// Every chapter there is.
  const ChapterCount.all() : all = true, limit = null;

  final bool all;
  final int? limit;

  /// Whether it says a number of chapters that can be loaded.
  bool get isValid => all || (limit ?? 0) > 0;
}

/// Buttons for how many chapters to load: 10, 25, 50, All, or Custom, which
/// opens a field to type the number in. When it is known that [available]
/// chapters are there, only smaller numbers are offered beside All.
class ChapterCountPicker extends StatefulWidget {
  const ChapterCountPicker({
    super.key,
    required this.onChanged,
    this.available,
    this.enabled = true,
    this.onSubmitted,
  });

  static const numbers = [10, 25, 50];

  /// What is picked when the picker opens: the first ten, or all of them
  /// when there are no more than that.
  static ChapterCount initial({int? available}) =>
      available != null && available <= numbers.first
      ? const ChapterCount.all()
      : ChapterCount.of(numbers.first);

  final int? available;
  final bool enabled;
  final ValueChanged<ChapterCount> onChanged;

  /// Called when Enter is pressed in the Custom field.
  final VoidCallback? onSubmitted;

  @override
  State<ChapterCountPicker> createState() => _ChapterCountPickerState();
}

class _ChapterCountPickerState extends State<ChapterCountPicker> {
  final _customController = TextEditingController();
  late ChapterCount _count = ChapterCountPicker.initial(
    available: widget.available,
  );
  bool _custom = false;

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  void _pick(ChapterCount count, {bool custom = false}) {
    setState(() {
      _count = count;
      _custom = custom;
    });
    widget.onChanged(count);
  }

  void _pickCustom() => _pick(
    ChapterCount.of(int.tryParse(_customController.text)),
    custom: true,
  );

  Widget _chip(String key, String label, bool selected, VoidCallback onPick) =>
      ChoiceChip(
        key: Key('chapter-count-$key'),
        label: Text(label),
        showCheckmark: false,
        selected: selected,
        onSelected: widget.enabled ? (_) => onPick() : null,
      );

  @override
  Widget build(BuildContext context) {
    final available = widget.available;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final n in ChapterCountPicker.numbers)
              if (available == null || n < available)
                _chip(
                  '$n',
                  '$n',
                  !_custom && _count.limit == n,
                  () => _pick(ChapterCount.of(n)),
                ),
            _chip(
              'all',
              available == null ? 'All' : 'All $available',
              !_custom && _count.all,
              () => _pick(const ChapterCount.all()),
            ),
            _chip('custom', 'Custom', _custom, _pickCustom),
          ],
        ),
        if (_custom) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: 180,
            child: TextField(
              key: const Key('chapter-count-field'),
              controller: _customController,
              enabled: widget.enabled,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(5),
              ],
              decoration: const InputDecoration(
                labelText: 'Number of chapters',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => _pickCustom(),
              onSubmitted: (_) => widget.onSubmitted?.call(),
            ),
          ),
        ],
      ],
    );
  }
}
