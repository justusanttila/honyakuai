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
