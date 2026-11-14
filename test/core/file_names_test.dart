import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/utils/file_names.dart';

int bytes(String s) => utf8.encode(s).length;

void main() {
  test('keeps a short name as it is', () {
    expect(
      safeFileName('My Book', suffix: ' [1-20]', extension: 'epub'),
      'My Book [1-20].epub',
    );
  });

  test('cuts a long Japanese title to the byte limit, keeping the suffix', () {
    final title = '転生したら' * 40; // 200 characters, 600 bytes
    final name = safeFileName(title, suffix: ' [1-250]', extension: 'epub');
    expect(bytes(name), lessThanOrEqualTo(maxFileNameBytes));
    expect(name, endsWith(' [1-250].epub'));
    expect(name, startsWith('転生したら'));
    // No character was split: decoding the bytes gives the name back.
    expect(utf8.decode(utf8.encode(name)), name);
  });

  test('never splits characters outside the basic plane', () {
    final name = safeFileName('😀' * 100, extension: 'epub', maxBytes: 30);
    expect(name, '${'😀' * 6}.epub');
  });

  test('replaces characters that file systems refuse', () {
    expect(
      safeFileName('a/b\\c:d*e?f"g<h>i|j', extension: 'yaml'),
      'a_b_c_d_e_f_g_h_i_j.yaml',
    );
  });

  test('turns line breaks and tabs into single spaces', () {
    expect(
      safeFileName('Title\n  with\tbreaks\r\n', extension: 'epub'),
      'Title with breaks.epub',
    );
  });

  test('drops leading dots and trailing dots or spaces', () {
    expect(safeFileName('..hidden...  ', extension: 'epub'), 'hidden.epub');
  });

  test('does not leave a trailing space where the cut falls', () {
    final name = safeFileName('word ' * 50, extension: 'epub', maxBytes: 15);
    expect(name, 'word word.epub');
  });

  test('uses the fallback for an empty or blank name', () {
    expect(
      safeFileName('  ', extension: 'epub', fallback: 'translated_book'),
      'translated_book.epub',
    );
  });

  test('avoids names Windows reserves', () {
    expect(safeFileName('CON', extension: 'epub'), 'CON_.epub');
    expect(safeFileName('lpt1', extension: 'yaml'), 'lpt1_.yaml');
  });

  test('is unchanged when applied twice', () {
    final once = safeFileName(
      '転生' * 100,
      suffix: '_glossary',
      extension: 'yaml',
    );
    final base = once.substring(0, once.length - '.yaml'.length);
    expect(safeFileName(base, extension: 'yaml'), once);
  });
}
