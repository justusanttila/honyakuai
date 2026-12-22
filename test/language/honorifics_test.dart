import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/language/book_languages.dart';
import 'package:honyakuai/core/language/honorifics.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/glossary/data/repositories/glossary_repository.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:honyakuai/features/projects/presentation/honorifics_dialog.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart';
import 'package:honyakuai/features/review/domain/passage_retranslator.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';
import 'package:honyakuai/features/translation/domain/session/translation_session.dart';

import '../helpers/texts.dart';

void main() {
  tearDown(() => Honorifics.byDefault = Honorifics.keep);

  LanguagePair dropping(String source, [String target = 'en']) =>
      LanguagePair.of(source, target).withHonorifics(Honorifics.drop);

  test('dropping them swaps the one rule in the translation prompt', () {
    final japanese = sessionSystemPromptFor(dropping('ja'));
    expect(japanese, isNot(contains('Preserve honorifics')));
    expect(japanese, contains('1. Honorifics: Do NOT keep'));
    expect(sessionSystemPromptFor(dropping('ja', 'de')), contains('German'));

    final korean = sessionSystemPromptFor(dropping('ko'));
    expect(korean, isNot(contains('keep -ssi')));
    expect(korean, contains('do NOT keep Korean honorifics'));

    // Fixing a line or a talk with the assistant goes by it too.
    for (final pair in [dropping('ja'), dropping('ko')]) {
      final rule = pair.source.dropHonorificsRule!;
      expect(PassageRetranslator.systemPromptFor(pair), contains(rule));
      expect(editorSystemPromptFor(pair), contains(rule));
    }

    // Other languages have none, whatever was chosen.
    expect(dropping('es'), LanguagePair.of('es', 'en'));
    expect(
      sessionSystemPromptFor(dropping('es')),
      sessionSystemPromptFor(LanguagePair.of('es', 'en')),
    );
  });

  test('a series goes by its own choice, or the one in Settings', () async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    final series = await db.projectsDao.createProject('Saga');
    await db.seedBook('b', projectId: series);
    final glossary = GlossaryRepository(database: db);
    Future<(bool, bool)> drops() async {
      final pair = await languagesOfBook(db, 'b', 'en');
      final entries = await glossary.fetchGlossary(projectId: series);
      // Without the built-in words the check for them has nothing to miss.
      final issues = TranslationChecks.run(
        textOf([('お兄さんが来た。', 'My big brother came.')]).paragraphs,
        glossary: entries,
        languages: pair,
      );
      return (pair.dropsHonorifics, issues.every((i) => i.code != 'glossary'));
    }

    expect(await drops(), (false, false));
    Honorifics.byDefault = Honorifics.drop;
    expect(await drops(), (true, true));
    await db.projectsDao.setHonorifics(series, 'keep');
    expect(await drops(), (false, false));
    Honorifics.byDefault = Honorifics.keep;
    await db.projectsDao.setHonorifics(series, 'drop');
    expect(await drops(), (true, true));

    // A book given a series of its own keeps to it.
    final book = (await db.booksDao.getBook('b'))!;
    final own = await ProjectLibrary(db).moveToNewSeries(book, 'Side story');
    expect((await db.projectsDao.getProject(own))!.honorifics, 'drop');
  });

  test('only a series with a Japanese or Korean book has the choice', () async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    for (final language in ['ja', 'ko', 'es', 'zh', 'und']) {
      await db.seedBook(language, language: language);
    }
    final shown = {
      for (final language in ['ja', 'ko', 'es', 'zh', 'und'])
        language: haveHonorifics([(await db.booksDao.getBook(language))!]),
    };
    // One not known yet is translated as Japanese.
    expect(shown, {
      'ja': true,
      'ko': true,
      'es': false,
      'zh': false,
      'und': true,
    });
  });
}
