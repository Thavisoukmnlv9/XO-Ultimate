"""Synthesise every sound effect and the two music loops (stdlib only) into assets/audio/*.wav.

SFX are tiny chiptune-ish blips; the music is a plucked-string (Karplus-Strong, koto-like) melody on the
Japanese 'yo' pentatonic scale over a soft triangle bass. Everything is deterministic (seeded).
"""
import math
import os
import random
import struct
import sys
import wave

SR = 22050
TAU = math.tau


def env(n, a=0.005, d=0.0, r=0.05, sustain=1.0):
    """Linear attack, decay to sustain, release at the end. n samples."""
    out = []
    for i in range(n):
        t = i / SR
        tail = (n - i) / SR
        v = 1.0
        if t < a:
            v = t / a if a else 1.0
        elif d and t < a + d:
            v = 1.0 - (1.0 - sustain) * ((t - a) / d)
        else:
            v = sustain
        if tail < r:
            v *= tail / r
        out.append(v)
    return out


def expdecay(n, tau):
    return [math.exp(-(i / SR) / tau) for i in range(n)]


def sine(freq, dur, vol=1.0, glide=None, vib=0.0):
    n = int(dur * SR)
    ph = 0.0
    out = []
    for i in range(n):
        f = freq if glide is None else freq + (glide - freq) * i / n
        if vib:
            f *= 1 + vib * math.sin(TAU * 6 * i / SR)
        ph += TAU * f / SR
        out.append(math.sin(ph) * vol)
    return out


def square(freq, dur, vol=1.0, duty=0.5, glide=None):
    n = int(dur * SR)
    ph = 0.0
    out = []
    for i in range(n):
        f = freq if glide is None else freq + (glide - freq) * i / n
        ph = (ph + f / SR) % 1.0
        out.append((vol if ph < duty else -vol))
    return out


def tri(freq, dur, vol=1.0):
    n = int(dur * SR)
    out = []
    for i in range(n):
        ph = (freq * i / SR) % 1.0
        out.append((4 * abs(ph - 0.5) - 1) * vol)
    return out


def saw(freq, dur, vol=1.0, glide=None):
    n = int(dur * SR)
    ph = 0.0
    out = []
    for i in range(n):
        f = freq if glide is None else freq + (glide - freq) * i / n
        ph = (ph + f / SR) % 1.0
        out.append((2 * ph - 1) * vol)
    return out


def noise(dur, vol=1.0, seed=1, lp=1.0):
    rnd = random.Random(seed)
    n = int(dur * SR)
    out = []
    y = 0.0
    for _ in range(n):
        y += (rnd.uniform(-1, 1) - y) * lp
        out.append(y * vol)
    return out


def pluck(freq, dur, vol=1.0, damp=0.996, seed=3):
    """Karplus-Strong string."""
    rnd = random.Random(seed)
    n = int(dur * SR)
    period = max(2, int(SR / freq))
    buf = [rnd.uniform(-1, 1) for _ in range(period)]
    out = []
    idx = 0
    for _ in range(n):
        v = buf[idx]
        nxt = buf[(idx + 1) % period]
        buf[idx] = (v + nxt) * 0.5 * damp
        out.append(v * vol)
        idx = (idx + 1) % period
    return out


def mul(a, b):
    return [x * y for x, y in zip(a, b)]


def shaped(sig, **kw):
    return mul(sig, env(len(sig), **kw))


class Buf:
    def __init__(self, seconds):
        self.n = int(seconds * SR)
        self.d = [0.0] * self.n

    def add(self, sig, at=0.0, vol=1.0, wrap=False):
        s = int(at * SR)
        for i, v in enumerate(sig):
            j = s + i
            if j >= self.n:
                if not wrap:
                    break
                j %= self.n
            self.d[j] += v * vol
        return self


def write_wav(path, samples, peak=0.85):
    m = max(1e-9, max(abs(x) for x in samples))
    g = peak / m if m > peak else 1.0
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b''.join(struct.pack('<h', int(max(-1, min(1, x * g)) * 32767)) for x in samples))


def hz(note):
    """MIDI note number to Hz."""
    return 440.0 * 2 ** ((note - 69) / 12.0)


