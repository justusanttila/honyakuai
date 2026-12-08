import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/books/domain/book_details_service.dart';
import 'package:honyakuai/features/translation/domain/services/translation_orchestrator.dart';

Book _book({String? synopsis, String? tags, String? translatedSynopsis}) =>
    Book(
      id: 'b',
      title: '勇者の旅',
      language: 'ja',
      createdAt: DateTime(2026),
      lastAccessedAt: DateTime(2026),
      readAsIs: false,
      synopsis: synopsis,
      tags: tags,
      translatedSynopsis: translatedSynopsis,
    );

void main() {
  test('the synopsis request carries the title, author and chapter titles', () {
    final about = BookDetailsService.bookFacts(
      title: '勇者の旅',
      translatedTitle: "The Hero's Journey",
      author: '山田',
      translatedAuthor: 'Yamada',
      chapterTitles: [('第一話 ユキ', 'Chapter 1: Yuki'), ('第二話', '')],
    );
    expect(about, contains("Title: 勇者の旅 → The Hero's Journey"));
    expect(about, contains('Author: 山田 → Yamada'));
    expect(about, contains('第一話 ユキ → Chapter 1: Yuki'));
    expect(about, contains('\n第二話'));

    final prompt = BookDetailsService.detailsPrompt(
      "The Hero's Journey",
      'あらすじ',
      const [],
      about: about,
    );
    expect(prompt.indexOf(about), lessThan(prompt.indexOf('Synopsis:\n')));
    // Without anything to add, the prompt is as before.
    expect(
      BookDetailsService.detailsPrompt('T', 's', const []),
      isNot(contains('About the book')),
    );
  });

  test('a long chapter list is cut and says so', () {
    final about = BookDetailsService.bookFacts(
      title: 'T',
      chapterTitles: [for (var i = 0; i < 50; i++) ('第$i話', null)],
      maxChapters: 10,
    );
    expect(about, contains('(first 10 of 50)'));
    expect(about, isNot(contains('第10話')));
  });

  test('the titles request carries the synopsis and tags', () {
    final context = metadataBookContext(
      _book(
        synopsis: 'ユキが旅に出る。',
        tags: '["異世界","冒険"]',
        translatedSynopsis: 'Yuki sets out.',
      ),
    );
    expect(context, contains('ユキが旅に出る。'));
    expect(context, contains('Yuki sets out.'));
    expect(context, contains('Tags: 異世界, 冒険'));
    expect(metadataBookContext(_book()), isEmpty);
  });
}
