import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/data/models/paragraph_extractor.dart';
import 'package:honyakuai/features/translation/data/models/paragraph_item.dart';

void main() {
  group('ParagraphExtractor.extract', () {
    test('extracts simple paragraphs', () {
      const html = '<p>Hello world</p><p>Second paragraph</p>';
      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(2));
      expect(items[0].id, equals('p0'));
      expect(items[0].text, equals('Hello world'));
      expect(items[1].id, equals('p1'));
      expect(items[1].text, equals('Second paragraph'));
    });

    test('strips inline HTML tags from paragraphs', () {
      const html = '<p><em>Italics</em> and <strong>bold</strong> text</p>';
      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(1));
      expect(items[0].text, equals('Italics and bold text'));
    });

    test('strips span wrappers entirely', () {
      const html =
          '<p><span class="foo">Wrapped text</span> <span>more</span></p>';
      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(1));
      expect(items[0].text, equals('Wrapped text more'));
    });

    test('skips image-only paragraphs', () {
      const html =
          '<p>{{IMG:0}}</p><p>Actual text</p><p>  {{IMG:1}}  </p>';
      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(1));
      expect(items[0].text, equals('Actual text'));
    });

    test('skips empty paragraphs', () {
      const html = '<p></p><p>  </p><p>Content</p>';
      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(1));
      expect(items[0].text, equals('Content'));
    });

    test('handles paragraphs with attributes', () {
      const html =
          '<p class="main">First</p><p id="second" class="alt">Second</p>';
      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(2));
      expect(items[0].text, equals('First'));
      expect(items[1].text, equals('Second'));
    });

    test('returns empty list for no paragraphs', () {
      const html = '<div>No paragraph tags here</div>';
      final items = ParagraphExtractor.extract(html);
      expect(items, isEmpty);
    });

    test('returns empty list for empty input', () {
      final items = ParagraphExtractor.extract('');
      expect(items, isEmpty);
    });

    test('ids are sequential even when image-only paragraphs are skipped', () {
      const html =
          '<p>{{IMG:0}}</p><p>First text</p><p>{{IMG:1}}</p><p>Second text</p>';
      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(2));
      expect(items[0].id, equals('p0'));
      expect(items[1].id, equals('p1'));
    });

    test('extracts Japanese text correctly', () {
      const html = '<p>彼女は微笑んだ。</p><p>「おはよう」と彼女は言った。</p>';
      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(2));
      expect(items[0].text, equals('彼女は微笑んだ。'));
      expect(items[1].text, equals('「おはよう」と彼女は言った。'));
    });

    test('preserves <a href> links in extracted text', () {
      const html = '<p>See <a href="chapter2.html">Chapter Two</a> for details.</p>';
      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(1));
      expect(items[0].text, contains('<a href="chapter2.html">Chapter Two</a>'));
      expect(items[0].text, contains('See'));
      expect(items[0].text, contains('for details.'));
    });

    test('preserves multiple <a> links in one paragraph', () {
      const html =
          '<p><a href="#fn1">注1</a>と<a href="#fn2">注2</a>を参照。</p>';
      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(1));
      expect(items[0].text, contains('<a href="#fn1">注1</a>'));
      expect(items[0].text, contains('<a href="#fn2">注2</a>'));
    });

    test('strips non-anchor tags but keeps <a> links', () {
      const html =
          '<p><em>Bold</em> text with <a href="ch.html">link</a> and <span>span</span>.</p>';
      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(1));
      expect(items[0].text, isNot(contains('<em>')));
      expect(items[0].text, isNot(contains('<span>')));
      expect(items[0].text, contains('<a href="ch.html">link</a>'));
    });
  });

  group('ParagraphExtractor.inject', () {
    test('injects translations back into paragraphs', () {
      const html = '<p>Original first</p><p>Original second</p>';
      final translations = {'p0': 'Translated first', 'p1': 'Translated second'};
      final result = ParagraphExtractor.inject(html, translations);
      expect(result, contains('<p>Translated first</p>'));
      expect(result, contains('<p>Translated second</p>'));
    });

    test('preserves paragraph attributes during injection', () {
      const html = '<p class="main">Original</p>';
      final translations = {'p0': 'Translated'};
      final result = ParagraphExtractor.inject(html, translations);
      expect(result, contains('<p class="main">Translated</p>'));
    });

    test('preserves image-only paragraphs unchanged', () {
      const html = '<p>{{IMG:0}}</p><p>Text</p><p>{{IMG:1}}</p>';
      final translations = {'p0': 'Translated text'};
      final result = ParagraphExtractor.inject(html, translations);
      expect(result, contains('<p>{{IMG:0}}</p>'));
      expect(result, contains('<p>{{IMG:1}}</p>'));
      expect(result, contains('<p>Translated text</p>'));
    });

    test('skips paragraphs with no translation', () {
      const html = '<p>First</p><p>Second</p>';
      final translations = {'p0': 'Translated first'};
      final result = ParagraphExtractor.inject(html, translations);
      expect(result, contains('<p>Translated first</p>'));
      // p1 has no translation → skip it entirely
      expect(result, isNot(contains('<p>Second</p>')));
      expect(result, isNot(contains('Second')));
    });

    test('inject skips empty spacer paragraphs — ids stay in sync with extract',
        () {
      // <p><br/></p> spacers are ubiquitous in Japanese EPUBs and must not
      // consume an id slot in either extract or inject.
      const html =
          '<p><br/></p><p>First real text</p><p><br/></p><p>Second real text</p><p><br/></p>';
      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(2));
      expect(items[0].id, equals('p0'));
      expect(items[1].id, equals('p1'));

      final translations = {'p0': 'First translated', 'p1': 'Second translated'};
      final result = ParagraphExtractor.inject(html, translations);

      // Spacers unchanged
      expect(result, contains('<p><br/></p>'));
      // Real paragraphs translated — NOT swapped or merged with spacers
      expect(result, contains('<p>First translated</p>'));
      expect(result, contains('<p>Second translated</p>'));
      // No Japanese left in output
      expect(result, isNot(contains('First real text')));
      expect(result, isNot(contains('Second real text')));
    });

    test('inject skips whitespace-only paragraphs — ids stay in sync', () {
      const html = '<p>   </p><p>Real content</p>';
      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(1));
      expect(items[0].id, equals('p0'));
      expect(items[0].text, equals('Real content'));

      final result =
          ParagraphExtractor.inject(html, {'p0': 'Translated content'});
      expect(result, contains('<p>   </p>')); // whitespace-only untouched
      expect(result, contains('<p>Translated content</p>'));
    });

    test(
        'inject handles multiple spacers before content without id drift', () {
      // Simulates a common light-novel EPUB pattern:
      // section break spacers followed by actual prose.
      const html = '<p><br/></p>'
          '<p><br/></p>'
          '<p>Chapter opening line.</p>'
          '<p><br/></p>'
          '<p>Second paragraph of prose.</p>'
          '<p><br/></p>';

      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(2));

      final translations = {
        'p0': 'Translated opening line.',
        'p1': 'Translated second paragraph.',
      };
      final result = ParagraphExtractor.inject(html, translations);

      expect(result, contains('<p>Translated opening line.</p>'));
      expect(result, contains('<p>Translated second paragraph.</p>'));
      // Original Japanese text must not appear anywhere
      expect(result, isNot(contains('Chapter opening line.')));
      expect(result, isNot(contains('Second paragraph of prose.')));
    });

    test('returns original html when translations map is empty', () {
      const html = '<p>First paragraph</p><p>Second paragraph</p>';
      final result = ParagraphExtractor.inject(html, {});
      expect(result, equals(html));
    });

    test('allows em and strong tags in translated text', () {
      const html = '<p>Original</p>';
      final translations = {'p0': 'She said <em>yes</em> loudly'};
      final result = ParagraphExtractor.inject(html, translations);
      expect(result, contains('<em>yes</em>'));
    });

    test('strips span tags from translated text', () {
      const html = '<p>Original</p>';
      final translations = {'p0': '<span class="foo">Clean</span> text'};
      final result = ParagraphExtractor.inject(html, translations);
      expect(result, isNot(contains('<span')));
      expect(result, contains('Clean text'));
    });

    test('preserves <a href> links in injected translation', () {
      const html = '<p>Original text</p>';
      final translations = {
        'p0': 'Translated text <a href="chapter2.html">Chapter Two</a> here.',
      };
      final result = ParagraphExtractor.inject(html, translations);
      expect(result, contains('<a href="chapter2.html">Chapter Two</a>'));
    });

    test('preserves <a> with fragment ids in injected translation', () {
      const html = '<p>Original</p>';
      final translations = {
        'p0': '詳細は<a href="#footnote1">注釈1</a>を参照。',
      };
      final result = ParagraphExtractor.inject(html, translations);
      expect(result, contains('<a href="#footnote1">注釈1</a>'));
    });

    test('href round-trip: extract preserves link, inject keeps it', () {
      const html =
          '<p>Visit <a href="ch2.html">next chapter</a> now.</p>';
      final items = ParagraphExtractor.extract(html);
      expect(items[0].text, contains('<a href="ch2.html">next chapter</a>'));

      // Simulate AI returning translated text with href intact
      final translations = {
        'p0': '今すぐ<a href="ch2.html">次の章</a>を読む。',
      };
      final result = ParagraphExtractor.inject(html, translations);
      expect(result, contains('<a href="ch2.html">次の章</a>'));
      expect(result, isNot(contains('next chapter')));
    });

    test('round-trip: extract then inject restores structure with translations',
        () {
      const html = '''<div class="chapter">
<p class="first">日本語のテキスト</p>
<p>{{IMG:0}}</p>
<p id="p2">別の段落</p>
</div>''';

      final items = ParagraphExtractor.extract(html);
      expect(items.length, equals(2));

      final translations = {
        'p0': 'Japanese text',
        'p1': 'Another paragraph',
      };

      final result = ParagraphExtractor.inject(html, translations);

      // Structural elements preserved
      expect(result, contains('<div class="chapter">'));
      expect(result, contains('</div>'));
      // Image paragraph untouched
      expect(result, contains('<p>{{IMG:0}}</p>'));
      // Translations injected with original attributes
      expect(result, contains('<p class="first">Japanese text</p>'));
      expect(result, contains('<p id="p2">Another paragraph</p>'));
    });

    test('multi-chapter scenario: inject respects per-chapter id prefix', () {
      // Simulate the orchestrator's prefixing approach (c0_p0, c1_p0)
      const chapter0Html = '<p>Chapter one paragraph</p>';
      const chapter1Html =
          '<p>Chapter two first paragraph</p><p>Chapter two second</p>';

      // Extract and prefix
      final c0Items = ParagraphExtractor.extract(chapter0Html)
          .map((p) => ParagraphItem(id: 'c0_${p.id}', text: p.text))
          .toList();
      final c1Items = ParagraphExtractor.extract(chapter1Html)
          .map((p) => ParagraphItem(id: 'c1_${p.id}', text: p.text))
          .toList();

      // Build translation map
      final allTranslations = {
        'p0': 'Chapter one translated',
        'p0_2': 'Chapter two first translated',
        'p1': 'Chapter two second translated',
      };

      // Strip prefix and inject per chapter
      final c0Trans = {
        for (final item in c0Items)
          item.id.substring('c0_'.length): allTranslations['p0'] ?? item.text,
      };
      final c1Trans = <String, String>{};
      for (final item in c1Items) {
        final local = item.id.substring('c1_'.length);
        // p0 → second chapter first para, p1 → second
        c1Trans[local] = local == 'p0'
            ? 'Chapter two first translated'
            : 'Chapter two second translated';
      }

      final r0 = ParagraphExtractor.inject(chapter0Html, c0Trans);
      final r1 = ParagraphExtractor.inject(chapter1Html, c1Trans);

      expect(r0, contains('Chapter one translated'));
      expect(r1, contains('Chapter two first translated'));
      expect(r1, contains('Chapter two second translated'));
    });
  });

  group('ParagraphItem serialization', () {
    test('toJson round-trips through fromJson', () {
      const item = ParagraphItem(id: 'p3', text: 'Hello world');
      final json = item.toJson();
      final restored = ParagraphItem.fromJson(json);
      expect(restored.id, equals(item.id));
      expect(restored.text, equals(item.text));
    });

    test('toJson includes id and text keys', () {
      const item = ParagraphItem(id: 'p0', text: 'test');
      final json = item.toJson();
      expect(json, containsPair('id', 'p0'));
      expect(json, containsPair('text', 'test'));
    });
  });
}