# --------------------------------------------------------------------------- SFX
def sfx():
    S = {}
    # wooden placement tok
    b = Buf(0.22)
    b.add(mul(sine(190, 0.2, 1.0, glide=80), expdecay(int(0.2 * SR), 0.05)))
    b.add(mul(noise(0.02, 0.5, 2, 0.5), expdecay(int(0.02 * SR), 0.006)))
    S['place'] = b.d
    b = Buf(0.3)
    for k in range(2):
        b.add(shaped(square(105, 0.11, 0.35, 0.5), r=0.03), k * 0.14)
    S['invalid'] = b.d
    b = Buf(0.6)
    for k, n in enumerate((74, 81, 86, 93)):
        b.add(mul(sine(hz(n), 0.4, 0.5), expdecay(int(0.4 * SR), 0.12)), k * 0.07)
        b.add(mul(sine(hz(n + 12), 0.3, 0.2), expdecay(int(0.3 * SR), 0.08)), k * 0.07)
    S['reveal'] = b.d
    b = Buf(1.1)
    b.add(mul(noise(0.9, 0.9, 5, 0.18), expdecay(int(0.9 * SR), 0.22)))
    b.add(mul(sine(130, 0.7, 0.9, glide=36), expdecay(int(0.7 * SR), 0.25)))
    b.add(mul(noise(0.05, 0.9, 9, 0.7), expdecay(int(0.05 * SR), 0.01)))
    S['bomb'] = b.d
    b = Buf(0.5)
    for k, n in enumerate((62, 66, 69, 74)):
        b.add(shaped(square(hz(n), 0.12, 0.28, 0.25), r=0.03), k * 0.07)
    S['extra'] = b.d
    b = Buf(0.35)
    b.add(mul(square(1900, 0.3, 0.4, 0.5, glide=260), expdecay(int(0.3 * SR), 0.12)))
    b.add(mul(noise(0.05, 0.3, 4, 0.6), expdecay(int(0.05 * SR), 0.015)))
    S['laser'] = b.d
    b = Buf(1.0)
    b.add(shaped(mul(saw(68, 0.9, 0.5, glide=45), [1 + 0.3 * math.sin(TAU * 11 * i / SR) for i in range(int(0.9 * SR))]), r=0.2))
    b.add(shaped(saw(72, 0.9, 0.35, glide=48), r=0.2))
    b.add(mul(sine(400, 0.15, 0.3, glide=120), expdecay(int(0.15 * SR), 0.05)), 0.05)
    S['demon'] = b.d
    b = Buf(0.9)
    for k, n in enumerate((86, 93, 98)):
        b.add(mul(sine(hz(n), 0.7, 0.4, vib=0.004), expdecay(int(0.7 * SR), 0.25)), k * 0.05)
    S['shield'] = b.d
    b = Buf(0.4)
    b.add(mul(sine(300, 0.2, 0.7, glide=900), env(int(0.2 * SR), r=0.05)))
    b.add(mul(sine(900, 0.2, 0.7, glide=300), env(int(0.2 * SR), r=0.05)), 0.18)
    S['swap'] = b.d
    b = Buf(0.7)
    for k, f in enumerate((2400, 3000, 3600, 2800)):
        b.add(mul(sine(f, 0.25, 0.35), expdecay(int(0.25 * SR), 0.06)), k * 0.06)
    S['freeze'] = b.d
    b = Buf(0.6)
    b.add(shaped(sine(520, 0.55, 0.6, vib=0.03), r=0.15))
    b.add(shaped(sine(780, 0.55, 0.3, vib=0.04), r=0.15))
    S['mystery'] = b.d
    b = Buf(0.25)
    b.add(mul(noise(0.18, 0.6, 7, 0.4), expdecay(int(0.18 * SR), 0.05)))
    b.add(mul(sine(220, 0.18, 0.6, glide=60), expdecay(int(0.18 * SR), 0.06)))
    S['hit'] = b.d
    b = Buf(1.6)
    for k, (n, d) in enumerate(((74, 0.18), (78, 0.18), (81, 0.18), (86, 0.9))):
        at = k * 0.18
        b.add(mul(pluck(hz(n), d + 0.5, 0.9, 0.998, seed=k + 1), env(int((d + 0.5) * SR), r=0.2)), at)
        b.add(shaped(square(hz(n - 12), d + 0.2, 0.12, 0.25), r=0.1), at)
    S['win'] = b.d
    b = Buf(1.3)
    for k, n in enumerate((69, 65, 62, 57)):
        b.add(shaped(tri(hz(n), 0.4, 0.7), r=0.1), k * 0.28)
    S['lose'] = b.d
    b = Buf(0.8)
    b.add(mul(pluck(hz(67), 0.5, 0.8, 0.997, 2), env(int(0.5 * SR), r=0.1)), 0.0)
    b.add(mul(pluck(hz(64), 0.7, 0.8, 0.997, 3), env(int(0.7 * SR), r=0.2)), 0.2)
    S['draw'] = b.d
    b = Buf(0.06)
    b.add(mul(sine(1300, 0.05, 0.5), expdecay(int(0.05 * SR), 0.012)))
    S['click'] = b.d
    b = Buf(0.04)
    b.add(mul(sine(900, 0.035, 0.3), expdecay(int(0.035 * SR), 0.01)))
    S['hover'] = b.d
    b = Buf(0.5)
    b.add(mul(sine(hz(81), 0.45, 0.5), expdecay(int(0.45 * SR), 0.14)))
    b.add(mul(sine(hz(93), 0.3, 0.15), expdecay(int(0.3 * SR), 0.08)))
    S['turn'] = b.d
    b = Buf(0.3)
    b.add(mul(sine(500, 0.12, 0.5, glide=260), env(int(0.12 * SR), r=0.04)))
    S['back'] = b.d
    return S


