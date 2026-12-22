import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/books/domain/english_release.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late List<String> asked;
  late Map<String, Object?> series;
  late List<String> hits;
  var down = false;

  setUp(() {
    asked = [];
    down = false;
    series = {
      'url': 'https://www.mangaupdates.com/series/x',
      'licensed': true,
      'publishers': [
        {'type': 'Original', 'publisher_name': 'TO Books'},
        {'type': 'English', 'publisher_name': 'J-Novel Club'},
      ],
    };
    hits = ['本好きの下剋上　～司書になるためには～　貴族院外伝 （小説）', '本好きの下剋上　～司書になるためには～（小説）'];
    SharedPreferences.setMockInitialValues({});
  });

  Future<EnglishReleaseLookup> lookup({DateTime Function()? clock}) async {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            asked.add(options.path);
            if (down) {
              return handler.reject(DioException(requestOptions: options));
            }
            handler.resolve(
              Response(
                requestOptions: options,
                data: options.path.endsWith('/search')
                    ? {
                        'results': [
                          for (final (i, hit) in hits.indexed)
                            {
                              'hit_title': hit,
                              'record': {'series_id': i, 'title': 'Romaji'},
                            },
                        ],
                      }
                    : series,
              ),
            );
          },
        ),
      );
    return EnglishReleaseLookup(
      await SharedPreferences.getInstance(),
      dio: dio,
      clock: clock,
      pause: Duration.zero,
    );
  }

  test('takes only the novel of the same title, past its spin-offs', () async {
    final found = await (await lookup()).find('【WEB版】本好きの下剋上 〜司書になるためには〜');
    expect(found!.label, 'Official English: J-Novel Club');
    expect(asked.last, endsWith('/series/1'));

    hits = ['転生したら剣でした （小説）'];
    asked.clear();
    expect(await (await lookup()).find('転移したら山の中だった。'), isNull);
    expect(asked, hasLength(1));
  });

  test('tells a fan translation from nothing', () {
    EnglishRelease? of(Map<String, Object?> more) =>
        EnglishReleaseLookup.releaseOf({
          'url': 'u',
          'licensed': false,
          ...more,
        });
    expect(of({'latest_chapter': 110})!.label, 'Fan translation');
    expect(of({'latest_chapter': 0}), isNull);
    expect(of({'licensed': true})!.label, 'Official English');
  });

  test('keeps the answer for a month, and a failure not at all', () async {
    var now = DateTime(2026, 1, 1);
    final first = await lookup(clock: () => now);
    down = true;
    expect(await first.find('本好きの下剋上 ～司書になるためには～'), isNull);
    down = false;
    expect(await first.find('本好きの下剋上 ～司書になるためには～'), isNotNull);

    asked.clear();
    final again = await lookup(clock: () => now);
    expect((await again.find('本好きの下剋上～司書になるためには～'))!.official, isTrue);
    expect(asked, isEmpty);
    now = now.add(const Duration(days: 31));
    await again.find('本好きの下剋上～司書になるためには～');
    expect(asked, isNotEmpty);
  });
}
