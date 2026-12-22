import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/daos/paragraphs_dao.dart';
import '../../../core/presentation/app_snack_bar.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/providers/translation_providers.dart';
import '../../../core/utils/file_names.dart';
import '../../../services/app_logger.dart';
import '../../../core/utils/platform_files.dart';
import '../../input/domain/web_novel_source_refill.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../../translation/presentation/providers/web_novel_imports.dart';
import '../data/book_image_store.dart';
import '../domain/book_details_service.dart';
import '../domain/book_export.dart';
import 'book_providers.dart';

final bookExportProvider = Provider<BookExport>(
  (ref) => BookExport(
    usecase: ref.watch(exportTranslationUsecaseProvider),
    images: ref.watch(bookImageStoreProvider),
    targetLanguage: ref.watch(targetLanguageProvider),
  ),
);

/// Asks for the format and the chapters, then where to save the file.
Future<void> showExportDialog(BuildContext context, String bookId) =>
    showDialog<void>(
      context: context,
      builder: (_) => ExportDialog(bookId: bookId),
    );

class ExportDialog extends ConsumerStatefulWidget {
  const ExportDialog({super.key, required this.bookId});

  final String bookId;

  @override
  ConsumerState<ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends ConsumerState<ExportDialog> {
  final _from = TextEditingController();
  final _to = TextEditingController();
  BookExportFormat _format = BookExportFormat.epub;
  bool _some = false;
  bool _busy = false;
  String? _error;

  /// Chapters whose original could not be downloaded for a translation
  /// file, by index. The user tries again or exports without it.
  List<int> _lacking = const [];
  bool _downloading = false;

  bool get _wholeBook => _format == BookExportFormat.translationFile;

  /// Downloads the original of a web novel that came from another device
  /// without all of it, so a translation file holds it. Returns whether
  /// nothing is missing.
  Future<bool> _fetchOriginal(int offset) async {
    final db = ref.read(databaseProvider);
    Future<List<int>> lacking() async => [
      for (final c in await db.paragraphsDao.countsOf(widget.bookId))
        if (c.lacksSource) c.chapterIndex,
    ];
    if ((await lacking()).isEmpty) return true;
    setState(() {
      _busy = _downloading = true;
      _error = null;
    });
    Object? failure;
    try {
      await WebNovelSourceRefill(
        db: db,
        importer: ref.read(syosetuImporterFactoryProvider),
      ).run(widget.bookId);
    } catch (e) {
      AppLogger().w('Could not download the original for export: $e');
      failure = e;
    }
    final left = await lacking();
    if (!mounted) return false;
    setState(() {
      _busy = _downloading = false;
      _lacking = left;
      _error = left.isEmpty
          ? null
          : 'The original of ${_chapterList(left, offset)} is not on this '
                'device and could not be downloaded'
                '${failure == null ? ': the site no longer has it as it was' : ''}'
                '. Try again, or export without it.';
    });
    return left.isEmpty;
  }

  static String _chapterList(List<int> chapters, int offset) {
    const shown = 12;
    final numbers = [for (final c in chapters.take(shown)) c + 1 + offset];
    final more = chapters.length - numbers.length;
    return '${chapters.length == 1 ? 'chapter' : 'chapters'} '
        '${numbers.join(', ')}${more > 0 ? ' and $more more' : ''}';
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  /// The chapters between the numbers typed, by index; null when they name
  /// none with a translation.
  Set<int>? _chosen(List<ChapterCounts> translated, int offset) {
    if (!_some) return {for (final c in translated) c.chapterIndex};
    final from = int.tryParse(_from.text);
    final to = int.tryParse(_to.text);
    if (from == null || to == null) return null;
    final chosen = {
      for (final c in translated)
        if (c.chapterIndex + 1 + offset >= from &&
            c.chapterIndex + 1 + offset <= to)
          c.chapterIndex,
    };
    return chosen.isEmpty ? null : chosen;
  }

  Future<void> _export(
    Set<int> chapters,
    int offset,
    bool all, {
    bool withoutMissing = false,
  }) async {
    final book = ref.read(bookProvider(widget.bookId)).value;
    if (book == null) return;
    if (_wholeBook && !withoutMissing && !await _fetchOriginal(offset)) return;
    if (!mounted) return;
    final export = ref.read(bookExportProvider);
    final snacks = Snacks.of(context);
    final navigator = Navigator.of(context);
    final numbers = chapters.toList()..sort();
    final first = numbers.first + 1 + offset;
    final last = numbers.last + 1 + offset;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var complete = true;
      final saved = await saveFileWith(
        dialogTitle: 'Save translated book',
        fileName: safeFileName(
          book.shownTitle,
          suffix: _wholeBook
              ? ''
              : first == last
              ? ' [$first]'
              : ' [$first-$last]',
          extension: _format.extension,
          fallback: 'translated_book',
        ),
        extension: _format.extension,
        write: (path) async => complete = await export.write(
          bookId: book.id,
          path: path,
          format: _format,
          chapters: all ? null : chapters,
        ),
      );
      if (saved == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      if (mounted) navigator.pop();
      complete
          ? snacks.success('Exported to $saved')
          : snacks.warning(
              'Exported to $saved, without some pictures that could not be '
              'downloaded.',
            );
    } catch (e) {
      AppLogger().e('Failed to export ${widget.bookId}', error: e);
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not export the book: $e';
        });
      } else {
        snacks.error('Could not export the book: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final offset = ref.watch(chapterNumberOffsetProvider(widget.bookId));
    final all = ref.watch(bookChaptersProvider(widget.bookId)).value;
    ref.watch(bookProvider(widget.bookId));
    final translated = [
      for (final c in all ?? const <ChapterCounts>[])
        if (c.hasText) c,
    ];
    final chosen = translated.isEmpty ? null : _chosen(translated, offset);
    final untranslatedInside =
        chosen != null &&
        translated.any(
          (c) => chosen.contains(c.chapterIndex) && !c.isTranslated,
        );

    Widget number(TextEditingController controller, String label, Key key) =>
        Expanded(
          child: TextField(
            key: key,
            controller: controller,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: label, isDense: true),
            onChanged: (_) => setState(() {}),
          ),
        );

    return AlertDialog(
      title: const Text('Export'),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RadioGroup<BookExportFormat>(
              groupValue: _format,
              onChanged: (format) {
                if (_busy) return;
                setState(() {
                  _format = format!;
                  _error = null;
                  _lacking = const [];
                });
              },
              child: Column(
                children: [
                  for (final format in BookExportFormat.values)
                    RadioListTile<BookExportFormat>(
                      key: Key('export-${format.name}'),
                      contentPadding: EdgeInsets.zero,
                      value: format,
                      title: Text(format.label),
                      subtitle: Text(format.description),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (!_wholeBook)
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: false,
                    label: Text('All translated (${translated.length})'),
                  ),
                  const ButtonSegment(
                    value: true,
                    label: Text('Some chapters'),
                  ),
                ],
                selected: {_some},
                showSelectedIcon: false,
                onSelectionChanged: _busy || translated.isEmpty
                    ? null
                    : (value) => setState(() {
                        _some = value.single;
                        if (_from.text.isEmpty && _to.text.isEmpty) {
                          _from.text =
                              '${translated.first.chapterIndex + 1 + offset}';
                          _to.text =
                              '${translated.last.chapterIndex + 1 + offset}';
                        }
                      }),
              ),
            if (_some && !_wholeBook) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  number(_from, 'From chapter', const Key('export-from')),
                  const SizedBox(width: 12),
                  number(_to, 'To chapter', const Key('export-to')),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                chosen == null
                    ? 'No translated chapters between these.'
                    : '${chosen.length} translated '
                          'chapter${chosen.length == 1 ? '' : 's'}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (untranslatedInside && !_wholeBook) ...[
              const SizedBox(height: 8),
              Text(
                'Some chapters are only partly translated. Their other '
                'paragraphs are exported in the original.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (_downloading) ...[
              const SizedBox(height: 8),
              Text(
                'Downloading the original from the novel\'s site. A long novel '
                'takes a few minutes.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        if (_lacking.isNotEmpty && !_busy && translated.isNotEmpty)
          TextButton(
            key: const Key('export-without'),
            onPressed: () => _export(
              {for (final c in translated) c.chapterIndex},
              offset,
              true,
              withoutMissing: true,
            ),
            child: const Text('Export without it'),
          ),
        FilledButton(
          key: const Key('export-save'),
          onPressed: _busy || (_wholeBook ? translated.isEmpty : chosen == null)
              ? null
              : () => _wholeBook
                    ? _export(
                        {for (final c in translated) c.chapterIndex},
                        offset,
                        true,
                      )
                    : _export(chosen!, offset, !_some),
          child: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_lacking.isEmpty ? 'Export' : 'Try again'),
        ),
      ],
    );
  }
}
