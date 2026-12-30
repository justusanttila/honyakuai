import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/listening/domain/book_listening.dart';
import 'package:honyakuai/features/listening/domain/listening_settings.dart';
import 'package:honyakuai/features/listening/domain/listening_text.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';

import 'fake_speech.dart';

ReaderTextBlock line(String text, {bool untranslated = false}) =>
    ReaderTextBlock(StyledText.plain(text), untranslated: untranslated);

ReaderChapter chapter(int id, List<ReaderBlock> blocks) => ReaderChapter(
  key: 'c$id',
  number: id,
  title: 'Chapter $id',
  blocks: blocks,
);

void main() {
  final first = chapter(1, [
    line('Opening'),
    const ReaderSceneGap(),
    line('One came in. Two went out.'),
    line('Three stayed.'),
  ]);
  final second = chapter(2, [
    line('Four slept.'),
    line('五は起きた。', untranslated: true),
    line('Six left.'),
  ]);

  group('a chapter as one text', () {
    final text = ListeningText.of(first);

    test('finds the way back to the blocks', () {
      expect(text.text, 'Opening\nOne came in. Two went out.\nThree stayed.');
      expect(text.isComplete, isTrue);
      final two = text.text.indexOf('Two');
      expect(text.placeAt(two), (block: 2, offset: 13));
      expect(text.rangesOf(two, two + 13), [(block: 2, start: 13, end: 26)]);
    });

    test('starts at a sentence, not in the middle of one', () {
      final one = text.text.indexOf('One');
      final two = text.text.indexOf('Two');
      expect(text.sentenceAt(2, 5), one);
      // The top of a page: the sentence it begins with started before it.
      expect(text.sentenceFrom(2, 5), two);
      expect(text.sentenceFrom(1, 0), one);
      expect(text.sentenceFrom(3, 5), text.text.length);
    });

    test('ends where the translation does', () {
      final text = ListeningText.of(second);
      expect(text.text, 'Four slept.');
      expect(text.isComplete, isFalse);
    });
  });

  group('reading a book', () {
    late FakeSpeech speech;
    late BookListening listening;
    var settings = const ListeningSettings();
    final chapters = {'c1': first, 'c2': second};

    setUp(() {
      settings = const ListeningSettings();
      speech = FakeSpeech();
      listening = BookListening(
        output: speech,
        book: () => ReaderBook(title: 'Book', chapters: [first, second]),
        load: (listed) async => chapters[listed.key],
        settings: () => settings,
      );
    });

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 5));

    test('goes on into the next chapter, and says why it stops', () async {
      unawaited(listening.start((chapter: 'c1', block: 3, offset: 0)));
      expect(listening.status, ListeningStatus.preparing);
      await settle();
      expect(listening.status, ListeningStatus.playing);
      expect(listening.words!.chapter, 'c1');
      expect(listening.words!.ranges, [(block: 3, start: 0, end: 13)]);
      speech.speakNext();
      expect(speech.said, ['Three stayed.', 'Four slept.']);
      expect(listening.place, (chapter: 'c2', block: 0, offset: 0));
      speech.speakNext();
      await settle();
      expect(listening.status, ListeningStatus.off);
      expect(listening.message, 'What comes next is not translated yet.');
      listening.dispose();
    });

    test('says a word as it is written out by then', () async {
      var spellings = const {'One': 'wun'};
      listening = BookListening(
        output: speech,
        book: () => ReaderBook(title: 'Book', chapters: [first, second]),
        load: (listed) async => listed,
        settings: () => settings,
        spellings: () async => spellings,
      );
      unawaited(listening.start((chapter: 'c1', block: 2, offset: 0)));
      await settle();
      expect(speech.spellings, {'One': 'wun'});

      // Changed after a sample, the paused book goes on with it.
      unawaited(listening.tryVoice('One.'));
      await settle();
      await listening.endSample();
      spellings = const {'One': 'won'};
      listening.again();
      listening.resume();
      await settle();
      expect(speech.spellings, {'One': 'won'});
      expect(speech.said.last, 'One came in.');
      listening.dispose();
    });

    test('waits for a chapter that is on its way', () async {
      var stored = ReaderBook(title: 'Book', chapters: [first]);
      var shown = stored;
      var coming = 3;
      final asked = <ReaderChapter?>[];
      final third = chapter(2, [line('Four slept.')]);
      listening = BookListening(
        output: speech,
        book: () => shown,
        load: (listed) async => listed,
        settings: () => settings,
        renew: () async => shown = stored,
        waitForNext: (next) async {
          asked.add(next);
          // It comes in just as nothing is being done any more.
          if (--coming == 0) {
            stored = ReaderBook(title: 'Book', chapters: [first, third]);
          }
          return coming > 0;
        },
      );
      unawaited(listening.start((chapter: 'c1', block: 3, offset: 0)));
      await settle();
      speech.speakNext();
      await settle();
      expect(speech.said, ['Three stayed.', 'Four slept.']);
      expect(asked.take(3), [null, null, null]);
    });

    test('the place moves along the sentence', () async {
      unawaited(listening.start((chapter: 'c1', block: 2, offset: 14)));
      await settle();
      expect(listening.place!.offset, 13);
      speech.heard = 1;
      expect(listening.place!.offset, 25);
      listening.dispose();
    });

    test('goes a sentence back and on', () async {
      unawaited(listening.start((chapter: 'c1', block: 2, offset: 0)));
      await settle();
      // Pressed twice before the voice got to the first.
      listening
        ..next()
        ..next();
      await settle();
      expect(speech.said.last, 'Three stayed.');
      listening.previous();
      await settle();
      expect(speech.said.last, 'Two went out.');
      listening.dispose();
    });

    test('goes to the start of the chapter, then to the one before', () async {
      unawaited(listening.start((chapter: 'c1', block: 3, offset: 0)));
      await settle();
      expect(listening.hasNextChapter, isTrue);
      listening.nextChapter();
      expect(listening.chapter, 'c2');
      await settle();
      expect(speech.said.last, 'Four slept.');
      expect(listening.hasNextChapter, isFalse);
      listening.previousChapter();
      await settle();
      expect(listening.words!.chapter, 'c1');
      final start = speech.said.last;
      listening.next();
      await settle();
      expect(speech.said.last, isNot(start));
      listening.previousChapter();
      await settle();
      expect(speech.said.last, start);
      listening.dispose();
    });

    test('paused before the first word, it waits there', () async {
      unawaited(listening.start((chapter: 'c1', block: 3, offset: 0)));
      listening.pause();
      expect(listening.isGoing, isFalse);
      await settle();
      expect(listening.status, ListeningStatus.paused);
      expect(speech.log, contains('pause'));
      listening.toggle();
      expect(listening.status, ListeningStatus.playing);
      listening.dispose();
    });

    test('after a pause it starts the sentence again, or the one before when '
        'little of it was heard', () async {
      speech.seconds = 10;
      unawaited(listening.start((chapter: 'c1', block: 0, offset: 0)));
      await settle();
      speech.speakNext();
      Future<void> pauseAt(double heard) async {
        speech.heard = heard;
        listening
          ..pause()
          ..resume();
        await settle();
      }

      await pauseAt(0.5);
      expect(speech.said, ['Opening', 'One came in.', 'One came in.']);
      // Again at once: it was only just heard, so it goes no further back.
      await pauseAt(0.1);
      expect(speech.said.last, 'One came in.');
      speech.speakNext();
      await pauseAt(0.1);
      expect(speech.said.sublist(4), ['Two went out.', 'One came in.']);
      expect(speech.log, isNot(contains('resume')));

      settings = settings.copyWith(goesBack: false);
      await pauseAt(0.5);
      expect(speech.log.last, 'resume');
      expect(speech.said, hasLength(6));
      listening.dispose();
    });

    test('knows how far into the chapter it is, and goes to a place in '
        'it', () async {
      settings = const ListeningSettings(speed: 1.5);
      unawaited(listening.start((chapter: 'c1', block: 0, offset: 0)));
      expect(listening.progress, isNull);
      await settle();
      final (:at, :length) = listening.progress!;
      expect(at, Duration.zero);
      final letters =
          'Opening\nOne came in. Two went out.\nThree stayed.'.length;
      expect(length.inMilliseconds, closeTo(letters / 15 / 1.5 * 1000, 1));
      listening.seek(length * 0.6);
      await settle();
      expect(speech.said.last, 'Two went out.');
      expect(listening.progress!.length, length);
      expect(listening.progress!.at, greaterThan(length * 0.3));
      listening.seek(length);
      await settle();
      expect(speech.said.last, 'Three stayed.');
      listening.dispose();
    });

    group('after an edit', () {
      final edited = chapter(1, [
        line('The opening'),
        const ReaderSceneGap(),
        line('Ones came in. Two went out.'),
        line('Three stayed on.'),
      ]);
      String marked() {
        final range = listening.words!.ranges.single;
        final block = edited.blocks[range.block] as ReaderTextBlock;
        return block.text.plain.substring(range.start, range.end);
      }

      tearDown(() => chapters['c1'] = first);
      void edit() {
        chapters['c1'] = edited;
        listening.textChanged(edited);
      }

      test('paused, it still marks its own sentence and reads what is there '
          'now', () async {
        unawaited(listening.start((chapter: 'c1', block: 2, offset: 14)));
        await settle();
        listening.pause();
        edit();
        expect(marked(), 'Two went out.');
        listening.resume();
        await settle();
        speech.speakNext();
        await settle();
        expect(speech.said.last, 'Three stayed on.');
        expect(marked(), 'Three stayed on.');
      });

      test('it reads its sentence to the end, and the next as it is '
          'now', () async {
        unawaited(listening.start((chapter: 'c1', block: 2, offset: 14)));
        await settle();
        edit();
        expect(listening.status, ListeningStatus.playing);
        expect(marked(), 'Two went out.');
        expect(speech.log.where((it) => it == 'stop'), isEmpty);
        speech.speakNext();
        await settle();
        expect(listening.status, ListeningStatus.playing);
        expect(speech.said.last, 'Three stayed on.');
        expect(marked(), 'Three stayed on.');
      });

      test('the sentence that was edited is read again', () async {
        unawaited(listening.start((chapter: 'c1', block: 2, offset: 0)));
        await settle();
        listening.pause();
        edit();
        expect(marked(), 'Ones came in.');
        listening.resume();
        await settle();
        expect(speech.said.last, 'Ones came in.');
      });

      test('more that is translated behind it interrupts nothing', () async {
        unawaited(listening.start((chapter: 'c1', block: 2, offset: 0)));
        await settle();
        listening.textChanged(
          chapter(1, [...first.blocks, line('Four came late.')]),
        );
        speech.speakNext();
        await settle();
        expect(speech.said, ['One came in.', 'Two went out.']);
        expect(speech.log.where((it) => it == 'stop'), isEmpty);
      });
    });

    test('goes back to where sentences read together began', () async {
      speech.together = true;
      unawaited(listening.start((chapter: 'c1', block: 2, offset: 0)));
      await settle();
      speech.speakNext();
      expect(speech.said, ['One came in. Two went out.', 'Three stayed.']);
      listening.previous();
      await settle();
      expect(speech.said.last, 'One came in. Two went out.');
      listening.dispose();
    });

    test('audio that was still in memory does not count as fast', () async {
      speech.madeIn = Duration.zero;
      unawaited(listening.start((chapter: 'c1', block: 2, offset: 0)));
      await settle();
      expect(listening.pace, isNull);
      listening.dispose();
    });

    test('another speed reads the sentence again', () async {
      unawaited(listening.start((chapter: 'c1', block: 0, offset: 0)));
      await settle();
      speech.speakNext();
      settings = const ListeningSettings(voice: 'bf_emma', speed: 1.2);
      listening.again();
      await settle();
      expect(speech.said, ['Opening', 'One came in.', 'One came in.']);
      expect(speech.log.last, startsWith('read bf_emma 1.2'));
      expect(listening.pace, 2);
      listening.dispose();
    });

    test('paused, another voice is only heard once it goes on', () async {
      unawaited(listening.start((chapter: 'c1', block: 2, offset: 0)));
      await settle();
      listening.pause();
      settings = const ListeningSettings(voice: 'bf_emma', goesBack: false);
      listening.again();
      await settle();
      expect(listening.status, ListeningStatus.paused);
      expect(speech.said, ['One came in.']);
      listening.resume();
      await settle();
      expect(speech.said, ['One came in.', 'One came in.']);
      expect(speech.log.last, startsWith('read bf_emma'));
      listening.dispose();
    });

    test('the book waits where it was while a voice is tried', () async {
      unawaited(listening.start((chapter: 'c1', block: 2, offset: 0)));
      await settle();
      unawaited(listening.tryVoice('A bell rang.'));
      await settle();
      expect(speech.said.last, 'A bell rang.');
      expect(listening.isTrying, isTrue);
      expect(listening.words, isNull);
      // Another one, before the first is over.
      unawaited(listening.tryVoice('It rang again.'));
      await settle();
      speech.speakNext();
      await settle();
      expect(listening.isTrying, isFalse);
      expect(listening.status, ListeningStatus.paused);
      expect(listening.place, (chapter: 'c1', block: 2, offset: 0));
      listening.resume();
      await settle();
      expect(speech.said.last, 'One came in.');

      unawaited(listening.tryVoice('A bell rang.'));
      await settle();
      await listening.stop();
      expect(listening.isOn, isFalse);
      // Without a book there is nothing to go back to.
      unawaited(listening.tryVoice('A bell rang.'));
      await settle();
      await listening.endSample();
      expect(listening.isOn, isFalse);
      listening.dispose();
    });

    test('the book goes on after a text read in between, and only then if it '
        'was being read', () async {
      unawaited(listening.start((chapter: 'c1', block: 2, offset: 0)));
      await settle();
      unawaited(listening.readAside('a', 'A bell is a sign.'));
      await settle();
      expect(speech.said.last, 'A bell is a sign.');
      expect(speech.log.last, endsWith('lower'));
      expect(listening.aside, 'a');
      expect(listening.words, isNull);
      // Another one, before the first is over.
      unawaited(listening.readAside('b', 'So is a horn.'));
      await settle();
      expect(listening.aside, 'b');
      speech.speakNext();
      await settle();
      expect(listening.aside, isNull);
      expect(listening.status, ListeningStatus.playing);
      expect(speech.said.last, 'One came in.');
      expect(speech.log.last, isNot(endsWith('lower')));

      // Ended early it goes on too.
      unawaited(listening.readAside('a', 'A bell is a sign.'));
      await settle();
      await listening.endAside();
      await settle();
      expect(listening.status, ListeningStatus.playing);
      expect(speech.said.last, 'One came in.');

      // Not when the text in between was paused.
      unawaited(listening.readAside('a', 'A bell is a sign.'));
      await settle();
      listening.pause();
      await listening.endAside();
      await settle();
      expect(listening.status, ListeningStatus.paused);
      expect(listening.place, (chapter: 'c1', block: 2, offset: 0));

      // Nor when the book was paused before.
      unawaited(listening.readAside('a', 'A bell is a sign.'));
      await settle();
      speech.speakNext();
      await settle();
      expect(listening.status, ListeningStatus.paused);
      expect(speech.said.last, 'A bell is a sign.');
      listening.resume();
      await settle();
      expect(speech.said.last, 'One came in.');
      await listening.stop();
      await listening.readAside('a', 'A bell is a sign.');
      expect(listening.isOn, isFalse);
      listening.dispose();
    });

    test(
      'the book stays paused when a text in between can not be read',
      () async {
        unawaited(listening.start((chapter: 'c1', block: 2, offset: 0)));
        await settle();
        speech.openError = StateError('gone');
        await listening.readAside('a', 'A bell is a sign.');
        await settle();
        expect(listening.status, ListeningStatus.paused);
        expect(listening.failed, isTrue);
        expect(listening.place, (chapter: 'c1', block: 2, offset: 0));
        listening.dispose();
      },
    );

    test('a voice tried before the first word is there keeps the place, and '
        'the buttons know it', () async {
      final loading = speech.opening = Completer();
      unawaited(listening.start((chapter: 'c1', block: 2, offset: 0)));
      await settle();
      expect(listening.status, ListeningStatus.preparing);
      expect(listening.words!.ranges.single, (block: 2, start: 0, end: 12));
      listening.next();
      expect(listening.words!.ranges.single.start, 13);
      unawaited(listening.tryVoice('A bell rang.'));
      loading.complete();
      await settle();
      expect(speech.said, ['A bell rang.']);
      speech.speakNext();
      await settle();
      expect(listening.status, ListeningStatus.paused);
      expect(listening.place, (chapter: 'c1', block: 2, offset: 13));
      listening.dispose();
    });

    test('moved while a sample is paused, the book stays there', () async {
      unawaited(listening.start((chapter: 'c1', block: 2, offset: 0)));
      await settle();
      unawaited(listening.tryVoice('A bell rang.'));
      await settle();
      listening.pause();
      await listening.waitAt((chapter: 'c1', block: 3, offset: 0));
      expect(listening.isTrying, isFalse);
      await listening.endSample();
      expect(listening.status, ListeningStatus.paused);
      expect(listening.place, (chapter: 'c1', block: 3, offset: 0));
      listening.dispose();
    });

    /// Lets [time] go by, and what ends then come to its end.
    Future<void> wait(WidgetTester tester, [Duration? time]) async {
      await tester.pump(time);
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(settle);
        await tester.pump();
      }
    }

    testWidgets('the voices leave the memory when they are turned off', (
      tester,
    ) async {
      unawaited(listening.start((chapter: 'c1', block: 0, offset: 0)));
      await wait(tester, const Duration(hours: 1));
      expect(speech.log, isNot(contains('unload')), reason: 'it reads');
      unawaited(listening.stop());
      await wait(tester);
      expect(speech.log.last, 'unload');
      await wait(tester, const Duration(hours: 1));
      expect(speech.log.where((what) => what == 'unload'), hasLength(1));
      listening.dispose();
    });

    testWidgets(
      'paused for a minute, it frees the voices and keeps the place',
      (tester) async {
        unawaited(listening.start((chapter: 'c1', block: 2, offset: 0)));
        await wait(tester);
        speech.speakNext();
        speech.heard = 1;
        final heard = speech.said.last;
        listening.pause();
        await wait(tester, const Duration(seconds: 59));
        expect(speech.log, isNot(contains('unload')));
        final marked = listening.words!.ranges;
        await wait(tester, const Duration(seconds: 1));
        expect(speech.log.last, 'unload');
        expect(listening.status, ListeningStatus.paused);
        expect(listening.words!.ranges, marked);

        speech.log.clear();
        listening.resume();
        await wait(tester);
        expect(speech.log, contains('open'));
        expect(listening.status, ListeningStatus.playing);
        expect(speech.said.last, anyOf(heard, 'One came in.'));
        listening.dispose();
      },
    );

    testWidgets('a voice that was only tried is freed too', (tester) async {
      unawaited(listening.tryVoice('A sample.'));
      await wait(tester);
      listening.pause();
      await wait(tester, const Duration(minutes: 1));
      expect(speech.log.last, 'unload');
      expect(listening.isOn, isFalse);
      listening.dispose();
    });

    test('gets ready without a sound, and moves without one', () async {
      await listening.getReady((chapter: 'c1', block: 0, offset: 0));
      await settle();
      expect(listening.status, ListeningStatus.paused);
      expect(listening.words!.ranges.single.block, 0);
      listening.next();
      listening.next();
      expect(listening.words!.ranges, [(block: 2, start: 13, end: 26)]);
      listening.previous();
      expect(listening.words!.ranges.single, (block: 2, start: 0, end: 12));
      await listening.waitAt((chapter: 'c1', block: 3, offset: 0));
      expect(listening.words!.ranges.single.block, 3);
      // Past the last sentence the next chapter follows.
      listening.next();
      await settle();
      expect(listening.words!.chapter, 'c2');
      expect(speech.said, isEmpty);
      listening.resume();
      await settle();
      expect(speech.said, ['Four slept.']);
      listening.dispose();
    });

    test('pressed while the voice loads, play begins once it has', () async {
      final ready = listening.getReady((chapter: 'c1', block: 0, offset: 0));
      expect(listening.isGoing, isFalse);
      listening.toggle();
      expect(listening.isGoing, isTrue);
      await ready;
      await settle();
      expect(speech.said, ['Opening']);
      listening.dispose();
    });

    test('stopping while the voices load leaves it off', () async {
      final started = listening.start((chapter: 'c1', block: 0, offset: 0));
      await listening.stop();
      await started;
      await settle();
      expect(listening.status, ListeningStatus.off);
      expect(speech.said, isEmpty);
      listening.dispose();
    });

    test('says what went wrong', () async {
      speech.openError = 'no memory';
      await listening.start((chapter: 'c1', block: 0, offset: 0));
      expect(listening.status, ListeningStatus.off);
      expect(listening.failed, isTrue);
      expect(listening.message, contains('no memory'));
      listening.dispose();
    });
  });
}
