import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:showtime/sound/app_sounds.dart';
import 'package:showtime/sound/film_sound.dart';

import '../../test_screens/harness.dart';

void main() {
  late FakeSoundOutput output;
  late double clock;
  setUp(() {
    AppSounds.output = output = FakeSoundOutput();
    clock = 0;
  });

  FilmSound film({Future<SceneTrack?> Function(int)? trackOf}) => FilmSound(
        trackOf: trackOf ?? (i) async => SceneTrack.file('$i'),
        clock: () => clock,
        sceneCount: 4,
      );
  Future<void> rest() => Future<void>.delayed(const Duration(milliseconds: 5));
  List<String?> playing() => [for (final d in output.decks) if (d.playing) d.loaded];

  test('plays a scene and gets the next one ready', () async {
    final sound = film();
    await sound.start(0);
    await rest();
    expect(playing(), ['0']);
    expect(output.decks.map((d) => d.loaded), containsAll(['0', '1']));
    await sound.start(1);
    await rest();
    expect(playing(), ['1']);
    expect(output.decks.map((d) => d.loaded), containsAll(['1', '2']));
  });

  test('skipping quickly leaves only the last one playing', () async {
    final sound = film(trackOf: (i) async {
      await Future<void>.delayed(const Duration(milliseconds: 2));
      return SceneTrack.file('$i');
    });
    unawaited(sound.start(0));
    unawaited(sound.start(1));
    unawaited(sound.start(2));
    await sound.start(3);
    await rest();
    expect(playing(), ['3']);
  });

  test('a scene that took time to load joins the picture where it is', () async {
    final ready = Completer<void>();
    final sound = film(trackOf: (i) async {
      await ready.future;
      return SceneTrack.file('$i');
    });
    final started = sound.start(0);
    clock = .8;
    ready.complete();
    await started;
    expect(output.decks.firstWhere((d) => d.playing).from, .8);
  });

  test('pausing while it loads keeps it quiet, and resuming picks it up', () async {
    final sound = film();
    unawaited(sound.start(0));
    sound.pause();
    await rest();
    expect(playing(), isEmpty);
    clock = 2;
    await sound.start(0);
    expect(playing(), ['0']);
    expect(output.decks.firstWhere((d) => d.playing).from, 2);
  });

  test('a track that fails does not stop the others', () async {
    final sound = film(trackOf: (i) async => i == 1 ? throw StateError('no') : SceneTrack.file('$i'));
    await sound.start(0);
    await rest();
    await sound.start(1);
    await rest();
    expect(playing(), isEmpty);
    await sound.start(2);
    expect(playing(), ['2']);
  });

  test('closing silences everything', () async {
    final sound = film();
    await sound.start(0);
    await sound.dispose();
    expect(output.decks.every((d) => d.disposed && !d.playing), isTrue);
  });
}
