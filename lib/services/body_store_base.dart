/// A TMDB response body kept on the device, with the moment it was saved.
class StoredBody {
  final String body;
  final DateTime savedAt;

  const StoredBody(this.body, this.savedAt);
}

/// Where TMDB response bodies live between launches.
///
/// Every method may throw (no storage on this platform, quota, I/O error);
/// callers treat a failure as "nothing stored" and carry on.
abstract class BodyStore {
  Future<StoredBody?> read(String key);
  Future<void> write(String key, String body);
  Future<void> delete(String key);
  Future<void> clear();
}

/// In-memory store, used by tests and as a fallback.
class MemoryBodyStore implements BodyStore {
  final Map<String, StoredBody> entries = {};

  @override
  Future<StoredBody?> read(String key) async => entries[key];

  @override
  Future<void> write(String key, String body) async {
    entries[key] = StoredBody(body, DateTime.now());
  }

  @override
  Future<void> delete(String key) async {
    entries.remove(key);
  }

  @override
  Future<void> clear() async => entries.clear();
}
