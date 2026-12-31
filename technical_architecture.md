# Technical Architecture

How HonyakuAI is put together: where each part lives and how a book gets
from a Japanese file to English you can review, read and export.
For what the app does and how to build it, see [README.md](README.md).

## 1. Runtime stack

- **UI**: Flutter (Material 3), on Android, iOS, Windows, macOS and Linux.
- **State**: Riverpod (`flutter_riverpod` / `hooks_riverpod`) with Hooks.
- **Persistence**: Drift over SQLite (`AppDatabase`, schema version 36),
  SharedPreferences for settings, `flutter_secure_storage` for API keys.
- **Model calls**: the [`multi_provider_ai`](https://github.com/justusanttila/multi_provider_ai)
  package (provider-neutral chat, streaming, tool use, prompt caching),
  plus Dio for model lists and web novel downloads.
- **Chat surfaces**: the [`conversation_ui`](https://github.com/justusanttila/conversation_ui)
  package (editing assistant, library chat).
- **Books**: `epubx` and `archive` for EPUB, `pdfium_dart` for PDF (PDFium
  is downloaded when the app is built; 0.4.4 and later need `archive` 4,
  which `epubx` can't use), `html` for HTML parsing.
- **Phones**: `flutter_foreground_task` and `flutter_local_notifications`
  for background runs.
- **Sync**: [`drift_row_sync`](https://github.com/justusanttila/drift_row_sync)
  (rows), [`encrypted_sync`](https://github.com/justusanttila/encrypted_sync)
  (account, keys, sealing) and `supabase_flutter`, as ChapterAI uses them,
  against the anttila.dev cloud ([`anttila_supabase`](https://github.com/justusanttila/anttila_supabase),
  schema `honyakuai`) (section 12).

The private packages are git dependencies, each pinned to a commit in
`pubspec.yaml`, so a push to a package can't change a build of this app and
an old build can be made again. For local work a `pubspec_overrides.yaml`
(never committed) points them at `../` checkouts, whatever they hold; CI and
the builds do the same through `.github/actions/setup`, after checking each
package out at its pinned commit. Taking a newer package means moving its
pin in a commit of its own; `tool/bump_packages.sh` moves every pin (or the
named ones) to the package's `main`.

## 2. Module layout

```
lib/
  main.dart            bootstrap, background work wiring, MaterialApp
  core/
    language/          languages list, LanguageProfile/LanguagePair,
                       script-aware text helpers, LanguageDetector
    database/          AppDatabase, tables, DAOs, migrations, seed
    platform/          volume_keys.dart (Android volume buttons)
    providers/         settings, database, AI service, project, orchestrator
    utils/             book ids, safe file names, phone file handling
  features/
    ai/                AIService over multi_provider_ai, FakeAI
    epub/              EPUB parsing, XHTML and EPUB building
    input/             input formats (EPUB, PDF, text, web novel HTML) and web novel
                       importers + the novel search agent (input/domain/syosetu)
    books/             the library (home), book pages, web novel details
                       (synopsis, tags, chapter total) and book navigation
    follow/            followed web novels: checking the sites, the count of
                       new chapters, loading them, the background check
    library_chat/      what the library chat can read and propose
    translation_file/  the .honyaku file: writing, reading, merging
    paragraphs/        the book's text by paragraph: reading it, saving a
                       request's answer, moving older books to it
    translation/       orchestration, long-context session, checks, queue,
                       the book's Translate/Review screen and Translate tab
    summaries/         what happens in each chapter: how it is asked for and
                       read, making missing ones, the list in Review
    review/            checks, review repository, editing
                       assistant, passage retranslation, the Review tab
    reader/            reader book model, paginator, the full screen reader
    glossary/          glossary model, YAML import/export, editor
    projects/          projects (series) and their books
    settings/          Settings screen, backup and restore
  services/            logging (and the on-disk log), background work,
                       finished notices, HTTP helper, glossary matcher
```

## 3. Data model

`AppDatabase` (lib/core/database) holds these tables:

| Table | What it holds |
| --- | --- |
| `projects` | One per series (the UI says "series"; code says project). Its books share a glossary no other series sees. |
| `books` | Title, author, translated title/author, the file while it still has to be read, `projectId`, `inputStyle` (`epub` or the web novel format), and the book page's details: `synopsis`, `tags` (JSON), their English versions, `totalChapters` on the site, `storyStatus`, `coverUrl`, `detailsUpdatedAt`. `followedAt` and `seenChapters` (schema 30) say it is followed and how many chapters the reader has seen listed; both sync. `chaptersRead` (schema 32) is how many chapters lie before the reader's place (with the open one, on its last page): the reader writes it as the place moves, by a jump too, and it goes down again when the reader goes back. |
| `chapters` | Original and translated title, the file in the EPUB, picture refs, the page on the site, `site_number` (schema 30; the chapter's number there when neither its page nor its place says it, see `siteNumberOf`), `paragraph_count` (how many lines the original has, also when this device holds only some). |
| `paragraphs` | The text: one row per line of the original (`position`, `source` as Markdown, `gap_before` for a break between scenes) with its `translation` beside it. `joined` says the line goes on with the paragraph above. |
| `paragraph_notes` | What was noted about a paragraph: what the checks found, the assistant's and the reader's notes, ignored warnings. |
| `translation_edits` | The latest changes with the text from before them, so undo survives a restart. Never synced. |
| `glossary_entries` | Term, preferred English, reading, gender, notes, aliases, `projectId` (null for the built-in honorifics every project uses). |
| `bookmarks` | A paragraph marked in the reader, by its row, so it holds when the chapter is translated again. |
| `summary_lines` | What happens in a chapter, a line on the paragraph it is about (schema 29). `outdated` marks one whose text was edited by hand since. |
| `word_readings` | How a word the voice says wrong is said, one per word and series (schema 34): `respelling` is what the user wrote. `symbols` is left from an earlier voice and empty in new ones. Synced with the library. |
| `common_readings` | The same for every book, one per word (schema 35). Synced with the library. |
| `favorite_voices` | The voices that come first in the voice lists (schema 36). Synced with the library. Voices the user added from a file aren't here: they are on one device, and so are their stars (`ListeningSettings.favorites`). |
| `copied_voices` | The voices copied from recordings (schema 38): name, the model that reads with it, and what was heard, at most 0.3 MB, from which each device makes the voice's file of about 7 MB. Synced with the library. |
| `ai_sessions` | Stored model conversations per book: the long translation session (`translator`) and the editing assistant (`editor`). |
| `book_images` | The pictures a book carries (an EPUB's images, keyed by their path in the book, and a web novel's illustrations, keyed by their https address): book, path, SHA-256, media type, size. The bytes are files named by the hash in the support folder's `book_images` (`BookImageStore`, books/data/book_image_store.dart). `books.imagesStoredAt` says they were copied. |

Rules worth knowing:

- **There is one original of a book, in the database.** Adding a file
  (`ProjectController.addFileTo`) stores its chapters, paragraphs and an
  EPUB's or a PDF's pictures right away (`BookStructure`,
  books/domain/book_structure.dart), and web novel imports write their
  chapters there directly. Everything else works from the database.
  `books.epub_path` is set only while a file still has to be read; a
  stored book is opened by a stand-in that names it (`missingFilePath`).
  The user's own file is left alone. The app's copies (a phone's picked
  files, the files older versions made of web novels) are deleted once no
  library on the device needs them (`OwnBookFiles`). For books from older
  versions, `bookFilesCleanupProvider` first stores what only the file
  has: pictures, cover, site pages and numbers, scene breaks, and Japanese
  that sync left out.

- **Paragraphs are the unit of everything stored.** Batches exist only
  while a run is on, as what one request asks for. A row is always one
  line of the original, so a paragraph's number is its line's and never
  changes: two lines joined into one paragraph stay two rows (the second
  `joined`, its translation empty), and a line that needs two paragraphs
  in the translation has a line break in it. People and tools name a
  paragraph `c12.3`: chapter 12, line 3 (`ChapterText.aliasFor`).
- `ChapterText` (paragraphs/domain/chapter_text.dart) is a chapter as
  everything reads it: paragraphs with the lines joined to them. Read it
  with `AppDatabase.chapterText` / `chapterTexts` (paragraphs/data).
  A novel can have thousands of chapters, so nothing that stays open holds
  or watches all their text: work over the book takes a part at a time
  (`chapterTextsInTurn`), and words are found by the database
  (`findParagraphs`, paragraphs/data/paragraph_search.dart), with the text
  looked at in Dart only where readings, joined lines or letters beyond
  ASCII leave it open. Only a whole export and a translation file read it
  all. The streams of chapter counts rest between two looks at a book of
  more than 500 chapters (`ParagraphsDao._watchBook`).
- Pictures are paragraphs too (`{{IMG:n}}`, a place in the chapter's
  `image_refs`), and a page that is only a picture is a chapter of one
  paragraph. They are never sent to the model: a picture gets itself as
  its translation when the request around it is saved (`saveRequest`).
- Readings printed over words are kept in the source as `{野中|のなか}`
  (`Furigana`, core/text/furigana.dart). Search, the glossary and the
  checks read the text without them; the model gets them (a plain reading
  once per chapter, `Furigana.forModel`). The reader leaves them out.
- A chapter is translated when every paragraph is; the book details
  (title, author, chapter titles, synopsis, tags) are when
  `TranslationRepository.bookDetailsTranslated` finds nothing left.
- `chapters.suggested_title` is a better title the model has for a chapter
  it finished (`TranslationRequest.titleQuestion`, answered in
  `better_titles`), kept only beside a title the user chose
  (`title_by_hand`, schema 33); any other is replaced at once. Titles of
  chapters translated before schema 33 count as chosen. Setting any
  title clears it (`ChaptersDao.updateTranslatedTitle`).
- `projects.honorifics` is a series' choice to keep or drop them; null goes
  by Settings (`Honorifics`, core/language/honorifics.dart).
  `languagesOfBook` puts it on the `LanguagePair`, which the prompts, the
  glossary and the checks read.
- A book that gains chapters (a web novel loaded in parts) keeps the ones
  it has: `TranslationRepository.saveChaptersBulk` stores only those whose
  index is new.
- **Books from before schema 27** kept their text in batches with HTML.
  The upgrade (paragraphs/data/batch_upgrade.dart, `convertBatches`)
  turns them into paragraphs, keeps a copy of the database from before it,
  and notes the books whose warnings came from older rules
  (`unchecked_books`); `upgradeRecheckProvider` checks those again in the
  background, once. Raising `TranslationChecks.rulesVersion` has every
  translated book checked again the same way.
- Raw SQL that writes to a table must name it (`updates:` or
  `notifyUpdates`), or the lists on screen don't hear of it.
- A book id names the book, not its file, so the same book has the same
  id on every device (core/utils/book_id.dart): a web novel is its site
  and code (`syosetu-n9669bk`, `kakuyomu-<work id>`), a book file a hash
  of its bytes (`file-<32 hex>`), so a copy of the same EPUB opens the
  same book. New books get theirs from `newBookIdForPath`; the open book
  is still found by its path through `bookIdForPath`, which reads
  `BookPaths` (filled from the books table at start). Books stored before
  this had a hash of their path (digits only); `upgradeBookIds`
  (core/database/book_id_upgrade.dart) moves them, with their chapters,
  chats, reader place and queue items, on the first start.
- Every new book gets a series of its own unless the import names one
  (`ProjectLibrary.addInNewSeries`; the Import screen's "Add to" picker,
  `SeriesPicker`). A web novel's series is named after the novel, a book
  file's after the file. A series of one book follows the book's title
  (stored title, then English title) as long as its name still matches,
  so renaming it by hand stops that (`BooksDao._renameSeriesAfter`). A
  book imported again stays in its series. "Move to a new series" on a
  book page copies the old series' glossary into the new one.
  A series card's "Give each book its own series…"
  (`ProjectLibrary.splitSeries`) does that for every book but the first,
  for series made before imports got series of their own; "My books" is
  then named after the book it keeps.
- **Shelves** (schema 25): `shelves` (name, position) and `shelf_series`
  (shelf, series). A shelf holds series, like a tag: a series can be on
  several, and a series of one book is that book. `ShelvesDao`; deleting
  a series takes it off its shelves, "Move to a new series" keeps the
  book on the old series' shelves (`copyShelves`). The library shows one
  shelf at a time (prefs `library_shelf`, `libraryShelfProvider`), or
  all of them as sections that fold (`libraryByShelfProvider`,
  `foldedShelvesProvider`, `shelfSections` in books/domain/shelves.dart).
- **Read as is** (`books.readAsIs`, schema 25): the book is read in its
  own language, untranslated. It is stored exactly like any book, so
  translating later is one tap ("Translate this book" on the book page
  clears the flag) and nothing is imported again. Set by the Import
  screen's "Just read it, without translating" switch, by the book
  menu's "Read without translating" / "Read the translation", and
  automatically for a new book whose detected language is the
  translation language (`ProjectController.addFileTo`).
- Glossary reads and writes always take a project id. A project holds a
  term once.
- An edit gives the text it was made against (`expectedBefore`); when a
  paragraph has changed since, it is refused (`StaleEditException`).

Files outside the database: kept pictures (`book_images`, by hash, in
the support folder), the pages of a web novel import until its chapters are
stored (`Documents/HonyakuAI/syosetu`; those of one the app was closed in
the middle of stay 30 days) live under the documents folder;
the database, the library chats beside it (`library_chats`), the app log (`logs/honyakuai.log`) and reader data live in
the app support folder.

## 4. Screens and navigation

Screens stack as **Library → book page → the book's Translate / Review
screen**, with the reader opened over a book page or the Translate /
Review screen. `BookRoutes` (books/presentation/book_navigation.dart)
opens each of them from anywhere (the bottom run bar, the queue, imports,
the reader's Review button) and keeps that order: a screen of the same
book already on the stack is gone back to, and another book's screens are
closed first. Opening any of them makes the book the open book
(`ProjectController.showBook`), so its series is the open project.

- **Library** (`LibraryScreen`, the home): Import and Library chat, the
  running imports, the book opened last with Continue reading, a row of
  shelves (`ShelfBar` in books/presentation/shelves_ui.dart: All, each
  shelf with its count, + Shelf; long press renames, moves or deletes
  one), then each series on the shown shelf as a card with its books
  (cover, title, translated of total, a progress bar; "Read as is" for a
  book read untranslated) and a menu (Shelves…, Glossary, Rename,
  Delete). A series of one
  book shows as that book, with the series menu on its row; there
  "Edit title…" renames the book and its series together. Counts come
  from one grouped query (`ParagraphsDao`).
- **Book page** (`BookScreen`): cover (Kakuyomu gives one), title,
  original title, author, site and status, a bar for the
  chapters read, out of all the novel has (`ReadProgress`, which the
  library's rows, covers and last read card show too; the bars for
  translated and loaded are `TranslationProgressCard`, at the top of the
  Translate tab), Start/Continue reading with the chapter the
  reader was left at, one Translate button (opens the Translate /
  Review / Assistant screen), the whole synopsis and tags (English once translated,
  with a switch back to the Japanese), and a menu (Check
  for new chapters, which says what it found, Open original page, and
  Ask in the library chat, Export and
  Book settings: `BookSettingsScreen`, a page with title, cover, language,
  honorifics, series, shelves and Read without translating, and Remove download and Delete at the bottom). Opening it stores the chapters of a book never
  opened before, and looks a web novel's details up again when they are
  more than 6 hours old (`BookDetailsService.refresh`).
- **Translate / Review / Assistant** (`TranslationScreen`): the book's
  title in the app bar (tap for the full title and Edit title), buttons
  for the glossary and Settings, and three text-only tabs:
  1. **Translate**: chapter selection, the token estimate,
     progress,
     the queue line (`TranslationQueueLine`: waiting count, Resume, Show
     queue) and the run report.
  2. **Review**: `ReviewView`, the list of chapters plus the open chapter
     with its notes. A bar over both (`_NotesBar`) counts the passages
     flagged while reading and has the arrows through every paragraph with
     a note. Chapters go by their translated titles, the original where none.
     Translate there starts a normal run for the chapter, or queues it
     (`TranslationQueueController.translateNow`). Every run writes Undo
     for the chapters that had a translation (`rememberTranslated`).
  3. **Assistant**: the editing assistant (`EditorChatPanel`). Asking the
     assistant from Review (`showAssistant`) switches to this tab, or
     opens its pane beside the others on a wide window.

On windows of 840 px or more the tabs sit after the title instead of
under it. From 1000 px the views show side by side instead of as tabs
(widgets/work_panes.dart): the tabs become toggles (`WorkPaneTabs`) that
open a view beside the others or close it, the open views are kept
oldest first in `openPanesProvider` (prefs `open_panes`), and
`fittingPanes` shows the newest ones that fit their minimum widths
(`paneMinWidths`), so the oldest gives way when a newer one has no room.
Between 600 and 1000 px of its own width the Translate view pins its run
panel under the chapter list.

## Desktop layouts

- **Library** (≥ 1000 px, `librarySplits`): the list stays on the left and
  the book page or the library chat shows on the right
  (`libraryPaneProvider`, books/presentation/library_layout.dart).
  `BookRoutes` and `findAndImportNovel` go there instead of pushing pages
  while `LibrarySplit.on`; narrowing the window opens the shown book as
  a page. The book page puts its read and Translate buttons side by side
  from 520 px.
- **Reader**: from 1000 px, in a window wider than tall, two pages show
  side by side (`twoPageMinWidth`, `_per` in reader_view.dart: each page
  view item is a spread starting at an even page of the chapter). On
  Windows, Linux and macOS arrows show at the page's sides on mouse hover.
- **Queue**: on windows ≥ 1000 px `showTranslationQueue` toggles the
  queue at the window's right side (`QueueDockHost` around the navigator
  in `MaterialApp.builder`, `queueDockedProvider`); it stays across pages
  until closed and steps aside in the reader.
- **Library chat** ≥ 900 px keeps the saved chats open on the right
  (prefs `saved_searches_docked`).
- **Settings** keep to a 760 px column (`settingsMaxWidth`), in two tabs:
  AI (provider and model, translation options with the Sampling page,
  context, the library chat) and App & Data (appearance, background, the
  account card, Backup & Restore, Delete & Reset). The update check is in
  the About dialog (`UpdateTile`).
- **Dividers**: the line beside the library list and the lines between
  side-by-side views drag (`ResizableSplit` in
  core/presentation/resizable_split.dart, `WorkPanes` handles). A raw
  `Listener` moves them and only that widget rebuilds while dragging; the
  width is saved once on release (prefs `library_list_width`,
  `pane_widths` as per-view weights, never below a view's minimum).
- **Window** (core/platform/window_state.dart, after Slugger): size,
  place and maximised state are kept in prefs and restored before the
  first frame; F11 toggles full screen; Windows has a 400 × 560 minimum
  (`WM_GETMINMAXINFO` in win32_window.cpp). `AppScrollBehavior` gives
  mouse drags and trackpads desktop scrolling.
- **Search**: the Library top bar has a search icon on every screen size.
- **Keyboard**: Ctrl+1/2/3 toggle Translate/Review/Assistant (switch
  tabs when narrow), Ctrl+F searches the library (`filterLibrary`), J/K
  step through Review notes while no text field has focus.
- **Mouse**: Shift+click on chapter rows chooses a range from the last
  clicked row; right clicks open menus on chapter rows, library books and
  series headings, and Review translations (`showMenuAt`).
- **Drops**: a book file dropped on the window (`BookFileDropHost`,
  desktop_drop) opens Import on Book file with it chosen.
- **Covers**: the library's sort menu has Show covers (prefs
  `library_covers`): one-book series flow as a grid of `_BookTile`s, a
  series of several keeps its heading over its own covers.

Each tab is kept alive (`_KeepAlive` in translation_screen.dart), so
switching tabs keeps scroll positions and does not rebuild or reload a
tab.

The Translate tab's chapter list is a lazy sliver
(`ChapterSelectionWidget` returns a sliver inside a `CustomScrollView`), so
only rows on screen are built. It comes from one query
(`ParagraphsDao.watchCounts`: titles, sizes and how much is translated,
no text), so a
book with a thousand chapters stays quick. Rows come in pages of 50
(`chapterListPages`, with a `_PageBar` above and below); the list opens
on the page of the first untranslated chapter, and "From–to…"
(`untranslatedChaptersBetween`) selects the untranslated
chapters from a chapter on, for skipping ones read elsewhere. Pages are
named by the titles they run from and to (`pageTitleRange`), not by
counting, since titles carry numbers of their own (side stories, a
prologue); the From–to dialog shows the title it starts at.
Rows are full width with their edit/reset buttons inside. Above the list:
"Chapters" with a ⋮ menu (`_ChapterMenu`: Load more chapters with how
many are new on the site (`newChaptersOnSiteProvider`, counted from the
last chapter held), Queue untranslated chapters, Reset all
translations…), then small tonal buttons (Select all, From–to…, and
"Load N new" when the site has more).

Tab switches on an open Translate / Review screen go through
`mainTabRequestProvider`; `reviewFocusProvider` scrolls Review to a
paragraph (the reader opens a flagged paragraph in Review).

Theme is System / Light / Dark (`themeModeProvider`); the reader has its
own themes, including Black.

## 5. Translation run

### Who does what

- `TranslationStateNotifier` (translation/presentation/providers) owns a
  run: it loops over the batches, collects `TranslationRunStats` and
  moves the state through idle → loading → translating → completed /
  error. It is not autoDispose, and it reads the orchestrator once per
  run, so changing the model mid-run does not rebuild the run. Its
  decisions are plain Dart in translation/domain/run: `BatchPlanner`
  cuts what is to be translated into batches and `BatchRetryPolicy`
  decides retries and stops. The run itself
  is tested with a scripted orchestrator (test/translation/translation_run_test.dart).
- `TranslationOrchestrator` (translation/domain/services) translates one
  batch: `RequestTranslator` reads its paragraphs as they are now, asks the
  model, and what comes back is saved (`saveRequest`) with new glossary
  terms. Paragraphs that got no translation are left for a retry
  (`IncompleteTranslationException`); the rest are kept.
- `TranslationSessionService` (translation/domain/session) handles a batch
  when long-context mode is on and the model can call tools.
  Otherwise `TranslationEngine.translateRequest` sends it
  as a request of its own.

### Browsing during a run

A run is bound to its book, not to what is on screen.
`activeRunProvider` names the busy book, and the user can open other
books and projects meanwhile. While a run goes, a compact bar
(`RunStatusBar`, translation/presentation/widgets/run_status_bar.dart)
sits under every page: book title, batches done, percent, what the model
is doing and how many books are queued, over a thin progress line, with
no buttons; a tap opens the running book's Translate tab. `RunBarHost` is
`MaterialApp.builder`, so the bar lives outside the navigator and takes
the bottom safe-area inset from the pages above it. It knows the page on
top from `TopPageObserver` (core/navigation/top_page.dart; dialogs and
sheets don't count) and steps aside in the reader, on the running book's
Translate tab (`translatePanelShownProvider`, set by the tab controller
or the side-by-side views) and while the keyboard is up. The reader shows the same
bar in its bottom bar overlay, so it appears only with the reader's bars
and never changes the page size. In the library, `PausedQueueBar` offers
Resume for a paused queue. The running book's own run and the queue show
in its Translate tab. Only the chapters the run still has to translate
are locked; changing them throws `BookBusyException`, and
`ReviewRepository` refuses edits to them (`ChapterBusyException`).

### Queue

`TranslationQueue` (translation/domain/queue, provider in
translation_queue_provider.dart) holds books, or chosen chapters of books,
from any project. Whenever nothing runs and the queue is not paused, the
first waiting item starts. A failed book is flagged and the queue moves
on; stopping a run by hand pauses the queue and puts the book back in
line. The queue is saved, and comes back paused after a restart.

### Batches and sizing

A run cuts what it translates into batches when it starts
(`BatchPlanner`), from the paragraphs' lengths alone. A batch holds up to
the Max batch size setting (`TranslationContextSettings.maxBatchTokens`,
1k to 6k), in answer tokens as `BatchMeasure` (session/batch_sizing.dart)
estimates them: the characters of the original times what the book's
languages take (about half a token per Japanese character into English),
plus each paragraph's marker. A context too small for the setting caps it
at 10% of the context length (`BatchSizing.maxAnswerTokens`).

A batch ends where a chapter does when it can. Short chapters of a book
file share one; a web novel's chapters each get their own. A chapter too
long for one is cut into about equal parts, between scenes when a break is
near the cut. Of a chapter translated in part only the rest is taken, and
a chapter chosen though translated is taken whole. Nothing about batches
is stored, so a new setting counts from the next run.

The thinking room is an eighth of the context length (4k to 16k), and the
answer limit is 1.6 times the batch's source characters (4k to 32k).

### What a request looks like

- `TranslationRequest` (translation/domain/request) is the paragraphs asked
  for, chapter by chapter. Each chapter is a page (`p0`, `p1`, …) with a
  paragraph per line, numbered through the request: `⟦12⟧ …`. Pictures are
  left out.
- `ParagraphMarkers.align` pairs the answer with what was asked by those
  numbers. The model may answer a sentence the web novel broke over two
  lines under one joined marker, `⟦12+13⟧` (up to 4 that follow each
  other), which joins the rows.
- What comes back right is kept at once (`RequestProgress`), and only the
  rest is asked for again, under the same numbers.
- The model answers with a `submit_translation` tool call (pages plus new
  or changed glossary entries). Models without tool calling (for example
  some local ones) get the JSON-in-text prompt, parsed with repair heuristics.
- The book details use `submit_metadata` (`translateBookMetadata`).
  A run asks for a chapter's missing title with its text instead
  (`TranslationRequest.untitledChapters`, the `titles` field of
  `submit_translation`), and `saveRequest` keeps it unless the chapter got a
  title meanwhile. Titles still missing at the end of the run get a request of
  their own. On the sheet they go in requests of 100; the synopsis and tags go
  with the first, with the tool's `synopsis` and `tags` fields. Anything left
  untranslated fails them, and a retry asks for only that.

### Long-context session

With long-context mode on (the default), each book is translated inside
one growing conversation per run, stored in `ai_sessions` until the next
one takes its place:

- Every run begins a new conversation (`TranslationOrchestrator.beginRun`),
  also a retry and a queue that goes on. The turns hold the answers as the
  model gave them, so an old conversation would hide edits made since from
  the chapters that follow. An edit made while a run goes reaches the model
  in the next run. A chapter the Assistant translates again has its own short
  conversation (`chapterKind`), so it leaves a run elsewhere in the book
  alone.
- The system message and the tool schema never change between batches,
  so each request is the previous one byte for byte plus the new batch
  and the provider serves the prefix from its prompt cache.
- Glossary entries ride in each batch's message, and only those for terms
  in that batch that were not given yet or have changed. They never go in
  the system message, so a glossary change does not break the cache.
- `ContextPruner` (session/context_pruning.dart) drops the oldest whole
  batches only when the next request would not fit, down to 60% of the
  context length, so requests between prunes stay append-only. Japanese
  is counted at one token per character. Glossary entries are given again
  after a prune. In a small context the newest batches keep at least half
  of the room the new text leaves.
- A new session is seeded with the text before the request in the book as
  it is now (source and translation of about six batches by default, or the
  translation only, or nothing; `earlierText`), cut from the front to at most
  a quarter of the context. A later batch with text before it that the
  conversation lacks gets just that text.
- Claude thinking blocks are kept on the messages and replayed unchanged.
- A batch that fails every attempt leaves no turns behind in the session.
- Before a request, the earlier turns with any of its paragraphs, and with
  paragraphs that have no translation now, are taken out of the session,
  so a reset chapter is not copied from its old translation. The cached prefix ends at the first turn taken out.
- Context meter: the session state stores `contextTokens` (the last
  accepted request's prompt plus answer, from `turnContextTokens`, which
  counts cache the same way for every provider and, when the provider
  reports the prompt but not the answer, counts the answer with tiktoken;
  session/context_usage.dart), whether that was the provider's count, the
  cache read and how many batches were pruned. The book Assistant
  (`EditorChat`) and the library chat (`NovelSearchAgent`) keep the same
  numbers with `ChatContextMeter`. The Assistant tab's Discuss/Edit bar
  shows a ring (`AssistantContextMeterButton`, widgets/context_meter.dart)
  that opens a details sheet; the library chat has its own. The translation
  conversation has no ring (the user cannot act on it); its numbers still
  drive pruning. The Assistant ring reads the session row through
  `AiSessionsDao.watchActiveState` (state column and message length
  only).

### Checks and retries

`TranslationChecks` (review/domain/translation_checks.dart) run on every
answer with no model call: missing pages, answers cut off at the output
limit, source-language text left in the translation, lost image placeholders, merged or
split paragraphs, pages far shorter or longer than their source, and
glossary terms not used (of the built-in honorifics only the words for
brothers and sisters, in any spelling), and paragraphs copied from the batch
before. `HtmlDebris` first takes out HTML tags the model wrote, and
`ParagraphMarkers.align` keeps text that belongs to no paragraph, or an
earlier pass through the markers, out of the page. A paragraph with an error is asked for again inside
the same request loop; warnings are stored as notes on their paragraph
(`paragraph_notes`). A batch some of whose paragraphs never came back is
marked failed, and its retry asks for only those. A translated paragraph
that fails when done again keeps the translation it had.

`Misalignment.find` (review/domain/misalignment.dart) looks for stretches
where the translations fit the original one paragraph on clearly better than
their own, by quotation marks, questions, numbers, glossary names and length.
The note (`misaligned`) opens Move translations with the move filled in.

Around that, the run retries a batch up to three times (`BatchRetryPolicy`). Provider
errors are told apart in `ai_service_model_fetch.dart`:

- `ProviderTemporaryError` (dropped connection, timeout, 429, 5xx, a
  stream broken off mid-answer) waits 5, 15, 30, 60 and 120 s without
  using up attempts. After that the run pauses with a reason instead of
  failing batch after batch.
- `ProviderFatalError` (refused key, no credit) stops the run at once.
- `ProviderContextTooLongError`: the session drops every earlier batch
  once and asks again; a batch too large on its own fails with that
  reason, so the context length setting can be lowered.

A paused run (`TranslationRunStats.haltReason`) shows a Continue button,
and a run with failed batches offers "Retry N failed batches".

### Languages

A book's source language is `books.language`; the target is the global
Translation language setting (`targetLanguageProvider`). Both are
resolved per request by `languagesOfBook` (core/language/book_languages.dart)
into a `LanguagePair`. Imports store `und`; `BookLanguageDetection.ensure`
detects the language once from the first pages (`LanguageDetector`: script
first, then common words for Latin/Cyrillic/Arabic/Devanagari text) and the
book page asks only when detection is unsure. Unknown is read as Japanese.

`LanguageProfile.of(code)` gives any language a generic profile; Japanese,
Chinese and Korean have special ones (prompt rules, glossary rules, term
matching, expected length). Prompts come from `TranslationPrompts`
(translation/domain/services/translation_prompts.dart): Japanese keeps the
original prompts byte for byte (test/language/fixtures guard this), other
languages get a generic template plus their profile's rules. A stored
session whose system prompt differs from the current one starts fresh.
The issue code `leftover_japanese` is kept for any language.

### Glossary merge

New terms from an answer are added to the book's project. An existing
term keeps its English, which may have been typed by hand; the model may
only add notes, a reading and a gender where there is none, and a different
English it suggests is logged. A reading the author printed over the name
beats the model's. The entries come only from answers with something saved.

### Progress

Model requests run inside `withGenerationProgress` (a zone value), which
feeds `generationActivityProvider` (waiting, thinking, writing plus
characters) and hears what each finished request wrote as its answer
(`countWrittenTokens`, session/context_usage.dart: text and tool calls
counted with tiktoken, never more than the provider's output count).

The card above the Translate button plans the selection with the same
`BatchPlanner` (`cost_estimate_widget.dart`), so it says how many requests
and tokens a run will take without measuring any text.

The run's percentage (`RunProgress`, services/streaming_progress.dart) is
the paragraphs done against all the paragraphs of the run, and it never goes
back. A batch translated or failed counts whole. In the running one
`TranslatedParagraphCounter` reads the `⟦n⟧` markers out of the answer as it
streams: a paragraph is done when the next marker comes or its page ends.
Those that went wrong are asked for again under the same numbers, so the bar
goes on from where it stood. The book details and titles count nothing,
unless the run has nothing else. While the model thinks the bar stands still.

Some providers send a tool call only once it is complete (many of Venice's
models), so all paragraphs come at the end. When a batch has shown that, the
bar moves by the time the finished batches took per paragraph
(`BatchTimeEstimator`), up to 95% of the batch.

The finished run's card splits the tokens received into writing (the
answers' tiktoken count) and thinking (what the provider counted beyond
it, shown or hidden), so both are estimates. Its cost is what OpenRouter or
Venice charged, as each answer reports it: `AIService` passes it to the
run's zone (`GenerationCost`) for every request, unusable answers included,
and `RunCost` (domain/run) adds it up. The prices in the model list come
from the package's `ModelPrices`, filled when the list is fetched.

## 6. AI layer

`AIService` (features/ai/domain/services) wraps `multi_provider_ai`. An
`AIProvider` is one of the package's built-in providers, a custom
OpenAI-compatible server the user added (any number, each with its name,
address and key; the old KoboldCpp choice became one), or Fake AI (a local
generator for testing without cost, found by searching the list).
`ai_service_provider.dart` builds it from the chosen provider, model and
key. It covers plain and streamed completions, tool turns
(`ai_service_tool_call.dart`), model lists, and turning provider errors
into the classes above. Anthropic requests use prompt caching and eager
tool input streaming; the newest Claude models get `auto` tool choice
because they reject forced tool choice.

## 7. Review and editing

- `ReviewRepository` (review/domain) reads chapters as `OpenChapter`
  (a `ChapterText` with its issues), applies edits and reruns checks.
  `allIssues` keeps hidden "ignored" markers; `issues` leaves them out, so
  a warning can be ignored per paragraph. Every change is stored as a
  `TranslationEdit` with the rows' text before and after, so it can be
  undone later, also after a restart, unless a paragraph of it was changed
  again.
- **Join with previous** and **Split joined lines** (Fix lines… in the
  paragraph editor and row menu): `joinParagraphs` / `splitParagraph` set and clear `joined` on
  the rows. No other number moves. A snackbar offers to translate the
  joined paragraph again. The assistant's `join_or_split` (`regroup`) does
  the same with the translation written for the new paragraphs, as one edit.
- **Move translations down / up** (same menus): when the model skipped or
  split a paragraph, everything after it is one off. `shift`
  (translation_shift.dart) moves the translations along the paragraphs
  with their notes, as one edit with one undo.
- **Chapter summaries** (`summaries/`): for finding an earlier event, not
  for reading instead of the text. The batch message asks for a number of
  lines per chapter (`TranslationRequest.summaryQuestion`, about one per
  1,000 tokens of translation) and the answer has them in `summaries`, an
  item with chapter, paragraph and sentence for each. Schemas are only a
  request to most providers, so `SummaryText` checks every line, reads the
  older form (text under the chapter's number) too, and puts text a
  provider split at its commas together again. A line that names no
  paragraph is dropped. They never fail an answer: a batch without them
  is saved as it is. `saveRequest` replaces the lines of the paragraphs it
  asked for. `SummaryMaker` makes missing ones from the finished
  translation, saving after each request (`summaryJobProvider`, from Book
  settings). A hand edit marks the line at or before the paragraph
  outdated; edits by the assistant carry the corrected line instead, and
  both are in the edit, so undo covers them. A name changed in a series'
  glossary changes in its lines (`SummariesDao.rename`). The assistant's
  `read_summaries` gives the last lines first when the book is too long
  for one answer; from Ask it ends before the passage, so nothing later in
  the book is given away.
- **Editing assistant**: `EditorChat` (review/domain/editor_chat.dart)
  runs a tool loop with Discuss and Edit modes. Its tools
  (`editor_tools.dart`) are `list_chapters`, `read_chapter`,
  `read_summaries`, `edit_summary`, `search`,
  `list_glossary`, `list_issues`, `run_checks`, `find_leftover_japanese`,
  `flag_issue`,
  `edit_translation`, `replace_text`, `update_glossary`, `shift_translations`,
  `join_or_split`,
  `edit_title`, `retranslate_chapters` and `retranslate_passages`. Edits arrive as proposals to approve or reject,
  and each turn can be undone. An approved one is applied and stored at
  once, also while others of the same reply wait; the model answers when
  all are decided. One that would change nothing goes back to the model
  without a card. `replace_text` (`TextReplacement`) finds and replaces
  words in named paragraphs, chapters or the whole book as one card, with
  an edit for each chapter; approved, it changes only the paragraphs that
  still read as they did when the card was made. A proposal passed over with a new message
  can still be applied (`EditorChat.applySkipped`): the tool runs without
  the model, checked against the text shown, and the model is told in the
  conversation. It can also be rejected, even while the model answers the
  new message; the model then hears of it with the next one. The
  conversation is stored in
  `ai_sessions`, with the chat as shown (its cards, what waits for the
  user, undo) in the `state` column (`StoredChat`). When it outgrows the context
  length, the chapters and other long tool results in it are replaced with
  a short note first, oldest first (`ContextPruner.shedResults`), as the
  model can read them again; only then are the oldest turns dropped, whole.
  This happens before each message. Between the steps of one answer
  `FittedBackend` does the first part: it wraps the model service, and
  before each request leaves out the results read first, keeping those the
  model has not seen yet. If one step asked for more than fits at once, it
  gets the first results and a note to ask for the rest again.
  One message takes at most 24 steps and 64 tool calls. At either limit the
  model gets one more request without tools to say what it found and what is
  left, and the chat says the user can write "go on". Of more than 16 calls
  in one step, the rest are answered as not run, for the model to repeat.
  `search` lists 25 matches, long paragraphs only around the match, and
  counts the rest by chapter, so one search takes little of the context.
  They are the last ones up to where the user is
  (`EditorWorkspace.readersPlace`: the place open in Review, else the
  chapter being read); `before` and `after` go on from there. In Ask it
  stops at the passage (`summariesBefore`) and only says how many come
  later, unless the model asks with `after` for a change everywhere.
  `read_chapter` needs the first and last paragraph; the counts are in
  `list_chapters`, the position line and every read.
  For a longer job the model keeps a task list with notes
  (`update_tasks`, `EditorTaskList`), stored in the chat's state, shown over
  the field and put before each user message while steps are open, so it
  outlives the turns that are dropped. Ask doesn't have it. A book keeps its 20 chats used last (`EditorChat.keptChats`), one
  of them active; `recentChatsProvider` lists them by the `title` in their
  state, written by the model after the first answer (`writeChatTitle`,
  review/domain/chat_title.dart), or by their first question. The chat UI comes from `conversation_ui`. Each user message
  starts with an `[Open in Review: …]` line (`ReviewPosition`,
  review/domain/review_position.dart) naming the open chapter,
  the paragraphs on screen and the selected one. Review's
  `ChapterReviewView` keeps `reviewPositionProvider` current; the line goes
  in the user turn so the cached system prompt never changes, and is
  stripped when the stored chat is shown.
- Paragraphs named in an answer are links (`ParagraphMentions`,
  review/domain/paragraph_mentions.dart), made when it is shown and never
  stored. They, the added paragraphs and a change card's row open
  `showParagraphs` (paragraph_peek.dart), which reads the chapter as it is
  now.
- **Fix flagged** in the bar over Review sends the assistant one request
  naming the book's flagged paragraphs with why (`issuesToFix`,
  `fixFlaggedRequest`), to be answered with an `edit_translation` for each.
- **Translating a paragraph again**: `PassageRetranslator`
  (review/domain/passage_retranslator.dart) sends only the paragraphs
  named, with the reasons on their notes, and puts the new English back by
  alias. It is reachable from the arrow on a note, from an untranslated
  paragraph in the reader, and as the assistant's `retranslate_passages`
  tool, which also takes kinds of flags.
- A chapter opened in Review is checked again (`ReviewRepository.recheck`),
  as the glossary may have changed since it was translated.

## 8. Reader

`readerBookProvider` builds a `ReaderBook` that lists the book's
chapters without their text (reader/domain/reader_book_builder.dart, from
`ParagraphsDao.watchListing`). The text of each chapter around the open one
comes from `readerChapterProvider`, which the view follows while the
chapter is near (`_textOf`, `_dropFarChapters`), so a saved paragraph lays
out only its own chapter again, and a chapter added further on moves
nothing (`ReaderBook.startsLike`). A run of chapters with nothing
translated is one page that says so and can translate them
(`ReaderChapter.missing`, reader_missing_page.dart). In the last quarter of
the chapter before it a notice offers to translate its first chapter, once
while the reader is open (`_offerNextChapter`), unless a run or the queue has
it already. A web novel has a page after its last chapter too
(`ReaderBook.awaiting`, `_AwaitedPage`) when its site lists another or the
story isn't finished (`chapterOnSiteProvider`): its button, or the notice when
one is listed, has `NextChapters.request` load that chapter and translate it.
With "Get the next chapter ready" on (`readsOnProvider`, prefs
`reader_gets_next_chapter`, off by default), opening the last translated
chapter instead has `NextChapters` (reader/presentation/next_chapter.dart)
translate the next one, or first load it from the site when the book ends
there. Such a run is `automatic` (`startTranslation`, `QueueItem`), so a
notification comes only when it failed or was paused (`translationNotice`). It waits for a sync round first, so what another device made isn't made
twice, and tries each chapter once while the reader is open. The page
at the book's end says how loading goes, and is never saved as the reading
place. In the other chapters a paragraph without a translation
shows its original in the muted colour (`ReaderTextBlock.untranslated`; the
EPUB export does the same with the class `untranslated`). A book read as is (`readAsIsProvider`) is built
from each chapter's original instead (`originalText`,
reader/domain/original_text.dart: the source standing in as its
translation, without its readings), with the chapters' own titles;
`ReaderBook.original` leaves only the question field and Explain in the
selection panel, and Ask sends the original paragraphs only with a prompt for
reading the original (`ExplainContext.untranslated`,
`PassageExplainer.untranslatedPromptFor`). `ReaderPaginator` lays out pages per chapter with
`TextPainter`, lazily. Settings live in prefs `reader_settings`, the
place in each book in `reader_position_<bookId>`. Pictures come from
`BookImageStore`, else the EPUB archive, else (a web novel whose pictures
weren't downloaded yet) the web, after which they are kept with the book
(`reader_images.dart`). A chapter never waits on a picture for more than
a moment: it is laid out with a "Loading picture…" place and laid out
again once the picture is in; a picture gives up after 30 s and shows
"Picture could not be loaded".

Web novel pictures are downloaded into `BookImageStore` at import and on
Load more (`BookImageStore.storeFromWeb`, one at a time with a 0.5 s
pause, error pages rejected by their bytes), when a web novel's book
page opens (for books imported before), and before an export.

Web novels keep their pages on the site: `books.sourceUrl` (the table of
contents) and `chapters.sourceUrl`. The book menu has "Open
original page" and the reader's top bar an "Open original chapter"
button (`openInBrowser`, core/utils/open_link.dart, url_launcher).

The reader's page view holds a window of whole chapters around the open
one (`_window` in reader_view.dart), so a chapter border is an ordinary
page turn. The window is made anew around the current chapter only while
the page is at rest with no finger on it (`_moveWindow`); replacing the
page view under a finger would drop its swipe. For the same reason a change
to the book or to a chapter's text or pictures waits while a page turns
(`_turning`, `_layStaleAgain`): turning into the last chapter is what starts
the next one loading. `_PageTurnPhysics` ends a
swipe in the time a tap's turn takes. Swipes that start where the system's
gestures do (the sides and the bottom) turn nothing (`_SystemSwipeEdges`).

The reader is always full screen (`BookRoutes.openReader`). The place
is kept in `readerPositionProvider`; only moving through the book saves
it, opening or laying out again never does. Only a page turn also counts
as reading (`lastReadProvider`, and the synced reading place), not
opening the book, the contents or the slider. It opens without bars, shows
them over the page on a center tap, and has a page slider for the
current chapter plus chapter skip buttons. On Android the volume buttons
turn its pages: `MainActivity` consumes volume keys only while Dart holds
them through the `honyakuai/volume_keys` channel
(core/platform/volume_keys.dart), and the reader holds them only while it
is the current route. The touch lock (`_locked`, Android only, as it needs
those buttons) puts an `AbsorbPointer` over the reader; Back unlocks it
through the reader's `PopScope`. While the book is read aloud the buttons
set the volume, locked or not.

The reader's search is `BookSearch`, a `TextSearchController` of
conversation_ui that holds no text: `ReaderSearchSource` counts the matches
of some chapters at a time, from the reader's place on and around, and only
the chapter gone to is read. A match's id is its chapter's key and block
index. A match opens its page as a kept anchor,
so looking something up saves no place. Each page marks its own part of a
match (`_MatchMarks` in reader_search.dart), painted behind the laid-out
text so the spans, and with them the line breaks, stay as measured. The
page's size never changes for the search bar or the keyboard: the page
moves up when the match would lie under them (`_liftSoon`).

Readers can flag a paragraph with a note (`reader_flags.dart`, issue code
`reader_flag`); flags show up in Review, and editing a flagged paragraph
clears its flag.

**Bookmarks** are rows of their own (`BookmarksDao`), placed in the open book
by `placeBookmarks` (reader/domain/reader_bookmarks.dart); the page's ribbon
and the list beside Contents read `readerBookmarksProvider`.

**The selection panel** (`SelectionPanel`, reader/presentation/selection_panel.dart)
comes up small at the bottom of the reader when a selection settles (the
finger is up), and grows in place into Ask or the paragraphs of Edit, and from
those into the flag's note. It is part of the reader's own stack, not a modal sheet, so the
page can still be used under it while it is small. A selection area loses its
selection with the focus, so `ReaderView` keeps the selected ranges by block
(`_HeldRange`) and paints them itself once the panel takes over
(`_holdSelection`); they also survive a new layout. `_liftSoon` moves the page
up when the panel or the keyboard would cover them, as it does for a search. While
something covers the page a vertical drag scrolls it (`_scrollPage`), beside a
grown panel too, and it stays there until another selection or match.

**Ask** (reader only; Review adds paragraphs or words to the
assistant's chat instead) is `AskPanel` (review/presentation/widgets/ask_panel.dart),
made by `loadAskPanel`. Explain asks for a footnote to the selected words:
what they mean, why they are used and what they refer to, with a doubt about
the translation last (`PassageExplainer.systemPromptFor`). That answer is one
plain streamed text request, no tools: `ExplainContext`
(review/domain/passage_explainer.dart) sends the selection's paragraphs with
up to five before and three after (same chapter), each with its Japanese, plus glossary entries whose term is in the
source or whose English is in the selection. When the paragraph has
the selected words more than once, `SelectedPlace` marks the ones meant (also
for words added to the assistant's chat in Review, and for the cursor in Edit).

When the reader writes back, or asks a question of their own first (the
passage then goes along with it, and no explanation is asked for), the panel starts an `EditorChat.aside`: the
assistant's chat, going on from the explanation (`PassageExplainer.opening`),
with a prompt of its own that is about getting the line right
(`followUpPromptFor`), only `followUpTools`, and
nothing stored. Its changes are the assistant's proposal cards
(`EditorEntryView`). **Continue in Assistant** stores it as a new
chat of the book's and opens that, waiting cards included (`EditorChat.continueFrom`). Without tool calling, or in a book read as is, follow-ups
stay plain text and resend the turns so far (`conversationPromptFor`). A follow-up moves to the top of
the panel and its answer grows below it.

**Edit** in the selection panel opens it on `ParagraphFields`: the
paragraphs ready to type in, saved with `replaceLines` against the text they
were read from. It needs no model. Tapping a gray paragraph (or Translate in
the selection panel) runs `translatePassagesAgain` on it.

**Speaking** (`lib/features/dictation`) is in beta: only builds with
the beta feature `dictation` have it (`dictationInBuild`).
The `speech_input` package records, and writes it down in one of two ways,
chosen in Settings, App & Data (`DictationSettings`, kept on the device). On
the device, for English, with a model of 141 MB (`dictationModel`) that is
downloaded there (`DictationFilesNotifier`), into `dictation/` in the
app's support folder. Or OpenRouter or Venice does it (`OnlineRecognizer`),
with the same key that translates there (`serviceKeyProvider`). It is always
told the language: left to find out, Whisper takes an accent for another
language and writes down a translation. Only once the model or the key is there
(`canDictateProvider`) do the microphones show: `WithDictation` gives one to the text fields that take
sentences, and `ChatComposerStyle.actionFor` to the chats' fields. The text
comes in at the cursor and is never sent by itself. With the model on the
device it is there while the user speaks: at each pause the whole recording is
written down again (`Dictation.draft`), and the field's words are replaced
until the end; typing in them ends the speaking. A service hears the recording
once, at the end. `VoiceWaveform` shows that the voice is heard, in the field
and over the voice's bar (`DictationChip`). The app has one
`Dictation` (`dictationProvider`), so a second field takes over from the
first, and it lets go of the model after a minute.
It listens with the headset's microphone when one is on, also over Bluetooth,
which takes a second or two (`DictationStatus.starting`); a phone in a pocket
hears nothing.
The microphone on the voice's bar does send: `_askAloud`
(reader_listening.dart) pauses the voice, takes the sentence it was at and
the first and last paragraph of the page, and opens the selection panel with
the question (`PanelSelection.spoken`), which goes straight on to the answer.
`ExplainContext.fromDocument` then takes the whole page along (`heardOn`),
with the original, and tells the model that the question was spoken and names
may be misheard; `followUpPromptFor` has it look at the whole glossary for
one, since `list_glossary` only finds what is spelled right. Going on with
the book drops the question.
On Android a question can also be asked with headphones alone, while the voice
is paused: three presses, or the skip back that headphones make of them
(`ListeningService.headphones`, `_askByButton`). A chime says that the
microphone is on, one press ends it, two forget it. The voice then says "Just
a moment." (`_sayMoment`), which gives way to the answer (`givesWay`). One press
also ends what is spoken into a field, and sends it from the panel's
(`_endField`). A Bluetooth headset may
take the recording for a call and hang up when pressed, which counts as that
one press (`asked`). Until the book is read on or moved, the next question goes
on in the same conversation. This works with the screen off too. Android allows
it because the player's service is of the type `microphone` as well, which it
can only become in view (`mayHear`, `PhonePlayer.hearsUnseen`). Flutter builds
nothing then, so while an answer is awaited `_drawUnseen` has the panel built
that asks for it; the page is the paragraphs around the voice
(`_askedUnseen`), and what goes wrong is said by the voice.
The microphone permissions and the plugins are in every build, beta or not.

**Reading aloud** (`lib/features/listening`) works for English
translations only: the reader has no button for it in other languages. The
`read_aloud` package makes the voice, in one of two ways. On the device it is Phonon, compressed (`deviceSpeechModel`);
`VoiceFilesNotifier` downloads its files (about 93 MB, checked by SHA-256) into `voices/` in the app's support folder,
shared by accounts and left out of backups. A beta build (`ListeningBeta.pocket`)
can read with Pocket TTS on the device as well (322 MB), chosen in the Listen
sheet (`ListeningSettings.device`). It takes over once its files are there, each
model keeps the voice it had, and only one is loaded at a time. It is slower than
Phonon and has one pace. Or a service makes it, OpenRouter
or Venice, chosen in the Listen sheet apart from the provider that translates.
A service uses the key stored for that provider (`getApiKeyFor`), and its
models, voices and prices come from its public lists (`onlineModelsProvider`).
The choice, with the last voice at each service, and the speed are in prefs
`listening_settings` (`ListeningSettings`), with the favorite voices and the
names of those the user added: a file from Gradium's studio, which
`VoiceFilesNotifier.addVoice` puts beside the downloaded ones. For Pocket it is a voice the device copies
from a recording (`CopyVoiceDialog`, `VoiceFilesNotifier.addCopy`, listed in
`copiedVoices`): the first copy downloads 40 MB more, the recording stays in
memory and isn't kept, and the user has to say that whoever is heard agreed,
which Kyutai requires. The library keeps what was heard (`copied_voices`), so
the voice syncs and is in backups. While the Listen sheet shows Pocket,
`VoiceFilesNotifier` follows that table: it makes the voices whose files this
device lacks, and deletes those that are gone from the library
(`ListeningSettings.libraryVoices` are the ones that came from it). Voices from
a file, and those that build 41 copied, are on one device only: they aren't
synced or in backups, and a name whose file is missing is forgotten. The EULA names both ways and
what the second sends to the service.

`BookListening` (listening/domain/book_listening.dart) holds no pages. It
joins a chapter's blocks into one text (`ListeningText`), hands it to a
`SpeechOutput` (`VoiceOutput`; tests have a silent one), and goes on into the
next chapter in the same stream of sentences, so nothing breaks off between
them. It stops with a message at the end of the book, a missing chapter or a
paragraph without a translation. Every start has a number (`_run`), and what
an earlier one still had going ends when it isn't the latest. `VoiceOutput`
keeps the last ten minutes or so of audio (`SpeechMemory`), and going back
starts where a piece that was read began (`_heard`), so it finds that audio:
the voice is there at once, and a service isn't paid twice. Going on after a
pause uses the same way back: it starts the sentence again, or the one before
when less than two seconds of it were heard (`ListeningSettings.goesBack`).
While a voice is tried (`tryVoice`) the book waits, paused at its sentence
(`_held`). Another voice or speed chosen while paused is only heard once the
book goes on (`_remakes`). `getReady` loads the voice and waits at a sentence
without a sound. Paused, every way to another sentence only moves where it
waits (`_waitAt`), and the device makes that sentence meanwhile (`_makeSoon`).
The top of the reader's Ask panel has a button while the voice is on that
reads the newest answer of the AI aloud (`ReadAnswerButton`, which finds the
voice through `AnswerVoice` and so shows nowhere else).
`BookListening.readAside` reads it
as a sample is read, in the same voice played 6% slower and so lower
(`VoiceOutput`), and the book goes on afterwards if it was being read.
`spokenAnswer` makes the text: no Markdown, and the original's words by the
reading beside them, in the passage's furigana or in the glossary, written in
Latin letters. A word whose reading isn't known is left out.
The answer to a question asked aloud is read by itself once it is all there
(`AskPanelState._readAnswer`), also when the question was dictated into the
panel's field (`SpokenTextController.hasSpoken`), unless the reader is speaking
or listening again by then. The book still waits for play.
Changes the AI proposes in that answer are decided on by ear when they are
small (`AskPanelState._readChanges`). `SpokenChange` works that out from what
differs, as the model often sends whole paragraphs: at most three sentences in
all, on or near the page. Only those sentences are read. `EditsAloud` then
chimes and listens for "approve it" or "reject it" (`EditAnswer`); one press of
the headphones approves and two reject. What is said after "reject" goes to the
AI as the reason. Anything else changes nothing: it asks once more, and then the
card waits. For bigger changes the voice only says that they are on the screen.
A headset that hangs up instead of sending its press never approves, as a
phone call looks the same.

The device's voices take some hundred megabytes, so `BookListening` lets go of
them when the voice is turned off, and once nothing was read for a minute, also
with the app out of view; whatever is read next loads them again.

Words the voice says wrong are written out by the user as they sound
(`Pronunciations`, listening/domain/pronunciations.dart), for the series
(`word_readings`) or for every book (`common_readings`); the series' own comes
first. It is done in `PronunciationDialog`, from the menu on selected words
while the voice is on, or from the list behind the Listen sheet, where the AI suggests spellings only when asked.
Pocket TTS says other words wrong than Phonon does, and needs the syllables of a
spelling apart (`joinsSyllables`), so it has words of its own
(`voice_readings`, with the model's id; `ListeningSettings.ownWords`). They
start empty, and the list has a button that copies those of the other voices.
`BookListening` looks them up at every start, and `VoiceOutput` puts them round
the voice (`RespellingMaker`), so the book's text and the places in it stay as
they are and a changed word is new audio.

**Android's player.** While the book is read, `PhonePlayer`
(listening/data/phone_player.dart) keeps Android's own player up to date:
the notification drawer, the lock screen and headphone buttons.
`ListeningService.kt` holds the media session in a foreground service of type
`mediaPlayback`, which keeps the voice going out of view, pauses it for calls,
other apps' audio and pulled out headphones, and sends each button to Dart.
The sentence jumps are custom actions, for their round arrows, and Android's
own skip actions are left out, as they would take those places. Skipping with
headphones, either way, or pressing their one button twice goes a sentence
back (`headphones`).
Android draws the player and takes its colours from the book's cover, or from
`drawable-nodpi/listening_cover.webp` without one. Its bar is the chapter,
measured in time worked out from the letters (`BookListening.progress`);
dragging it goes to the sentence there (`seek`). The app has no Android tests: the service was
tried with Robolectric when it was made.

The reader's half is the mixin `_Listening` (reader_listening.dart). It marks
the words being read (`_MatchMarks.spoken`) and turns to the page the voice is
on, also in the middle of a sentence; a selection, a search or a finger on the
page holds that up. Turning a page by hand pauses the voice (`_turnedByHand`),
unless the sentence being read ends there anyway. The sentence it was at stays
marked, and an arrow in the bar points to that page and leads there
(`_backToVoice`). The sentence buttons go on from the marked one, while play
starts from the page shown (`_toggleVoice`), which moves the mark. A question
asked aloud is about the page shown (`_topWords`).
The voice's bar (`ListeningBar`) floats over the page for as long as the voice
is on. The page stays still under it; the bar is dragged up or down instead, and
its place is kept on the device (`listening_bar_place`). Drags from the lowest
32 px of a phone's screen are the system's (`_SystemSwipeEdges.barBottomOf`),
and the bar rests above them (`MovableBar`). A ring
round its play button tells when speech is made about as slowly as it is heard,
or slower (`BookListening.keepsUp`).
Pages the voice turns count as read. With the app out of view no frame is
drawn and no page turns, so the voice itself keeps the reader's place
(`_keepUnseen`), and the page goes there on coming back (`_listeningShown`).
The voice then also asks for the stored book itself at the end of each
chapter (`_renewBook`), so it goes on into one that was translated meanwhile,
and it gets the next chapter ready for those who chose that. While the next
chapter is on its way (`NextChapters.isComing`), the voice waits for it, up to
15 minutes. What stands in stacked quotes is said by
two or three voices together (`ListeningSettings.crowd`), and a service is
paid for each. While it reads, the volume buttons set the
volume, the space bar pauses, the screen stays on (`wakelock_plus`), and
Android's player keeps the app going; on iOS it pauses when the app goes out
of view.

ONNX Runtime needs iOS 16 and macOS 14, which sets the app's lowest versions.

## 9. Input and imports

- **Input formats**: `InputStyleRegistry` lists the `BookInputParser`s,
  `EpubInputParser`, `TextInputParser`, `PdfInputParser` and
  `SyosetuHtmlParser`. A book remembers which one it was added with. One
  that can't be read throws `UnreadableBookException`, whose message is
  shown, and no book is added.
- **Text files** (`input/domain/text`): `decodeText` finds the encoding
  (the tables come from `tool/make_charset_tables.py`), `plainTextLines`,
  `aozoraLines` or `markdownLines` make `BookLine`s, and `bookOfLines` cuts
  them into chapters.
- **PDFs** (`input/domain/pdf`): `readPdf` takes each character and its box
  from PDFium, in an isolate and one file at a time, and `PdfLayout` finds
  the lines, columns, readings, paragraphs and headings from the boxes,
  ending in the same `bookOfLines`. Scanned, locked and garbled files are
  refused. `PdfPictures` finds the images on each page, joins those that
  touch, and leaves out ornaments (the same image on three pages) and the
  scan behind recognised text. A plain JPEG is taken out as it is; the rest
  is drawn as the page shows it. They go to `book_images` as
  `pictures/...`, like an EPUB's (`BookParseResult.pictures`).
- **Import screen**: one Import button opens a screen with a Web novel /
  Book file switch (`SyosetuImportDialog`, `book_file_import.dart`).
  "Load more chapters" of a book has a small dialog of its own
  (`LoadChaptersDialog`) that asks only how many: the novel's page is
  known, so its link can't be changed there. Both pick the number with
  `ChapterCountPicker`. EPUB, PDF, text and translation files are imported as
  files (`InputStyleRegistry.canImport`); `SyosetuHtmlParser` reads
  downloaded chapters and the files older versions kept.
- **Web novels**: `SyosetuImporter` (input/domain/syosetu) downloads a
  novel's chapters from a link or ncode, and
  `WebNovelImports` stores them. It handles Narou, Nocturne / Moonlight / Midnight
  (novel18.syosetu.com) and Kakuyomu (`kakuyomu_pages.dart`, table of
  contents from the page's Next.js data). Requests are 0.5 s apart.
  Imports can stop after the first N chapters; "Load more chapters"
  later downloads only those after the last one stored (`HeldChapters`;
  on Kakuyomu, whose numbers move, after that chapter's page) and appends
  them to the book. The UI says "chapters" throughout; the sites' word
  "episode" survives only in code names (`SyosetuEpisode`, the
  `episodes` import phase).
  A Syosetu contents page lists 100 chapters, so an import starts at the
  page of the last chapter held, stops at the page with the last one
  asked for, and reads the final page only for the total. When the
  chapters have moved it reads from the first page instead.
- **Details**: after an import, `BookDetailsService`
  (books/domain/book_details_service.dart) stores the chapter total the
  table of contents listed, then looks up the synopsis, tags, status and
  total through `WebNovelDetailsFetcher`: the Narou API by ncode
  (`NarouSearchApi.lookup`, also for Nocturne) or Kakuyomu's work page
  data (`parseKakuyomuWorkDetails`, which also gives a cover). The book
  page's Details and titles sheet (`DetailsAndTitlesSheet`) translates
  or resets each part alone: title and author, synopsis and tags, chapter
  titles (all of them, in requests of 100). A run does whatever is
  missing. These requests are jobs of `bookDetailsJobsProvider`
  (books/presentation/book_details_jobs.dart), one at a time and apart
  from the page, so the book page, the library row and
  `DetailsStatusBar` (above the run bar) show the same job; a failure
  stays with its reason until it is tried again.
- **Titles across the library**: `bookTitlesProvider`
  (books/presentation/book_titles_jobs.dart) translates the titles of
  many books in one request, from the library's menu or as books arrive
  (prefs `translate_new_titles`).
- **Already in English**: `EnglishReleaseLookup`
  (books/domain/english_release.dart) asks MangaUpdates' API by the
  Japanese title, one request at a time, and counts only a novel of the
  same title. Answers are kept 30 days in the preferences.
- **Following** (features/follow): `Follower` checks 8 s after the start,
  every 6 h while the app is open and when it comes back after that long.
  Syosetu's API answers for many novels at once; Kakuyomu's pages are read
  one at a time. `FollowBackground` (workmanager; Android about every
  12 h, iOS when it allows) runs without the database: it reads what to
  check from a file the app writes (`FollowFiles`) and leaves its
  findings in another, so it can't get in the way of the account's
  library. `ChapterNotices` shows the notification, only while the app
  isn't in front. New chapters load by themselves only when the book had
  every chapter before and has fewer than 10 loaded ones untranslated.
- Imports run in the background in `webNovelImportsProvider`
  (translation/presentation/providers/web_novel_imports.dart), apart from
  any dialog. Each chapter is stored as soon as it is downloaded
  (`SyosetuImporter.onChapter`), so it shows in the chapter list and can be
  read or translated while the rest load, also while the book is being
  translated. The first store adds the book to its series and looks up its
  details; an import that is stopped or fails keeps what it got to.
- **Library chat**: `NovelSearchPage` is a chat (one per saved chat)
  over `NovelSearchAgent` (input/domain/syosetu/novel_search_agent.dart).
  The model calls `search_novels` (`NovelSiteSearch`: the Narou APIs,
  and Kakuyomu's and AlphaPolis's search pages, read slowly; a change to
  a page breaks only that site; up to 15 searches per request), `read_novel` for a
  synopsis or a chapter's text, `ask_reader` for a clarifying question on vague
  requests, and `submit_results` with ranked picks and a name for the
  search. Picks import with one tap. Searches are saved as JSON per
  search (`NovelSearchStore`). It needs a model with tool calling. `LibraryTools` (features/library_chat)
  adds `list_library` and `read_library_books`, and tools that propose a
  change (`propose_shelves`, `propose_titles`, `propose_import`,
  `propose_translation`): each becomes a `LibraryProposal`, saved with
  the chat and shown as a card, and `LibraryProposals` carries it out
  only when the card is approved. The
  book page menu's Ask in the library chat attaches the book (`LibraryBookContext`,
  `NovelSearch.attachBook`) to the open chat's next message; the new
  search button (`startNew(keepAttachments: true)`) takes attached
  novels and books along to a fresh chat. The agent knows the library's
  books (`NovelSearch.library` from `libraryBooksOf`, `LibraryBook`: where
  each is from, its titles, series, shelves and how far it is read). Each request tells
  the model only what changed since that chat last heard (all of it the
  first time; `libraryTold` is saved with the chat), so earlier messages
  stay cacheable; search results mark owned novels "(already in my
  library)", the prompt says to leave them out of picks, and their cards
  show In library. Results (for the model and on cards,
  `novelDatesLabel`) carry when a story started (`firstPublished`, API
  `general_firstup`) and its latest chapter (`lastUpdate`). Book pages
  show the same line (`storyDatesLabel`, core/utils/story_dates.dart)
  from `books.storyStartedAt` / `latestChapterAt` (schema 23), filled by
  `BookDetailsService.refresh` (Narou API, or Kakuyomu `publishedAt` /
  `lastEpisodePublishedAt`).
- **Start at chapter**: a new import can start at a later chapter
  (`importNovel(firstEpisode:)`). Chapters keep their site numbers, and
  loading more goes on after the last one held; `webNovelChapterRange`
  reads the file's first and last number for the book page.

## 10. Export

Export… on the book page opens `ExportDialog` (`BookExport`,
books/domain/book_export.dart): EPUB, EPUB with the original, text,
Markdown, or a translation file, for all translated chapters or a range.
An original a synced web novel lacks is downloaded first when the format
needs it.

`ExportTranslationUsecase` loads translated chapters and metadata,
builds each chapter's XHTML from its paragraphs (`XhtmlBuilder`),
and writes an EPUB (`EpubZipBuilder`) with
cover, nav, NCX, CSS and images. Partial exports work when only some
of the text is translated. A web novel's kept pictures go in under
`Images/web/<hash>.<ext>`; any still missing are left out. File names go through
`safeFileName` (core/utils/file_names.dart). On phones, export goes
through the system save dialog.

**Translation files** (features/translation_file): a zip with
`book.json` (`format: honyaku-translation`, `version: 1`) and the
pictures. `translationFileOf` writes the whole book: every line with its
translation, notes, summaries, the glossary without the built-in
honorifics, titles and details; not the reading place, bookmarks or
following. A change of the format raises `version`, and version 1 stays
readable (`TranslationFile.decode`; a newer one is refused with a
message). Importing goes through the Import screen's book file or a
drop (`importTranslationFile`). `TranslationFileImport` creates the book
under its own id, or merges: chapters pair up by their page on the site,
else by place, and lines by their original (longest common subsequence),
so a line the author changed is listed, not overwritten. New chapters go
only after the last one here.

## 11. Glossary

Entries live in `glossary_entries`, per project, with the built-in
honorifics shared (`app_database_seed.dart`; schema 26 added aniki, aneki
and more spellings of onii-chan and onee-chan). A series' own entry for a
term goes before the built-in one. `GlossaryMatcher` picks the entries a request needs
(aliases and name parts). Import and export of YAML happen only on the
glossary page (`pickAndImportGlossary`,
glossary/presentation/glossary_import.dart). The glossary check skips a
term found only inside a longer katakana or kanji word
(`TranslationChecks.containsTerm`).

## 12. Background work, logs, backup

- **Background work** (Android): `BackgroundWork`
  (services/background_work.dart) holds a foreground service with a
  notification while a run or import is going, with progress and what
  the model is doing on its second line. `WorkNotices` says when work
  finished while nobody was looking. `MainActivity` caches the Flutter
  engine so a run outlives the activity. Settings can turn it off and
  offer to lift battery limits.
- **Log**: `AppLogger` also writes to `<appSupport>/logs/honyakuai.log`
  (`LogFile`), kept on the device; Settings no longer exports it.
- **Backup and restore**: `AppBackup`
  (settings/domain/services/app_backup.dart) writes one zip with the
  database, the app's own files, the settings and the API keys. The
  sign-in, the account's keys and the device's id stay out, and those in
  older backups are passed over: two devices sharing an id can't sync with
  each other. Restore stops what writes to the library, unpacks everything
  beside its place and checks it before replacing anything, moves stored
  paths to the new install's folders and closes the app.

- **Sync between devices**: Settings → App & Data's account card signs in to the anttila.dev
  account (`AccountCard`, features/account). `LibrarySync`
  (features/account/domain/library_sync.dart, ChapterAI's `StorySync`
  without billing) runs a round on sign-in, unlock, every 2 minutes,
  soon after a local write, and when the app comes back to the front
  (`resumed`), as timers stand still while a phone has the app frozen. A
  round that found the cloud out of reach is tried again after 5, 15 and
  30 seconds. Requests go through `encrypted_sync`'s `TimeLimitClient`, so a connection that
  died while the phone slept fails instead of holding every later round.
  `SyncTitle` shows a round longer than a second, and being
  offline, beside the Library title. The database records changes only once
  someone signs in; `librarySyncProvider` is watched from `TranslatorApp`
  so it runs app-wide, and only in builds made with
  `--dart-define-from-file=cloud.json`.
  - Rows: the registry in core/sync/sync_tables.dart (`honyakuSyncTables`).
    Each book is a log of its own, named by its id (see the book id rule
    in section 3), holding its chapters, paragraphs, their notes,
    bookmarks and summary lines, and its pictures' rows, one row each, so one edited paragraph sends
    only itself; the series, the glossary, the shelves
    and the series on them share the `library` log (a shelf's uid is
    `shelf/<lower-case name>`, so a shelf made on two devices is one).
    `books.read_as_is` syncs. Left on the device: file paths, `images_stored_at`,
    `translation_edits` and the model conversations. A web novel's lines
    stay on the device until they are translated (`heldWhen`): the site has
    them, and `WebNovelSourceRefill` brings them on another device, from the page
    of each chapter that lacks some. Rows with a natural
    key get their uid from it (`uidFrom`: `<book>/chapter/<index>`,
    `<book>/<chapter>/<line>`, `<series uid>/term/<term>`, honorifics
    `honorific-<term>`), so the same book imported on two devices before
    they synced comes together as one, and a deleted book imported again
    comes back everywhere. On such a first meeting an untranslated field
    never replaces a translated one (`blanks`), whichever is newer. The
    book can be in one series, so the other device's series for it is
    folded into that one when it is left empty (core/sync/lost_series.dart,
    also used by `mergeLibrary`). A book whose series was deleted
    elsewhere gets a series of its own (`ProjectsDao.adoptLeftBooks`, after
    each round and at start). A row from another device carries only synced
    columns, so every NOT NULL column without a default must be in the
    registry (test/core/sync_tables_test.dart checks this).
  - In steps: a round never holds the database for long. `LibrarySync`
    gives `RowSync` a `RowSteps`, so rows are written in transactions of
    about 50 ms and the reader's queries run in between. `chapterOfRow`
    (sync_tables.dart) names the chapter a row belongs to; the chapter list
    comes first, then the chapters nearest the reading place
    (`ReadingPlaces.chapterAt`), ahead before behind. The library's log is
    pulled first, then a book the user asked for, then the others, last
    opened first. `BookRowLog` reads a log page by page. The reader opens
    once the reading place's chapter is here (`bookArrivedProvider`), and
    shows the others as `MissingChapter.downloading` until their rows come.
  - Server names (`LibraryNames`): the account's library project has the
    account's id; a book is a script whose id is an HMAC of the book id
    with version 1 of the library's key, and whose sealed title is the
    book id, so other devices find it by listing the library. A round
    pulls only the books whose log moved past this device's position.
  - Pictures (`PictureSync`): after the rows, each picture of a synced book
    that this device has and hasn't sent (`sync_sent_pictures`) goes to
    the `honyakuai_files` bucket sealed with the book's key
    (`EncryptedFileStore`), named by an HMAC of its hash; pictures a row
    names and this device lacks come down into `BookImageStore`.
  - `LibrarySync.pulled` → `showPulledChanges` bumps
    `bookStructureRevisionProvider` and reloads covers; everything else
    follows drift's table streams.
  - Reset database replaces the file, so it is local only: the next round
    pulls the account's library again. The reader's place syncs
    in the book's row (`books.reading_place`). Not synced: saved library
    chats.
  - Tests: test/account/library_sync_test.dart runs two devices on
    encrypted_sync's fake cloud and keys.

- **A library per account** (features/account/domain/account_storage.dart,
  account_switching.dart): each account that signs in on the device has
  its own database, and the books added signed out have one too (the
  `account_databases` package: `databases/unsigned/` and
  `databases/accounts/<id>/` in the support folder, each with its
  `book_images`, `reader_images` and `library_chats`). `databaseFolder()` is the open one's
  folder, and `AppDatabase()` the open one, which `databaseProvider`
  follows.
  - A switch first stops running work (`stopRunningWork`: web novel
    imports through their cancel tokens, and the translation run through
    `cancelTranslation`, waiting until each has saved what it finished),
    then the sync round, puts an empty
    database in memory in place of the shared one, opens the next, and
    goes back to the library screen.
  - Sign out in the account card runs `signOutSaving`: running work stops as
    above, a last sync round sends it while still signed in, and only then
    the account signs out, behind a progress dialog.
  - `accountSwitchingProvider`, kept alive by `AccountDatabaseQuestions`
    under the navigator, follows the signed-in account, and asks the merge
    question and the deleted-account question.
  - A merge copies the synced tables with `drift_row_sync`'s
    `copyRowsFrom`, as if another device sent them; a book that came in
    keeps its file paths, `images_stored_at` and `download_state`. The
    model conversations stay behind. Library chats come along, their shelf
    cards with the new keys of the series and shelves (`mergeChats`).
  - Library chats that builds before kept for all accounts together
    (`Documents/HonyakuAI/novel_searches`) go to the library open at the
    next start, with their shelf cards closed (`adoptSharedChats`).
  - The device's binding to an account is the library's account: the
    signed-out library syncs with none. On the first start of this build
    the old library goes to the account the device synced with
    (`accountSync.accountId`), or else to the signed-out books.
  - Backup and restore cover the open library.

## 13. Dependency wiring

Riverpod providers in `lib/core/providers` assemble the runtime:
settings (`settings_provider.dart`, with initializer and auto-save
providers watched by `TranslatorApp`), the database, the AI service (with
the sampling settings, `aiSamplingProvider`, which the package filters to
what each provider takes), the
open project (`currentProjectIdProvider`) and the orchestrator
(`translation_providers.dart`). Feature providers sit next to their
features. Widgets stay thin; domain classes take their dependencies in
constructors and are tested without Flutter where possible.

## 14. Builds and tests

- `CI` (pull requests) runs `flutter analyze` and a smoke set of test
  files, one from each step of a translation; started by hand it runs the
  full suite instead, which is otherwise run locally before a pull request.
  A file that ended only in a `flutter_tester` segfault is run again.
- `Build` (manual) makes the Android, Windows, Linux, macOS and iOS builds
  and the packages for Google Play, the App Store and the Microsoft Store,
  and can send those in. Both check out the shared packages at the commits
  `pubspec.yaml` pins with the `PACKAGES_TOKEN` secret; the other secrets
  are listed at the top of `build.yml`.
- Its beta channel builds with `--dart-define=BETA=all`: the same
  app on the same key, with `-beta` in its file names. `lib/core/beta.dart`
  answers `isBeta(feature)` for a feature still in beta (a value of an enum
  of its own) and `isBetaBuild`; a beta build reads
  `update-feed-beta.json`, which only beta builds are released to, and its
  version says beta. Data a beta feature keeps is read, kept and synced by
  every build.
- Tests live under `test/`, grouped by feature. Drift widget tests close
  their database inside `runAsync` after pumping an empty widget, or the
  test hangs.
