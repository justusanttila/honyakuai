import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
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
