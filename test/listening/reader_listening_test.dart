import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/beta.dart';
import 'package:honyakuai/core/platform/volume_keys.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/dictation/dictation_providers.dart';
import 'package:honyakuai/features/dictation/presentation/voice_waveform.dart';
import 'package:honyakuai/features/listening/data/phone_player.dart';
import 'package:honyakuai/features/listening/data/voice_recorder.dart';
import 'package:honyakuai/features/listening/domain/device_models.dart';
import 'package:honyakuai/features/listening/listening_providers.dart';
import 'package:honyakuai/features/listening/presentation/listening_bar.dart';
import 'package:honyakuai/features/reader/presentation/reader_view.dart';
import 'package:honyakuai/features/reader/presentation/selection_panel.dart';
import 'package:honyakuai/features/review/presentation/widgets/ask_panel.dart';
import 'package:read_aloud/read_aloud.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:shared_preferences/shared_preferences.dart';

import '../dictation/fake_dictation.dart';
import '../helpers/queue_backend.dart';
import '../helpers/texts.dart';
import '../reader/reader_view_test.dart' show readerDatabase, showBars;
import 'fake_speech.dart';

class _Files extends VoiceFilesNotifier {
  _Files(super.model, this.missing);

  final int missing;

  @override
  VoiceFiles build() => VoiceFiles(missing: missing);

  @override
  Future<VoiceFiles> look({String? error}) async => state;

  @override
  Future<void> download() async =>
      state = VoiceFiles(missing: missing, progress: 0.5);

  @override
  Future<String> addCopy(
    String name,
    SpeechAudio recording, {
    void Function(double? done)? onDownload,
  }) async {
    if (recording.samples.length < 100) throw const RecordingTooShort();
    ref.read(listeningSettingsProvider.notifier).addCopied('copied-1', name);
    return 'copied-1';
  }

  @override
  Future<void> removeVoice(String id) async =>
      ref.read(listeningSettingsProvider.notifier).removeOwn(id);

  /// The download comes to its end.
  void arrive() {
    ref.read(listeningSettingsProvider.notifier).useOnDevice(model);
    state = VoiceFiles(missing: missing);
    state = const VoiceFiles(missing: 0);
  }
}

class _Recorder implements VoiceRecorder {
  final log = <String>[];
  int samples = 10;

  @override
  Future<bool> isAllowed() async => true;

  @override
  Future<void> start() async => log.add('start');

  @override
  Future<SpeechAudio> stop() async {
    log.add('stop');
    return SpeechAudio(Float32List(samples), 44100);
  }
}

const _models = [
  OnlineSpeechModel(
    id: 'maker/free',
    name: 'Free one',
    format: 'pcm',
    voices: [SpeechVoice('nadine', 'Nadine')],
    dollarsPerHour: 0,
  ),
  OnlineSpeechModel(
    id: 'hexgrad/kokoro',
    name: 'Kokoro',
    format: 'mp3',
    voices: [SpeechVoice('af_heart', 'Heart'), SpeechVoice('bf_emma', 'Emma')],
    speeds: (min: 0.25, max: 4),
    dollarsPerHour: 0.0535,
  ),
];

