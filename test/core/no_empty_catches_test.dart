import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// An empty catch hides a failure from the user and from the log alike: a
/// translation step, an import or a picture just goes missing. Each catch
/// in lib/ logs what went wrong (AppLogger) or tells the user. The
/// `empty_catches` lint lets `catch (_) {}` through, so this test is the
/// check.
void main() {
  test('no catch block in lib/ is empty', () {
    final empty = RegExp(r'catch\s*\([^)]*\)\s*\{\s*\}');
    final found = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.path.endsWith('.g.dart')) continue;
      final text = entity.readAsStringSync();
      for (final match in empty.allMatches(text)) {
        final line = '\n'.allMatches(text.substring(0, match.start)).length + 1;
        found.add('${entity.path}:$line');
      }
    }
    expect(found, isEmpty, reason: 'Log the error or tell the user.');
  });
}
