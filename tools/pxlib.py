"""PIXEL XO pixel-art toolkit (stdlib only).

Everything is drawn at 1 art pixel = 1 game pixel. No smoothing anywhere:
scaling is nearest-neighbour, light is quantised into palette bands.
"""
import math
import random
import struct
import zlib


def hx(h, a=255):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


# --------------------------------------------------------------------------- palette
# Warm tea-house palette. Every ramp runs dark -> light. Shadows lean cool-brown,
# highlights lean golden, which is what keeps the lighting feeling cozy.
OUT = hx('#2b1a14')            # dark chocolate outline (never pure black)
DEEP = hx('#1f120d')

WOOD = [hx(h) for h in ('#3a2217', '#4a2c1d', '#5e3a24', '#7a4a2c', '#93592f',
                        '#a86b3c', '#c0814b', '#d49a5a', '#e8b878')]
CREAM = [hx(h) for h in ('#bfa67e', '#d9c298', '#ecdab4', '#f6e7c8', '#fff6e3')]
RED = [hx(h) for h in ('#5c1f22', '#7f2a2a', '#a63a35', '#c4453a', '#dc5f43', '#ee8052')]
ORANGE = [hx(h) for h in ('#a8431f', '#d9622b', '#f0913a', '#f8b25a', '#fdd08a')]
GOLD = [hx(h) for h in ('#9c6f26', '#c98f2e', '#e8b23f', '#f7cf63', '#ffe9a8')]
GREEN = [hx(h) for h in ('#2f4a2a', '#3f6234', '#56803c', '#6f9a4a', '#8fb258', '#b3cc78', '#dbe6ac')]
INDIGO = [hx(h) for h in ('#1f2745', '#2d3860', '#3f4f7a', '#5a6b9a', '#8393b8')]
PLUM = [hx(h) for h in ('#2f2447', '#4a3a6e', '#655090', '#8570b0', '#a893cf')]
SKY = [hx(h) for h in ('#8fb3c4', '#acc9d4', '#c9dde2', '#e4eeea')]
ROOF = [hx(h) for h in ('#4d5872', '#6b7892', '#8a95ab')]
PINK = [hx(h) for h in ('#b45672', '#d47a92', '#eba0b2', '#f6c6d0', '#fde3e6')]
BLUSH = hx('#f29a8a')
BLUSH2 = hx('#e87f78')
ICE = [hx(h) for h in ('#5c8fb0', '#86b8d4', '#b4dcea', '#e0f4f8', '#ffffff')]
BRASS = [hx(h) for h in ('#6e4d1c', '#9c6f26', '#c98f2e', '#e8b23f', '#ffe9a8')]
IVORY = CREAM[4]
CLEAR = (0, 0, 0, 0)


