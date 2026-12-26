import 'dart:math';
import 'dart:typed_data';

/// The recap's sounds are 16-bit mono at this rate (tool/sounds).
const soundRate = 32000;

/// A short recorded piece, ready to be mixed.
class SoundSample {
  final Float32List data;

  SoundSample(this.data);

  /// Reads a 16-bit mono .wav.
  factory SoundSample.fromWav(ByteData wav) {
    var at = 12;
    while (at + 8 <= wav.lengthInBytes) {
      final size = wav.getUint32(at + 4, Endian.little);
      // "data"
      if (wav.getUint32(at) == 0x64617461) {
        final start = at + 8, count = min(size, wav.lengthInBytes - start) ~/ 2;
        final data = Float32List(count);
        for (var i = 0; i < count; i++) {
          data[i] = wav.getInt16(start + i * 2, Endian.little) / 32768;
        }
        return SoundSample(data);
      }
      at += 8 + size + (size & 1);
    }
    throw const FormatException('No data in this .wav');
  }
}

/// A scene's sound, put together from samples at the moments things happen
/// on screen: which months light up, when each ticket lands.
class Soundtrack {
  final Float32List _mix;

  Soundtrack(double seconds) : _mix = Float32List((seconds * soundRate).ceil());

  /// [semitones] retunes the sample.
  void add(SoundSample sample, double at, {double gain = 1, double semitones = 0}) {
    final step = pow(2, semitones / 12).toDouble(), data = sample.data;
    var from = 0.0;
    for (var i = (at * soundRate).round(); i < _mix.length; i++, from += step) {
      final k = from.floor();
      if (k + 1 >= data.length) break;
      if (i < 0) continue;
      final f = from - k;
      _mix[i] += (data[k] * (1 - f) + data[k + 1] * f) * gain;
    }
  }

  double get peak => _mix.fold(0, (m, v) => max(m, v.abs()));

  /// As a .wav file. Turned down as a whole if it would saturate.
  Uint8List toWav() {
    final p = peak, scale = p > .75 ? .75 / p : 1.0;
    final n = _mix.length, out = ByteData(44 + n * 2);
    void tag(int at, String text) {
      for (var i = 0; i < 4; i++) {
        out.setUint8(at + i, text.codeUnitAt(i));
      }
    }

    tag(0, 'RIFF');
    out.setUint32(4, 36 + n * 2, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    out
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, soundRate, Endian.little)
      ..setUint32(28, soundRate * 2, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little);
    tag(36, 'data');
    out.setUint32(40, n * 2, Endian.little);
    // The last instants fade, so nothing clicks.
    final fade = soundRate ~/ 10;
    for (var i = 0; i < n; i++) {
      final end = min(1.0, (n - 1 - i) / fade);
      out.setInt16(44 + i * 2, (_mix[i] * scale * end * 32767).round(), Endian.little);
    }
    return out.buffer.asUint8List();
  }
}

/// Up the pentatonic scale, a note a month.
const _monthNotes = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24, 26];

/// A bell as each month lights up, louder for the busier ones, then a chord
/// for the busiest. Quiet months stay silent.
Soundtrack buildingTrack(
  List<int> monthlyEpisodes, {
  required double seconds,
  required SoundSample bell,
  required SoundSample crickets,
}) {
  final track = Soundtrack(seconds), busiest = monthlyEpisodes.reduce(max);
  for (var at = 0.0; at < seconds; at += 1.6) {
    track.add(crickets, at, gain: .22);
  }
  if (busiest == 0) return track;
  for (var m = 0; m < 12; m++) {
    final n = monthlyEpisodes[m];
    if (n > 0) track.add(bell, .5 + m * .27, gain: .35 + .45 * n / busiest, semitones: _monthNotes[m] - 5);
  }
  for (final (i, note) in const [0, 4, 7, 12].indexed) {
    track.add(bell, 4.6 + i * .07, gain: .5, semitones: note + 0.0);
  }
  return track;
}

/// A tap for every ticket that lands, harder when it falls faster, then the
/// till.
Soundtrack ticketTrack(
  List<({double at, double speed})> landings, {
  required double seconds,
  required List<SoundSample> taps,
  required SoundSample till,
}) {
  final track = Soundtrack(seconds);
  if (landings.isEmpty) return track;
  final random = Random(8), fastest = landings.map((l) => l.speed).reduce(max);
  for (final (i, l) in landings.indexed) {
    track.add(
      taps[i % taps.length],
      l.at,
      gain: .35 + .55 * (fastest == 0 ? 1 : l.speed / fastest),
      semitones: random.nextDouble() * 5 - 2.5,
    );
  }
  track.add(till, landings.map((l) => l.at).reduce(max) + .35, gain: .8);
  return track;
}
