import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../../../core/presentation/context_menu.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/project_provider.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../paragraphs/domain/chapter_text.dart';
import '../../../reader/domain/reader_document.dart' show ParagraphRef;
import '../../../reader/domain/reader_flags.dart';
import '../../../summaries/presentation/chapter_summary_sheet.dart';
import '../../../translation/presentation/widgets/chapter_title_dialog.dart';
import '../../../translation/domain/session/translation_context_settings.dart';
import '../../../translation/presentation/providers/translation_state_provider.dart'
    show activeRunProvider;
import '../../domain/added_paragraphs.dart';
import '../../domain/note_navigation.dart';
import '../../domain/passage_retranslator.dart';
import '../../domain/review_position.dart';
import '../../domain/review_repository.dart';
import '../../domain/translation_issue.dart';
import '../../domain/misalignment.dart';
import '../../domain/translation_shift.dart';
import '../review_providers.dart';
import 'editor_chat_panel.dart';
import 'passage_fix_dialog.dart';
import 'review_status.dart';
import '../../../../core/presentation/app_snack_bar.dart';

part 'chapter_review_rows.dart';
part 'paragraph_note_dialog.dart';
part 'shift_dialog.dart';

/// One chapter side by side: Japanese and English per paragraph, the issues
/// found, and editing by hand.
class ChapterReviewView extends ConsumerStatefulWidget {
  const ChapterReviewView({
    super.key,
    required this.bookId,
    required this.chapter,
    this.picker,
  });

  final String bookId;
  final OpenChapter chapter;

  /// The chapter picker of narrow windows. Given, the header is one bar:
  /// the picker, the note arrows and the chapter's buttons, with no title
  /// of its own (the picker already names the chapter).
  final Widget? picker;

  @override
  ConsumerState<ChapterReviewView> createState() => _ChapterReviewViewState();
}

class _ChapterReviewViewState extends ConsumerState<ChapterReviewView> {
  int? _editing;
  final _editController = TextEditingController();
  final _scroll = ScrollController();
  final _list = ListController();

  /// The paragraphs opened from the reader (all that were selected there),
  /// or the one last worked on, marked until others are.
  List<String> _marked = const [];

  /// The first of them, where the note arrows go on from.
  String? get _highlight => _marked.firstOrNull;

