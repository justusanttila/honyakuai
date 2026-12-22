import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/utils/open_link.dart';

void main() {
  test('a web search carries the words, and only the start of long ones', () {
    expect(
      Uri.parse(webSearchUrl('魔王 & maou')).queryParameters['q'],
      '魔王 & maou',
    );
    expect(
      Uri.parse(webSearchUrl('あ' * 400)).queryParameters['q'],
      hasLength(150),
    );
  });
}
