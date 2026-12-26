// Makes every sound of the app from scratch (no samples, no licences).
//   node tool/sounds/make_sounds.mjs     (needs ffmpeg for the .mp3 ones)
// Short effects and the pieces lib/sound/soundtrack.dart mixes are .wav, so
// they start at once; the recap's full scenes are .mp3, being longer.
import { writeFileSync, mkdirSync, rmSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const SR = 32000, TAU = Math.PI * 2;
const out = join(dirname(fileURLToPath(import.meta.url)), '../../assets/sounds');
mkdirSync(out, { recursive: true });

let seed = 1;
const rnd = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const seg = (t, a, b) => clamp((t - a) / (b - a));
const note = (n) => 440 * 2 ** ((n - 69) / 12); // MIDI number to Hz
const C4 = 60, C5 = 72, C6 = 84;

class Sound {
  constructor(seconds) { this.b = new Float32Array(Math.ceil(seconds * SR)); }
  /** Adds f(seconds since at) for [dur] seconds. */
  add(at, dur, f) {
    const s = Math.round(at * SR), n = Math.round(dur * SR);
    for (let i = Math.max(0, -s); i < n && s + i < this.b.length; i++) this.b[s + i] += f(i / SR, i);
    return this;
  }
  bell(at, f, g = .3, decay = 1) {
    [[1, 1, 1], [2, .42, .6], [3.01, .18, .38], [4.2, .1, .22], [5.43, .05, .14]].forEach(([r, a, d]) => {
      if (f * r < SR * .45) this.add(at, decay * d * 1.6, (t) => g * a * Math.exp(-4.2 * t / (decay * d)) * Math.min(1, t / .003) * Math.sin(TAU * f * r * t));
    });
    return this;
  }
  /** Marimba-like: round, short, warm. */
  wood(at, f, g = .35, decay = .35) {
    [[1, 1, 1], [3.93, .22, .3], [9.2, .06, .12]].forEach(([r, a, d]) => {
      if (f * r < SR * .45) this.add(at, decay * d * 2, (t) => g * a * Math.exp(-5 * t / (decay * d)) * Math.min(1, t / .002) * Math.sin(TAU * f * r * t));
    });
    return this;
  }
  /** Harp or soft piano. */
  string(at, f, g = .25, decay = 1.6) {
    for (let h = 1; h <= 6; h++) if (f * h < SR * .45) this.add(at, decay * 1.5 / Math.sqrt(h), (t) => g / h ** 1.5 * Math.exp(-3.6 * t * Math.sqrt(h) / decay) * Math.min(1, t / .004) * Math.sin(TAU * f * h * t));
    return this;
  }
  pad(at, dur, freqs, g = .08, attack = .4, release = .8) {
    const env = (t) => Math.min(1, t / attack) * Math.min(1, (dur - t) / release);
    for (const f of freqs) for (const d of [-.0025, .0022]) for (let h = 1; h <= 5; h++)
      this.add(at, dur, (t) => env(t) * g / freqs.length / h ** 1.7 * Math.sin(TAU * f * (1 + d) * h * t + h * d * 900));
    return this;
  }
  /** A sine whose pitch follows f(t). */
  glide(at, dur, f, env) {
    let p = 0;
    return this.add(at, dur, (t) => { p += TAU * f(t) / SR; return env(t) * Math.sin(p); });
  }
  /** Noise through a band-pass around f(t), of quality q. */
  noise(at, dur, f, q, env) {
    let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
    return this.add(at, dur, (t) => {
      const w = TAU * clamp(f(t), 30, SR * .46) / SR, al = Math.sin(w) / (2 * q), a0 = 1 + al, x = rnd() * 2 - 1;
      const y = (al * x - al * x2 + 2 * Math.cos(w) * y1 - (1 - al) * y2) / a0;
      x2 = x1; x1 = x; y2 = y1; y1 = y;
      return y * env(t) * Math.sqrt(q) * 1.6;
    });
  }
  /** A small room, so nothing sounds bone dry. */
  room(wet = .16, size = 1) {
    const dry = this.b, sum = new Float32Array(dry.length);
    for (const [ms, fb] of [[29.7, .72], [37.1, .7], [41.1, .68], [43.7, .66]]) {
      const d = Math.round(ms * size * SR / 1000), line = new Float32Array(d); let lp = 0;
      for (let i = 0, k = 0; i < dry.length; i++, k = (k + 1) % d) { const y = line[k]; lp += (y - lp) * .45; line[k] = dry[i] + lp * fb; sum[i] += y / 4; }
    }
    for (const ms of [5, 1.7]) {
      const d = Math.round(ms * SR / 1000), line = new Float32Array(d);
      for (let i = 0, k = 0; i < sum.length; i++, k = (k + 1) % d) { const y = line[k] - .6 * sum[i]; line[k] = sum[i] + .6 * y; sum[i] = y; }
    }
    for (let i = 0; i < dry.length; i++) dry[i] += sum[i] * wet;
    return this;
  }
  /** Sets the loudest point, and closes softly so nothing clicks. */
  save(name, peak = .5, { mp3 = false, fade = .03 } = {}) {
    let m = 0; for (const v of this.b) m = Math.max(m, Math.abs(v));
    const n = this.b.length, f = Math.round(fade * SR), pcm = Buffer.alloc(44 + n * 2);
    pcm.write('RIFF', 0); pcm.writeUInt32LE(36 + n * 2, 4); pcm.write('WAVEfmt ', 8); pcm.writeUInt32LE(16, 16); pcm.writeUInt16LE(1, 20); pcm.writeUInt16LE(1, 22);
    pcm.writeUInt32LE(SR, 24); pcm.writeUInt32LE(SR * 2, 28); pcm.writeUInt16LE(2, 32); pcm.writeUInt16LE(16, 34); pcm.write('data', 36); pcm.writeUInt32LE(n * 2, 40);
    for (let i = 0; i < n; i++) pcm.writeInt16LE(Math.round(this.b[i] * peak / m * Math.min(1, (n - 1 - i) / f) * 32767), 44 + i * 2);
    const wav = join(out, `${name}.wav`); writeFileSync(wav, pcm);
    if (mp3) { execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', wav, '-c:a', 'libmp3lame', '-b:a', '80k', '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact', join(out, `${name}.mp3`)]); rmSync(wav); }
  }
}

// ---------------------------------------------------------------- the app

new Sound(.55).wood(0, note(79), .3, .22).wood(.075, note(C6), .4, .34).room(.12).save('check', .42);
new Sound(.4).wood(0, note(76), .3, .16).wood(.07, note(C5), .3, .2).room(.1).save('uncheck', .26);
new Sound(.8).string(0, note(C5), .25, .7).string(.06, note(76), .25, .7).string(.12, note(79), .3, .9).room(.16).save('add', .36);
new Sound(.6).glide(0, .06, (t) => 260 + 9000 * t, (t) => .5 * Math.sin(Math.PI * t / .06)).bell(.05, note(88), .22, .5).room(.14).save('favorite', .34);
{ // Dice rattling, then the pick.
  const s = new Sound(1.3); let t = 0;
  for (let i = 0; i < 9; i++) { s.noise(t, .05, () => 1500 + 1400 * rnd(), 4, (u) => .5 * (1 - i * .06) * Math.exp(-u * 90)).wood(t, 420 + 260 * rnd(), .3 - i * .015, .05); t += .045 + i * .009 + rnd() * .012; }
  s.string(t + .03, note(79), .24, .7).string(t + .1, note(C6), .3, .9).room(.14).save('dice', .4);
}
{ // A show finished for good.
  const s = new Sound(2.9);
  [C5, 76, 79].forEach((n, i) => s.string(i * .11, note(n), .24, .6).wood(i * .11, note(n), .16, .3));
  [C5, 76, 79, C6].forEach((n) => s.string(.36, note(n), .22, 2.2)); s.string(.36, note(48), .3, 2).pad(.34, 2.3, [note(C4), note(67), note(76)], .22, .08, 1.6);
  for (let i = 0; i < 14; i++) s.bell(.5 + i * .075 + rnd() * .03, note([91, 93, 96, 98, 100, 103][Math.floor(rnd() * 6)]), .07 * (1 - i / 18), .5);
  s.room(.22, 1.2).save('complete', .5, { fade: .3 });
}

// Ticking something as watched, by ambiance.
{ // Sleigh bells.
  const s = new Sound(.95);
  for (const [at, g] of [[0, .8], [.14, .55], [.28, 1]]) for (let i = 0; i < 9; i++) { const f = 3300 + rnd() * 5200; s.add(at + rnd() * .018, .3, (t) => g * .07 * Math.exp(-t * (13 + f / 700)) * Math.sin(TAU * f * t)); }
  s.bell(.28, note(88), .16, .6).room(.16).save('check_christmas', .4);
}
{ // A cork, then bubbles.
  const s = new Sound(1);
  s.glide(0, .055, (t) => 320 + 13000 * t, (t) => .8 * Math.sin(Math.PI * t / .055)).noise(0, .09, () => 1300, 1.2, (t) => .5 * Math.exp(-t * 60));
  s.noise(.06, .8, () => 6500, .8, (t) => .05 * Math.exp(-t * 4));
  for (let i = 0; i < 12; i++) s.bell(.1 + i * .05 + rnd() * .03, 1500 + rnd() * 2600, .05, .12);
  s.bell(.12, note(C6), .16, .6).bell(.2, note(91), .16, .7).room(.14).save('check_newYear', .42);
}
{ // A small ghost.
  const s = new Sound(.95);
  const f = (t) => note(74 + 7 * Math.sin(Math.PI * clamp(t / .75))) * (1 + .014 * Math.sin(TAU * 6.5 * t));
  s.glide(0, .8, f, (t) => .3 * Math.sin(Math.PI * clamp(t / .8)) ** .8).glide(0, .8, (t) => f(t) * 2, (t) => .05 * Math.sin(Math.PI * clamp(t / .8)));
  s.string(0, note(50), .12, .7).string(0, note(56), .1, .7).room(.3, 1.4).save('check_halloween', .36, { fade: .12 });
}
{ const s = new Sound(1.2); [C5, 76, 79, 83, C6, 88].forEach((n, i) => s.string(i * .038, note(n), .2, 1)); s.room(.2).save('check_valentine', .36, { fade: .15 }); }
{ const s = new Sound(1); [C5, 74, 76, 79, 81, C6].forEach((n, i) => s.wood(i * .055, note(n), .28, .26).bell(i * .055, note(n + 12), .05, .3)); s.room(.14).save('check_pride', .4); }
{ // A rocket goes up, and bursts.
  const s = new Sound(1.15);
  s.glide(0, .26, (t) => 900 + 5200 * t, (t) => .16 * Math.sin(Math.PI * t / .26)).noise(0, .26, (t) => 1500 + 9000 * t, 5, (t) => .12 * Math.sin(Math.PI * t / .26));
  s.glide(.27, .4, (t) => 130 * Math.exp(-t * 5) + 42, (t) => .7 * Math.exp(-t * 9)).noise(.27, .35, () => 700, .7, (t) => .4 * Math.exp(-t * 14));
  for (let i = 0; i < 26; i++) s.noise(.36 + rnd() * .6, .02, () => 3000 + rnd() * 6000, 3, (t) => .16 * Math.exp(-t * 220));
  s.room(.18, 1.3).save('check_bastilleDay', .44, { fade: .1 });
}
new Sound(1.2).string(0, note(77), .24, 1.1).string(.07, note(81), .24, 1.1).string(.14, note(C6), .28, 1.2).pad(0, 1.1, [note(65), note(69), note(72)], .14, .15, .6).room(.2).save('check_pinkOctober', .36, { fade: .15 });

// -------------------------------------------------------------- the recap

{ // 1. Projector and countdown beeps, then the light comes on.
  const s = new Sound(7.2), on = 3.36;
  for (let i = 0; i < 7.1 * 18; i++) { const at = i / 18, g = at < on ? .13 : .13 * Math.exp(-(at - on) * 1.1); s.noise(at, .03, () => 1900 + 500 * rnd(), 1.6, (t) => g * Math.exp(-t * 130)).noise(at + .024, .02, () => 950, 2, (t) => g * .7 * Math.exp(-t * 150)); }
  s.noise(0, 7.1, () => 240, .8, (t) => .035 * Math.min(1, t / .2) * (t < on ? 1 : Math.exp(-(t - on) * 1.1)));
  for (let i = 0; i < 3; i++) s.add(i * 1.12 + .01, .11, (t) => .3 * Math.min(1, t / .004, (.11 - t) / .012) * Math.sin(TAU * 1000 * t));
  s.glide(on - .02, .9, (t) => 150 * Math.exp(-t * 4) + 40, (t) => .7 * Math.exp(-t * 4.5)).noise(on - .25, 1.1, (t) => 300 + 5000 * seg(t, 0, .25), .7, (t) => .28 * (t < .25 ? (t / .25) ** 2 : Math.exp(-(t - .25) * 5)));
  s.pad(on, 3.8, [48, 55, 64, 71, 74].map(note), .5, .12, 2.4);
  [C5, 76, 79, 83, 86].forEach((n, i) => s.string(on + .28 + i * .09, note(n), .13, 2.2));
  s.room(.2, 1.3).save('recap_leader', .6, { mp3: true, fade: .3 });
}
// 2. One bell, retuned for each month, and the night behind it.
new Sound(1.1).bell(0, note(C5), .3, .95).string(0, note(C5), .1, .8).room(.2).save('recap_bell', .5, { fade: .2 });
const cricket = (s, at, g) => { for (let k = 0; k < 3; k++) s.add(at + k * .045, .034, (t) => g * Math.sin(Math.PI * t / .034) * Math.sin(TAU * 4350 * t + 1.6 * Math.sin(TAU * 90 * t))); };
{ const s = new Sound(1.6); cricket(s, .05, .2); cricket(s, .52, .14); cricket(s, 1.05, .2); s.room(.2, 1.4).save('recap_crickets', .3); }
{ // 3. A clock, birds by day and crickets by night: one version per number of turns.
  const bird = (s, at, g) => { const base = 2500 + rnd() * 900, n = 2 + Math.floor(rnd() * 3); for (let k = 0; k < n; k++) { const up = rnd() > .4 ? 1 : -1, b = base * (1 + .1 * rnd()); s.glide(at + k * .115, .085, (t) => b + up * 900 * t / .085 + 130 * Math.sin(TAU * 34 * t), (t) => g * Math.sin(Math.PI * t / .085)); } };
  for (const turns of [1, 2, 3]) {
    seed = 40 + turns; const s = new Sound(9);
    const phase = (t) => .78 + (turns - .3) * (1 - Math.cos(Math.PI * seg(t, .3, 6.4))) / 2;
    const day = (t) => { const p = phase(t) % 1; return seg(p, .22, .3) * (1 - seg(p, .7, .78)); };
    for (let i = 0; i < 26; i++) { const at = .3 + i * .25; s.wood(at, i % 2 ? 1250 : 1650, .12, .035).noise(at, .02, () => 3200, 3, (t) => .1 * Math.exp(-t * 260)); }
    for (let at = .1; at < 8.6; at += .16) { const d = day(at); if (d > .3 && rnd() < .42) bird(s, at + rnd() * .08, .07 * d); }
    for (let at = .1; at < 8.6; at += .5) { const d = day(at); if (d < .6) cricket(s, at + rnd() * .05, .06 * (1 - d)); }
    // A soft chord under each stretch of day.
    let was = false; for (let t = 0; t < 8; t += .02) { const is = day(t) > .5; if (is && !was) { s.pad(t - .1, 1.8, [53, 60, 69, 76].map(note), .2, .4, 1); s.string(t, note(77), .08, 1.4).string(t + .12, note(81), .08, 1.4); } was = is; }
    s.bell(6.45, note(C5), .22, 1.8).bell(6.45, note(79), .12, 1.8).room(.2, 1.3).save(`recap_days_${turns}`, .5, { mp3: true, fade: .5 });
  }
}
{ // 4. Drum roll, curtain, ta-da, applause.
  seed = 9; const s = new Sound(7.5);
  for (let at = .15; at < 2.42; at += .043) { const g = .1 + .5 * seg(at, .15, 2.4) ** 1.6; s.noise(at + rnd() * .006, .06, () => 1700, .7, (t) => g * .32 * Math.exp(-t * 55)).glide(at, .07, (t) => 210 - 700 * t, (t) => g * .28 * Math.exp(-t * 45)); }
  s.noise(.7, 1.9, (t) => 700 + 1500 * Math.sin(Math.PI * t / 1.9), .7, (t) => .12 * Math.sin(Math.PI * t / 1.9));
  const brass = (at, dur, notes, g) => { for (const n of notes) for (let h = 1; h <= 9; h++) { const f = note(n) * h; if (f < SR * .45) s.add(at, dur, (t) => { const e = Math.min(1, t / .035) * Math.min(1, (dur - t) / .12), bright = Math.min(1, .35 + t * 6); return g * e / h * (h > 2 ? bright * Math.exp(-h * .16) : 1) * Math.sin(TAU * f * t + .05 * h * Math.sin(TAU * 5.2 * t)); }); } };
  brass(2.42, .13, [55, 62, 67, 71], .07); brass(2.62, 1.15, [48, 55, 60, 64, 67, 72], .07);
  s.noise(2.62, 2.4, () => 7600, .6, (t) => .3 * Math.exp(-t * 2.4)).noise(2.62, 1.6, () => 5100, 5, (t) => .1 * Math.exp(-t * 3)).glide(2.62, .4, (t) => 95 * Math.exp(-t * 6) + 42, (t) => .6 * Math.exp(-t * 8));
  for (let i = 0; i < 620; i++) { const at = 2.95 + rnd() ** 1.25 * 4.2, g = seg(at, 2.9, 3.5) * (1 - seg(at, 4.8, 7.2)); if (g > .02) s.noise(at, .018, () => 900 + rnd() * 1900, 1.8, (t) => .2 * g * (.4 + .6 * rnd()) * Math.exp(-t * 190)); }
  s.room(.24, 1.5).save('recap_curtain', .62, { mp3: true, fade: .4 });
}
// 5. Card landing on card, three ways, and the till once they're all down.
[[1500, 165, 3], [2050, 190, 5], [1150, 145, 7]].forEach(([f, low, sd], i) => { seed = sd; new Sound(.16).noise(0, .09, () => f, .9, (t) => .8 * Math.exp(-t * 75)).noise(.012, .05, () => f * 2.4, 1.2, (t) => .3 * Math.exp(-t * 120)).glide(0, .1, (t) => low * (1 - t * 2.5), (t) => .55 * Math.exp(-t * 42)).room(.06).save(`recap_ticket_${i + 1}`, .6); });
{ const s = new Sound(1.5); s.noise(0, .05, () => 2600, 2, (t) => .3 * Math.exp(-t * 80)).noise(.09, .05, () => 1900, 2, (t) => .3 * Math.exp(-t * 80)); s.bell(.16, 2093, .3, 1.1).bell(.16, 2637, .16, .9).room(.16).save('recap_till', .45, { fade: .3 }); }
{ // 6. Credits: a slow waltz of chords, faded out by the player when the names run out.
  seed = 12; const s = new Sound(22), bar = 2.2;
  const chords = [[48, 60, 64, 67, 71], [45, 57, 60, 64, 67], [41, 57, 60, 65, 69], [43, 55, 59, 62, 67]], tune = [79, 76, 77, 74, 76, 72, 74, 79, 84, 83];
  for (let i = 0; i < 10; i++) { const at = .1 + i * bar, c = chords[i % 4]; s.string(at, note(c[0]), .3, 2.4).pad(at, bar + .5, c.slice(1).map(note), .13, .5, .7); [1, 2, 3, 4, 3, 2].forEach((k, j) => s.string(at + j * bar / 6, note(c[k]), .12, 1.3)); s.string(at + .02, note(tune[i]), .17, 2).string(at + bar * .67, note(tune[(i + 3) % 10]), .1, 1.4); }
  s.room(.26, 1.5).save('recap_credits', .5, { mp3: true, fade: 1.2 });
}
{ // 7. The poster: everything resolves.
  seed = 5; const s = new Sound(5);
  s.pad(0, 4.8, [48, 55, 60, 64, 71].map(note), .4, .25, 3).string(.02, note(36), .3, 3);
  [60, 64, 67, 71, 72, 76, 79, 84].forEach((n, i) => s.string(.1 + i * .085, note(n), .16, 2.6)); s.bell(1, note(91), .12, 2).bell(1.12, note(96), .1, 2);
  s.room(.26, 1.5).save('recap_poster', .5, { mp3: true, fade: 1 });
}
