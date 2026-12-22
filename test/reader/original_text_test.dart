import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/reader/domain/original_text.dart';
import 'package:honyakuai/features/reader/domain/reader_book_builder.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/review/domain/passage_explainer.dart';

import '../helpers/texts.dart';

void main() {
  final stored = textOf([
    ('魔王が来た。', null),
    ('勇者は《逃げた》。', null),
    ('{剣|けん}を取った。', null),
    ('{{IMG:0}}', null),
  ], chapterIndex: 3);

  test('a book read as is shows its original paragraphs', () {
    final document = originalText(stored);
    expect(document.paragraphs.map((p) => p.translation), [
      '魔王が来た。',
      '勇者は《逃げた》。',
      '剣を取った。',
      '{{IMG:0}}',
    ]);
    final book = buildReaderBook(
      title: '本',
      original: true,
      chapters: [
        ReaderSourceChapter(
          id: 4,
          title: '第一話',
          translatedTitle: '',
          sourceHref: 'ch.xhtml',
          paragraphs: document.paragraphs,
        ),
      ],
    );
    expect(book.original, isTrue);
    expect(book.chapters.any((c) => c.isMissing), isFalse);
    final blocks = book.chapters.single.blocks.whereType<ReaderTextBlock>();
    expect(blocks.map((b) => b.text.plain), [
      '第一話',
      '魔王が来た。',
      '勇者は《逃げた》。',
      '剣を取った。',
    ]);
    // Paragraphs keep the numbers Explain finds them by.
    expect(blocks.last.ref?.alias, 'c4.3');
  });

  test('Explain for a book read as is sends the original only', () {
    final explain = ExplainContext.fromDocument(
      originalText(stored),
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