# --------------------------------------------------------------------------- image
class Img:
    def __init__(self, w, h, fill=CLEAR):
        self.w, self.h = w, h
        self.p = [[fill] * w for _ in range(h)]

    def copy(self):
        o = Img(self.w, self.h)
        o.p = [row[:] for row in self.p]
        return o

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.p[y][x]
        return CLEAR

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.p[y][x] = c

    def solid(self, x, y):
        return self.get(x, y)[3] > 0

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.set(x, y, c)

    def hline(self, x0, x1, y, c):
        for x in range(x0, x1 + 1):
            self.set(x, y, c)

    def vline(self, x, y0, y1, c):
        for y in range(y0, y1 + 1):
            self.set(x, y, c)

    def line(self, x0, y0, x1, y1, c, thick=1):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            x = round(x0 + (x1 - x0) * i / n)
            y = round(y0 + (y1 - y0) * i / n)
            for tx in range(thick):
                self.set(x + tx, y, c)

    def blend(self, x, y, c):
        if not (0 <= x < self.w and 0 <= y < self.h) or c[3] == 0:
            return
        if c[3] == 255:
            self.p[y][x] = c
            return
        d = self.p[y][x]
        a = c[3] / 255.0
        if d[3] == 0:
            self.p[y][x] = c
            return
        self.p[y][x] = (round(c[0] * a + d[0] * (1 - a)), round(c[1] * a + d[1] * (1 - a)),
                        round(c[2] * a + d[2] * (1 - a)), 255)

    def blit(self, o, dx, dy, blend=True):
        for y in range(o.h):
            for x in range(o.w):
                c = o.p[y][x]
                if c[3]:
                    if blend:
                        self.blend(dx + x, dy + y, c)
                    else:
                        self.set(dx + x, dy + y, c)

    def grid(self, x0, y0, rows, legend):
        """Stamp a text grid. '.' and ' ' are transparent."""
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                if ch in '. ':
                    continue
                self.set(x0 + i, y0 + j, legend[ch])

    def flipped(self):
        o = Img(self.w, self.h)
        o.p = [row[::-1] for row in self.p]
        return o

    def scaled(self, k):
        o = Img(self.w * k, self.h * k)
        for y in range(o.h):
            src = self.p[y // k]
            o.p[y] = [src[x // k] for x in range(o.w)]
        return o

    def save(self, path):
        raw = b''.join(b'\x00' + b''.join(bytes(c) for c in row) for row in self.p)

        def chunk(t, d):
            c = struct.pack('>I', len(d)) + t + d
            return c + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)

        data = (b'\x89PNG\r\n\x1a\n'
                + chunk(b'IHDR', struct.pack('>IIBBBBB', self.w, self.h, 8, 6, 0, 0, 0))
                + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))
        with open(path, 'wb') as f:
            f.write(data)


def strip(frames):
    """Horizontal sprite sheet from equal-size frames."""
    w, h = frames[0].w, frames[0].h
    o = Img(w * len(frames), h)
    for i, f in enumerate(frames):
        o.blit(f, i * w, 0, blend=False)
    return o


# --------------------------------------------------------------------------- shading
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def bayer(x, y):
    return BAYER[y & 3][x & 3] / 16.0


def shade_ellipse(img, cx, cy, rx, ry, ramp, light=(-0.5, -0.72, 0.55), dith=0.09,
                  rim=True, mask=None):
    """Lit sphere-ish ellipse quantised into palette bands (cel shading with a touch of
    ordered dither on band edges, plus reflected light on the lower rim)."""
    lx, ly, lz = light
    n = math.sqrt(lx * lx + ly * ly + lz * lz)
    lx, ly, lz = lx / n, ly / n, lz / n
    k = len(ramp)
    for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
        for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
            dx = (x + 0.5 - cx) / rx
            dy = (y + 0.5 - cy) / ry
            d2 = dx * dx + dy * dy
            if d2 > 1.0:
                continue
            if mask and not mask(x, y):
                continue
            nz = math.sqrt(1.0 - d2)
            lum = dx * lx + dy * ly + nz * lz
            t = max(0.0, min(0.999, (lum + 0.55) / 1.55))
            f = t * k + (bayer(x, y) - 0.5) * 2 * dith * k * 0.5
            i = max(0, min(k - 1, int(math.floor(f))))
            if rim and d2 > 0.70 and dy > 0.15 and dx * lx + dy * ly < 0:
                i = max(i, 1)
            img.set(x, y, ramp[i])


def fill_poly(img, pts, col):
    for y in range(img.h):
        for x in range(img.w):
            px, py = x + 0.5, y + 0.5
            ins = False
            j = len(pts) - 1
            for i in range(len(pts)):
                xi, yi = pts[i]
                xj, yj = pts[j]
                if (yi > py) != (yj > py) and px < (xj - xi) * (py - yi) / (yj - yi) + xi:
                    ins = not ins
                j = i
            if ins:
                img.set(x, y, col)


def outline(img, col=OUT, diag=False):
    """Add a 1px outline around the opaque region (canvas must leave a 1px margin)."""
    o = img.copy()
    for y in range(img.h):
        for x in range(img.w):
            if img.p[y][x][3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)) + (((1, 1), (-1, 1), (1, -1), (-1, -1)) if diag else ()):
                if img.get(x + dx, y + dy)[3] == 255:
                    o.p[y][x] = col
                    break
    return o


def inner_shadow(img, col, mask_fn=None):
    """Darken the opaque pixels that touch transparency at their bottom/right (selout)."""
    o = img.copy()
    for y in range(img.h):
        for x in range(img.w):
            if img.p[y][x][3] and (not img.solid(x + 1, y) or not img.solid(x, y + 1)):
                if mask_fn is None or mask_fn(x, y):
                    o.p[y][x] = col
    return o