  bool _working = false;
  bool _showSource = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_reportAfterLayout);
    // Fires when the rows on screen change, after the list lays out.
    _list.addListener(_reportAfterLayout);
  }

  bool _reportScheduled = false;

  /// Reads the visible rows once the frame is laid out; on a scroll the
  /// list has not placed the new rows yet.
  void _reportAfterLayout() {
    if (_reportScheduled) return;
    _reportScheduled = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _reportScheduled = false;
        _reportPosition();
      })
      ..ensureVisualUpdate();
  }

  /// Tells the assistant which chapter and paragraphs are on screen. Runs
  /// after layout, on scroll and when the marked or edited paragraph
  /// changes; the provider only changes when the position does.
  void _reportPosition() {
    if (!mounted) return;
    final chapter = widget.chapter;
    final paragraphs = chapter.document.paragraphs;
    String? first;
    String? last;
    if (chapter.hasText && _list.isAttached) {
      final range = _list.unobstructedVisibleRange ?? _list.visibleRange;
      if (range != null && paragraphs.isNotEmpty) {
        first = paragraphs[range.$1.clamp(0, paragraphs.length - 1)].alias;
        last = paragraphs[range.$2.clamp(0, paragraphs.length - 1)].alias;
      }
    }
    final editing = _editing == null
        ? null
        : paragraphs.where((p) => p.number == _editing).firstOrNull?.alias;
    final position = ReviewPosition(
      chapterIndex: chapter.chapterIndex,
      label: chapter.label,
      paragraphCount: chapter.hasText ? paragraphs.length : 0,
      firstVisible: first,
      lastVisible: last,
      selected: editing ?? (_marked.isEmpty ? null : _marked.join(', ')),
    );
    final notifier = ref.read(reviewPositionProvider(widget.bookId).notifier);
    if (notifier.state != position) notifier.state = position;
  }

  @override
  void didUpdateWidget(covariant ChapterReviewView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chapter.chapterIndex != widget.chapter.chapterIndex) {
      _editing = null;
    }
  }

  final _keys = FocusNode(debugLabel: 'review notes keys');

  /// Whether a text field has the keyboard, so letters are typing and a tap
  /// leaves the keyboard where it is. The focus sits on a widget inside the
  /// field, so the field is looked for above it. Text that can only be
  /// selected, as the paragraph labels, is a field too but takes no typing.
  bool get _typing {
    final field = FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<EditableText>();
    return field != null && !field.readOnly;
  }

  @override
  void dispose() {
    _keys.dispose();
    _editController.dispose();
    _scroll.dispose();
    _list.dispose();
    super.dispose();
  }

  /// Marks [aliases] (asked for by the reader or a note arrow) and scrolls
  /// to the first, row [index]. The list knows where each row is, even rows it has not
  /// built yet, so this lands on the row itself.
  void _focus(List<String> aliases, int index) {
    if (!mounted) return;
    setState(() => _marked = aliases);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_list.isAttached || _marked != aliases) return;
      if (index < 0 || index >= _list.numberOfItems) return;
      _list.jumpToItem(
        index: index,
        scrollController: _scroll,
        alignment: _focusAlignment,
      );
    });
  }

  static const _focusAlignment = 0.1;

  /// Moves to the next (or previous) paragraph with notes, going on to the
  /// following (or earlier) chapters once this one has no more.
  void _goToNote({required bool forward}) {
    final chapters =
        ref.read(reviewChaptersProvider(widget.bookId)).value ??
        [widget.chapter];
    final stop = nextNote(
      chapters,
      widget.chapter.chapterIndex,
      _highlight,
      forward: forward,
    );
    if (stop == null) {
      Snacks.of(context).info(
        forward ? 'No more notes after this one.' : 'No notes before this one.',
        duration: const Duration(seconds: 2),
      );
      return;
    }
    if (stop.chapterIndex == widget.chapter.chapterIndex) {
      final index = widget.chapter.document.paragraphs.indexWhere(
        (p) => p.alias == stop.alias,
      );
      _focus([stop.alias], index);
      return;
    }
    ref.read(selectedReviewChapterProvider(widget.bookId).notifier).state =
        stop.chapterIndex;
    ref.read(reviewFocusProvider(widget.bookId).notifier).state = [stop.alias];
  }

  ReviewRepository get _repo => ref.read(reviewRepositoryProvider);

  Future<List<GlossaryEntry>> _glossary() => loadGlossary(
    ref.read(databaseProvider),
    ref.read(currentProjectIdProvider),
  );

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _working = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        Snacks.of(context).error('$e');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _replace(int number, String line, {String? description}) =>
      _run(() async {
        await _repo.replaceParagraphs(
          bookId: widget.bookId,
          chapterIndex: widget.chapter.chapterIndex,
          from: number,
          to: number,
          lines: [line],
          glossary: await _glossary(),
          expectedBefore: {
            number: widget.chapter.document.paragraphs
                .where((p) => p.number == number)
                .firstOrNull
                ?.translation,
          },
          byHand: true,
          description: description,
        );
        if (mounted) setState(() => _editing = null);
      });

  /// Joins paragraph [number] with the next one (that one's Join with
  /// previous), then offers to translate the joined paragraph again, since
  /// its translation is still two halves.
  Future<void> _join(int number) => _run(() async {
    final alias = await _repo.joinParagraphs(
      bookId: widget.bookId,
      chapterIndex: widget.chapter.chapterIndex,
      number: number,
      glossary: await _glossary(),
    );
    if (!mounted) return;
    setState(() {
      _editing = null;
      _marked = [alias];
    });
    Snacks.of(context).success(
      'Joined into $alias. Translate it again so the translation reads '
      'as one sentence.',
      duration: const Duration(seconds: 10),
      actionLabel: 'Translate again',
      onAction: () => _translateAgain({alias}),
    );
  });

  /// Splits joined paragraph [p] into the original's lines again. Right
  /// after a join it is put back as it was; later its translation is
  /// divided by a guess, which the message says.
  Future<void> _split(ChapterParagraph p) => _run(() async {
    final (:aliases, :guessed) = await _repo.splitParagraph(
      bookId: widget.bookId,
      chapterIndex: widget.chapter.chapterIndex,
      number: p.number,
      glossary: await _glossary(),
    );
    if (!mounted) return;
    setState(() {
      _editing = null;
      _marked = aliases;
    });
    final names = '${aliases.first} to ${aliases.last}';
    if (!guessed) {
      Snacks.of(context).success('Split into $names again.');
      return;
    }
    Snacks.of(context).success(
      'Split into $names. Check where the translation is divided, or '
      'translate them again.',
      duration: const Duration(seconds: 10),
      actionLabel: 'Translate again',
      onAction: () => _translateAgain(aliases.toSet()),
    );
  });

  /// Asks how to move the translations from [p] on, for a chapter where
  /// they are one paragraph off, and moves them.
  /// Opens the move the checks suggest from [p] on, ready to look over.
  Future<void> _fixMisaligned(ChapterParagraph p) async {
    final suggested = await _repo.misalignmentFrom(
      widget.bookId,
      widget.chapter.document,
      p.number,
      await _glossary(),
    );
    if (mounted) await _shift(p, suggested: suggested);
  }

  Future<void> _shift(ChapterParagraph p, {Misalignment? suggested}) async {
    final choice = await showDialog<ShiftChoice>(
      context: context,
      builder: (_) => ShiftTranslationsDialog(
        text: widget.chapter.document,
        from: p,
        suggested: suggested,
      ),
    );
    if (choice == null || !mounted) return;
    await _run(() async {
      final edit = await _repo.shift(
        bookId: widget.bookId,
        chapterIndex: widget.chapter.chapterIndex,
        from: p.number,
        to: choice.to,
        down: choice.down,
        glossary: await _glossary(),
      );
      if (!mounted) return;
      final emptied = choice.down ? p.alias : null;
      setState(() {
        _editing = null;
        _marked = [p.alias];
      });
      Snacks.of(context).success(
        'Moved ${edit.rows.length} translations '
        '${choice.down ? 'down' : 'up'}.'
        '${emptied == null ? '' : ' $emptied has none now.'}',
        duration: const Duration(seconds: 10),
        actionLabel: emptied == null ? 'Undo' : 'Translate $emptied',
        onAction: emptied == null
            ? () => _undo(edit)
            : () => _translateAgain({emptied}),
      );
    });
  }

  /// Shows what happens in the chapter, and goes to the paragraph of a
  /// line that is tapped.
  Future<void> _showSummary() async {
    final alias = await showChapterSummary(
      context,
      bookId: widget.bookId,
      chapter: widget.chapter.document,
    );
    if (alias == null || !mounted) return;
    ref.read(reviewFocusProvider(widget.bookId).notifier).state = [alias];
  }

  void _translateAgain(Set<String> aliases) {
    if (!mounted) return;
    translatePassagesAgain(context, ref, widget.bookId, aliases: aliases);
  }

  Future<void> _undo(TranslationEdit edit) =>
      _run(() async => _repo.undo(widget.bookId, edit, await _glossary()));

  /// Adds a note to paragraph [p] (a flag, as when flagging while
  /// reading), or edits or removes the one it has.
  Future<void> _note(ChapterParagraph p) async {
    final existing = readingFlags([
      widget.chapter,
    ]).where((f) => f.alias == p.alias).firstOrNull;
    final result = await showDialog<ParagraphNoteResult>(
      context: context,
      builder: (_) =>
          ParagraphNoteDialog(alias: p.alias, initialNote: existing?.note),
    );
    if (result == null || !mounted) return;
    final repo = _repo;
    final ref0 = ParagraphRef(widget.chapter.chapterIndex, p.number);
    await _run(() async {
      if (result.remove) {
        await clearFlags(repo, widget.bookId, [ref0]);
      } else if (existing != null) {
        await editFlagNote(repo, widget.bookId, existing, result.note);
      } else {
        await flagPassages(repo, widget.bookId, [
          SelectedPassage(ref0, ''),
        ], note: result.note);
      }
    });
    if (!mounted) return;
    setState(() {
      _editing = null;
      _marked = [p.alias];
    });
  }

  /// Asks what to translate: what is missing, flagged passages here or in
  /// the whole book, or the chapter.
  Future<void> _chooseTranslation({required bool hasFlagged}) async {
    final chapter = widget.chapter;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) {
        Widget option(String value, String title, [String? detail]) => ListTile(
          key: ValueKey('translate-$value'),
          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
          title: Text(title),
          subtitle: detail == null ? null : Text(detail),
          onTap: () => Navigator.pop(context, value),
        );
        return SimpleDialog(
          title: Text('Translate in chapter ${chapter.number}'),
          children: [
            if (chapter.hasText && !chapter.isTranslated)
              option('missing', 'What is missing'),
            if (hasFlagged)
              option('passages', 'Flagged passages', 'Only in this chapter'),
            option(
              'retranslate',
              chapter.hasText ? 'The whole chapter again' : 'The whole chapter',
              chapter.hasText ? 'Replaces its translation' : null,
            ),
            option('book_passages', 'Flagged passages in the whole book'),
          ],
        );
      },
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'missing':
        await _retranslate(onlyMissing: true);
      case 'passages':
        await translatePassagesAgain(
          context,
          ref,
          widget.bookId,
          onlyChapter: chapter.chapterIndex,
        );
      case 'retranslate':
        await _retranslate();
      case 'book_passages':
        await translatePassagesAgain(context, ref, widget.bookId);
    }
  }

  /// Translates paragraph [p] again. Its open editor is closed first, as it
  /// would hold the old text.
  void _retranslateParagraph(ChapterParagraph p) {
    if (_editing == p.number) setState(() => _editing = null);
    _translateAgain({p.alias});
  }

  /// Translates the chapter: what is missing in it, or all of it anew
  /// once the user agrees to lose what is there.
  Future<void> _retranslate({bool onlyMissing = false}) async {
    if (widget.chapter.hasText && !onlyMissing) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Translate chapter ${widget.chapter.number} again?'),
          content: const Text(
            'This replaces the current translation of the whole chapter, '
            'including any edits. It can be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Translate again'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final ai = ref.read(aiServiceProvider);
    if (ai == null) {
      Snacks.of(context).warning('Choose a model in Settings first.');
      return;
    }
    await _run(() async {
      await _repo.retranslate(
        bookId: widget.bookId,
        chapterIndex: widget.chapter.chapterIndex,
        aiService: ai,
        glossary: await _glossary(),
        settings: ref.read(translationContextSettingsProvider),
        onlyMissing: onlyMissing,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the assistant alive while this chapter is open, so a request
    // sent from the actions menu finishes even when its panel is closed.
    ref.listen(editorChatProvider(widget.bookId), (_, _) {});
    _reportAfterLayout();
    final chapter = widget.chapter;
    final theme = Theme.of(context);
    final edits =
        (ref.watch(translationEditsProvider(widget.bookId)).value ??
                const <TranslationEdit>[])
            .where((e) => e.chapterIndex == chapter.chapterIndex)
            .toList();
    final byAlias = <String, List<TranslationIssue>>{};
    for (final issue in chapter.issues) {
      if (issue.alias != null) (byAlias[issue.alias!] ??= []).add(issue);
    }
    final hasFlagged = chapter.issues.any(
      (i) => i.alias != null && PassageFlagKind.all.contains(i.code),
    );
    // A chapter the running translation has still to do can't be changed
    // until the run has translated it.
    final busy =
        ref
            .watch(activeRunProvider)
            ?.locks(widget.bookId, chapter.chapterIndex) ??
        false;
    final paragraphs = chapter.document.paragraphs;
    final noted = notedAliases(chapter);
    final bookHasNotes =
        noted.isNotEmpty ||
        (ref
                .watch(reviewChaptersProvider(widget.bookId))
                .value
                ?.any((c) => notedAliases(c).isNotEmpty) ??
            false);

    final added = ref.watch(addedParagraphsProvider(widget.bookId));
    final focus = ref.watch(reviewFocusProvider(widget.bookId));
    final focusIndex = focus.isEmpty
        ? -1
        : paragraphs.indexWhere((p) => p.alias == focus.first);
    if (focusIndex >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(reviewFocusProvider(widget.bookId).notifier).state = const [];
        _focus(focus, focusIndex);
      });
    }

    final compact = widget.picker != null;
    final density = compact ? VisualDensity.compact : null;
    final noteNavigator = bookHasNotes
        ? _NoteNavigator(
            noted: noted,
            current: _highlight,
            compact: compact,
            onPrevious: () => _goToNote(forward: false),
            onNext: () => _goToNote(forward: true),
          )
        : null;
    final actions = <Widget>[
      if (_working)
        const Padding(
          padding: EdgeInsets.all(12),
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      if (edits.isNotEmpty)
        IconButton(
          tooltip: 'Undo: ${edits.last.description}',
          visualDensity: density,
          icon: const Icon(Icons.undo),
          onPressed: _working || busy ? null : () => _undo(edits.last),
        ),
      IconButton(
        visualDensity: density,
        tooltip: _showSource ? 'Hide original' : 'Show original',
        icon: Icon(_showSource ? Icons.translate : Icons.subject),
        onPressed: () => setState(() => _showSource = !_showSource),
      ),
      PopupMenuButton<String>(
        tooltip: 'Chapter actions',
        enabled: !_working && !busy,
        onSelected: (value) async {
          switch (value) {
            case 'checks':
              await _run(() async {
                await _repo.recheck(
                  widget.bookId,
                  chapter.chapterIndex,
                  await _glossary(),
                );
              });
            case 'summary':
              await _showSummary();
            case 'translate':
              await _chooseTranslation(hasFlagged: hasFlagged);
          }
        },
        itemBuilder: (context) => [
          const PopupMenuItem(value: 'translate', child: Text('Translate…')),
          const PopupMenuItem(value: 'checks', child: Text('Run checks')),
          if (chapter.hasText)
            const PopupMenuItem(value: 'summary', child: Text('Summary')),
        ],
      ),
    ];

    final header = compact
        ? Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 0, 2),
            child: Row(
              children: [
                Expanded(child: widget.picker!),
                ?noteNavigator,
                ...actions,
              ],
            ),
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(chapter.label, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusPill(chapter: chapter),
                          if (chapter.hasText)
                            Text(
                              '${paragraphs.length} paragraphs',
                              style: theme.textTheme.bodySmall,
                            ),
                          ?noteNavigator,
                        ],
                      ),
                    ],
                  ),
                ),
                ...actions,
              ],
            ),
          );

    // J and K step to the next and previous note, as the arrows do, while
    // the keyboard is on the review rather than in a text field.
    return Listener(
      onPointerDown: (_) {
        if (!_typing) _keys.requestFocus();
      },
      child: Focus(
        focusNode: _keys,
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent || _typing) return KeyEventResult.ignored;
          if (HardwareKeyboard.instance.isControlPressed ||
              HardwareKeyboard.instance.isMetaPressed ||
              HardwareKeyboard.instance.isAltPressed) {
            return KeyEventResult.ignored;
          }
          if (event.logicalKey == LogicalKeyboardKey.keyJ) {
            _goToNote(forward: true);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.keyK) {
            _goToNote(forward: false);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            if (busy)
              Container(
                color: theme.colorScheme.secondaryContainer,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.hourglass_top,
                      size: 18,
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This chapter is being translated right now. It can be '
                        'edited once the run has translated it.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (chapter.document.suggestedTitle case final suggested?)
              _TitleSuggestion(
                suggested: suggested,
                onUse: () => _settleTitle(suggested),
                onKeep: () => _settleTitle(chapter.document.translatedTitle),
              ),
            const Divider(height: 1),
            Expanded(
              child: !chapter.hasText
                  ? _EmptyChapter(chapter: chapter, onTranslate: _retranslate)
                  : SuperListView.builder(
                      controller: _scroll,
                      listController: _list,
                      padding: const EdgeInsets.only(bottom: 48),
                      itemCount: paragraphs.length,
                      itemBuilder: (context, i) {
                        final p = paragraphs[i];
                        // A paragraph that goes on with the sentence before it
                        // joins that one; a chapter's first cannot.
                        final joinable = i > 0;
                        final row = _ParagraphRow(
                          highlighted: _marked.contains(p.alias),
                          added: added.any((a) => a.alias == p.alias),
                          paragraph: p,
                          showSource: _showSource,
                          issues: byAlias[p.alias] ?? const [],
                          editing: _editing == p.number,
                          controller: _editController,
                          enabled: !_working && !busy,
                          onEdit: () => setState(() {
                            _editing = p.number;
                            _editController.text = p.translation ?? '';
                          }),
                          onCancel: () => setState(() => _editing = null),
                          onSave: (text) => _replace(p.number, text),
                          onApplySuggestion: (issue) => _replace(
                            p.number,
                            issue.suggestion!,
                            description:
                                'Applied the suggestion for ${p.alias}',
                          ),
                          onDismiss: _dismiss,
                          onIgnore: _ignore,
                          onJoin: joinable
                              ? () => _join(paragraphs[i - 1].number)
                              : null,
                          onSplit: p.isJoined ? () => _split(p) : null,
                          onShift: p.isPicture || paragraphs.length < 2
                              ? null
                              : () => _shift(p),
                          onFixMisaligned: () => _fixMisaligned(p),
                          onNote: () => _note(p),
                          onAddWords: (words) => _addWords(p, words),
                          onRetranslate: () => _retranslateParagraph(p),
                          onToggleAdded: () => _toggleAdded(p),
                        );
                        if (_editing == p.number) return row;
                        return _AddSwipe(
                          key: ValueKey(('add-swipe', p.alias)),
                          added: added.any((a) => a.alias == p.alias),
                          onSwiped: () => _toggleAdded(p),
                          child: row,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// Takes the suggested title, or keeps the one there is; either way the
  /// suggestion goes.
  Future<void> _settleTitle(String title) => _run(
    () => saveChapterTitle(
      ProviderScope.containerOf(context, listen: false),
      widget.chapter.chapterId,
      title,
    ),
  );

  /// Adds [p] to the assistant's next message, or takes it out again.
  void _toggleAdded(ChapterParagraph p) {
    final added = ref.read(addedParagraphsProvider(widget.bookId));
    final paragraph = _added(p);
    _setAdded(p, toggleAdded(added, paragraph), !added.contains(paragraph));
  }

  /// Adds [p] to the assistant's next message for the [words] selected in
  /// it, also when it was added before.
  void _addWords(ChapterParagraph p, String words) {
    final paragraph = _added(p, words: words);
    final others = ref
        .read(addedParagraphsProvider(widget.bookId))
        .where((a) => a != paragraph);
    _setAdded(p, [...others, paragraph], true);
  }

  AddedParagraph _added(ChapterParagraph p, {String words = ''}) =>
      AddedParagraph(
        chapterIndex: widget.chapter.chapterIndex,
        number: p.number,
        preview: words.isEmpty
            ? previewOf(p.translation, p.source)
            : previewOf(words, ''),
        words: words,
      );

  void _setAdded(ChapterParagraph p, List<AddedParagraph> added, bool isIn) {
    HapticFeedback.selectionClick();
    ref.read(addedParagraphsProvider(widget.bookId).notifier).state = added;
    // The chip shows up beside the list; no need to say so.
    if (assistantInSidePane(context, ref)) return;
    Snacks.of(context).info(
      !isIn
          ? 'Took ${p.alias} out of the assistant message.'
          : added.length == 1
          ? 'Added ${p.alias} to the assistant message.'
          : 'Added ${p.alias}. ${added.length} paragraphs go with the next '
                'message.',
      // Goes by itself, even with its Open button.
      duration: const Duration(seconds: 2),
      actionLabel: isIn ? 'Open' : null,
      onAction: isIn ? () => showAssistant(context, ref) : null,
    );
  }

  Future<void> _ignore(TranslationIssue issue) => _run(
    () => _repo.ignoreIssue(widget.bookId, widget.chapter.chapterIndex, issue),
  );

  Future<void> _dismiss(TranslationIssue issue) => _run(
    () => _repo.dismissIssues(
      widget.bookId,
      widget.chapter.chapterIndex,
      (i) =>
          i.code == issue.code &&
          i.alias == issue.alias &&
          i.message == issue.message,
    ),
  );
}

/// Previous / next arrows that step through the paragraphs with notes.
class _NoteNavigator extends StatelessWidget {
  const _NoteNavigator({
    required this.noted,
    required this.current,
    required this.onPrevious,
    required this.onNext,
    this.compact = false,
  });

  final List<String> noted;
  final String? current;

  /// Short label ("2/5") for the one-bar header of phones.
  final bool compact;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = current == null ? -1 : noted.indexOf(current!);
    final label = compact
        ? noted.isEmpty
              ? '0'
              : at >= 0
              ? '${at + 1}/${noted.length}'
              : '${noted.length}'
        : noted.isEmpty
        ? 'No notes here'
        : at >= 0
        ? 'Note ${at + 1} of ${noted.length}'
        : noted.length == 1
        ? '1 note'
        : '${noted.length} notes';
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Previous note',
            visualDensity: VisualDensity.compact,
            iconSize: 20,
            icon: const Icon(Icons.keyboard_arrow_up),
            onPressed: onPrevious,
          ),
          Tooltip(
            message: noted.isEmpty
                ? 'No notes in this chapter'
                : noted.length == 1
                ? '1 note in this chapter'
                : '${noted.length} notes in this chapter',
            child: Text(label, style: theme.textTheme.labelMedium),
          ),
          IconButton(
            tooltip: 'Next note',
            visualDensity: VisualDensity.compact,
            iconSize: 20,
            icon: const Icon(Icons.keyboard_arrow_down),
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

class _EmptyChapter extends StatelessWidget {
  const _EmptyChapter({required this.chapter, required this.onTranslate});
  final OpenChapter chapter;
  final VoidCallback onTranslate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.article_outlined,
              size: 40,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 12),
            const Text(
              'This chapter is not translated yet.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onTranslate,
              child: const Text('Translate this chapter'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A better title the model has for the chapter now that it is translated,
/// to take or turn down.
class _TitleSuggestion extends StatelessWidget {
  const _TitleSuggestion({
    required this.suggested,
    required this.onUse,
    required this.onKeep,
  });

  final String suggested;
  final VoidCallback onUse;
  final VoidCallback onKeep;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('title-suggestion'),
      color: theme.colorScheme.surfaceContainerHigh,
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Wrap(
        spacing: 4,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Suggested title: ',
                  style: theme.textTheme.bodySmall,
                ),
                TextSpan(text: suggested),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: onKeep,
                child: const Text('Keep the old one'),
              ),
              TextButton(
                key: const Key('title-suggestion-use'),
                onPressed: onUse,
                child: const Text('Use it'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
