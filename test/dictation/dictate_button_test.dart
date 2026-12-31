import 'dart:async';

import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/beta.dart';
import 'package:honyakuai/features/ai/presentation/chat_composer_style.dart';
import 'package:honyakuai/features/dictation/dictation_providers.dart';
import 'package:honyakuai/features/dictation/domain/dictation_settings.dart';
import 'package:honyakuai/features/dictation/presentation/dictate_button.dart';
import 'package:honyakuai/features/dictation/presentation/voice_waveform.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_dictation.dart';

void main() {
  late FakeDictation speech;
  setUp(() {
    betaForTesting = {'dictation'};
    speech = FakeDictation();
  });
  tearDown(() => betaForTesting = null);

  final microphone = find.byKey(const Key('dictate'));

  /// Lets the recording go from one step to the next.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    bool downloaded = true,
  }) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...speech.overrides(downloaded: downloaded),
        dictationSettingsProvider.overrideWithBuild(
          (_, _) => const DictationSettings(),
        ),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );

  Widget field(TextEditingController controller) => WithDictation(
    controller: controller,
    builder: (_, button) => TextField(
      controller: controller,
      decoration: InputDecoration(suffixIcon: button),
    ),
  );

  test('the words go where the cursor is', () {
    String inserted(String text, int start, [int? end]) {
      final controller = TextEditingController(text: text)
        ..selection = TextSelection(
          baseOffset: start,
          extentOffset: end ?? start,
        );
      insertSpoken(controller, 'the old');
      final value = controller.value;
      return value.text.replaceRange(value.selection.start, null, '|') +
          value.text.substring(value.selection.start);
    }

    expect(inserted('', 0), 'the old|');
    expect(inserted('Who is king?', 7), 'Who is the old |king?');
    expect(inserted('Who is?', 6), 'Who is the old|?');
    expect(inserted('Who is a king?', 7, 8), 'Who is the old| king?');
    expect(inserted('“king”', 1), '“the old |king”');
    // A field that was never tapped.
    expect(inserted('Who is', -1), 'Who is the old|');
  });

  testWidgets('a field has a microphone only once the model is there', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await pump(tester, field(controller), downloaded: false);
    expect(microphone, findsNothing);
    await pump(tester, const SizedBox());
    betaForTesting = {'listening'};
    await tester.pumpWidget(const SizedBox());
    await pump(tester, field(controller));
    expect(microphone, findsNothing);
    betaForTesting = {'dictation'};
    await tester.pumpWidget(const SizedBox());
    await pump(tester, field(controller));
    expect(microphone, findsOneWidget);
  });

  testWidgets('what is said comes into the field, to be looked over', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'Hm.');
    addTearDown(controller.dispose);
    await pump(tester, field(controller));
    await tester.tap(microphone);
    await settle(tester);
    expect(speech.isOn, isTrue);
    speech.writing = Completer();
    await tester.tap(find.byTooltip('Done speaking'));
    await settle(tester);
    expect(speech.isOn, isFalse);
    expect(find.byTooltip('Writing it down…'), findsOneWidget);
    speech.writing!.complete();
    await settle(tester);
    expect(controller.text, 'Hm. Who is that?');
    expect(find.byTooltip('Speak'), findsOneWidget);
    // The model leaves the memory after a minute.
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('the words come into the field while they are spoken', (
    tester,
  ) async {
    speech.writesAlong = true;
    final controller = SpokenTextController()
      ..text = 'Hm. Why?'
      ..selection = const TextSelection.collapsed(offset: 3);
    addTearDown(controller.dispose);
    await pump(tester, field(controller));
    expect(find.byType(VoiceWaveform), findsNothing);
    await tester.tap(microphone);
    await settle(tester);
    expect(find.byType(VoiceWaveform), findsOneWidget);
    speech.sayAlong('Who is');
    await settle(tester);
    expect(controller.text, 'Hm. Who is Why?');
    expect(controller.hasSpoken, isTrue);
    speech.sayAlong('Who was that?');
    await settle(tester);
    expect(controller.text, 'Hm. Who was that? Why?');
    speech.says = 'Who was that man?';
    await tester.tap(find.byTooltip('Done speaking'));
    await settle(tester);
    expect(controller.text, 'Hm. Who was that man? Why?');
    expect(controller.selection.extentOffset, 21);
    expect(find.byType(VoiceWaveform), findsNothing);
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('typing in the words ends the speaking and stays', (
    tester,
  ) async {
    speech.writesAlong = true;
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await pump(tester, field(controller));
    await tester.tap(microphone);
    await settle(tester);
    speech.sayAlong('Who is Omoi?');
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Who is Omui?');
    await settle(tester);
    expect(speech.isOn, isFalse);
    expect(controller.text, 'Who is Omui?');
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('one field at a time, and one that goes away stops', (
    tester,
  ) async {
    final first = TextEditingController();
    final second = TextEditingController();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    final both = Column(children: [field(first), field(second)]);
    await pump(tester, both);
    await tester.tap(microphone.first);
    await settle(tester);
    await tester.tap(find.byTooltip('Speak'));
    await settle(tester);
    expect(find.byTooltip('Done speaking'), findsOneWidget);
    await tester.tap(find.byTooltip('Done speaking'));
    await settle(tester);
    expect((first.text, second.text), ('', 'Who is that?'));

    await tester.tap(microphone.first);
    await settle(tester);
    expect(speech.isOn, isTrue);
    await pump(tester, const SizedBox());
    await settle(tester);
    expect(speech.isOn, isFalse);
    expect(first.text, '');
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('says why nothing came', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await pump(tester, field(controller));
    speech.allowed = false;
    await tester.tap(microphone);
    await settle(tester);
    expect(find.textContaining('allow HonyakuAI to use'), findsOneWidget);
    speech
      ..allowed = true
      ..says = '';
    await tester.tap(microphone);
    await settle(tester);
    await tester.tap(microphone);
    await settle(tester);
    expect(find.textContaining('No words could be made out'), findsOneWidget);
    // A microphone that is off isn't the speaker's doing.
    speech.loudness = 0;
    await tester.tap(microphone);
    await settle(tester);
    await tester.tap(microphone);
    await settle(tester);
    expect(find.textContaining('gave no sound'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('a chat’s field has it beside the send button', (tester) async {
    final controller = TextEditingController();
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    final sent = <String>[];
    Widget composer(ComposerMode mode) => Builder(
      builder: (context) => ConversationComposer(
        controller: controller,
        focusNode: focus,
        mode: mode,
        submitInsideField: true,
        decoration: ChatComposerStyle.decoration(context),
        actionBuilder: ChatComposerStyle.actionFor(controller),
        onSubmit: sent.add,
        onCancel: () {},
      ),
    );
    await pump(tester, composer(ComposerMode.compose));
    await tester.tap(microphone);
    await settle(tester);
    await tester.tap(microphone);
    await settle(tester);
    expect(sent, isEmpty);
    await tester.tap(find.byTooltip('Send message'));
    expect(sent, ['Who is that?']);
    await pump(tester, composer(ComposerMode.busy));
    expect(microphone, findsNothing);
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('a recording ends with the app out of view, unless it is made '
      'for that', (tester) async {
    final container = ProviderContainer(
      overrides: [
        microphoneProvider.overrideWithValue(speech),
        dictationSettingsProvider.overrideWithBuild(
          (_, _) => const DictationSettings(),
        ),
        dictationStoreProvider.overrideWith((_) => throw StateError('none')),
      ],
    );
    addTearDown(container.dispose);
    final dictation = container.read(dictationProvider);
    for (final (owner, goesOn) in [
      (Object(), false),
      (_Unseen(false), false),
      (_Unseen(true), true),
    ]) {
      unawaited(dictation.record(owner).then<void>((_) {}, onError: (_) {}));
      await tester.pump();
      expect(speech.isOn, isTrue);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(speech.isOn, goesOn);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      dictation.cancel();
      await tester.pump();
    }
    await tester.pump(const Duration(minutes: 1));
  });
}

class _Unseen implements UnseenSpeaker {
  _Unseen(this.recordsUnseen);

  @override
  final bool recordsUnseen;
}
