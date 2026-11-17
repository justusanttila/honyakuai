import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/books/domain/book_details_service.dart';
import 'package:honyakuai/features/input/domain/syosetu/kakuyomu_pages.dart';

void main() {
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
  "publicEpisodeCount":207,"serialStatus":"RUNNING","adminCoverImageUrl":"https://example.com/c.jpg"
}}}}}
</script></body></html>''';
    final details = parseKakuyomuWorkDetails(html, workId: '123')!;
    expect(details.introduction, 'あらすじです。');
    expect(details.catchphrase, 'キャッチ');
    expect(details.tags, ['ファンタジー', '異世界転移']);
    expect(details.episodeCount, 207);
    expect(details.status, 'ongoing');
    expect(details.coverUrl, 'https://example.com/c.jpg');
  });
}
