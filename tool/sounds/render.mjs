// Fabrique les sons du design réaliste dans `assets/sounds/saloon/`.
//
//   node tool/sounds/render.mjs
//
// Il faut Playwright avec Chromium (pour Web Audio) et ffmpeg (pour le MP3).
import { execFileSync } from 'node:child_process';
import { mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const out = join(here, '../../assets/sounds/saloon');
const { chromium } = createRequire(import.meta.url)('playwright');

const sounds = readFileSync(join(here, 'saloon_sounds.js'), 'utf8');

// Nom du fichier : [durée, fréquence d'échantillonnage, dessin du son].
const effects = `({
  chip: [0.12, 44100, (a, d) => BRUITS.jeton(a, d, 0.005, 1, 0.2)],
  lift: [0.24, 44100, (a, d) => BRUITS.glisse(a, d, 0.005, 1, 1)],
  drop: [0.2, 44100, (a, d) => BRUITS.glisse(a, d, 0.005, 1, 0)],
  cash: [1.35, 44100, (a, d) => BRUITS.caisse(a, d, 0.005, 1)],
  wind: [1.4, 22050, (a, d) => {
    for (let i = 0; i < 6; i++) beep(a, d, 300 + i * 60, 0.5, 'sine', 0.03, i * 0.12, 180);
    frotte(a, d, 0, 1.3, 500, 1400, 0.6, 0.12);
  }],
  cat: [0.5, 44100, (a, d) => {
    beep(a, d, 620, 0.18, 'triangle', 0.09, 0, 880);
    beep(a, d, 860, 0.25, 'triangle', 0.09, 0.17, 520);
  }],
  cuckoo: [2.1, 22050, (a, d) => {
    for (const t of [0, 0.8, 1.6]) {
      beep(a, d, 784, 0.16, 'triangle', 0.1, t);
      beep(a, d, 622, 0.24, 'triangle', 0.1, t + 0.22);
    }
  }],
  glass: [0.35, 44100, (a, d) => {
    frotte(a, d, 0, 0.08, 6000, 3500, 0.8, 0.4);
    for (let j = 0; j < 5; j++) beep(a, d, 1500 + j * 420 + j * 53, 0.09, 'square', 0.03, j * 0.03);
  }],
  gulp: [1.15, 22050, (a, d) => BRUITS.gloup(a, d, 0.005, 1)],
  delirium: [1.2, 22050, (a, d) => BRUITS.delire(a, d, 0.005, 1.6)],
  dizzy: [3.05, 22050, (a, d) => BRUITS.vertige(a, d, 0.005, 1.2)],
  burp: [1.55, 22050, (a, d) => BRUITS.rot(a, d, 0.005, 1)],
  lighter: [1.7, 44100, (a, d) => BRUITS.briquet(a, d, 0.005, 1)],
  exhale: [1.4, 22050, (a, d) => BRUITS.expire(a, d, 0.005, 1.4)],
  click: [0.12, 44100, (a, d) => beep(a, d, 500, 0.07, 'square', 0.05)],
  clap: [0.12, 44100, (a, d) => BRUITS.clap(a, d, 0.005, 1)],
  tap: [0.08, 44100, (a, d) => BRUITS.tape(a, d, 0.005, 1, 1)],
  thump: [0.45, 44100, (a, d) => BRUITS.choc(a, d, 0.005, 1)],
  chandelier: [0.65, 44100, (a, d) => {
    for (let i = 0; i < 4; i++) beep(a, d, 1200 + i * 170, 0.3, 'sine', 0.05, i * 0.09);
  }],
})`;

const musics = {
  russian: 'radio',
  lounge: 'salon',
  saucer: 'ovni_o',
  worm: 'ver_o',
  kraken: 'kraken_o',
  flower: 'fleur',
  rex: 'rex_o',
  saucerClassic: 'ovni',
  wormClassic: 'ver',
  krakenClassic: 'kraken',
  rexClassic: 'rex',
};

const browser = await chromium.launch();
const page = await browser.newPage();
await page.setContent('<!doctype html>');
await page.addScriptTag({
  content: `${sounds}
  const beep = (a, dst, f, d, w, v, at, f2) => {
    const o = a.createOscillator(), k = a.createGain(), t = (at || 0) + 0.005;
    o.type = w; o.frequency.setValueAtTime(f, t);
    if (f2) o.frequency.exponentialRampToValueAtTime(f2, t + d);
    k.gain.setValueAtTime(v, t); k.gain.exponentialRampToValueAtTime(0.0005, t + d);
    o.connect(k); k.connect(dst); o.start(t); o.stop(t + d + 0.02);
  };
  const EFFECTS = ${effects};
  window.names = () => Object.keys(EFFECTS);
  // PCM 16 bits, en base64.
  const pcm = async (a, gain) => {
    const x = (await a.startRendering()).getChannelData(0);
    // Les bruits très faibles sont remontés pour s'entendre sur un téléphone.
    const peak = x.reduce((m, v) => Math.max(m, Math.abs(v)), 1e-6);
    gain = Math.max(gain, 0.35 / peak);
    const y = new Int16Array(x.length);
    for (let i = 0; i < x.length; i++) y[i] = Math.max(-1, Math.min(1, x[i] * gain)) * 32767;
    const b = new Uint8Array(y.buffer);
    let s = '';
    for (let i = 0; i < b.length; i += 8192) s += String.fromCharCode(...b.subarray(i, i + 8192));
    return btoa(s);
  };
  window.effect = async (name) => {
    const [d, rate, draw] = EFFECTS[name];
    const a = new OfflineAudioContext(1, Math.ceil(d * rate), rate);
    bruit = null;
    draw(a, a.destination);
    return [rate, await pcm(a, 1.6)];
  };
  window.music = async (name) => {
    const m = MUS[name], rate = 44100;
    const a = new OfflineAudioContext(1, Math.ceil(m.len * rate), rate);
    bruit = null;
    const c = a.createDynamicsCompressor();
    c.connect(a.destination);
    for (const e of m.ev) note(a, c, e, e[0]);
    return [rate, await pcm(a, 2)];
  };`,
});

function wav(rate, data) {
  const h = Buffer.alloc(44);
  h.write('RIFF', 0);
  h.writeUInt32LE(36 + data.length, 4);
  h.write('WAVEfmt ', 8);
  h.writeUInt32LE(16, 16);
  h.writeUInt16LE(1, 20);
  h.writeUInt16LE(1, 22);
  h.writeUInt32LE(rate, 24);
  h.writeUInt32LE(rate * 2, 28);
  h.writeUInt16LE(2, 32);
  h.writeUInt16LE(16, 34);
  h.write('data', 36);
  h.writeUInt32LE(data.length, 40);
  return Buffer.concat([h, data]);
}

mkdirSync(out, { recursive: true });
for (const name of await page.evaluate(() => names())) {
  const [rate, data] = await page.evaluate((n) => effect(n), name);
  writeFileSync(join(out, `${name}.wav`), wav(rate, Buffer.from(data, 'base64')));
}
for (const [file, name] of Object.entries(musics)) {
  const [rate, data] = await page.evaluate((n) => music(n), name);
  const tmp = join(tmpdir(), `saloon-${file}.wav`);
  writeFileSync(tmp, wav(rate, Buffer.from(data, 'base64')));
  execFileSync('ffmpeg', [
    '-loglevel', 'error', '-y', '-i', tmp, '-b:a', '64k', join(out, `${file}.mp3`),
  ]);
  rmSync(tmp);
}
await browser.close();
