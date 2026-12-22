import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

import 'helpers/requests.dart';

/// What comes of a model's text answer [response] to [pages] pages of one
/// paragraph.
RequestOutput _parsed(String response, {int pages = 1}) => answered(
  requestOf([
    for (var i = 0; i < pages; i++) ['原文$i'],
  ]),
  [?TranslationEngine.decodeAnswer(response)],
);

String? _text(String response) =>
    _parsed(response).translated.firstOrNull?.translation;

List<String?> _texts(String response) => [
  for (final p in _parsed(response, pages: 2).translated) p.translation,
];

void main() {
  test('a missing page stays untranslated', () {
    final parsed = _parsed(
      '{"pages":{"p1":"translated second"},"glossary_entries":[]}',
      pages: 2,
    );
    expect(parsed.translated.single.translation, 'translated second');
    expect(parsed.untranslated.single.source, '原文0');
    expect(parsed.issues.map((i) => i.code), contains('paragraph_missing'));
  });

  test('an empty answer is none', () {
    final parsed = _parsed('{"content":"","glossary_entries":[]}');
    expect(parsed.translated, isEmpty);
    expect(parsed.failure, isNotNull);
    expect(parsed.issues.map((i) => i.code), contains('no_answer'));
  });

  test('glossary entries may be missing or an empty string', () {
    for (final response in [
      '{"content":"hello"}',
      '{"content":"hello","glossary_entries":""}',
    ]) {
      final parsed = _parsed(response);
      expect(parsed.translated.single.translation, 'hello');
      expect(parsed.glossaryEntries, isEmpty);
    }
  });

  test('broken keys are understood', () {
    for (final response in [
      '{"content:":"hello","glossary_entries":[]}',
      '{"content:""hello","glossary_entries":[]}',
      '{"":"hello","glossary_entries":[]}',
      '{"weird_payload":"hello","glossary_entries":[]}',
    ]) {
      expect(_text(response), contains('hello'), reason: response);
    }
  });

  test('Japanese quotation marks and brackets become English ones', () {
    expect(_text('{"content":"「a」『b』（c）《d》"}'), '“a”‘b’(c)<d>');
    expect(_texts('{"pages":{"p0":"「a」《x》","p1":"『b』（y）"}}'), [
      '“a”<x>',
      '‘b’(y)',
    ]);
  });

  test('leaked backslashes before quotes are removed', () {
    expect(
      _text(r'{"":"He said \"hello\" to me","glossary_entries":[]}'),
      'He said "hello" to me',
    );
  });

  test('pages wrapped under an empty key are found', () {
    expect(_texts('{"":{"p0":"first page","p1":"second page"}}'), [
      'first page',
      'second page',
    ]);
  });

  test('a stray backslash is no part of the text', () {
    final text = _text(r'{"content":"Line one\Line two"}');
    expect(text, contains('Line one'));
    expect(text, contains('Line two'));
    expect(text, isNot(contains(r'\')));
  });

  test('angle brackets in the text are shown, not read as tags', () {
    final text = _text('{"content":"look <text> here"}')!;
    expect(text, 'look <text> here');
    expect(
      TranslationEngine.renderPage(text),
      contains('<p>look &lt;text&gt; here</p>'),
    );
  });
}
