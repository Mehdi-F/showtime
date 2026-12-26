import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:showtime/ambiance/ambiance.dart';
import 'package:showtime/recap/ticket_pile.dart';
import 'package:showtime/sound/app_sounds.dart';
import 'package:showtime/sound/soundtrack.dart';

SoundSample _sample(String name) =>
    SoundSample.fromWav(ByteData.sublistView(File('assets/sounds/$name.wav').readAsBytesSync()));

/// How loud the sound is just after [at].
double _level(SoundSample s, double at, [double length = .04]) {
  final from = (at * soundRate).round(), to = min(s.data.length, from + (length * soundRate).round());
  var sum = 0.0;
  for (var i = from; i < to; i++) {
    sum += s.data[i] * s.data[i];
  }
  return sqrt(sum / max(1, to - from));
}

void main() {
  test('every sound the app asks for is there', () {
    for (final sfx in Sfx.values) {
      for (final ambiance in Ambiance.values) {
        final file = File('assets/sounds/${AppSounds.fileOf(sfx, ambiance)}');
        expect(file.existsSync(), isTrue, reason: file.path);
        final sample = SoundSample.fromWav(ByteData.sublistView(file.readAsBytesSync()));
        expect(sample.data.map((v) => v.abs()).reduce(max), inInclusiveRange(.2, .6), reason: file.path);
        // Nothing to wait for before hearing it.
        expect(_level(sample, 0, .05), greaterThan(.01), reason: file.path);
      }
    }
    for (final name in ['leader', 'days_1', 'days_2', 'days_3', 'curtain', 'credits', 'poster']) {
      expect(File('assets/sounds/recap_$name.mp3').existsSync(), isTrue, reason: name);
    }
  });

  test('months ring as they light up, and only those with episodes', () {
    final months = [10, 0, 0, 0, 4, 0, 0, 0, 0, 0, 0, 0];
    final wav = buildingTrack(months, seconds: 8.5, bell: _sample('recap_bell'), crickets: SoundSample(Float32List(10))).toWav();
    final sound = SoundSample.fromWav(ByteData.sublistView(wav));
    expect(sound.data.length, (8.5 * soundRate).ceil());
    expect(_level(sound, .3), 0);
    expect(_level(sound, .5), greaterThan(.03)); // January
    final may = .5 + 4 * .27;
    expect(_level(sound, may), greaterThan(_level(sound, may - .05) * 1.2));
    expect(_level(sound, 4.6), greaterThan(.03)); // the busiest month
  });

  test('a busy year does not saturate', () {
    final track = buildingTrack(List.filled(12, 300), seconds: 8.5, bell: _sample('recap_bell'), crickets: _sample('recap_crickets'));
    final data = SoundSample.fromWav(ByteData.sublistView(track.toWav())).data;
    expect(data.map((v) => v.abs()).reduce(max), lessThanOrEqualTo(.76));
  });

  test('each ticket is heard when it lands', () {
    for (final films in [1, 7, 250]) {
      final pile = TicketPile(size: const Size(393, 851), films: films);
      expect(pile.landings, hasLength(pile.count));
      for (final l in pile.landings) {
        expect(l.at, inInclusiveRange(.25, pile.lastDrop + 1.2));
        expect(l.speed, greaterThan(0));
      }
      final wav = ticketTrack(
        pile.landings,
        seconds: 7.5,
        taps: [for (var i = 1; i <= 3; i++) _sample('recap_ticket_$i')],
        till: _sample('recap_till'),
      ).toWav();
      final sound = SoundSample.fromWav(ByteData.sublistView(wav));
      expect(_level(sound, 0, .2), 0);
      for (final l in pile.landings) {
        expect(_level(sound, l.at), greaterThan(.02), reason: '$films films, at ${l.at}');
      }
    }
  });
}