# --------------------------------------------------------------------------- transforms
def transform(img, sx=1.0, sy=1.0, dx=0, dy=0, shear=0.0, anchor=None):
    """Nearest-neighbour squash/stretch/tilt about an anchor (default bottom centre).
    Output keeps the input size, so frames of a sheet stay aligned."""
    ax, ay = anchor if anchor else (img.w / 2.0, img.h - 1.0)
    o = Img(img.w, img.h)
    for y in range(img.h):
        sy_src = ay + ((y + 0.5) - dy - (ay + 0.5)) / sy
        syi = int(math.floor(sy_src + 0.5))
        if not 0 <= syi < img.h:
            continue
        tilt = shear * (ay - y)
        for x in range(img.w):
            sx_src = ax + ((x + 0.5) - dx - tilt - (ax + 0.5)) / sx
            sxi = int(math.floor(sx_src + 0.5))
            if 0 <= sxi < img.w:
                o.p[y][x] = img.p[syi][sxi]
    return o


def tint(img, col, amount):
    """Mix opaque pixels toward col by amount (0..1), used for hit-flash frames."""
    o = img.copy()
    for y in range(img.h):
        for x in range(img.w):
            c = img.p[y][x]
            if c[3]:
                o.p[y][x] = (round(c[0] + (col[0] - c[0]) * amount), round(c[1] + (col[1] - c[1]) * amount),
                             round(c[2] + (col[2] - c[2]) * amount), c[3])
    return o


# --------------------------------------------------------------------------- noise / wood
def hash2(x, y, seed=0):
    n = (x * 374761393 + y * 668265263 + seed * 2147483647) & 0xffffffff
    n = (n ^ (n >> 13)) * 1274126177 & 0xffffffff
    return ((n ^ (n >> 16)) & 0xffff) / 65535.0


def planks(img, x0, y0, x1, y1, size, vertical, tones, seed, seam=True, knots=True, contrast=1):
    """Hand-feeling wood: per-plank base tone, long grain streaks, seams, butt joints, knots.
    tones is a dark->light list of palette colours."""
    rnd = random.Random(seed)
    k = len(tones)
    span = (y1 - y0 + 1) if not vertical else (x1 - x0 + 1)
    length = (x1 - x0 + 1) if not vertical else (y1 - y0 + 1)
    n = (span + size - 1) // size
    for pi in range(n):
        a = pi * size
        b = min(span - 1, a + size - 1)
        base = max(1, min(k - 2, k // 2 + rnd.choice((-1, 0, 0, 1))))

        def put(u, v, idx):
            idx = max(0, min(k - 1, idx))
            if vertical:
                img.set(x0 + a + v, y0 + u, tones[idx])
            else:
                img.set(x0 + u, y0 + a + v, tones[idx])

        width = b - a + 1
        for v in range(width):
            for u in range(length):
                put(u, v, base)
        # grain streaks
        for _ in range(max(3, length * width // 70)):
            v = rnd.randrange(width)
            u0 = rnd.randrange(-6, length)
            ln = rnd.randrange(6, 34)
            idx = base + rnd.choice((-contrast, -contrast, -1, 1, 1))
            for u in range(u0, min(length, u0 + ln)):
                if u >= 0:
                    put(u, v, idx)
                    if rnd.random() < 0.08:
                        v = max(0, min(width - 1, v + rnd.choice((-1, 1))))
        # light top / dark bottom edge of every plank
        for u in range(length):
            put(u, 0, base + 1) if seam else None
            put(u, width - 1, max(0, base - 2)) if seam else None
        # butt joints
        for _ in range(max(0, length // 150)):
            u = rnd.randrange(20, max(21, length - 20))
            for v in range(width):
                put(u, v, 0)
            for v in range(width):
                put(u + 1, v, base + 1)
        # knots
        if knots and rnd.random() < 0.55 and width >= 8:
            u = rnd.randrange(10, max(11, length - 10))
            v = rnd.randrange(3, width - 3)
            for du, dv, idx in ((-2, 0, base - 1), (-1, -1, base - 2), (0, -1, base - 2), (1, -1, base - 2),
                                (2, 0, base - 1), (1, 1, base - 2), (0, 1, base - 2), (-1, 1, base - 2),
                                (0, 0, base - 1)):
                put(u + du, v + dv, idx)
            put(u - 1, v - 1 if vertical else v, base + 1)
