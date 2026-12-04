"""Party-mode art: 8 seat tokens, small board tiles, obstacles, Black Hole and Trap items.

Everything is drawn per tile size (no runtime scaling), so a 20x20 board stays pixel-crisp at
every zoom step. Shapes are defined as inside(u, v) tests on [-1, 1]^2 and rasterised with 4x4
supersampling and a 50% threshold: hard pixels, no smoothing.
"""
import math
from pxlib import *
import sprites as sp

# Party zoom steps. 32+ reuse the existing tile sheets (art_bg.TILE_SIZES).
SMALL_TILES = [12, 16, 20, 24, 28]
ALL_TILES = SMALL_TILES + [32, 36, 40, 44, 48, 52]

# Seat colours, dark -> light. Each seat also has its own symbol shape, so colour is never the
# only cue (colour-blind friendly).
SEAT_RAMPS = [
    RED[1:6],                                                         # 1 red        X
    [hx(h) for h in ('#1f3f6e', '#2d5f9a', '#3f7fc0', '#6aa4dc', '#a6cdf0')],   # 2 blue  O
    GREEN[1:6],                                                       # 3 green      triangle
    GOLD,                                                             # 4 gold       square
    PLUM,                                                             # 5 plum       star
    ORANGE,                                                           # 6 orange     diamond
    PINK,                                                             # 7 pink       heart
    [hx(h) for h in ('#164845', '#1f6b67', '#2f8f88', '#4fb0a8', '#8fd6c8')],   # 8 teal  moon
]
SYMBOLS = ['x', 'o', 'triangle', 'square', 'star', 'diamond', 'heart', 'moon']
LIGHT_SEATS = (3, 6)   # 0-based seats whose discs are light: their symbol is drawn dark


# --------------------------------------------------------------------------- shapes
def _in_poly(u, v, pts):
    ins = False
    j = len(pts) - 1
    for i in range(len(pts)):
        xi, yi = pts[i]
        xj, yj = pts[j]
        if (yi > v) != (yj > v) and u < (xj - xi) * (v - yi) / (yj - yi) + xi:
            ins = not ins
        j = i
    return ins


def _star_pts(r_out=1.0, r_in=0.45, n=5):
    pts = []
    for k in range(n * 2):
        a = -math.pi / 2 + k * math.pi / n
        r = r_out if k % 2 == 0 else r_in
        pts.append((math.cos(a) * r, math.sin(a) * r + 0.06))
    return pts


STAR = _star_pts()


def shape_fn(name, thick):
    """inside(u, v) for a symbol on [-1, 1]^2. thick is the stroke width in the same units."""
    if name == 'x':
        return lambda u, v: (abs(u - v) < thick * 0.75 or abs(u + v) < thick * 0.75) and max(abs(u), abs(v)) < 0.92
    if name == 'o':
        return lambda u, v: 0.92 - thick * 1.05 < math.hypot(u, v) < 0.92
    if name == 'triangle':
        return lambda u, v: _in_poly(u, v, [(0, -0.92), (0.95, 0.78), (-0.95, 0.78)])
    if name == 'square':
        return lambda u, v: max(abs(u), abs(v)) < 0.74
    if name == 'star':
        return lambda u, v: _in_poly(u, v, STAR)
    if name == 'diamond':
        return lambda u, v: abs(u) + abs(v) < 0.98
    if name == 'heart':
        def heart(u, v):
            v = v + 0.12
            if v < 0.05:
                return math.hypot(u - 0.42, v + 0.02) < 0.47 or math.hypot(u + 0.42, v + 0.02) < 0.47
            return abs(u) < 0.89 - (v - 0.05) * 1.0 and v < 0.9
        return heart
    if name == 'moon':
        return lambda u, v: math.hypot(u, v) < 0.9 and math.hypot(u - 0.42, v - 0.28) > 0.66
    raise ValueError(name)


def raster(img, fn, x0, y0, size, col, ss=4):
    """Fill the pixels of a size x size box at (x0, y0) whose area is mostly inside fn."""
    for py in range(size):
        for px in range(size):
            hit = 0
            for sy in range(ss):
                for sx in range(ss):
                    u = ((px + (sx + 0.5) / ss) / size) * 2 - 1
                    v = ((py + (sy + 0.5) / ss) / size) * 2 - 1
                    if fn(u, v):
                        hit += 1
            if hit * 2 >= ss * ss:
                img.set(x0 + px, y0 + py, col)


