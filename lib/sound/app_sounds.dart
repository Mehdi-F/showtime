import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show BuildContext;

import '../ambiance/ambiance.dart';

/// The app's short sounds. [check] changes with the ambiance.
enum Sfx { check, uncheck, add, favorite, complete, dice }

/// Plays a sound for what the user just did, unless they turned them off.
class AppSounds {
  AppSounds._();

  /// Kept up to date by SettingsProvider.
  static bool enabled = true;

  /// What makes the noise; tests put their own.
  static SoundOutput output = DeviceSoundOutput();

  static String fileOf(Sfx sfx, Ambiance ambiance) =>
      sfx == Sfx.check && ambiance != Ambiance.none ? 'check_${ambiance.name}.wav' : '${sfx.name}.wav';

  static void play(BuildContext context, Sfx sfx) {
    if (enabled) output.effect(fileOf(sfx, context.ambiance));
  }

  /// Gets the most common one ready, so that the first tick isn't late.
  static void warmUp(Ambiance ambiance) {
    if (enabled) output.prepare(fileOf(Sfx.check, ambiance));
  }
}

abstract class SoundOutput {
  void prepare(String file);
  void effect(String file);
  SoundDeck deck();
}

/// Plays one long track at a time, for the recap.
abstract class SoundDeck {
  Future<void> load(SceneTrack track);
  Future<void> play({double from = 0});
  Future<void> pause();
  Future<void> setVolume(double volume);
  Future<void> dispose();
}

/// A scene's sound: a file of assets/sounds, or one put together on the spot.
class SceneTrack {
  final String? file;
  final Uint8List? wav;

  const SceneTrack.file(String this.file) : wav = null;
  const SceneTrack.wav(Uint8List this.wav) : file = null;
}

class DeviceSoundOutput implements SoundOutput {
  final _effects = <String, Future<AudioPlayer>>{};

  // Interface sounds: on Android they follow the ringer, so they keep quiet
  // on a silenced phone, and they leave the music that's playing alone.
  static final _effectContext = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.assistanceSonification,
      audioFocus: AndroidAudioFocus.none,
    ),
  );

  Future<AudioPlayer> _effect(String file) => _effects.putIfAbsent(file, () async {
        final player = AudioPlayer();
        await player.setAudioContext(_effectContext);
        await player.setPlayerMode(PlayerMode.lowLatency);
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setSource(AssetSource('sounds/$file', mimeType: 'audio/wav'));
        return player;
      });

  // A sound that can't be played must never get in the way of the action.
  Future<void> _quietly(String file, Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('Sound $file failed: $e');
      unawaited(_effects.remove(file)?.then((p) => p.dispose()).catchError((_) {}));
    }
  }

  @override
  void prepare(String file) => _quietly(file, () => _effect(file));

  @override
  void effect(String file) => _quietly(file, () async {
        final player = await _effect(file);
        await player.stop();
        await player.resume();
      });

  @override
  SoundDeck deck() => _DeviceDeck();
}

class _DeviceDeck implements SoundDeck {
  // The recap is a film: it uses the media volume, over lowered music.
  static final _context = AudioContext(
    android: const AudioContextAndroid(audioFocus: AndroidAudioFocus.gainTransientMayDuck),
  );

  final _player = AudioPlayer();
  bool _moved = false; // already played since it was loaded

  @override
  Future<void> load(SceneTrack track) async {
    _moved = false;
    await _player.setAudioContext(_context);
    await _player.setReleaseMode(ReleaseMode.stop);
    final file = track.file, wav = track.wav;
    if (file != null) {
      await _player.setSource(AssetSource('sounds/$file', mimeType: 'audio/mpeg'));
    } else if (wav != null) {
      await _player.setSource(BytesSource(wav, mimeType: 'audio/wav'));
    }
  }

  @override
  Future<void> play({double from = 0}) async {
    // The player answers once it has moved. Should that answer get lost, a
    // sound slightly off is better than none.
    if (_moved || from > .06) {
      await _player
          .seek(Duration(microseconds: (from * 1e6).round()))
          .timeout(const Duration(milliseconds: 500), onTimeout: () {});
    }
    _moved = true;
    await _player.resume();
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> dispose() => _player.dispose();
}
