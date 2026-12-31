import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/dictation/domain/edit_answer.dart';

void main() {
  test('approve stands alone', () {
    for (final heard in [
      'Approve.',
      'approve',
      'Approved!',
      'Okay, approve it.',
      'Um... approve that change.',
      'Approve, approve.',
      // As the model on the device heard it.
      'A prove it',
      'A proof.',
      'Approving',
    ]) {
      expect(EditAnswer.of(heard)?.approves, isTrue, reason: heard);
    }
  });

  test('reject can say what is wrong', () {
    for (final (heard, reason) in [
      ('Reject.', null),
      ('No, reject that.', null),
      ('Rejected', null),
      ('Reject. It was Haruka, not Angelica.', 'It was Haruka, not Angelica.'),
      ('Reject, make it Omui town', 'make it Omui town'),
    ]) {
      final answer = EditAnswer.of(heard);
      expect(answer?.approves, isFalse, reason: heard);
      expect(answer?.reason, reason, reason: heard);
    }
  });

  test('anything else is no answer', () {
    for (final heard in [
      '',
      'Yes.',
      'No.',
      'Improve.',
      'A proof of what?',
      'A priest.',
      'Don’t approve.',
      'I don’t approve of him.',
      'No, approve.',
      'Approve, no, reject.',
      'Reject. No, approve.',
      'Approve the first one but not the second.',
      'Who is that?',
    ]) {
      expect(EditAnswer.of(heard), isNull, reason: heard);
    }
  });
}
