import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/services/app_logger.dart';

void main() {
  test('the log masks what looks like an API key', () {
    expect(
      LogFile.mask('key sk-ant-api03-abcdefghijklmnop rest'),
      'key [key] rest',
    );
    expect(
      LogFile.mask('Authorization: Bearer abcdefghijklmnopqrst'),
      'Authorization: Bearer [key]',
    );
    expect(LogFile.mask('Batch 3 failed: max_tokens'), 'Batch 3 failed: max_tokens');
  });
}