# --------------------------------------------------------------------------- music
# 'yo' pentatonic in D: D E G A B  (MIDI relative to D)
YO = [0, 2, 5, 7, 9]


def scale_note(root, degree):
    """degree may be negative or exceed the scale; returns MIDI note."""
    octv, idx = divmod(degree, 5)
    return root + 12 * octv + YO[idx]


def music(bpm, bars, seed, root, melody_density, bass_pattern):
    rnd = random.Random(seed)
    beat = 60.0 / bpm
    total = bars * 4 * beat
    tail = 3.0
    b = Buf(total)
    # chord roots per 2 bars (degrees into the pentatonic scale)
    prog = [0, 2, 3, 1, 0, 3, 2, 1]
    deg = 7
    for bar in range(bars):
        root_deg = prog[(bar // 2) % len(prog)] - 5
        bar_t = bar * 4 * beat
        # bass: triangle on beats 1 and 3
        for k, off in enumerate(bass_pattern):
            note = scale_note(root, root_deg)
            b.add(shaped(tri(hz(note), beat * 1.6, 0.55), r=0.25, a=0.01), bar_t + off * beat, wrap=True)
        # soft pad fifth
        b.add(shaped(sine(hz(scale_note(root, root_deg + 3)), beat * 3.5, 0.1), a=0.4, r=0.8), bar_t, wrap=True)
        # melody (plucked), phrase repeats every 4 bars with small variation
        phrase = bar % 4
        prng = random.Random(seed * 100 + phrase)
        t = 0.0
        while t < 4:
            if prng.random() < melody_density:
                step = prng.choice((-2, -1, -1, 0, 1, 1, 2))
                deg = max(2, min(12, deg + step))
                if bar % 8 >= 4 and prng.random() < 0.3:
                    step = 0
                dur = beat * prng.choice((0.5, 1, 1, 1.5))
                n = scale_note(root, deg)
                b.add(mul(pluck(hz(n), 1.6, 0.8, 0.9965, seed=int(bar * 7 + t * 3) + 1), env(int(1.6 * SR), r=0.5)),
                      bar_t + t * beat, wrap=True)
                t += dur / beat
            else:
                t += 0.5
        # soft wood tick on 2 and 4
        for off in (1, 3):
            b.add(mul(noise(0.03, 0.18, bar * 4 + off, 0.4), expdecay(int(0.03 * SR), 0.008)), bar_t + off * beat, wrap=True)
    return b.d


def main(out):
    os.makedirs(out, exist_ok=True)
    for name, data in sfx().items():
        write_wav(os.path.join(out, name + '.wav'), data)
    # menu: slow and spacious; game: a touch livelier
    write_wav(os.path.join(out, 'music_menu.wav'), music(72, 16, 11, 50, 0.55, (0, 2)), peak=0.7)
    write_wav(os.path.join(out, 'music_game.wav'), music(96, 16, 23, 50, 0.8, (0, 1.5, 2, 3.5)), peak=0.7)
    print('audio written to', out)


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'audio'))
