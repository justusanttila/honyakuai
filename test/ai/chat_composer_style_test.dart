import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/ai/presentation/chat_composer_style.dart';

void main() {
  testWidgets(
    'fields lift their text on Windows, whose font sits low, and only there',
    (tester) async {
      final text = TextEditingController();
      final focus = FocusNode();
      addTearDown(text.dispose);
      addTearDown(focus.dispose);

      /// How far the text's box is above the middle of its field.
      double lift() =>
          tester.getCenter(find.byType(InputDecorator)).dy -
          tester.getCenter(find.byType(EditableText)).dy;

      final composer = Builder(
        builder: (context) => ConversationComposer(
          controller: text,
          focusNode: focus,
          submitInsideField: true,
          decoration: ChatComposerStyle.decoration(context),
          actionBuilder: ChatComposerStyle.action,
        ),
      );
      final dense = TextField(
        controller: text,
        minLines: 1,
        maxLines: 4,
        textAlignVertical: TextAlignVertical.top,
        decoration: InputDecoration(
          isDense: true,
          contentPadding: ChatComposerStyle.densePadding,
          border: const OutlineInputBorder(),
        ),
      );
      final expected = defaultTargetPlatform == TargetPlatform.windows ? 2 : 0;
      for (final field in [composer, dense]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: Center(child: field)),
          ),
        );
        for (final value in ['', 'One', 'One\nTwo\nThree']) {
          text.text = value;
          await tester.pumpAndSettle();
          expect(lift(), expected, reason: '$field with "$value"');
        }
      }
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.linux,
      TargetPlatform.android,
    }),
  );
}
