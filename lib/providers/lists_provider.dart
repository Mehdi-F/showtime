import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/watch_list.dart';
import '../services/lists_service.dart';

class ListsProvider extends ChangeNotifier {
  final ListsService _listsService;
  StreamSubscription<List<WatchList>>? _subscription;
  List<WatchList> _lists = [];
  String? _uid;

  ListsProvider(this._listsService);

  List<WatchList> get lists => _lists;

  void watch(String uid) {
    if (_uid == uid && _subscription != null) return;
    _subscription?.cancel();
    _uid = uid;
    _subscription = _listsService.watchLists(uid).listen(
      (lists) {
        _lists = lists;
        notifyListeners();
      },
      onError: (Object e) => debugPrint('Lists stream error: $e'),
    );
  }

  /// See LibraryProvider.stop.
  void stop([String? uid]) {
    // A newer session (another account) may already be watching.
    if (uid != null && uid != _uid) return;
    _subscription?.cancel();
    _subscription = null;
    _uid = null;
    _lists = [];
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
