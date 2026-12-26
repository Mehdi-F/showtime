import 'package:flutter/foundation.dart';

import 'app_sounds.dart';

/// The recap's sound, scene by scene, kept in step with the picture. Two
/// decks: while one plays a scene, the other gets the next one ready, so it
/// starts right on the cut.
class FilmSound {
  /// Builds a scene's track, or null when it has none.
  final Future<SceneTrack?> Function(int scene) trackOf;

  /// Where the picture is, in seconds into the scene.
  final double Function() clock;
  final int sceneCount;

  final List<_Deck> _decks;
  int _order = 0; // goes up with every request; late answers are dropped
  bool _disposed = false;

  FilmSound({required this.trackOf, required this.clock, required this.sceneCount})
      : _decks = [_Deck(AppSounds.output.deck()), _Deck(AppSounds.output.deck())];

  /// Plays [scene] from wherever the picture is.
  /// Done once it plays.
  Future<void> start(int scene) {
    final order = ++_order;
    bool isCurrent() => order == _order && !_disposed;
    _silence();
    late _Deck deck;
    final started = _queue(isCurrent, () async {
      deck = _decks.firstWhere((d) => d.scene == scene, orElse: () => _decks.first);
      await _load(deck, scene);
      if (!isCurrent() || !deck.hasTrack) return;
      await deck.setVolume(1);
      await deck.play(clock());
      // Paused or skipped in the meantime.
      if (!isCurrent()) await deck.pause();
    });
    if (scene + 1 < sceneCount) {
      _queue(isCurrent, () => _load(_decks.firstWhere((d) => d != deck), scene + 1));
    }
    return started;
  }

  void pause() {
    _order++;
    _silence();
  }

  // Right away, whatever is still being loaded.
  void _silence() {
    for (final d in _decks) {
      if (d.playing) _quietly(d.pause);
    }
  }

  /// For the end of the credits, whose length depends on the names.
  Future<void> setVolume(double volume) => _quietly(() async {
        for (final d in _decks) {
          if (d.playing) await d.setVolume(volume);
        }
      });

  Future<void> dispose() async {
    _disposed = true;
    _order++;
    for (final d in _decks) {
      await _quietly(d.deck.dispose);
    }
  }

  Future<void> _load(_Deck deck, int scene) async {
    if (deck.scene == scene) return;
    deck.scene = null;
    final track = await trackOf(scene);
    if (_disposed) return;
    deck.hasTrack = track != null;
    if (track != null) await deck.deck.load(track);
    deck.scene = scene;
  }

  // One at a time, and only what still matters: skipping quickly through the
  // scenes must not leave two of them playing.
  Future<void> _last = Future.value();

  Future<void> _queue(bool Function() isCurrent, Future<void> Function() action) {
    return _last = _last.then((_) async {
      if (isCurrent()) await _quietly(action);
    });
  }

  // No sound is no reason to stop the film.
  Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('Recap sound failed: $e');
    }
  }
}

class _Deck {
  final SoundDeck deck;
  int? scene;
  bool hasTrack = false;
  bool playing = false;

  _Deck(this.deck);

  Future<void> play(double from) async {
    playing = true;
    await deck.play(from: from);
  }

  Future<void> pause() async {
    playing = false;
    await deck.pause();
  }

  Future<void> setVolume(double volume) => deck.setVolume(volume);
}