# --------------------------------------------------------------------------- tokens
def token(seat, size):
    """Seat token for a size x size tile: a lacquered disc in the seat colour with its symbol."""
    im = Img(size, size)
    ramp = SEAT_RAMPS[seat]
    d = size - 4 if size <= 20 else int(round(size * 0.74))
    if d % 2 != size % 2:
        d -= 1
    r = d / 2.0
    cx = size / 2.0
    cy = size / 2.0 - (0 if size < 16 else 1)
    shade_ellipse(im, cx, cy, r, r, ramp, dith=0.0 if size < 20 else 0.06)
    # symbol
    m = int(round(d * (0.62 if size >= 20 else 0.70)))
    if m % 2 != size % 2:
        m += 1
    thick = 0.5 if size <= 16 else (0.42 if size <= 28 else 0.34)
    col = ramp[0] if seat in LIGHT_SEATS else IVORY
    sx = int(round(cx - m / 2.0))
    sy = int(round(cy - m / 2.0))
    if size >= 24:   # little drop shadow under the symbol
        raster(im, shape_fn(SYMBOLS[seat], thick), sx, sy + 1, m, ramp[1] if seat not in LIGHT_SEATS else ramp[2])
    raster(im, shape_fn(SYMBOLS[seat], thick), sx, sy, m, col)
    if size >= 20:   # specular glint, top left
        g = max(1, size // 16)
        gx = int(cx - r * 0.55)
        gy = int(cy - r * 0.62)
        im.rect(gx, gy, gx + g - 1, gy + g - 1, IVORY if seat not in LIGHT_SEATS else CREAM[4])
    return outline(im)


def token_sheet(size):
    return strip([token(s, size) for s in range(8)])


def symbol_icon(seat, size=12):
    """Small flat symbol in the seat colour (HUD chips, turn ribbon, results)."""
    im = Img(size, size)
    raster(im, shape_fn(SYMBOLS[seat], 0.5), 1, 1, size - 2, SEAT_RAMPS[seat][3])
    return outline(im)


# --------------------------------------------------------------------------- small tiles
def small_tile(state, seed, size):
    """Same 9-frame layout as the big tile sheets: 4 normals, hover, selected, invalid, frozen, win."""
    t = Img(size, size)
    planks(t, 0, 0, size - 1, size - 1, size, True, WOOD[4:9], 40 + seed, seam=False, knots=False)
    for i in range(size):
        t.set(i, 0, WOOD[1]); t.set(i, size - 1, WOOD[1]); t.set(0, i, WOOD[1]); t.set(size - 1, i, WOOD[1])
    for i in range(1, size - 1):
        t.set(i, 1, WOOD[8]); t.set(1, i, WOOD[8]); t.set(i, size - 2, WOOD[3]); t.set(size - 2, i, WOOD[3])
    arm = max(2, size // 5)
    corners = ((1, 1, 1, 1), (size - 2, 1, -1, 1), (1, size - 2, 1, -1), (size - 2, size - 2, -1, -1))
    if state == 'hover':
        t = tint(t, IVORY, 0.16)
        for (cx, cy, dx, dy) in corners:
            for k in range(arm):
                t.set(cx + dx * k, cy, GOLD[3]); t.set(cx, cy + dy * k, GOLD[3])
    elif state == 'selected':
        t = tint(t, GOLD[3], 0.2)
        for i in range(size):
            t.set(i, 1, GOLD[3]); t.set(i, size - 2, GOLD[2]); t.set(1, i, GOLD[3]); t.set(size - 2, i, GOLD[2])
            t.set(i, 0, OUT); t.set(i, size - 1, OUT); t.set(0, i, OUT); t.set(size - 1, i, OUT)
    elif state == 'invalid':
        t = tint(t, RED[3], 0.42)
        a, b = size // 4, size - 1 - size // 4
        t.line(a, a, b, b, RED[1]); t.line(b, a, a, b, RED[1])
    elif state == 'frozen':
        t = tint(tint(t, ICE[0], 0.55), ICE[2], 0.35)
        for (cx, cy, dx, dy) in corners:
            for k in range(arm):
                t.set(cx + dx * k, cy, ICE[4]); t.set(cx, cy + dy * k, ICE[3])
    elif state == 'win':
        t = tint(t, GOLD[4], 0.4)
        sp.sparkle(t, size // 4, size // 4)
        sp.sparkle(t, size - 1 - size // 4, size - 1 - size // 4)
    return t


def small_tile_sheet(size):
    frames = [small_tile('normal', s, size) for s in range(4)]
    frames += [small_tile(st, 0, size) for st in ('hover', 'selected', 'invalid', 'frozen', 'win')]
    return strip(frames)


# --------------------------------------------------------------------------- obstacles
# Frame order matters (PartyBoard.OB_FRAME): locked, temp block, poison, black hole a, black hole b,
# zone, trap (revealed), poisoned-symbol bubbles.
OB_FRAMES = ['locked', 'temp', 'poison', 'hole_a', 'hole_b', 'zone', 'trap', 'bubbles']


def _box(size, inset):
    return inset, inset, size - 1 - inset, size - 1 - inset


def ob_locked(size):
    """A mossy stone block bound with a red shimenawa cord."""
    im = Img(size, size)
    x0, y0, x1, y1 = _box(size, max(1, size // 10))
    stone = [hx(h) for h in ('#4a4540', '#615a52', '#7a7268', '#958c80', '#b2a898')]
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            k = 2 + (1 if (x - x0) < (x1 - x0) // 2 and y - y0 < (y1 - y0) // 2 else 0)
            if hash2(x, y, 5) < 0.12:
                k -= 1
            if y == y0 or x == x0:
                k = 4
            if y == y1 or x == x1:
                k = 0
            im.set(x, y, stone[k])
    # moss on the top edge
    for x in range(x0 + 1, x1):
        if hash2(x, 1, 9) < 0.45:
            im.set(x, y0, GREEN[4]); im.set(x, y0 + 1, GREEN[3])
    # cord with paper zigzags
    cy = y0 + (y1 - y0) * 2 // 5
    im.hline(x0, x1, cy, RED[3]); im.hline(x0, x1, cy + 1, RED[1])
    if size >= 20:
        for zx in (x0 + (x1 - x0) // 3, x0 + 2 * (x1 - x0) // 3):
            for k in range(max(2, size // 8)):
                im.set(zx + (k % 2), cy + 2 + k, IVORY)
    return outline(im)


def ob_temp(size):
    """A bamboo barricade (it falls apart after a few rounds)."""
    im = Img(size, size)
    x0, y0, x1, y1 = _box(size, max(1, size // 8))
    bam = GREEN[2:7]
    n = max(3, (x1 - x0 + 1) // 4)
    w = (x1 - x0 + 1) / n
    for k in range(n):
        a = int(x0 + k * w)
        b = int(x0 + (k + 1) * w) - 1
        for x in range(a, b + 1):
            c = bam[3] if x == a else (bam[0] if x == b else bam[2])
            im.vline(x, y0 + (k % 2), y1, c)
        for ny in (y0 + (y1 - y0) // 3 + (k % 2), y0 + 2 * (y1 - y0) // 3):
            im.hline(a, b, ny, bam[1])
    # rope ties
    for ty in (y0 + 2, y1 - 2):
        im.hline(x0, x1, ty, ORANGE[1])
    return outline(im)


def ob_poison(size):
    """A violet bubbling puddle."""
    im = Img(size, size)
    r = size * 0.42
    shade_ellipse(im, size / 2, size / 2 + size * 0.06, r, r * 0.72, PLUM[0:5], light=(-0.3, -0.9, 0.4),
                  dith=0.0, rim=False)
    for (bx, by, br) in ((0.36, 0.48, 0.10), (0.62, 0.40, 0.08), (0.55, 0.62, 0.06)):
        cx, cy, rr = size * bx, size * by, max(1.0, size * br)
        for y in range(int(cy - rr) - 1, int(cy + rr) + 2):
            for x in range(int(cx - rr) - 1, int(cx + rr) + 2):
                d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
                if d <= rr:
                    im.set(x, y, PLUM[4] if d > rr - 1.2 else PLUM[3])
        im.set(int(cx - rr * 0.4), int(cy - rr * 0.4), IVORY)
    return outline(im)


def ob_hole(size, phase):
    """A swirling black hole (two frames)."""
    im = Img(size, size)
    c = size / 2.0
    R = size * 0.46
    for y in range(size):
        for x in range(size):
            dx, dy = x + 0.5 - c, y + 0.5 - c
            d = math.hypot(dx, dy) / R
            if d > 1.0:
                continue
            a = math.atan2(dy, dx) + phase * math.pi / 3 + d * 3.2
            band = (math.sin(a * 2) + 1) / 2
            if d < 0.38:
                col = DEEP
            elif d < 0.6:
                col = PLUM[0] if band < 0.5 else INDIGO[0]
            elif d < 0.82:
                col = PLUM[1] if band < 0.5 else PLUM[2]
            else:
                col = PLUM[3] if band < 0.55 else INDIGO[2]
            im.set(x, y, col)
    for k in range(3):
        a = phase * 1.1 + k * 2.1
        im.set(int(c + math.cos(a) * R * 0.7), int(c + math.sin(a) * R * 0.7), IVORY)
    return outline(im)


def ob_zone(size):
    """Destruction-zone overlay: warning stripes on the tile edges (translucent fill drawn in code)."""
    im = Img(size, size)
    w = max(2, size // 8)
    for i in range(size):
        for k in range(w):
            for (x, y) in ((i, k), (i, size - 1 - k), (k, i), (size - 1 - k, i)):
                im.set(x, y, GOLD[3] if ((x + y) // max(2, w)) % 2 == 0 else OUT)
    if size >= 16:   # little skull-bomb mark in the middle
        m = max(5, size // 3)
        raster(im, lambda u, v: math.hypot(u, v + 0.1) < 0.8, (size - m) // 2, (size - m) // 2, m, RED[3])
        im.set(size // 2 - 1, size // 2 - 1, IVORY)
        im.set(size // 2 + 1, size // 2 - 1, IVORY)
    return im


def ob_trap(size):
    """A sprung trap: iron jaws (shown only when it bites)."""
    im = Img(size, size)
    iron = [hx(h) for h in ('#3b3a40', '#55545c', '#7a7882', '#a4a2ac')]
    c = size / 2.0
    r = size * 0.38
    for y in range(size):
        for x in range(size):
            d = math.hypot(x + 0.5 - c, y + 0.5 - c)
            if r - max(1.5, size / 14) < d < r:
                im.set(x, y, iron[2] if y < c else iron[1])
    teeth = 8 if size >= 20 else 6
    for k in range(teeth):
        a = k * 2 * math.pi / teeth
        x0, y0 = c + math.cos(a) * r, c + math.sin(a) * r
        x1, y1 = c + math.cos(a) * r * 0.45, c + math.sin(a) * r * 0.45
        im.line(int(x0), int(y0), int(x1), int(y1), iron[3])
    im.rect(int(c) - 1, int(c) - 1, int(c), int(c), RED[3])
    return outline(im)


def ob_bubbles(size):
    """Bubbles floating over a poisoned symbol."""
    im = Img(size, size)
    for (bx, by) in ((0.22, 0.18), (0.78, 0.26), (0.30, 0.78)):
        x, y = int(size * bx), int(size * by)
        im.set(x, y, PLUM[4])
        if size >= 24:
            im.set(x + 1, y, PLUM[3]); im.set(x, y + 1, PLUM[3]); im.set(x + 1, y + 1, PLUM[2])
    return im


def obstacle_sheet(size):
    return strip([ob_locked(size), ob_temp(size), ob_poison(size), ob_hole(size, 0), ob_hole(size, 1),
                  ob_zone(size), ob_trap(size), ob_bubbles(size)])


# --------------------------------------------------------------------------- items (32x32)
def blackhole_item(phase, scale=1.0):
    im = Img(32, 32)
    h = ob_hole(26, phase)
    im.blit(h, 3, 3)
    # little gold ring orbiting it
    for k in range(24):
        a = k * math.pi / 12
        x = 16 + math.cos(a) * 14
        y = 16 + math.sin(a) * 5
        if not (math.sin(a) < 0 and 8 < x < 24):
            im.set(int(x), int(y), GOLD[3] if k % 3 else GOLD[4])
    return im


def blackhole_idle():
    return [sp.prep(blackhole_item(i), sy=1.0 - 0.02 * (i % 2)) for i in range(4)]


def blackhole_act():
    out = []
    for i, s in enumerate((1.0, 1.15, 1.3, 1.18, 0.9, 1.0)):
        im = blackhole_item(i)
        if i in (2, 3):
            im = tint(im, PLUM[4], 0.35)
        out.append(sp.prep(im, sx=s, sy=s, anchor=(16, 16)))
    return out


def trap_item(open_f):
    im = Img(32, 32)
    t = ob_trap(24)
    im.blit(t, 4, 6 - open_f)
    return im


def trap_idle():
    return [sp.prep(trap_item(f)) for f in (0, 1, 0, 0)]


def trap_act():
    out = []
    for i, s in enumerate((1.0, 0.8, 1.2, 1.1, 1.0, 1.0)):
        im = trap_item(0)
        if i == 2:
            im = tint(im, RED[4], 0.5)
        out.append(sp.prep(im, sx=s, sy=s, anchor=(16, 18)))
    return out
