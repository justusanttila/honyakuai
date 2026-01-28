import 'package:json_repair_flutter/json_repair_flutter.dart';

void main(List<String> arguments) {
  // Test JSON repair
  final brokenJson = '{"name": "test", "value": 123,}'; // trailing comma
  print('Broken JSON: $brokenJson');

  try {
    // Try as a top-level function
    final repaired = repairJson(brokenJson);
    print('Repaired JSON: $repaired');
  } catch (e) {
    print('Error with repairJson: $e');
  }
}