void main() {
  late FakeSpeech speech;

  setUp(() => speech = FakeSpeech());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.pump(const Duration(milliseconds: 500));
  }

  /// Until a page turned by hand lies still.
  Future<void> comeAlong(WidgetTester tester) async {
    await settle(tester);
    await settle(tester);
  }

  Future<void> pump(
    WidgetTester tester,
    AppDatabase db, {
    int missing = 0,
    int missingPocket = 322000000,
    List<Override> extra = const [],
  }) async {
    tester.view.physicalSize = const Size(400, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          speechOutputProvider.overrideWithValue(() => speech),
          voiceFilesProvider.overrideWith2(
            (model) =>
                _Files(model, model.id == 'pocket' ? missingPocket : missing),
          ),
          onlineModelsProvider.overrideWith((ref, service) async => _models),
          ...extra,
        ],
        child: MaterialApp(home: ReaderView.screen('book')),
      ),
    );
    await settle(tester);
    await showBars(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester);
  }

  Finder onPage(int paragraph) =>
      find.textContaining('Paragraph $paragraph of the opening');
  final listen = find.byKey(const Key('reader-listen'));
  final play = find.byKey(const Key('listening-play'));
  final wayBack = find.byTooltip('Back to where the voice was');
  final readAnswer = find.byTooltip('Read the answer aloud');
  final stopAnswer = find.byTooltip('Stop reading the answer');

  /// Loads the voice and has it read from the page shown.
  Future<void> startReading(WidgetTester tester) async {
    await tester.tap(listen);
    await settle(tester);
    await tester.tap(play);
  }

  testWidgets('every build has the button', (tester) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    expect(listen, findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a beta build has Pocket TTS too, with words of its own', (
    tester,
  ) async {
    betaForTesting = {'pocket'};
    addTearDown(() => betaForTesting = null);
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await tester.runAsync(
      () => db.wordReadingsDao.correctCommon('opening', 'ohp-ning'),
    );
    await pump(tester, db);
    await startReading(tester);
    await settle(tester);
    expect(speech.spellings, {'opening': 'ohp-ning'});
    await tester.tap(find.byTooltip('Voice and speed'));
    await settle(tester);

    // Phonon reads on until the others are there.
    await tester.tap(find.text('Pocket TTS'));
    await settle(tester);
    speech.log.clear();
    final download = find.text('Download the voices (322 MB)');
    await tester.ensureVisible(download);
    await tester.tap(download);
    await settle(tester);
    expect(find.text('Downloading the voices, 50%'), findsOneWidget);
    expect(speech.log, isEmpty);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReaderView)),
    );
    (container.read(voiceFilesProvider(SpeechModel.pocket).notifier) as _Files)
        .arrive();
    await settle(tester);
    expect(speech.log, contains('read anna 1.0'));
    expect(speech.spellings, isEmpty);
    expect(find.text('Anna, UK female'), findsOneWidget);
    expect(find.text('Add your own voice'), findsNothing);
    expect(find.textContaining('Speed: '), findsNothing);

    // The words come over only when they are asked for.
    final words = find.text('Pronunciations');
    await tester.ensureVisible(words);
    await tester.tap(words);
    await settle(tester);
    expect(find.text('ohp-ning'), findsNothing);
    await tester.tap(find.text('Copy 1 word from the other voices'));
    await settle(tester);
    expect(find.text('ohp-ning'), findsOneWidget);
    expect(find.textContaining('Copy 1 word'), findsNothing);
    expect(speech.spellings, {'opening': 'ohp-ning'});
    await tester.pageBack();
    await settle(tester);

    // Phonon is still there, in the voice it had.
    await tester.ensureVisible(find.text('Phonon'));
    await tester.tap(find.text('Phonon'));
    await settle(tester);
    expect(speech.log.last, startsWith('read tilly'));
    expect(find.textContaining('Speed: '), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Pocket reads in a voice copied from a recording', (
    tester,
  ) async {
    betaForTesting = {'pocket'};
    addTearDown(() => betaForTesting = null);
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    final recorder = _Recorder();
    await pump(
      tester,
      db,
      missingPocket: 0,
      extra: [voiceRecorderProvider.overrideWithValue(recorder)],
    );
    await startReading(tester);
    await settle(tester);
    await tester.tap(find.byTooltip('Voice and speed'));
    await settle(tester);
    await tester.tap(find.text('Pocket TTS'));
    await settle(tester);
    Future<void> press(String text) async {
      final button = find.text(text).last;
      await tester.ensureVisible(button);
      await settle(tester);
      await tester.tap(button);
      await settle(tester);
    }

    bool canCopy() => tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Copy'))
        .enabled;

    speech.log.clear();
    await press('Copy a voice');
    expect(speech.log, contains('pause'), reason: 'or it would be recorded');
    await press('Record');
    expect(recorder.log, ['start']);
    await tester.tap(find.textContaining('Stop ('));
    await settle(tester);
    expect(find.textContaining('Recorded '), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Grandpa');
    await settle(tester);
    expect(canCopy(), isFalse, reason: 'nobody said that they agreed');
    await press('This is my voice, or its owner agreed to this.');
    expect(canCopy(), isTrue);
    await tester.tap(find.widgetWithText(FilledButton, 'Copy'));
    await settle(tester);
    expect(find.textContaining('too little speech'), findsOneWidget);

    recorder.samples = 1000;
    await press('Record again');
    // It ends by itself.
    await tester.pump(const Duration(seconds: 21));
    await settle(tester);
    expect(recorder.log, ['start', 'stop', 'start', 'stop']);
    await tester.tap(find.widgetWithText(FilledButton, 'Copy'));
    await settle(tester);
    expect(find.text('Copy'), findsNothing);
    expect(find.text('Grandpa'), findsOneWidget);
    await press('Try the voice');
    expect(speech.log, contains('read copied-1 1.0'));

    // The list finds it by a tag, also when another was on.
    await tester.tap(find.byKey(const Key('listening-voice')));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilterChip, 'UK'));
    await settle(tester);
    expect(find.widgetWithText(MenuItemButton, 'Grandpa'), findsNothing);
    await tester.tap(find.widgetWithText(FilterChip, 'Yours'));
    await settle(tester);
    expect(find.byType(MenuItemButton), findsOneWidget);
    await tester.tap(find.widgetWithText(MenuItemButton, 'Grandpa'));
    await settle(tester);

    await press('Remove Grandpa');
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await settle(tester);
    expect(find.text('Grandpa'), findsNothing);
    expect(find.text('Anna, UK female'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('offers the voices before the first use', (tester) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db, missing: 340000000);
    await tester.tap(listen);
    await tester.pumpAndSettle();
    expect(find.text('Download the voices (340 MB)'), findsOneWidget);
    expect(speech.log, isEmpty);
    await unmount(tester);
  });

  for (final closed in [false, true]) {
    testWidgets('once the voices are downloaded the player is there, '
        '${closed ? 'also with the sheet closed' : 'in the sheet too'}', (
      tester,
    ) async {
      final db = (await tester.runAsync(readerDatabase))!;
      addTearDown(db.close);
      await pump(tester, db, missing: 340000000);
      await tester.tap(listen);
      await settle(tester);
      final files =
          ProviderScope.containerOf(
                tester.element(find.byType(ReaderView)),
              ).read(voiceFilesProvider(deviceSpeechModel).notifier)
              as _Files;
      await tester.tap(find.text('Download the voices (340 MB)'));
      await settle(tester);
      expect(find.text('Downloading the voices, 50%'), findsOneWidget);
      if (closed) {
        await tester.tapAt(const Offset(200, 20));
        await settle(tester);
      }
      expect(play, findsNothing);

      files.arrive();
      await settle(tester);
      expect(play, findsWidgets);
      expect(speech.log, contains('open'));
      expect(speech.said, isEmpty, reason: 'it waits for its play button');
      await tester.tap(play.last);
      await settle(tester);
      expect(speech.said, ['Opening']);
      await unmount(tester);
    });
  }

  testWidgets('a service reads with its own key, apart from the translation', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    // Nothing has to be downloaded for it.
    await pump(tester, db, missing: 340000000);
    tester.view.physicalSize = const Size(400, 1000);
    await settle(tester);
    await tester.tap(listen);
    await settle(tester);
    await tester.tap(find.text('Venice'));
    await settle(tester);
    expect(find.textContaining('The text being read is sent'), findsOneWidget);
    expect(play, findsNothing);

    await tester.enterText(find.byType(TextField), 'my key');
    await tester.tap(find.text('Save'));
    await settle(tester);
    const storage = FlutterSecureStorage();
    expect(await storage.readAll(), {'api_key.venice': 'my key'});
    expect(find.text('Kokoro'), findsOneWidget);
    // With the key it has all it needs, and waits for its play button.
    expect(play, findsWidgets);
    expect(speech.said, isEmpty);
    expect(find.text('About \$0.05 for an hour of listening'), findsOneWidget);

    // A model with one pace has no speed to set.
    expect(find.text('Speed: 1.0'), findsOneWidget);
    await tester.tap(find.byKey(const Key('listening-model')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Free one'));
    await tester.pumpAndSettle();
    expect(find.text('Speed: 1.0'), findsNothing);
    expect(find.text('Nadine'), findsOneWidget);

    await tester.tap(play.last);
    await settle(tester);
    expect(speech.said, ['Opening']);
    expect(speech.log, contains('read nadine 1.0'));
    await unmount(tester);
  });

  testWidgets('the voice reads an explanation while the book is listened to, '
      'and goes on with the book', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    final backend = QueueBackend(
      [mpa.ToolTurn(text: 'The end comes last.')],
      texts: ['The **start** (kaishi).', 'The start again.'],
    );
    await pump(
      tester,
      db,
      extra: [
        aiServiceProvider.overrideWith(
          (ref) => AIService(
            apiKey: 'k',
            provider: AIProvider.openai,
            model: 'm',
            backend: backend,
          ),
        ),
      ],
    );
    tester.view.physicalSize = const Size(700, 900);
    await settle(tester);

    Future<void> explain() async {
      final found = find.byWidgetPredicate(
        (w) =>
            w is RichText && w.text.toPlainText().startsWith('Paragraph 3 of'),
      );
      final paragraph = tester.renderObject<RenderParagraph>(found);
      final caret = paragraph.getOffsetForCaret(
        TextPosition(
          offset: paragraph.text.toPlainText().indexOf('opening') + 3,
        ),
        Rect.zero,
      );
      await tester.longPressAt(
        paragraph.localToGlobal(caret + const Offset(0, 6)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Explain'));
      await settle(tester);
    }

    Future<void> leave() async {
      await tester.tapAt(const Offset(350, 60));
      await settle(tester);
    }

    // Without the voice there is no button.
    await explain();
    expect(find.textContaining('kaishi'), findsOneWidget);
    expect(readAnswer, findsNothing);
    await leave();
    await tester.tapAt(const Offset(350, 450));
    await settle(tester);
    await startReading(tester);
    await settle(tester);
    final sentence = speech.said.single;

    await explain();
    // Beside the pencil, however long the answer is.
    expect(
      tester.getCenter(readAnswer).dy,
      tester.getCenter(find.byKey(const ValueKey('ask-edit'))).dy,
    );
    await tester.tap(readAnswer);
    await settle(tester);
    expect(speech.said.last, 'The start again.');
    expect(stopAnswer, findsOneWidget);
    speech.speakNext();
    await settle(tester);
    expect(speech.said.last, sentence);
    expect(readAnswer, findsOneWidget);

    // While the next answer is written it reads the one before, and then
    // the new one.
    final hold = backend.hold = Completer<void>();
    await tester.enterText(
      find.byKey(const Key('conversation-composer-field')),
      'And the end?',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await settle(tester);
    expect(find.text('And the end?'), findsOneWidget);
    await tester.tap(readAnswer);
    await settle(tester);
    expect(speech.said.last, 'The start again.');
    await tester.tap(stopAnswer);
    hold.complete();
    await settle(tester);
    expect(find.text('The end comes last.'), findsOneWidget);

    // Closing the panel ends it as well.
    await tester.tap(readAnswer);
    await settle(tester);
    expect(speech.said.last, 'The end comes last.');
    await leave();
    expect(find.text('Explain'), findsNothing);
    expect(speech.said.last, sentence);
    await unmount(tester);
  });

  testWidgets('a selected word is written out as it sounds, for its series', (
    tester,
  ) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    late int series;
    await tester.runAsync(() async {
      series = await db.projectsDao.createProject('Saga');
      await db.booksDao.setProject('book', series);
    });
    final backend = QueueBackend(
      [],
      texts: ['{"spellings": ["oh-pen-ing", "ohp-ning"]}'],
    );
    await pump(
      tester,
      db,
      extra: [
        aiServiceProvider.overrideWith(
          (ref) => AIService(
            apiKey: 'k',
            provider: AIProvider.openai,
            model: 'm',
            backend: backend,
          ),
        ),
      ],
    );
    tester.view.physicalSize = const Size(700, 900);
    await settle(tester);

    Future<void> select() async {
      final found = find.byWidgetPredicate(
        (w) =>
            w is RichText && w.text.toPlainText().startsWith('Paragraph 3 of'),
      );
      final paragraph = tester.renderObject<RenderParagraph>(found);
      final caret = paragraph.getOffsetForCaret(
        TextPosition(
          offset: paragraph.text.toPlainText().indexOf('opening') + 3,
        ),
        Rect.zero,
      );
      await tester.longPressAt(
        paragraph.localToGlobal(caret + const Offset(0, 6)),
      );
      await tester.pumpAndSettle();
    }

    // Without the voice the menu has nothing of it.
    await select();
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Listen from here'), findsNothing);
    expect(find.text('Pronunciation'), findsNothing);
    await tester.tapAt(const Offset(350, 450));
    await settle(tester);
    await tester.tapAt(const Offset(350, 450));
    await settle(tester);
    await tester.tap(listen);
    await settle(tester);

    await select();
    expect(find.text('Listen from here'), findsOneWidget);
    await tester.tap(find.text('Pronunciation'));
    await settle(tester);
    expect(find.widgetWithText(TextField, 'opening'), findsOneWidget);
    expect(backend.textRequests, isEmpty);

    // Heard on its own and where it was read, before it is saved.
    await tester.enterText(
      find.byKey(const Key('pronunciation-sound')),
      'oh-puh-ning',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Hear it'));
    await settle(tester);
    expect(speech.said, ['ohpuhning.']);
    speech.speakNext();
    expect(speech.said.last, startsWith('Paragraph 3 of the ohpuhning, which'));

    await tester.tap(find.text('Suggest spellings'));
    await settle(tester);
    speech.said.clear();
    await tester.tap(find.text('ohp-ning'));
    await settle(tester);
    expect(speech.said, ['ohpning.']);

    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Sounds like'), findsNothing);
    // The book waits where it was, and goes on with the new spelling.
    speech.said.clear();
    await tester.tap(play);
    await settle(tester);
    expect(speech.said, ['Opening']);
    expect(speech.spellings, {'opening': 'ohp-ning'});

    // The settings list it, to take it out again.
    await tester.tap(find.byTooltip('Voice and speed'));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.text('Pronunciations'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Pronunciations'));
    await settle(tester);
    expect(find.text('This series'), findsOneWidget);
    expect(find.text('All books'), findsNothing);
    // Moved to every book from there.
    await tester.tap(find.text('ohp-ning'));
    await settle(tester);
    await tester.tap(find.text('All books'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('This series'), findsNothing);
    expect(find.text('All books'), findsOneWidget);
    expect(speech.spellings, {'opening': 'ohp-ning'});
    await tester.tap(find.text('ohp-ning'));
    await settle(tester);
    await tester.tap(find.text('Remove'));
    await settle(tester);
    expect(find.textContaining('says a name wrong'), findsOneWidget);
    expect(speech.spellings, isEmpty);
    await unmount(tester);
  });

  testWidgets(
    'the headphones load the voice, which waits for its play button',
    (tester) async {
      final db = (await tester.runAsync(readerDatabase))!;
      addTearDown(db.close);
      await pump(tester, db);
      await tester.tap(listen);
      await settle(tester);
      expect(speech.log, contains('open'));
      expect(speech.said, isEmpty);
      expect(find.byTooltip('Go on reading aloud'), findsOneWidget);

      // Its buttons move the place without a sound.
      await tester.tap(find.byTooltip('Next sentence'));
      await settle(tester);
      await tester.tap(find.byTooltip('Next sentence'));
      await settle(tester);
      expect(speech.said, isEmpty);
      await tester.tap(find.byTooltip('Previous sentence'));
      await settle(tester);
      expect(speech.said, isEmpty);
      await tester.tap(play);
      await settle(tester);
      expect(speech.said.single, startsWith('Paragraph 1 of'));

      // The headphones end it again.
      await tester.tap(listen);
      await settle(tester);
      expect(play, findsNothing);
      await unmount(tester);
    },
  );

  testWidgets('the voice’s bar is dragged up and down, and the page stays '
      'still', (tester) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    final title = find.byKey(const Key('reader-title-contents'));
    final words = tester.getRect(onPage(1));
    double top() => tester.getRect(find.byType(ListeningBar)).top;
    void still(String when) =>
        expect(tester.getRect(onPage(1)), words, reason: when);

    await startReading(tester);
    await settle(tester);
    still('with every bar');
    final withBars = top();
    await showBars(tester);
    expect(listen, findsNothing);
    still('with the voice’s bar alone');
    final lowest = top();
    expect(lowest, greaterThan(withBars + 40));

    // Dragging the page doesn't move it, nor does the bar's own drag.
    await tester.drag(onPage(2), const Offset(0, -300));
    await settle(tester);
    still('dragged');
    await tester.drag(play, const Offset(0, -200));
    await settle(tester);
    still('the bar dragged');
    expect(top(), inInclusiveRange(lowest - 200, lowest - 170));
    expect(find.byTooltip('Pause'), findsOneWidget, reason: 'a drag is no tap');
    final left = top();

    // Where it was left the other bars don't reach it, nor does the phone's
    // status bar, which comes with them.
    tester.view.padding = const FakeViewPadding(top: 40, bottom: 20);
    await showBars(tester);
    expect(top(), left);
    tester.view.padding = FakeViewPadding.zero;
    await tester.pump();
    expect(top(), left);
    // All the way up it stays under the one at the top, and goes on up when
    // that one leaves.
    await tester.drag(play, const Offset(0, -900));
    await settle(tester);
    expect(top(), greaterThan(tester.getRect(title).bottom));
    final under = top();
    await showBars(tester);
    expect(top(), lessThan(under));
    still('at the top');

    // The next time it is where it was left.
    final kept = top();
    await tester.tap(find.byTooltip('Stop reading aloud'));
    await settle(tester);
    expect(play, findsNothing);
    await showBars(tester);
    await tester.tap(listen);
    await settle(tester);
    await showBars(tester);
    expect(top(), kept);
    await tester.drag(play, const Offset(0, 900));
    await settle(tester);
    expect(top(), lowest);
    await unmount(tester);
  });

  testWidgets('the phone’s own swipe from the bottom leaves the voice’s bar '
      'where it is', (tester) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    await startReading(tester);
    await settle(tester);
    await showBars(tester);
    final bar = tester.getRect(find.byType(ListeningBar));
    for (final up in [2.0, 12.0]) {
      await tester.dragFrom(
        Offset(bar.center.dx, bar.bottom - up),
        const Offset(0, -200),
      );
      await settle(tester);
      expect(tester.getRect(find.byType(ListeningBar)), bar);
    }
    // From a little higher, at the bar's own lower edge, it is dragged.
    await tester.dragFrom(
      Offset(bar.center.dx, bar.bottom - 16),
      const Offset(0, -200),
    );
    await settle(tester);
    expect(
      tester.getRect(find.byType(ListeningBar)).top,
      lessThan(bar.top - 150),
    );
    await unmount(tester);
  });

  testWidgets('the voice’s bar is dragged by its buttons, also after holding '
      'one down', (tester) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    await tester.tap(listen);
    await settle(tester);
    double top() => tester.getRect(find.byType(ListeningBar)).top;
    for (final button in [
      find.byTooltip('Voice and speed'),
      find.byTooltip('Next sentence'),
      play,
    ]) {
      for (final hold in [Duration.zero, const Duration(seconds: 1)]) {
        for (final by in [-100.0, 100.0]) {
          final before = top();
          final finger = await tester.startGesture(tester.getCenter(button));
          await tester.pump(hold);
          for (var i = 0; i < 5; i++) {
            await finger.moveBy(Offset(0, by / 5));
            await tester.pump();
          }
          await finger.up();
          await settle(tester);
          expect(top(), moreOrLessEquals(before + by), reason: '$button $hold');
        }
      }
    }
    expect(speech.said, isEmpty);
    await unmount(tester);
  });

  testWidgets('an edit leaves the voice at its sentence', (tester) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    await startReading(tester);
    await settle(tester);
    // The title, and the first paragraph.
    speech.speakNext();
    speech.speakNext();
    await settle(tester);
    expect(speech.said.last, startsWith('Paragraph 2 '));
    await tester.tap(play);
    await settle(tester);
    await tester.runAsync(() async {
      final [first, _] = await db.paragraphsDao.countsOf('book');
      final rows = await db.paragraphsDao.rowsOf(first.chapterId);
      await db.paragraphsDao.saveTranslations({
        rows.first.id: 'A first paragraph with quite other words in it.',
      });
    });
    await comeAlong(tester);
    await tester.tap(play);
    await settle(tester);
    // Little of the second was heard, so it goes back to the one before.
    expect(speech.said.last, startsWith('A first paragraph'));
    await unmount(tester);
  });

  testWidgets('its place stays marked while other pages are looked at', (
    tester,
  ) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);

    /// The words marked on the page.
    List<String> marked() => [
      for (final element
          in find
              .byWidgetPredicate((w) => '${w.runtimeType}' == '_MatchMarks')
              .evaluate())
        if ((element.widget as dynamic).spoken case (
          final int start,
          final int end,
        ))
          tester
              .widget<RichText>(
                find.descendant(
                  of: find.byWidget(element.widget),
                  matching: find.byType(RichText),
                ),
              )
              .text
              .toPlainText()
              .substring(start, end),
    ];
    await tester.tap(listen);
    await settle(tester);
    await tester.tap(find.byTooltip('Next sentence'));
    await comeAlong(tester);
    final words = marked();
    expect(words.single, startsWith('Paragraph 1 of'));
    expect(wayBack, findsNothing);
    final settings = tester.getCenter(find.byTooltip('Voice and speed'));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await comeAlong(tester);
    expect(onPage(1), findsNothing);
    expect(marked(), isEmpty);
    Finder arrow(IconData icon) =>
        find.descendant(of: wayBack, matching: find.byIcon(icon));
    expect(arrow(Icons.arrow_back), findsOneWidget);
    Color? color(Finder button) => tester
        .widget<IconButton>(
          find.ancestor(of: button, matching: find.byType(IconButton)),
        )
        .color;
    expect(color(arrow(Icons.arrow_back)), color(find.byIcon(Icons.tune)));
    expect(tester.getCenter(find.byTooltip('Voice and speed')), settings);
    await tester.tap(wayBack);
    await comeAlong(tester);
    expect(marked(), words);
    expect(wayBack, findsNothing);

    // Play on another page moves it there.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await comeAlong(tester);
    await tester.tap(play);
    await comeAlong(tester);
    expect(marked().single, startsWith(speech.said.single.substring(0, 24)));
    await tester.tap(play);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await comeAlong(tester);
    expect(onPage(1), findsOneWidget);
    expect(marked(), isEmpty);
    expect(arrow(Icons.arrow_forward), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('paused on another page, its buttons go from its own place', (
    tester,
  ) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    await tester.tap(listen);
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await comeAlong(tester);
    expect(onPage(1), findsNothing);
    await tester.tap(find.byTooltip('Next sentence'));
    await comeAlong(tester);
    expect(onPage(1), findsOneWidget);
    expect(wayBack, findsNothing);
    await tester.tap(play);
    await settle(tester);
    expect(speech.said.single, startsWith('Paragraph 1 of'));
    await unmount(tester);
  });

  testWidgets('a ring round the play button warns of a slow device', (
    tester,
  ) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    final ring = find.byKey(const Key('listening-pace'));
    Color color() =>
        ((tester.widget<DecoratedBox>(ring).decoration as BoxDecoration).border!
                as Border)
            .top
            .color;
    // Half as fast again as it is heard is enough.
    speech.madeIn = const Duration(milliseconds: 667);
    await startReading(tester);
    await settle(tester);
    expect(ring, findsNothing);
    await tester.tap(listen);
    await settle(tester);

    for (final (madeIn, warning) in [
      (900, const Color(0xFFF5A623)),
      (2000, const Color(0xFFE5533D)),
    ]) {
      await unmount(tester);
      speech = FakeSpeech()..madeIn = Duration(milliseconds: madeIn);
      await pump(tester, db);
      await startReading(tester);
      await settle(tester);
      expect(color(), warning);
    }
    expect(find.byTooltip(RegExp('Too slow for listening')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('the pages follow the voice, and turning one by hand pauses it', (
    tester,
  ) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    await startReading(tester);
    await settle(tester);
    expect(speech.said, ['Opening']);

    // On to the next page and the one after.
    expect(onPage(1), findsOneWidget);
    var spoken = 0;
    Future<void> speakTo(int paragraph) async {
      while (spoken < paragraph) {
        speech.speakNext();
        spoken++;
      }
      await settle(tester);
    }

    var turned = 1;
    while (onPage(turned).evaluate().isNotEmpty) {
      turned++;
    }
    await speakTo(turned);
    expect(onPage(turned), findsOneWidget);
    expect(onPage(1), findsNothing);
    expect(wayBack, findsNothing);

    // Turned back by hand, it is quiet until it is let go on, and then
    // reads from the top of the page shown.
    speech.said.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await comeAlong(tester);
    expect(onPage(1), findsOneWidget);
    expect(speech.log.last, 'pause');
    expect(speech.said, isEmpty);
    expect(wayBack, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(tester);
    expect(speech.said, ['Opening']);
    expect(wayBack, findsNothing);

    await unmount(tester);
    expect(speech.log.last, 'close');
  });

  testWidgets('a page turned a moment early waits for the voice', (
    tester,
  ) async {
    final db = (await tester.runAsync(() => readerDatabase(longer: 8)))!;
    addTearDown(db.close);
    await pump(tester, db);
    await startReading(tester);
    await comeAlong(tester);
    // To the paragraph that goes over to the next page.
    var last = 1;
    while (onPage(last + 1).evaluate().isNotEmpty) {
      last++;
    }
    for (var i = 0; i < last; i++) {
      speech.speakNext();
    }
    await comeAlong(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await comeAlong(tester);
    expect(onPage(1), findsNothing);
    expect(onPage(last + 1), findsOneWidget);
    expect(speech.said, hasLength(last + 1), reason: 'it did not start again');
    expect(wayBack, findsNothing);
    await unmount(tester);
  });

  testWidgets('paused, it goes on from the top of the page turned to', (
    tester,
  ) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    await startReading(tester);
    await comeAlong(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await comeAlong(tester);
    // Nothing is read until it is let go on, and there is a way back.
    expect(speech.said, ['Opening']);
    expect(wayBack, findsOneWidget);
    await tester.tap(wayBack);
    await comeAlong(tester);
    expect(onPage(1), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(speech.log.last, 'resume');

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await comeAlong(tester);
    expect(onPage(1), findsNothing);
    await showBars(tester);
    await tester.tap(find.byTooltip('Go on reading aloud'));
    await comeAlong(tester);
    expect(speech.said, hasLength(2));
    expect(
      find.textContaining(speech.said.last.substring(0, 24)),
      findsOneWidget,
    );
    expect(wayBack, findsNothing);

    // Turned back to where it was paused, it goes on mid-sentence.
    await tester.tap(find.byTooltip('Pause'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await comeAlong(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await comeAlong(tester);
    await tester.tap(find.byTooltip('Go on reading aloud'));
    await tester.pump();
    expect(speech.log.last, 'resume');
    expect(speech.said, hasLength(2));
    await unmount(tester);
  });

  testWidgets('the bar pauses, goes on and stops', (tester) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    await startReading(tester);
    await settle(tester);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    expect(speech.log.last, 'pause');
    // The space bar does the same.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(speech.log.last, 'resume');
    await tester.tap(find.byTooltip('Next sentence'));
    await settle(tester);
    expect(speech.said.last, startsWith('Paragraph 1 of'));
    // Its own buttons leave the bars where they are.
    await tester.tap(find.byTooltip('Stop reading aloud'));
    await settle(tester);
    expect(find.byTooltip('Pause'), findsNothing);
    expect(listen, findsOneWidget);
    await unmount(tester);
  });

  group('the microphone on the bar', () {
    late FakeDictation dictation;
    late QueueBackend backend;
    final ask = find.byKey(const Key('listening-ask'));

    setUp(() {
      betaForTesting = {'dictation'};
      dictation = FakeDictation();
      backend = QueueBackend([mpa.ToolTurn(text: 'The narrator.')]);
    });
    tearDown(() => betaForTesting = null);

    /// Until the speech model is out of the memory too.
    Future<void> leave(WidgetTester tester) async {
      await unmount(tester);
      await tester.pump(const Duration(minutes: 1));
    }

    Future<void> read(
      WidgetTester tester, {
      bool downloaded = true,
      bool hasModel = true,
    }) async {
      final db = (await tester.runAsync(readerDatabase))!;
      addTearDown(db.close);
      await pump(
        tester,
        db,
        extra: [
          ...dictation.overrides(downloaded: downloaded),
          aiServiceProvider.overrideWith(
            (ref) => !hasModel
                ? null
                : AIService(
                    apiKey: 'k',
                    provider: AIProvider.openai,
                    model: 'm',
                    backend: backend,
                  ),
          ),
        ],
      );
      await startReading(tester);
      await settle(tester);
      await tester.tap(find.byTooltip('Next sentence'));
      await settle(tester);
      expect(speech.said.last, startsWith('Paragraph 1 of'));
    }

    testWidgets('asks about the page, with the original', (tester) async {
      await read(tester);
      // A Bluetooth headset takes a moment, and what is said then is lost.
      final starting = dictation.starting = Completer<void>();
      await tester.tap(ask);
      await settle(tester);
      expect(find.text('Starting the microphone…'), findsOneWidget);
      starting.complete();
      await settle(tester);
      // The voice would be recorded too.
      expect(speech.log.last, 'pause');
      expect(dictation.isOn, isTrue);
      expect(find.textContaining('then tap again'), findsOneWidget);

      await tester.tap(ask);
      await settle(tester);
      await settle(tester);
      expect(find.byType(AskPanel), findsOneWidget);
      expect(find.text('Who is that?'), findsOneWidget);
      expect(find.textContaining('The narrator.'), findsOneWidget);
      final asked = backend.requests.single;
      expect(asked.first.content, contains('list_glossary without a query'));
      final question = asked.last.content;
      expect(question, contains('The voice was at: "Paragraph 1 of'));
      expect(question, contains('c1.1 *\nJA: 文0。\nEN: Paragraph 1 of'));
      // All of the page, and no more.
      final shown = [
        for (var i = 1; i <= 24; i++)
          if (question.contains('c1.$i\n') || question.contains('c1.$i *')) i,
      ];
      expect(shown.length, inInclusiveRange(3, 12));
      expect(shown.last, shown.length);
      expect(question, contains('written down by speech recognition'));
      expect(question, endsWith('Who is that?'));

      // The book waits until play.
      await tester.tapAt(const Offset(200, 30));
      await settle(tester);
      expect(find.byType(SelectionPanel), findsNothing);
      expect(speech.said.last, 'The narrator.');
      await tester.tap(play);
      await settle(tester);
      expect(speech.said.last, startsWith('Paragraph 1 of'));
      await leave(tester);
    });

    testWidgets('its answer is read aloud by itself, until the reader speaks '
        'again, and so is the next one', (tester) async {
      backend = QueueBackend([
        mpa.ToolTurn(text: 'The narrator.'),
        mpa.ToolTurn(text: 'He is a hunter.'),
        mpa.ToolTurn(text: 'In the north.'),
      ]);
      await read(tester);
      await tester.tap(ask);
      await settle(tester);
      await tester.tap(ask);
      await settle(tester);
      await settle(tester);
      expect(speech.said.last, 'The narrator.');
      expect(stopAnswer, findsOneWidget);

      dictation.says = 'What does he do?';
      await tester.tap(find.byTooltip('Speak'));
      await settle(tester);
      expect(dictation.isOn, isTrue);
      expect(speech.log.last, 'pause');
      await tester.tap(find.byTooltip('Done speaking'));
      await settle(tester);
      await tester.tap(find.byIcon(Icons.send));
      await settle(tester);
      await settle(tester);
      expect(speech.said.last, 'He is a hunter.');

      // The book waits for play, as before the question.
      speech.speakNext();
      await settle(tester);
      expect(speech.said.last, 'He is a hunter.');

      // A question that is typed has the button only.
      await tester.enterText(
        find.descendant(
          of: find.byType(AskPanel),
          matching: find.byType(TextField),
        ),
        'Where?',
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send));
      await settle(tester);
      await settle(tester);
      expect(find.textContaining('In the north.'), findsOneWidget);
      expect(speech.said.last, 'He is a hunter.');
      await leave(tester);
    });

    testWidgets('an answer that comes while the reader speaks again isn’t '
        'read', (tester) async {
      await read(tester);
      await tester.tap(ask);
      await settle(tester);
      final said = speech.said.length;
      backend.hold = Completer();
      await tester.tap(ask);
      await settle(tester);
      await settle(tester);
      expect(find.byType(AskPanel), findsOneWidget);
      unawaited(dictation.dictation.record(Object()));
      await settle(tester);
      expect(dictation.isOn, isTrue);
      backend.hold!.complete();
      await settle(tester);
      expect(find.textContaining('The narrator.'), findsOneWidget);
      expect(speech.said.length, said);
      dictation.dictation.cancel();
      await leave(tester);
    });

    testWidgets('going on with the book drops the question', (tester) async {
      await read(tester);
      await tester.tap(ask);
      await settle(tester);
      await tester.tap(play);
      await settle(tester);
      expect(dictation.isOn, isFalse);
      expect(speech.log.last, 'resume');
      expect(find.byType(SelectionPanel), findsNothing);
      expect(backend.requests, isEmpty);

      // So does leaving the book.
      await tester.tap(ask);
      await settle(tester);
      expect(dictation.isOn, isTrue);
      await leave(tester);
      expect(dictation.isOn, isFalse);
    });

    testWidgets('on a page turned to by hand it is about that one', (
      tester,
    ) async {
      await read(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await comeAlong(tester);
      await tester.tap(ask);
      await settle(tester);
      await tester.tap(ask);
      await settle(tester);
      await settle(tester);
      final question = backend.requests.single.last.content;
      expect(question, isNot(contains('The voice was at: "Paragraph 1 of')));
      expect(question, isNot(contains('c1.1 *')));
      await leave(tester);
    });

    group('started with three presses of the headphones', () {
      late List<MethodCall> sent;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      setUp(() {
        sent = [];
        messenger.setMockMethodCallHandler(PhonePlayer.channel, (call) async {
          sent.add(call);
          return null;
        });
      });
      tearDown(
        () => messenger.setMockMethodCallHandler(PhonePlayer.channel, null),
      );

      Future<void> press(
        WidgetTester tester,
        String button, [
        Object? argument,
      ]) => messenger.handlePlatformMessage(
        PhonePlayer.channel.name,
        PhonePlayer.channel.codec.encodeMethodCall(
          MethodCall(button, argument),
        ),
        (_) {},
      );

      bool chimed() => sent.any((call) => call.method == 'chime');
      bool shown(String what) =>
          (sent.lastWhere((call) => call.method == 'show').arguments
                  as Map<Object?, Object?>)[what]!
              as bool;

      void turnScreen(WidgetTester tester, {required bool on}) {
        const states = [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ];
        for (final state in on ? states.reversed.skip(1) : states) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        if (on) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        }
      }

      /// Time goes by, and only what the app builds itself is built.
      Future<void> unseen(WidgetTester tester) async {
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.binding.delayed(const Duration(milliseconds: 250));
        }
      }

      testWidgets('it chimes once it hears, and the next one goes on with the '
          'conversation', (tester) async {
        backend = QueueBackend([
          mpa.ToolTurn(text: 'The narrator.'),
          mpa.ToolTurn(text: 'He is a hunter.'),
        ]);
        await read(tester);
        await press(tester, 'pause');
        await settle(tester);
        expect(shown('asks'), isTrue);
        final starting = dictation.starting = Completer<void>();
        await press(tester, 'ask');
        await settle(tester);
        expect(shown('asking'), isTrue);
        expect(chimed(), isFalse);
        // A press too many doesn't end it before it began.
        await press(tester, 'play');
        starting.complete();
        await settle(tester);
        expect(chimed(), isTrue);
        expect(dictation.isOn, isTrue);

        await press(tester, 'play');
        await settle(tester);
        await settle(tester);
        expect(dictation.isOn, isFalse);
        expect(speech.said.last, 'The narrator.');
        expect(shown('asking'), isFalse);
        speech.speakNext();
        await settle(tester);

        dictation.says = 'What does he do?';
        await press(tester, 'ask');
        await settle(tester);
        await press(tester, 'asked');
        await settle(tester);
        await settle(tester);
        expect(speech.said.last, 'He is a hunter.');
        expect(backend.requests.last.map((message) => message.content), [
          anything,
          contains('Who is that?'),
          contains('The narrator.'),
          contains('What does he do?'),
        ]);
        await leave(tester);
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));

      testWidgets('with the screen off it is about where the voice is, and the '
          'answer is there on coming back', (tester) async {
        await read(tester);
        await press(tester, 'microphone', true);
        addTearDown(() => press(tester, 'microphone', false));
        turnScreen(tester, on: false);
        while (!speech.said.last.startsWith('Paragraph 20 of')) {
          speech.speakNext();
          await tester.idle();
        }
        await press(tester, 'pause');
        await unseen(tester);
        await press(tester, 'ask');
        await unseen(tester);
        expect(dictation.isOn, isTrue);
        expect(chimed(), isTrue);
        await press(tester, 'play');
        await unseen(tester);

        final question = backend.requests.single.last.content;
        // Nothing of the twentieth was heard yet.
        expect(question, contains('The voice was at: "Paragraph 19 of'));
        expect(question, contains('c1.19 *\n'));
        expect(question, contains('c1.20\n'));
        expect(speech.said.last, 'The narrator.');
        turnScreen(tester, on: true);
        await settle(tester);
        expect(find.textContaining('The narrator.'), findsOneWidget);
        await leave(tester);
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));

      testWidgets('with the screen off the voice says what went wrong', (
        tester,
      ) async {
        backend = QueueBackend(
          [mpa.ToolTurn(text: 'The narrator.')],
          failures: {for (var i = 0; i < 9; i++) i: Exception('no network')},
        );
        await read(tester);
        await press(tester, 'pause');
        await settle(tester);
        turnScreen(tester, on: false);
        // Android didn't let the player hear.
        await press(tester, 'ask');
        await unseen(tester);
        expect(dictation.isOn, isFalse);
        expect(speech.said.last, 'To ask a question, open the app first.');
        speech.speakNext();
        await unseen(tester);

        await press(tester, 'microphone', true);
        addTearDown(() => press(tester, 'microphone', false));
        dictation.says = '';
        await press(tester, 'ask');
        await unseen(tester);
        await press(tester, 'play');
        await unseen(tester);
        expect(speech.said, contains('No words could be made out.'));
        await press(tester, 'pause');
        await unseen(tester);

        dictation.says = 'Who is that?';
        await press(tester, 'ask');
        await unseen(tester);
        await press(tester, 'play');
        await unseen(tester);
        expect(speech.said.last, 'Your question could not be answered.');
        turnScreen(tester, on: true);
        await settle(tester);
        await tester.pump(const Duration(seconds: 20));
        await leave(tester);
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));

      testWidgets('the press that ends it is answered at once', (tester) async {
        await read(tester);
        await press(tester, 'pause');
        await settle(tester);
        await press(tester, 'ask');
        await settle(tester);
        final hold = backend.hold = Completer<void>();
        await press(tester, 'play');
        await settle(tester);
        await settle(tester);
        expect(speech.said.last, 'Just a moment.');
        // Pressed once more it doesn't go on with the book.
        expect(shown('playing'), isFalse);
        expect(shown('asking'), isTrue);
        await press(tester, 'play');
        await settle(tester);
        expect(speech.said.last, 'Just a moment.');
        expect(find.byTooltip('Read the answer aloud'), findsOneWidget);

        // The answer doesn't wait for it to end.
        hold.complete();
        await settle(tester);
        await settle(tester);
        expect(speech.said.last, 'The narrator.');
        expect(shown('playing'), isTrue);
        expect(shown('asking'), isFalse);
        speech.speakNext();
        await settle(tester);
        expect(shown('playing'), isFalse);
        await leave(tester);
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));

      testWidgets('a press sends what is spoken into the panel’s field too', (
        tester,
      ) async {
        backend = QueueBackend([
          mpa.ToolTurn(text: 'The narrator.'),
          mpa.ToolTurn(text: 'He is a hunter.'),
        ]);
        await read(tester);
        await tester.tap(ask);
        await settle(tester);
        await tester.tap(ask);
        await settle(tester);
        await settle(tester);
        // On the screen one sees that it was heard.
        expect(speech.said, isNot(contains('Just a moment.')));
        speech.speakNext();
        await settle(tester);

        dictation.says = 'What does he do?';
        dictation.writesAlong = true;
        await tester.tap(find.byTooltip('Speak'));
        await settle(tester);
        expect(shown('asking'), isTrue);
        // Words that are in the field already count as spoken.
        dictation.sayAlong('What does he do?');
        await settle(tester);
        expect(find.text('What does he do?'), findsOneWidget);
        await press(tester, 'play');
        await settle(tester);
        await settle(tester);
        expect(backend.requests.last.last.content, 'What does he do?');
        expect(speech.said, contains('Just a moment.'));
        expect(speech.said.last, 'He is a hunter.');

        // With nothing heard nothing is sent.
        speech.speakNext();
        await settle(tester);
        dictation.says = '';
        await tester.tap(find.byTooltip('Speak'));
        await settle(tester);
        await press(tester, 'play');
        await settle(tester);
        expect(backend.requests, hasLength(2));
        await tester.pump(const Duration(seconds: 10));
        await leave(tester);
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));

      group('a small change', () {
        mpa.ToolTurn change(Map<int, String> lines, {String text = ''}) =>
            mpa.ToolTurn(
              text: text,
              toolCalls: [
                for (final MapEntry(key: number, value: line) in lines.entries)
                  mpa.ToolCall(
                    id: 'edit-$number-${line.hashCode}',
                    name: 'edit_translation',
                    arguments: {
                      'from': 'c1.$number',
                      'lines': [line],
                    },
                  ),
              ],
            );

        /// Asks for the change, up to where the voice starts to tell of it.
        Future<void> request(WidgetTester tester) async {
          await read(tester);
          await press(tester, 'pause');
          await settle(tester);
          await press(tester, 'ask');
          await settle(tester);
          await press(tester, 'play');
          await settle(tester);
          await settle(tester);
        }

        /// The voice reads on until it waits for something.
        Future<void> hearOut(WidgetTester tester) async {
          for (var i = 0; i < 12 && shown('playing'); i++) {
            speech.speakNext();
            await settle(tester);
          }
          await settle(tester);
        }

        Finder text(String words) => find.textContaining(words);

        testWidgets('is read without its paragraph, and approved by voice', (
          tester,
        ) async {
          backend = QueueBackend([
            change({1: 'He ran.'}, text: 'It is he.'),
            mpa.ToolTurn(text: 'Done, it says so now.'),
          ]);
          await request(tester);
          expect(speech.said.last, 'It is he.');
          sent.removeWhere((call) => call.method == 'chime');
          await hearOut(tester);
          expect(speech.said, contains('He ran.'));
          expect(speech.said.last, 'Approve it, or reject it?');
          expect(chimed(), isTrue);
          expect(dictation.isOn, isTrue);
          expect(shown('asking'), isTrue);
          expect(text('Say “approve it” or “reject it”'), findsOneWidget);
          expect(backend.requests, hasLength(1));

          dictation.writesAlong = true;
          dictation.sayAlong('Approve.');
          await settle(tester);
          await settle(tester);
          expect(dictation.isOn, isFalse);
          expect(speech.said.last, 'Changed.');
          expect(backend.requests, hasLength(2));
          // That it is done was said already.
          await hearOut(tester);
          expect(speech.said.last, 'Changed.');
          expect(shown('asking'), isFalse);
          // The next press goes on with the book, in the new words.
          await press(tester, 'play');
          await settle(tester);
          expect(speech.said.last, 'He ran.');
          await leave(tester);
        }, variant: TargetPlatformVariant.only(TargetPlatform.android));

        testWidgets('one press approves and two reject, one change after the '
            'other', (tester) async {
          backend = QueueBackend([
            change({1: 'He ran.', 2: 'She ran.'}),
            mpa.ToolTurn(text: 'What should it be?'),
          ]);
          await request(tester);
          await hearOut(tester);
          expect(speech.said, contains('He ran.'));
          expect(speech.said, isNot(contains('She ran.')));
          await press(tester, 'play');
          await settle(tester);
          expect(speech.said.last, 'Changed.');
          await hearOut(tester);
          expect(speech.said, contains('She ran.'));
          expect(dictation.isOn, isTrue);
          expect(backend.requests, hasLength(1));
          await press(tester, 'previous');
          await settle(tester);
          await settle(tester);
          expect(speech.said, contains('It stays as it was.'));
          expect(speech.said.last, 'What should it be?');
          final results = backend.requests.last
              .where((message) => message.toolCallId != null)
              .map((message) => message.content)
              .toList();
          expect(results.first, contains('The user has approved'));
          expect(results.last, contains('rejected'));
          await leave(tester);
        }, variant: TargetPlatformVariant.only(TargetPlatform.android));

        testWidgets('what is said after reject has the AI try again', (
          tester,
        ) async {
          backend = QueueBackend([
            change({1: 'He ran.'}),
            change({1: 'Haruka ran.'}),
            mpa.ToolTurn(text: 'Done.'),
          ]);
          await request(tester);
          dictation.says = 'Reject. It was Haruka.';
          await hearOut(tester);
          dictation.dictation.finish();
          await settle(tester);
          await settle(tester);
          expect(
            backend.requests.last.last.content,
            contains('"It was Haruka."'),
          );
          await hearOut(tester);
          expect(speech.said, contains('Haruka ran.'));
          await press(tester, 'play');
          await settle(tester);
          await settle(tester);
          expect(speech.said.last, 'Changed.');
          await leave(tester);
        }, variant: TargetPlatformVariant.only(TargetPlatform.android));

        testWidgets('anything else changes nothing: it asks once more, and '
            'leaves it for the screen', (tester) async {
          backend = QueueBackend([
            change({1: 'He ran.'}),
            mpa.ToolTurn(text: 'Done.'),
          ]);
          await request(tester);
          dictation.says = 'Yes, I approve of him.';
          await hearOut(tester);
          dictation.dictation.finish();
          await settle(tester);
          expect(speech.said.last, 'Say “approve it” or “reject it”.');
          await hearOut(tester);
          expect(dictation.isOn, isTrue);
          // Nothing is said at all.
          dictation.says = '';
          await tester.pump(const Duration(seconds: 10));
          await settle(tester);
          expect(dictation.isOn, isFalse);
          expect(speech.said.last, 'The change waits on the screen.');
          expect(backend.requests, hasLength(1));
          await hearOut(tester);
          // It is still there, and a press goes on with the book as it was.
          expect(find.text('Approve'), findsOneWidget);
          await press(tester, 'play');
          await settle(tester);
          expect(speech.said.last, startsWith('Paragraph 1 of'));
          await leave(tester);
        }, variant: TargetPlatformVariant.only(TargetPlatform.android));

        testWidgets('a call or a tap on the card ends the asking', (
          tester,
        ) async {
          backend = QueueBackend([
            change({1: 'He ran.'}),
            mpa.ToolTurn(text: 'Done.'),
          ]);
          await request(tester);
          await hearOut(tester);
          await press(tester, 'pause');
          await settle(tester);
          expect(dictation.isOn, isFalse);
          expect(backend.requests, hasLength(1));
          expect(speech.said.last, 'Approve it, or reject it?');
          await tester.tap(find.text('Approve'));
          await settle(tester);
          expect(backend.requests, hasLength(2));
          expect(speech.said.last, 'Approve it, or reject it?');
          await leave(tester);
        }, variant: TargetPlatformVariant.only(TargetPlatform.android));

        testWidgets('many are left for the screen', (tester) async {
          backend = QueueBackend([
            change({
              for (final n in [1, 2, 3, 4]) n: 'He ran $n miles.',
            }, text: 'All of them are he.'),
          ]);
          await request(tester);
          await hearOut(tester);
          expect(
            speech.said.last,
            'There are 4 changes to look at on the screen.',
          );
          expect(speech.said, isNot(contains('He ran 1 miles.')));
          expect(dictation.isOn, isFalse);
          await leave(tester);
        }, variant: TargetPlatformVariant.only(TargetPlatform.android));

        testWidgets('works with the screen off', (tester) async {
          backend = QueueBackend([
            change({1: 'He ran.'}),
            mpa.ToolTurn(text: 'Done.'),
          ]);
          await read(tester);
          await press(tester, 'microphone', true);
          addTearDown(() => press(tester, 'microphone', false));
          await press(tester, 'pause');
          await settle(tester);
          turnScreen(tester, on: false);
          await press(tester, 'ask');
          await unseen(tester);
          await press(tester, 'play');
          await unseen(tester);
          for (var i = 0; i < 12 && shown('playing'); i++) {
            speech.speakNext();
            await unseen(tester);
          }
          expect(speech.said.last, 'Approve it, or reject it?');
          expect(dictation.isOn, isTrue);
          await press(tester, 'play');
          await unseen(tester);
          expect(speech.said.last, 'Changed.');
          turnScreen(tester, on: true);
          await settle(tester);
          await leave(tester);
        }, variant: TargetPlatformVariant.only(TargetPlatform.android));
      });

      testWidgets('two presses forget it', (tester) async {
        await read(tester);
        await press(tester, 'pause');
        await settle(tester);
        final said = speech.said.length;
        await press(tester, 'ask');
        await settle(tester);
        await press(tester, 'previous');
        await settle(tester);
        expect(dictation.isOn, isFalse);
        expect(find.byType(SelectionPanel), findsNothing);
        expect(speech.said.length, said);
        await leave(tester);
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));
    });

    testWidgets('the words of a question are over the bar as they are spoken', (
      tester,
    ) async {
      dictation.writesAlong = true;
      await read(tester);
      await tester.tap(ask);
      await settle(tester);
      expect(find.text('Ask your question, then tap again'), findsOneWidget);
      expect(find.byType(VoiceWaveform), findsOneWidget);
      dictation.sayAlong('Who is');
      await settle(tester);
      expect(find.text('Who is'), findsOneWidget);
      dictation.sayAlong('Who is that ${'very ' * 80}old man?');
      await settle(tester);
      // Of a long one the end is seen.
      final chip = tester.getRect(find.byType(DictationChip));
      final words = tester.getRect(find.textContaining('old man?'));
      expect(words.height, greaterThan(chip.height));
      expect(words.bottom, lessThan(chip.bottom));
      await tester.tap(ask);
      await settle(tester);
      expect(find.byType(VoiceWaveform), findsNothing);
      expect(backend.requests, hasLength(1));
      await tester.pump(const Duration(seconds: 10));
      await leave(tester);
    });

    testWidgets('without a model to ask it says so before recording', (
      tester,
    ) async {
      await read(tester, hasModel: false);
      await tester.tap(ask);
      await settle(tester);
      expect(dictation.isOn, isFalse);
      expect(find.text('Choose a model in Settings first.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await leave(tester);
    });

    testWidgets('is there once the speech model is downloaded, with the play '
        'button in the middle', (tester) async {
      await read(tester, downloaded: false);
      expect(ask, findsNothing);
      final bar = find.byType(ListeningBar);
      expect(tester.getCenter(play).dx, tester.getCenter(bar).dx);
      final container = ProviderScope.containerOf(tester.element(bar));
      (container.read(dictationFilesProvider.notifier) as FakeDictationFiles)
          .arrive();
      await tester.pump();
      expect(ask, findsOneWidget);
      expect(tester.getCenter(play).dx, tester.getCenter(bar).dx);
      // On a narrow phone too.
      tester.view.physicalSize = const Size(320, 640);
      await settle(tester);
      expect(tester.getCenter(play).dx, tester.getCenter(bar).dx);
      expect(tester.takeException(), isNull);
      await leave(tester);
    });
  });

  testWidgets('voices are tried and changed while the book waits', (
    tester,
  ) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    tester.view.physicalSize = const Size(400, 1000);
    await startReading(tester);
    await settle(tester);
    await tester.tap(find.byTooltip('Voice and speed'));
    await settle(tester);
    Finder inSheet(String tooltip) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byTooltip(tooltip),
    );
    // The voice's bar is here too, and works without closing the sheet.
    await tester.tap(inSheet('Pause'));
    await settle(tester);
    expect(speech.log.last, 'pause');
    await tester.tap(inSheet('Next sentence'));
    await settle(tester);
    expect(speech.said, ['Opening']);
    await tester.tap(inSheet('Previous sentence'));
    await settle(tester);
    await tester.tap(inSheet('Go on reading aloud'));
    await settle(tester);
    expect(speech.said, ['Opening', 'Opening']);
    await tester.tap(find.text('Try the voice'));
    await settle(tester);
    expect(speech.said.last, startsWith('The rain had stopped'));
    await tester.tap(find.text('Stop'));
    await settle(tester);

    final said = speech.said.length;
    await tester.drag(find.byType(Slider).last, const Offset(60, 0));
    await settle(tester);
    expect(find.text('Speed: 1.0'), findsNothing);
    expect(speech.said, hasLength(said));

    // Closed in the middle of a sample, the book is still where it was.
    await tester.tap(find.text('Try the voice'));
    await settle(tester);
    await tester.tapAt(const Offset(200, 20));
    await settle(tester);
    expect(find.byTooltip('Go on reading aloud'), findsOneWidget);
    await tester.tap(find.byTooltip('Voice and speed'));
    await settle(tester);
    await tester.tap(find.text('Try the voice'));
    await settle(tester);
    // Playing the book ends the sample.
    await tester.tap(inSheet('Go on reading aloud'));
    await settle(tester);
    expect(speech.said.last, 'Opening');
    expect(find.text('Try the voice'), findsOneWidget);
    await tester.tap(inSheet('Voice and speed'));
    await settle(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byTooltip('Pause'), findsOneWidget);
    await tester.tap(find.byTooltip('Voice and speed'));
    await settle(tester);
    await tester.tap(inSheet('Stop reading aloud'));
    await settle(tester);
    expect(play, findsNothing);
    await unmount(tester);
  });

  testWidgets('a voice of the device is found by what it sounds like', (
    tester,
  ) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    tester.view.physicalSize = const Size(400, 1000);
    await startReading(tester);
    await settle(tester);
    await tester.tap(find.byTooltip('Voice and speed'));
    await settle(tester);
    expect(find.text('Tilly, UK female'), findsOneWidget);
    final voices = find.byKey(const Key('listening-voice'));
    await tester.tap(voices);
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'wizard');
    await settle(tester);
    await tester.tap(find.text('Master Aldric, character'));
    await settle(tester);
    expect(speech.log.last, startsWith('read master-aldric'));
    expect(
      find.descendant(
        of: voices,
        matching: find.text('Master Aldric, character'),
      ),
      findsOneWidget,
    );
    await unmount(tester);
  });

  testWidgets('voices are narrowed down by tags, and favorites come first', (
    tester,
  ) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    tester.view.physicalSize = const Size(400, 1000);
    await tester.tap(listen);
    await settle(tester);
    await tester.tap(find.byTooltip('Voice and speed'));
    await settle(tester);
    final voices = find.byKey(const Key('listening-voice'));
    List<String> names() => [
      for (final text in tester.widgetList<Text>(
        find.descendant(
          of: find.byType(MenuItemButton),
          matching: find.byType(Text),
        ),
      ))
        if (text.maxLines == 1) text.data!,
    ];
    await tester.tap(voices);
    await settle(tester);
    expect(names(), [...names()]..sort());
    expect(find.text('Favorites'), findsNothing);

    await tester.tap(find.widgetWithText(FilterChip, 'UK'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilterChip, 'Male'));
    await settle(tester);
    expect(names(), isNotEmpty);
    expect(names(), everyElement(endsWith(', UK male')));
    // The other kind takes its place.
    await tester.tap(find.widgetWithText(FilterChip, 'Female'));
    await settle(tester);
    expect(names(), everyElement(endsWith(', UK female')));

    final tilly = find.widgetWithText(MenuItemButton, 'Tilly, UK female');
    await tester.ensureVisible(tilly);
    await tester.tap(
      find.descendant(of: tilly, matching: find.byIcon(Icons.star_border)),
    );
    await settle(tester);
    expect(names(), hasLength(greaterThan(1)), reason: 'the list stays open');
    await tester.tap(find.byTooltip('Close the list'));
    await settle(tester);
    expect(find.byType(MenuItemButton), findsNothing);
    await tester.tap(voices);
    await settle(tester);
    expect(names().first, 'Tilly, UK female');
    await tester.tap(find.widgetWithText(FilterChip, 'Favorites'));
    await settle(tester);
    expect(names(), ['Tilly, UK female']);
    await unmount(tester);
  });

  testWidgets('the voice list opens at the voice in use, with the tags it was '
      'left with', (tester) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    tester.view.physicalSize = const Size(400, 850);
    await tester.tap(listen);
    await settle(tester);
    await tester.tap(find.byTooltip('Voice and speed'));
    await settle(tester);
    final voices = find.byKey(const Key('listening-voice'));
    final tilly = find.widgetWithText(MenuItemButton, 'Tilly, UK female');

    void expectInView() {
      final row = tester.getRect(tilly);
      final list = tester.getRect(
        find
            .ancestor(of: tilly, matching: find.byType(SingleChildScrollView))
            .first,
      );
      expect(row.top, greaterThanOrEqualTo(list.top));
      expect(row.bottom, lessThanOrEqualTo(list.bottom));
    }

    Finder chip(String tag) => find.widgetWithText(FilterChip, tag);
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await settle(tester);
    }

    await tap(voices);
    expectInView();
    // Also once the list is narrowed, and all of it is back.
    await tap(chip('Female'));
    expectInView();
    await tap(chip('Female'));
    expectInView();

    await tap(chip('Female'));
    await tap(find.byTooltip('Close the list'));
    // Another sheet, later.
    Navigator.of(tester.element(voices)).pop();
    await settle(tester);
    await tap(find.byTooltip('Voice and speed'));
    await tap(voices);
    expect(tester.widget<FilterChip>(chip('Female')).selected, isTrue);
    expect(find.textContaining(', US male'), findsNothing);
    expectInView();
    await tap(find.byTooltip('Close the list'));
    await unmount(tester);
  });

  testWidgets('with touch locked the volume buttons still set the volume '
      'while the voice reads', (tester) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    final messenger = tester.binding.defaultBinaryMessenger;
    final held = <bool>[];
    messenger.setMockMethodCallHandler(VolumeKeys.channel, (call) async {
      if (call.method == 'setEnabled') held.add(call.arguments as bool);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(VolumeKeys.channel, null),
    );
    await pump(tester, db);
    await startReading(tester);
    await settle(tester);
    await tester.tap(find.byKey(const Key('reader-lock')));
    await settle(tester);
    expect(find.text('Touch is locked. Go back to unlock.'), findsOneWidget);
    expect(held.lastOrNull ?? false, isFalse);

    // Once it has ended they turn the pages.
    await speech.stop();
    await settle(tester);
    expect(held.last, isTrue);
    await tester.pump(const Duration(seconds: 10));
    await unmount(tester);
  });

  testWidgets('goes over to the next chapter and ends with the book', (
    tester,
  ) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    await startReading(tester);
    await settle(tester);
    while (!speech.said.last.startsWith('The second')) {
      speech.speakNext();
    }
    await settle(tester);
    expect(find.textContaining('The second chapter begins.'), findsOneWidget);
    speech.speakNext();
    await settle(tester);
    expect(find.text('That was the end of the book.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await unmount(tester);
  });

  group('the player of the phone', () {
    late List<MethodCall> sent;

    setUp(() {
      sent = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PhonePlayer.channel, (call) async {
            sent.add(call);
            return null;
          });
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PhonePlayer.channel, null),
    );

    Future<void> press(WidgetTester tester, String button, [Object? place]) =>
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          PhonePlayer.channel.name,
          PhonePlayer.channel.codec.encodeMethodCall(MethodCall(button, place)),
          (_) {},
        );

    Map<Object?, Object?> shown() =>
        sent.lastWhere((call) => call.method == 'show').arguments
            as Map<Object?, Object?>;

    testWidgets('shows the chapter while the book is read, and its buttons '
        'work', (tester) async {
      final db = (await tester.runAsync(readerDatabase))!;
      addTearDown(db.close);
      await pump(tester, db);
      await startReading(tester);
      await settle(tester);
      expect(shown(), {
        'title': 'Opening',
        'book': '本',
        'playing': true,
        'nextChapter': true,
        'at': 0,
        'length': isPositive,
        'moving': true,
        'asks': false,
        'asking': false,
      });
      final length = shown()['length']! as int;
      expect(sent.where((call) => call.method == 'cover'), hasLength(1));

      await press(tester, 'pause');
      expect(speech.log.last, 'pause');
      expect(shown()['playing'], isFalse);
      // Android asks again when headphones are pulled out.
      await press(tester, 'pause');
      expect(shown()['playing'], isFalse);
      await press(tester, 'play');
      expect(speech.log.last, 'resume');
      await press(tester, 'next');
      await settle(tester);
      expect(speech.said.last, startsWith('Paragraph 1 of'));
      await press(tester, 'seek', length ~/ 2);
      await settle(tester);
      expect(shown()['at'], closeTo(length / 2, length / 10));
      expect(shown()['length'], length);
      await press(tester, 'stop');
      await settle(tester);
      expect(sent.last.method, 'hide');
      await unmount(tester);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('goes on to another chapter with the screen off', (
      tester,
    ) async {
      final db = (await tester.runAsync(readerDatabase))!;
      addTearDown(db.close);
      await pump(tester, db);
      await startReading(tester);
      await settle(tester);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      // No frame is drawn from here on.
      await press(tester, 'nextChapter');
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.idle();
      }
      expect(speech.said.last, 'Second');
      expect(shown()['title'], 'Second');
      expect(shown()['nextChapter'], isFalse);

      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
      expect(find.textContaining('The second chapter begins.'), findsOneWidget);
      await unmount(tester);
      expect(sent.last.method, 'hide');
    });
  });

  group('with the screen off', () {
    /// The app out of view, where no frame is drawn, or back in it.
    void show(WidgetTester tester, bool shown) {
      const states = [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ];
      for (final state in shown ? states.reversed.skip(1) : states) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      if (shown) {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      }
    }

    Future<void> hearUntil(WidgetTester tester, String words) async {
      while (!speech.said.last.startsWith(words)) {
        speech.speakNext();
        await tester.idle();
      }
    }

    Future<void> start(WidgetTester tester) async {
      final db = (await tester.runAsync(readerDatabase))!;
      addTearDown(db.close);
      await pump(tester, db);
      await startReading(tester);
      await settle(tester);
      expect(onPage(1), findsOneWidget);
    }

    String saved(WidgetTester tester) => ProviderScope.containerOf(
      tester.element(find.byType(ReaderView)),
    ).read(sharedPreferencesProvider).getString('reader_position_book')!;

    testWidgets('the place goes along, and the page is there on coming '
        'back', (tester) async {
      await start(tester);
      final before = saved(tester);
      show(tester, false);
      await hearUntil(tester, 'Paragraph 20 of');
      // Android may end the app before it is seen again.
      expect(saved(tester), isNot(before));
      // Paused on the lock screen, nothing moves the page later on.
      speech.heard = 0.5;
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        PhonePlayer.channel.name,
        PhonePlayer.channel.codec.encodeMethodCall(const MethodCall('pause')),
        (_) {},
      );
      show(tester, true);
      await settle(tester);
      expect(onPage(20), findsOneWidget);
      expect(wayBack, findsNothing);
      await unmount(tester);
    });

    testWidgets('it reads on, and paused there it leaves the memory after a '
        'minute', (tester) async {
      await start(tester);
      show(tester, false);
      await tester.pump(const Duration(minutes: 5));
      expect(speech.log, isNot(contains('unload')));
      Future<void> press(String button) =>
          tester.binding.defaultBinaryMessenger.handlePlatformMessage(
            PhonePlayer.channel.name,
            PhonePlayer.channel.codec.encodeMethodCall(MethodCall(button)),
            (_) {},
          );
      Future<void> unseen() async {
        for (var i = 0; i < 5; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.idle();
        }
      }

      await press('pause');
      await tester.pump(const Duration(minutes: 1));
      await unseen();
      expect(speech.log, contains('unload'));
      speech.log.clear();
      await press('play');
      await unseen();
      expect(speech.log, contains('open'));
      show(tester, true);
      await settle(tester);
      expect(find.byTooltip('Pause'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('it goes on into a chapter that came in meanwhile', (
      tester,
    ) async {
      final db = (await tester.runAsync(readerDatabase))!;
      addTearDown(db.close);
      await pump(tester, db);
      await startReading(tester);
      await settle(tester);
      show(tester, false);

      /// The database answers in real time, and no frame is drawn.
      Future<void> work([VoidCallback? also]) async {
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(() {
            if (i == 0) also?.call();
            return Future<void>.delayed(const Duration(milliseconds: 10));
          });
          await tester.pump(const Duration(milliseconds: 10));
        }
      }

      await work();
      // Not waited for, as the reader has the database too.
      await work(
        () => unawaited(
          db.seedChapter('book', 2, [('三', 'The third one begins.')]),
        ),
      );
      // The voice is made far ahead here, so it gets to the second chapter's
      // end again.
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        PhonePlayer.channel.name,
        PhonePlayer.channel.codec.encodeMethodCall(
          const MethodCall('nextChapter'),
        ),
        (_) {},
      );
      await work();
      for (var i = 0; i < 6; i++) {
        if (speech.said.last.startsWith('The third one')) break;
        speech.speakNext();
        await work();
      }
      expect(speech.said.last, 'The third one begins.');
      show(tester, true);
      await settle(tester);
      expect(find.textContaining('The third one begins.'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('a voice that ended leaves the page where it ended', (
      tester,
    ) async {
      await start(tester);
      show(tester, false);
      await hearUntil(tester, 'The second');
      speech.speakNext();
      await tester.idle();
      show(tester, true);
      await settle(tester);
      expect(find.textContaining('The second chapter begins.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await unmount(tester);
    });
  });
}
