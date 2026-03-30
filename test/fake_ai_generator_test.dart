import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/ai/domain/services/fake_ai_generator.dart';
import 'dart:convert';

void main() {
  group('FakeAIGenerator', () {
    test('generateFakeTranslation returns valid JSON for metadata prompt',
        () async {
      final result = await FakeAIGenerator.generateFakeTranslation(
          'extract metadata from this epub');

      expect(result, isNotEmpty);
      final json = jsonDecode(result);
      expect(json, contains('title'));
      expect(json, contains('author'));
      expect(json['title'], isNotEmpty);
      expect(json['author'], isNotEmpty);
    });

    test('generateFakeTranslation returns valid JSON for chapter title prompt',
        () async {
      final result = await FakeAIGenerator.generateFakeTranslation(
          'translate chapter title');

      expect(result, isNotEmpty);
      expect(result, isNotEmpty); // Should return a string, not JSON for titles
    });

    test('generateFakeTranslation returns valid JSON for translation prompt',
        () async {
      final result = await FakeAIGenerator.generateFakeTranslation(
          'translate 3 pages of content');

      expect(result, isNotEmpty);
      final json = jsonDecode(result);
      expect(json, contains('pages'));
      expect(json, contains('glossary_entries'));
      expect(json['pages'], isA<Map>());
      expect(json['glossary_entries'], isA<List>());
      expect((json['pages'] as Map).length, equals(3));
    });

    test('generated translation contains English characters only', () async {
      final result = await FakeAIGenerator.generateFakeTranslation(
          'translate 1 pages of content');
      final json = jsonDecode(result);
      final text = (json['content'] as String?) ?? '';

      // Check for English characters only (no Japanese characters)
      final hasEnglish = text.contains(RegExp(r'[a-zA-Z]'));
      final hasHiragana = text.contains(RegExp(r'[\u3040-\u309F]'));
      final hasKatakana = text.contains(RegExp(r'[\u30A0-\u30FF]'));
      final hasKanji = text.contains(RegExp(r'[\u4E00-\u9FAF]'));

      expect(hasEnglish, isTrue, reason: 'Should contain English characters');
      expect(hasHiragana, isFalse,
          reason: 'Should not contain Japanese Hiragana characters');
      expect(hasKatakana, isFalse,
          reason: 'Should not contain Japanese Katakana characters');
      expect(hasKanji, isFalse,
          reason: 'Should not contain Japanese Kanji characters');
    });

    test('simulateDelay completes within expected time range', () async {
      final start = DateTime.now();
      await FakeAIGenerator.simulateDelay();
      final end = DateTime.now();

      final duration = end.difference(start).inMilliseconds;
      expect(duration, greaterThanOrEqualTo(500));
      expect(duration, lessThanOrEqualTo(2500)); // 500 + 2000 buffer
    });
  });
}
