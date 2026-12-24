/// [path], as a book's file names one of its own, with its escapes read
/// (`cover%20page.jpg`). One that isn't escaped but has a percent sign in
/// it (`100%.jpg`) is the name as it is.
String unescapedPath(String path) {
  try {
    return Uri.decodeFull(path);
  } on ArgumentError {
    return path;
  }
}
