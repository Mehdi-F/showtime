// Files on Android/desktop, IndexedDB in the browser. Before this split the
// cache only used dart:io files, which don't exist on the web, so the web
// build had no cache at all and re-downloaded the whole library from TMDB on
// every visit.
export 'body_store_base.dart';
export 'body_store_io.dart' if (dart.library.js_interop) 'body_store_web.dart';
