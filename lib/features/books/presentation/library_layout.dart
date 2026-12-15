import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../services/app_logger.dart';

/// The narrowest window where the library keeps its list on the left and
/// shows the open book (or Find a novel) on the right, instead of opening
/// them as pages of their own.
const librarySplitMinWidth = 1000.0;

/// Whether a window of this size shows the library split in two.
bool librarySplits(Size size) => size.width >= librarySplitMinWidth;

/// What the right side of a split library shows.
sealed class LibraryPane {
  const LibraryPane();
}

/// A book's page.
final class BookPane extends LibraryPane {
  const BookPane(this.bookId);

  final String bookId;

  @override
  bool operator ==(Object other) => other is BookPane && other.bookId == bookId;

  @override
  int get hashCode => bookId.hashCode;
}

/// Find a novel.
final class FindNovelPane extends LibraryPane {
  const FindNovelPane();

  @override
  bool operator ==(Object other) => other is FindNovelPane;

  @override
  int get hashCode => 0;
}

/// What the split library shows on its right side, or null for nothing
/// chosen yet. A narrow window ignores it.
final libraryPaneProvider = StateProvider<LibraryPane?>((ref) => null);

/// Whether the library on the app's first page is split in two right now,
/// so what opens a book's page or Find a novel shows it there instead of
/// pushing a page. Kept by the library as it builds.
abstract final class LibrarySplit {
  static bool active = false;

  /// Whether [navigator]'s first page is a split library.
  static bool on(NavigatorState navigator) =>
      active && librarySplits(MediaQuery.sizeOf(navigator.context));
}

/// How wide the split library's list is, once its line has been dragged;
/// null keeps the default share of the window. Remembered between runs.
final libraryListWidthProvider =
    StateNotifierProvider<LibraryListWidth, double?>(
      (ref) => LibraryListWidth(ref),
    );

class LibraryListWidth extends StateNotifier<double?> {
  LibraryListWidth(this._ref) : super(_load(_ref));

  final Ref _ref;
  static const _key = 'library_list_width';

  static double? _load(Ref ref) {
    try {
      return ref.read(sharedPreferencesProvider).getDouble(_key);
    } catch (e) {
      // A layout preference: without it the list takes its usual width.
      AppLogger().d('Could not read the library list width', error: e);
      return null;
    }
  }

  void set(double width) {
    state = width;
    try {
      _ref.read(sharedPreferencesProvider).setDouble(_key, width);
    } catch (e) {
      AppLogger().d('Could not save the library list width', error: e);
    }
  }
}

/// The list's width in a window [windowWidth] wide when nothing was saved.
double defaultLibraryListWidth(double windowWidth) =>
    (windowWidth * 0.36).clamp(360.0, 460.0);
