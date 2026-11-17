import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/utils/old_app_data.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late Directory from;
  late Directory to;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('old_data_test');
    from = Directory(p.join(root.path, 'com.example.honyakuai'));
    to = Directory(p.join(root.path, 'dev.anttila.honyakuai'));
  });
  tearDown(() => root.delete(recursive: true));

  Future<void> put(Directory dir, String rel, String text) async {
    final file = File(p.joinAll([dir.path, ...rel.split('/')]));
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
  }

  test('copies the old folder when the new one has no database', () async {
    await put(from, 'app_database.sqlite', 'db');
    await put(from, 'shared_preferences.json', '{}');
    await put(from, 'logs/honyakuai.log', 'old log');
    await put(to, 'logs/honyakuai.log', 'new log');

    expect(await copyOldAppData(from: from, to: to), isTrue);
    expect(
      File(p.join(to.path, 'app_database.sqlite')).readAsStringSync(),
      'db',
    );
    expect(
      File(p.join(to.path, 'shared_preferences.json')).existsSync(),
      isTrue,
    );
    // Files already there are kept, and the old folder stays.
    expect(
      File(p.join(to.path, 'logs', 'honyakuai.log')).readAsStringSync(),
      'new log',
    );
    expect(File(p.join(from.path, 'app_database.sqlite')).existsSync(), isTrue);
  });

  test('leaves a new folder that already has a database alone', () async {
    await put(from, 'app_database.sqlite', 'old');
    await put(to, 'app_database.sqlite', 'new');
    expect(await copyOldAppData(from: from, to: to), isFalse);
    expect(
      File(p.join(to.path, 'app_database.sqlite')).readAsStringSync(),
      'new',
    );
  });

  test('does nothing without old data', () async {
    expect(await copyOldAppData(from: from, to: to), isFalse);
    expect(to.existsSync(), isFalse);
  });

  test('finds the old folders', () {
    expect(
      oldDesktopSupportDir({
        'APPDATA': r'C:\Users\J\AppData\Roaming',
      }, windows: true)!.path,
      r'C:\Users\J\AppData\Roaming\com.example\honyakuai',
    );
    expect(
      oldDesktopSupportDir({'HOME': '/home/j'}, windows: false)!.path,
      '/home/j/.local/share/com.example.honyakuai',
    );
    expect(
      oldDesktopSupportDir({
        'HOME': '/home/j',
        'XDG_DATA_HOME': '/data',
      }, windows: false)!.path,
      '/data/com.example.honyakuai',
    );
  });
}
