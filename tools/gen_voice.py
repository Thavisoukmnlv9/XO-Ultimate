"""Synthesise the 'chirp' voices of the nine characters (stdlib only) into assets/audio/voice/.

There are no recordings and no speech synthesis. Each character gets a BANK of 12 short babble syllables
(a consonant-ish onset plus a formant vowel); the game builds a spoken line at runtime by chaining
syllables and bending their pitch along a contour (rise / fall / wave / shout), see ui/voice_babbler.gd.
Pitch and timbre come from the character (CharacterDef.voice_pitch / voice_timbre, mirrored in VOICES below).

Output per character: <key>.pcm  (raw mono signed 16-bit little-endian, 12 equal slots; a plain file, not an
imported audio resource, so the game can read the samples exactly) and one voice.json describing the layout.
Deterministic: the same script always writes the same files.
"""
import json
import math
import os
import random
import struct
import wave

SR = 22050
TAU = math.tau
SLOT = 3087                       # 0.14 s per syllable slot
ONSET = 0.035                     # seconds of consonant before the vowel
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'audio', 'voice')

# key: (pitch multiplier, timbre) -- keep in step with core/characters/character_registry.gd
VOICES = [('daruma', 0.8, 'deep'), ('mochi', 1.2, 'round'), ('tanuki', 0.95, 'round'), ('kitsune', 1.25, 'bright'),
          ('neko', 1.15, 'bright'), ('kappa', 1.0, 'nasal'), ('oni', 0.7, 'deep'), ('slime', 1.4, 'bubbly'),
          ('ghost', 1.3, 'airy')]

VOWELS = {'a': (800, 1250), 'e': (520, 1900), 'i': (310, 2300), 'o': (520, 930), 'u': (330, 820)}
# (onset kind, vowel): 12 syllables
SYLLABLES = [('b', 'a'), ('d', 'e'), ('g', 'i'), ('m', 'o'), ('n', 'u'), ('p', 'a'),
             ('t', 'o'), ('s', 'a'), ('k', 'u'), ('n', 'e'), ('h', 'i'), ('y', 'o')]
TIMBRE = {  # formant scale, brightness (extra 2nd harmonic), breath noise, vibrato depth, nasal
    'round': (1.00, 0.30, 0.02, 0.012, 0.0), 'deep': (0.88, 0.15, 0.02, 0.010, 0.0),
    'bright': (1.12, 0.55, 0.02, 0.014, 0.0), 'nasal': (0.95, 0.35, 0.02, 0.010, 0.6),
    'bubbly': (1.08, 0.40, 0.02, 0.070, 0.0), 'airy': (1.05, 0.20, 0.30, 0.020, 0.0),
}


class Resonator:
    """Two-pole band-pass formant."""
    def __init__(self, f, bw):
        r = math.exp(-math.pi * bw / SR)
        self.a1 = -2 * r * math.cos(TAU * f / SR)
        self.a2 = r * r
        self.g = 1 - r
        self.y1 = self.y2 = 0.0

    def run(self, x):
        y = self.g * x - self.a1 * self.y1 - self.a2 * self.y2
        self.y2, self.y1 = self.y1, y
        return y


def syllable(consonant, vowel, f0, timbre, rng):
    fs, bright, breath, vib, nasal = TIMBRE[timbre]
    f1, f2 = VOWELS[vowel]
    f1 *= fs
    f2 *= fs
    r1, r2 = Resonator(f1, 90 + 80 * nasal), Resonator(f2, 140)
    rn = Resonator(300, 100)
    n = SLOT
    onset = int(ONSET * SR)
    out = [0.0] * n
    phase = 0.0
    voiced_start = onset if consonant in 'bdgptk' else int(onset * 0.6)
    for i in range(n):
        t = i / SR
        f = f0 * (1 + vib * math.sin(TAU * 6.5 * t))
        phase += f / SR
        ph = phase % 1.0
        # a soft glottal pulse: a saw with the sharp edge rounded
        src = (1 - 2 * ph) * (1 - 0.35 * ph) + bright * math.sin(TAU * 2 * phase)
        noise = rng.uniform(-1, 1)
        # vowel envelope: quick rise after the onset, a gentle fall
        if i < voiced_start:
            venv = 0.0
        else:
            k = (i - voiced_start) / (n - voiced_start)
            venv = min(1.0, (i - voiced_start) / (0.012 * SR)) * (1.0 - 0.55 * k) * (min(1.0, (n - i) / (0.02 * SR)))
        v = (r1.run(src) * 1.0 + r2.run(src) * 0.55) * venv
        v += noise * breath * venv * 0.6
        c = 0.0
        if i < onset:
            k = i / onset
            if consonant in 'ptk':       # a click of noise
                c = noise * 0.9 * (1 - k) ** 2
            elif consonant in 'bdg':     # a low thump
                c = math.sin(TAU * 140 * t) * 0.5 * (1 - k)
            elif consonant == 's' or consonant == 'h':
                c = noise * 0.55 * math.sin(math.pi * k)
            elif consonant in 'mn':      # murmur
                c = rn.run(src) * 0.9 * math.sin(math.pi * min(1.0, k * 1.2))
            elif consonant == 'y':
                c = r2.run(src) * 0.5 * k
        out[i] = v + c
    # normalise to a gentle level
    peak = max(abs(x) for x in out) or 1.0
    return [x / peak * 0.8 for x in out]


def bank(key, pitch, timbre):
    rng = random.Random(hash_str(key))
    f0 = 215.0 * pitch
    samples = []
    for k, (c, v) in enumerate(SYLLABLES):
        samples += syllable(c, v, f0 * (1.0 + 0.03 * ((k * 5) % 7 - 3)), timbre, rng)
    return samples


def hash_str(s):
    h = 2166136261
    for ch in s.encode():
        h = ((h ^ ch) * 16777619) & 0xffffffff
    return h


def write_pcm(path, samples):
    with open(path, 'wb') as f:
        f.write(b''.join(struct.pack('<h', int(max(-1, min(1, s)) * 32000)) for s in samples))


def main():
    os.makedirs(ROOT, exist_ok=True)
    for key, pitch, timbre in VOICES:
        write_pcm(os.path.join(ROOT, key + '.pcm'), bank(key, pitch, timbre))
    meta = {'sample_rate': SR, 'slot_samples': SLOT, 'slots': len(SYLLABLES),
            'syllables': [c + v for c, v in SYLLABLES], 'voices': {k: {'pitch': p, 'timbre': t} for k, p, t in VOICES}}
    with open(os.path.join(ROOT, 'voice.json'), 'w') as f:
        json.dump(meta, f, indent=1, sort_keys=True)
    print('voices written:', len(VOICES), 'banks of', len(SYLLABLES), 'syllables')


if __name__ == '__main__':
    main()
