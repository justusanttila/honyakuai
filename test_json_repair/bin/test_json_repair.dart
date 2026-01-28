import 'package:json_repair_flutter/json_repair_flutter.dart';
import 'dart:io';

void main(List<String> arguments) {
  // Test JSON repair
  final brokenJson = '{"name": "test", "value": 123,}'; // trailing comma
  stdout.writeln('Broken JSON: $brokenJson');

  try {
    // Try as a top-level function
    final repaired = repairJson(brokenJson);
    stdout.writeln('Repaired JSON: $repaired');
  } catch (e) {
    stdout.writeln('Error with repairJson: $e');
  }
}
