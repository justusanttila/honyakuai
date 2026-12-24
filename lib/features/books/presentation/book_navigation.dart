import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';

import '../../projects/presentation/project_controller.dart';
import '../../reader/data/reading_places.dart';
import '../../reader/presentation/reader_view.dart';
import '../../review/presentation/review_providers.dart';
import '../../translation/presentation/screens/translation_screen.dart';
import 'book_screen.dart';
import 'library_layout.dart';

/// The book whose reader is taking a noticeable moment to open; null
/// otherwise, also while one opens at once, so its button doesn't flicker.
final openingReaderProvider = StateProvider<String?>((ref) => null);

/// The app's screens stack up as Library → a book's page → its Translate
/// and Review tabs, with the reader over either. These open a book's
/// screens from anywhere, keeping that order: a screen of the book that is
/// already open is gone back to rather than opened twice. The one
/// exception: Translate and Review opened from the book's reader go over
/// the reader, so going back returns to the same page of the book.
///
/// On a wide window the library is split in two ([LibrarySplit]) and a
/// book's page shows on its right side instead of as a page of its own.
abstract final class BookRoutes {
  static String page(String bookId) => '/book/$bookId';
  static String work(String bookId) => '/work/$bookId';
  static String read(String bookId) => '/read/$bookId';

  /// Whether [bookId], still downloading, has the chapter it is read at
  /// here: the reader opens on it, and the rest comes meanwhile.
  static Future<bool> _canStart(
    ProviderContainer container,
    String bookId,
  ) async => (await ReadingPlaces(
    container.read(databaseProvider),
    container.read(sharedPreferencesProvider),
  ).arrivedOf(bookId)).ready;

  /// Whether [bookId] is only in the cloud: its page downloads it before
  /// it can be read or translated.
  static Future<bool> _inCloud(
    ProviderContainer container,
    String bookId,
  ) async =>
      (await container.read(databaseProvider).booksDao.getBook(bookId))
          ?.downloadState !=
      null;

  /// Opens [bookId]'s page.
  static Future<void> openPage(BuildContext context, String bookId) =>
      openPageWith(
        Navigator.of(context),
        ProviderScope.containerOf(context, listen: false),
        bookId,
      );

  /// [openPage] for callers whose own context may be gone by then, such
  /// as a dialog that closed itself.
  static Future<void> openPageWith(
    NavigatorState navigator,
    ProviderContainer container,
    String bookId,
  ) async {
    if (!await container.read(projectControllerProvider).showBook(bookId)) {
      return;
    }
    if (!navigator.mounted) return;
    if (LibrarySplit.on(navigator)) {
      _back(navigator, const {});
      _showInLibrary(container, bookId);
      return;
    }
    _back(navigator, {page(bookId)});
    if (!_isOn(navigator, page(bookId))) _pushPage(navigator, bookId);
  }

  /// Shows [bookId]'s page on the right side of the split library.
  static void _showInLibrary(ProviderContainer container, String bookId) {
    container.read(libraryPaneProvider.notifier).state = BookPane(bookId);
  }

  /// Opens [bookId] on the Translate (0) or Review (1) tab.
  static Future<void> openWork(
    BuildContext context,
    String bookId, {
    int tab = 0,
  }) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final navigator = Navigator.of(context);
    if (await _inCloud(container, bookId)) {
      return openPageWith(navigator, container, bookId);
    }
    if (!await container.read(projectControllerProvider).showBook(bookId)) {
      return;
    }
    if (!navigator.mounted) return;
    if (_isOn(navigator, read(bookId))) {
      // From the reader: stack over it, so back comes to it again.
      _pushWork(navigator, bookId, tab);
      return;
    }
    _back(navigator, {page(bookId), work(bookId)});
    if (_isOn(navigator, work(bookId))) {
      container.read(mainTabRequestProvider.notifier).state = tab;
      return;
    }
    if (LibrarySplit.on(navigator) && !_isOn(navigator, page(bookId))) {
      // Back from the work screen lands on the book in the library.
      _back(navigator, const {});
      _showInLibrary(container, bookId);
    } else if (!_isOn(navigator, page(bookId))) {
      _pushPage(navigator, bookId);
    }
    _pushWork(navigator, bookId, tab);
  }

  static void _pushWork(NavigatorState navigator, String bookId, int tab) {
    navigator.push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: work(bookId)),
        builder: (_) => TranslationScreen(initialTab: tab),
      ),
    );
  }

  /// Whether a reader is on its way.
  static bool _openingReader = false;

  /// How long opening a book takes before its button says so.
  static const openingShowsAfter = Duration(milliseconds: 200);

  /// Opens the reader on [bookId] where it was left. More taps do nothing
  /// until it is there, and when that takes a moment
  /// [openingReaderProvider] names the book.
  static Future<void> openReader(BuildContext context, String bookId) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final navigator = Navigator.of(context);
    if (_openingReader) return;
    _openingReader = true;
    final opening = container.read(openingReaderProvider.notifier);
    final shows = Timer(openingShowsAfter, () => opening.state = bookId);
    final bool inCloud;
    try {
      inCloud =
          await _inCloud(container, bookId) &&
          !await _canStart(container, bookId);
      if (!inCloud &&
          !await container.read(projectControllerProvider).showBook(bookId)) {
        return;
      }
    } finally {
      _openingReader = false;
      shows.cancel();
      if (opening.mounted) opening.state = null;
    }
    if (inCloud) return openPageWith(navigator, container, bookId);
    // A second reader over an open one would have Back land on the place
    // the first still shows.
    if (!navigator.mounted || _isOn(navigator, read(bookId))) return;
    await navigator.push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: read(bookId)),
        builder: (_) => ReaderView.screen(bookId),
      ),
    );
  }

  /// Opens [bookId]'s page as a page of its own, as a narrow window does.
  static void pushPage(NavigatorState navigator, String bookId) =>
      _pushPage(navigator, bookId);

  static void _pushPage(NavigatorState navigator, String bookId) {
    navigator.push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: page(bookId)),
        builder: (_) => BookScreen(bookId: bookId),
      ),
    );
  }

  /// Goes back to the newest route named in [names], or to the first.
  static void _back(NavigatorState navigator, Set<String> names) {
    navigator.popUntil(
      (route) => route.isFirst || names.contains(route.settings.name),
    );
  }

  static bool _isOn(NavigatorState navigator, String name) {
    var on = false;
    navigator.popUntil((route) {
      on = route.settings.name == name;
      return true;
    });
    return on;
  }
}
