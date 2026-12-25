import 'package:idb_shim/idb_browser.dart';

import 'body_store_base.dart';

/// IndexedDB-backed store for the web build. localStorage (what
/// SharedPreferences uses on the web) is capped at a few MB and blocks the
/// page while it reads, so it can't hold a library's worth of TMDB data.
class IndexedDbBodyStore implements BodyStore {
  static const _dbName = 'showtime_tmdb_cache';
  static const _storeName = 'bodies';

  Future<Database>? _db;

  Future<Database> _open() {
    return _db ??= idbFactoryBrowser.open(
      _dbName,
      version: 1,
      onUpgradeNeeded: (VersionChangeEvent event) {
        final db = event.database;
        if (!db.objectStoreNames.contains(_storeName)) {
          db.createObjectStore(_storeName);
        }
      },
    );
  }

  @override
  Future<StoredBody?> read(String key) async {
    final db = await _open();
    final txn = db.transaction(_storeName, idbModeReadOnly);
    final value = await txn.objectStore(_storeName).getObject(key);
    await txn.completed;
    if (value is! Map) return null;
    final body = value['b'];
    final savedAt = value['t'];
    if (body is! String || savedAt is! num) return null;
    return StoredBody(body, DateTime.fromMillisecondsSinceEpoch(savedAt.toInt()));
  }

  @override
  Future<void> write(String key, String body) async {
    final db = await _open();
    final txn = db.transaction(_storeName, idbModeReadWrite);
    await txn.objectStore(_storeName).put(<String, Object>{
      'b': body,
      't': DateTime.now().millisecondsSinceEpoch,
    }, key);
    await txn.completed;
  }

  @override
  Future<void> delete(String key) async {
    final db = await _open();
    final txn = db.transaction(_storeName, idbModeReadWrite);
    await txn.objectStore(_storeName).delete(key);
    await txn.completed;
  }

  @override
  Future<void> clear() async {
    final db = await _open();
    final txn = db.transaction(_storeName, idbModeReadWrite);
    await txn.objectStore(_storeName).clear();
    await txn.completed;
  }
}

BodyStore createBodyStore() => IndexedDbBodyStore();
