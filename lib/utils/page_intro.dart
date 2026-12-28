/// How much of the logo the site's page has traced while downloading the app,
/// from 0 to 1. Asking for it stops the page there: the app carries on from
/// that very point. Always 0 on Android, which has no such page.
library;

export 'page_intro_stub.dart' if (dart.library.js_interop) 'page_intro_web.dart';
