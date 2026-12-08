/// Where a book's content is, as `books.download_state` says. Null there
/// means it is on this device.
abstract final class BookDownload {
  /// Only in the cloud: the library lists it, its chapters aren't here.
  static const cloud = 'cloud';

  /// Coming down at the next sync round.
  static const downloading = 'downloading';
}
