import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/reader/domain/original_text.dart';
import 'package:honyakuai/features/reader/domain/reader_book_builder.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/review/domain/passage_explainer.dart';

void main() {
  const stored =
      '<p>魔王が来た。</p><p>勇者は《逃げた》。</p>'
      '<p><ruby>剣<rt>けん</rt></ruby>を取った。</p>';

  test('a book read as is shows its original paragraphs', () {
    final document = originalDocument(4, stored);
    expect(document.paragraphs.map((p) => p.translation), [
      '魔王が来た。',
      '勇者は《逃げた》。',
      '剣を取った。',
    ]);
    final book = buildReaderBook(
      title: '本',
      original: true,
      batches: [
        ReaderSourceBatch(
          batchIndex: 4,
          originalPages: const [stored],
          document: document,
          chapters: const [
            ReaderSourceChapter(
              id: 1,
              title: '第一話',
              translatedTitle: '',
              sourceHref: 'ch.xhtml',
            ),
          ],
        ),
      ],
    );
    expect(book.original, isTrue);
    expect(book.untranslatedChapters, 0);
    final blocks = book.chapters.single.blocks.whereType<ReaderTextBlock>();
    expect(blocks.map((b) => b.text.plain), [
      '第一話',
      '魔王が来た。',
      '勇者は《逃げた》。',
      '剣を取った。',
    ]);
    // Paragraphs keep the numbers Explain finds them by.
    expect(blocks.last.ref?.alias, 'b4.3');
  });

  test('a picture-only page stays the original page', () {
    final document = originalDocument(
      1,
      '<p><img src="a.png"/></p>\n\n<!-- PAGE_SEPARATOR -->\n\n<p>本文</p>',
    );
    expect(document.translatedPages, [null, '本文']);
    expect(document.isPreserved(0), isTrue);
  });

  test('Explain for a book read as is sends the original only', () {
    final explain = ExplainContext.fromDocument(
      originalDocument(2, stored),
      first: 2,
      selection: '逃げた',
      untranslated: true,
    )!;
    expect(explain.untranslated, isTrue);
    final prompt = explain.prompt();
    expect(prompt, contains('勇者は《逃げた》。'));
    expect(prompt, isNot(contains('translation')));
    expect(prompt, isNot(contains('EN:')));
    expect(
      PassageExplainer.untranslatedPromptFor(LanguagePair.japaneseToEnglish),
      allOf(contains('original Japanese'), contains('hiragana')),
    );
    final english = LanguagePair.of('en', 'en');
    expect(
      PassageExplainer.untranslatedPromptFor(english),
      isNot(contains('rendering')),
    );
  });
}
