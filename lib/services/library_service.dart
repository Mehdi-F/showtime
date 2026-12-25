import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../logic/rewatch.dart';
import '../models/library_item.dart';
import '../models/rewatch_run.dart';

class LibraryService {
  final FirebaseFirestore _firestore;

  LibraryService({FirebaseFirestore? firestore}) : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _libraryRef(String uid) =>
      _firestore.collection('users').doc(uid).collection('library');

  // One malformed document used to fail the whole snapshot, so the library
  // stopped updating; it's now skipped on its own.
  Stream<List<LibraryItem>> watchLibrary(String uid) {
    return _libraryRef(uid).snapshots().map((snapshot) {
      final items = <LibraryItem>[];
      for (final doc in snapshot.docs) {
        try {
          items.add(LibraryItem.fromMap(doc.id, doc.data()));
        } catch (e) {
          debugPrint('Skipping library item ${doc.id}: $e');
        }
      }
      return items;
    });
  }

  Future<LibraryItem> addToLibrary({required String uid, required int tmdbId, required String type}) async {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: type);
    final item = LibraryItem(
      docId: docId,
      tmdbId: tmdbId,
      type: type,
      status: 'watching',
      addedAt: DateTime.now(),
      watchedEpisodes: const {},
      watched: false,
      watchedAt: null,
    );
    await _libraryRef(uid).doc(docId).set(item.toMap());
    return item;
  }

  /// Creates a tv LibraryItem with a pre-populated watched-episodes map and
  /// favorite flag in a single write. Used by the TV Time import — assumes
  /// the show isn't already in the library (callers must dedupe first).
  Future<void> importTvShow({
    required String uid,
    required int tmdbId,
    required Map<String, bool> watchedEpisodes,
    required bool favorite,
  }) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'tv');
    final item = LibraryItem(
      docId: docId,
      tmdbId: tmdbId,
      type: 'tv',
      status: 'watching',
      addedAt: DateTime.now(),
      watchedEpisodes: watchedEpisodes,
      watched: false,
      watchedAt: null,
      favorite: favorite,
    );
    return _libraryRef(uid).doc(docId).set(item.toMap());
  }

  Future<void> markEpisodeWatched({
    required String uid,
    required int tmdbId,
    required int season,
    required int episode,
    required bool watched,
  }) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'tv');
    final key = 's${season}e$episode';
    return _libraryRef(uid).doc(docId).update({
      'watchedEpisodes.$key': watched,
      'episodeWatchedAt.$key': watched ? DateTime.now().toIso8601String() : FieldValue.delete(),
      'lastActivityAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> markSeasonWatched({
    required String uid,
    required int tmdbId,
    required int season,
    required List<int> episodeNumbers,
    required bool watched,
  }) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'tv');
    final now = DateTime.now().toIso8601String();
    final updates = <String, dynamic>{
      for (final episode in episodeNumbers) 'watchedEpisodes.s${season}e$episode': watched,
      for (final episode in episodeNumbers)
        'episodeWatchedAt.s${season}e$episode': watched ? now : FieldValue.delete(),
      'lastActivityAt': now,
    };
    return _libraryRef(uid).doc(docId).update(updates);
  }

  /// Sets an arbitrary set of episodes (possibly spanning multiple seasons)
  /// watched/unwatched in a single write. Used by the "mark all" action.
  Future<void> setEpisodesWatched({
    required String uid,
    required int tmdbId,
    required List<String> episodeKeys,
    required bool watched,
  }) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'tv');
    final now = DateTime.now().toIso8601String();
    final updates = <String, dynamic>{
      for (final key in episodeKeys) 'watchedEpisodes.$key': watched,
      for (final key in episodeKeys) 'episodeWatchedAt.$key': watched ? now : FieldValue.delete(),
      'lastActivityAt': now,
    };
    return _libraryRef(uid).doc(docId).update(updates);
  }

  /// Increments the rewatch counter for the given episodes by 1 each, and
  /// bumps them back to the top of the watch history.
  Future<void> incrementRewatch({
    required String uid,
    required int tmdbId,
    required List<String> episodeKeys,
  }) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'tv');
    final now = DateTime.now().toIso8601String();
    // Firestore refuses more than 500 increments on one document at once, so
    // "+1 Revue" on a very long series is sent in several writes.
    final batches = <Future<void>>[];
    for (var i = 0; i < episodeKeys.length; i += 400) {
      final chunk = episodeKeys.skip(i).take(400);
      batches.add(_libraryRef(uid).doc(docId).update({
        for (final key in chunk) 'episodeRewatchCounts.$key': FieldValue.increment(1),
        for (final key in chunk) 'episodeWatchedAt.$key': now,
        'lastActivityAt': now,
      }));
    }
    return Future.wait(batches);
  }

  /// Starts tracking a rewatch (replacing any previous one).
  Future<void> startRewatch({
    required String uid,
    required int tmdbId,
    required RewatchRun run,
  }) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'tv');
    return _libraryRef(uid).doc(docId).update({
      'rewatch': run.toMap(),
      'lastActivityAt': DateTime.now().toIso8601String(),
    });
  }

  /// Saves the result of ticking or unticking episodes in a rewatch.
  Future<void> applyRewatchChange({
    required String uid,
    required int tmdbId,
    required RewatchChange change,
  }) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'tv');
    return _libraryRef(uid).doc(docId).update({
      'rewatch': change.run?.toMap() ?? FieldValue.delete(),
      for (final e in change.counts.entries)
        'episodeRewatchCounts.${e.key}': e.value > 0 ? e.value : FieldValue.delete(),
      for (final e in change.watchedAt.entries)
        'episodeWatchedAt.${e.key}': e.value?.toIso8601String() ?? FieldValue.delete(),
      if (change.completedRewatches != null) 'completedRewatches': change.completedRewatches,
      'lastActivityAt': DateTime.now().toIso8601String(),
    });
  }

  /// Stops a rewatch. Episodes already rewatched keep their count.
  Future<void> stopRewatch({required String uid, required int tmdbId}) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'tv');
    return _libraryRef(uid).doc(docId).update({'rewatch': FieldValue.delete()});
  }

  /// Resets the rewatch counters for the given episodes back to zero (i.e.
  /// "watched once") without touching their watched state — used by "Vue une
  /// fois" to correct an accidental rewatch count.
  Future<void> resetRewatch({
    required String uid,
    required int tmdbId,
    required List<String> episodeKeys,
    bool wholeSeries = false,
  }) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'tv');
    final updates = <String, dynamic>{
      for (final key in episodeKeys) 'episodeRewatchCounts.$key': FieldValue.delete(),
      if (wholeSeries) 'completedRewatches': FieldValue.delete(),
    };
    return _libraryRef(uid).doc(docId).update(updates);
  }

  Future<void> markMovieWatched({required String uid, required int tmdbId, required bool watched}) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'movie');
    return _libraryRef(uid).doc(docId).update({
      'watched': watched,
      'watchedAt': watched ? DateTime.now().toIso8601String() : null,
    });
  }

  /// Increments the rewatch counter for a movie and bumps its watched date,
  /// used when re-checking an already-watched movie ("+1 Revue").
  Future<void> incrementMovieRewatch({required String uid, required int tmdbId}) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'movie');
    return _libraryRef(uid).doc(docId).update({
      'movieRewatchCount': FieldValue.increment(1),
      'watchedAt': DateTime.now().toIso8601String(),
    });
  }

  /// Resets a movie's rewatch counter back to zero ("watched once").
  Future<void> resetMovieRewatch({required String uid, required int tmdbId}) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'movie');
    return _libraryRef(uid).doc(docId).update({'movieRewatchCount': 0});
  }

  Future<void> removeFromLibrary({required String uid, required int tmdbId, required String type}) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: type);
    return _libraryRef(uid).doc(docId).delete();
  }

  Future<void> setSkipGapPrompt({required String uid, required int tmdbId, required bool skip}) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'tv');
    return _libraryRef(uid).doc(docId).update({'skipGapPrompt': skip});
  }

  Future<void> setNotificationsEnabled({
    required String uid,
    required int tmdbId,
    required bool enabled,
  }) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: 'tv');
    return _libraryRef(uid).doc(docId).update({'notificationsEnabled': enabled});
  }

  Future<void> toggleFavorite({
    required String uid,
    required int tmdbId,
    required String type,
    required bool favorite,
  }) {
    final docId = LibraryItem.buildDocId(tmdbId: tmdbId, type: type);
    return _libraryRef(uid).doc(docId).update({
      'favorite': favorite,
      'favoritedAt': favorite ? DateTime.now().toIso8601String() : null,
    });
  }
}
