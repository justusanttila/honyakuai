import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/utils/story_dates.dart';
import 'package:honyakuai/features/books/domain/book_details_service.dart';
import 'package:honyakuai/features/books/presentation/book_screen.dart';
import 'package:honyakuai/features/input/domain/syosetu/kakuyomu_pages.dart';

void main() {
  test('a check of the site says what it found', () {
    expect(
      refreshSummary(before: 63, after: 66),
      '3 new chapters on the site (66 now). Load them from Translate.',
    );
    expect(
      refreshSummary(before: 63, after: 63),
      'Checked the site: 63 chapters, nothing new.',
    );
    expect(
      refreshSummary(before: null, after: 10),
      'Checked the site: 10 chapters, nothing new.',
    );
    expect(refreshSummary(), contains('no chapter count'));
  });

  test('reads the model\'s JSON answer around other text', () {
    final parsed = BookDetailsService.parseDetailsAnswer(
      'Here you go:\n{"synopsis": "A hero.", "tags": ["Fantasy", " "]}',
      tagCount: 2,
    );
    expect(parsed!.synopsis, 'A hero.');
    expect(parsed.tags, ['Fantasy']);
    expect(
      BookDetailsService.parseDetailsAnswer('no json', tagCount: 0),
      isNull,
    );
  });

  test('reads a Kakuyomu work page\'s details', () {
    const html = '''
<html><body><script id="__NEXT_DATA__" type="application/json">
{"props":{"pageProps":{"__APOLLO_STATE__":{"Work:123":{
  "introduction":"あらすじです。","catchphrase":"キャッチ","tagLabels":["ファンタジー","異世界転移"],
  "publicEpisodeCount":207,"serialStatus":"RUNNING","adminCoverImageUrl":"https://example.com/c.jpg",
  "publishedAt":"2016-06-04T04:14:52Z","lastEpisodePublishedAt":"2026-08-15T05:58:10Z"
}}}}}
</script></body></html>''';
    final details = parseKakuyomuWorkDetails(html, workId: '123')!;
    expect(details.introduction, 'あらすじです。');
    expect(details.catchphrase, 'キャッチ');
    expect(details.tags, ['ファンタジー', '異世界転移']);
    expect(details.episodeCount, 207);
    expect(details.status, 'ongoing');
    expect(details.coverUrl, 'https://example.com/c.jpg');
    expect(details.publishedAt!.toUtc(), DateTime.utc(2016, 6, 4, 4, 14, 52));
    expect(details.lastEpisodeAt!.toUtc(), DateTime.utc(2026, 8, 15, 5, 58, 10));
  });

  test('story dates read as a line', () {
    expect(
      storyDatesLabel(
        started: DateTime(2019, 3, 2),
        latest: DateTime(2024, 5, 17),
      ),
      'Started Mar 2019 · Latest chapter 17 May 2024',
    );
    expect(
      storyDatesLabel(latest: DateTime(2024, 5, 17), finished: true),
      'Last chapter 17 May 2024',
    );
    expect(
      storyDatesLabel(
        started: DateTime(2020, 1, 1),
        latest: DateTime(2020, 1, 1),
        shortStory: true,
      ),
      'Posted Jan 2020',
    );
    expect(storyDatesLabel(), isNull);
  });
}
