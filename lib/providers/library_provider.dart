import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/library_item.dart';
import '../services/home_widget_service.dart';
import '../services/library_service.dart';

class LibraryProvider extends ChangeNotifier {
  final LibraryService _libraryService;
  StreamSubscription<List<LibraryItem>>? _subscription;
  List<LibraryItem> _items = [];
  String? _uid;
  bool _loaded = false;

  LibraryProvider(this._libraryService);

  List<LibraryItem> get items => _items;

  // False from app start until the Firestore stream's first snapshot lands.
  // Callers that need to know "is this really the user's whole library, or
  // just the empty placeholder before the stream connects" must wait for
  // this instead of treating an empty `items` as authoritative.
  bool get isLoaded => _loaded;

  void watch(String uid) {
    if (_uid == uid && _subscription != null) return;
    _subscription?.cancel();
    _uid = uid;
    _loaded = false;
    _subscription = _libraryService.watchLibrary(uid).listen(
      (items) {
        _items = items;
        _loaded = true;
        notifyListeners();
        if (!kIsWeb) updateLibraryWidget(items);
      },
      onError: (Object e) {
        // Keep whatever was last shown; Firestore retries transient errors
        // itself. Without a handler every error surfaced as an uncaught
        // exception.
        debugPrint('Library stream error: $e');
      },
    );
  }

  /// Called on sign-out. Before this, the old listener stayed registered
  /// (and died on the permission error that follows a sign-out), and signing
  /// back in with the same account skipped re-subscribing because the uid
  /// hadn't changed — the library then never updated again until a restart.
  /// Doesn't notify: it runs while the signed-in screens are being torn down.
  void stop([String? uid]) {
    // A newer session (another account) may already be watching.
    if (uid != null && uid != _uid) return;
    _subscription?.cancel();
    _subscription = null;
    _uid = null;
    _items = [];
    _loaded = false;
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
