"""The party roster: 9 characters with a full animation set each, all generated.

Every character is drawn once as a raw 32x32 base (no outline) by a function `draw(eye, mouth)`.
Eye kinds: open, closed, happy, hurt, dizzy.  Mouth kinds: smile, open.
Animation frames are derived from the base by pixel transforms (squash / stretch / tilt / hop),
outlined, then decorated with small effects (hearts, sweat drops, stars, a slash) that carry their
own outline. Frames live on a 40x44 canvas with head room, so a hop never clips the ears or horns.

One atlas per character: assets/chars/<key>.png, 8 columns x 8 rows (row = animation).
"""
import math
from pxlib import *
import sprites as sp
import art_net as net

S = 32
W, H = 40, 44            # frame size
OX, OY = 4, 10           # where the 32x32 base sits on the canvas
FEET = (W / 2.0, OY + 30)  # squash / stretch anchor: the ground under the character
COLS = 8

ANIMS = [            # (name, frames) in atlas row order
    ('idle', 4), ('hop', 5), ('place', 6), ('attack', 5),
    ('damage', 4), ('victory', 4), ('defeat', 3), ('emote', 8),
]
EMOTES = ['love', 'angry', 'laugh', 'cry']   # two frames each, in this order, inside the 'emote' row

# a cool, cute indigo skin for the oni; a lilac slime; a pale blue-white ghost
ONI = [hx(h) for h in ('#2a3f73', '#3a5a9c', '#4f77bd', '#6c93d4', '#92b5e6')]
GHOST = [hx(h) for h in ('#8ea6cc', '#adc2e2', '#c9daf0', '#e4eef9', '#f8fbff')]
SLIME = [hx(h) for h in ('#4a3a6e', '#655090', '#7f68ad', '#9a84c6', '#bba9dc', '#dccff0')]


# --------------------------------------------------------------------------- new characters
def oni(eye='open', mouth='smile', raw=False):
    im = Img(S, S)
    # spiky hair first, then horns and face over it
    fill_poly(im, [(8, 12), (10, 5), (13, 8), (16, 3.5), (19, 8), (22, 5), (24, 12)], INDIGO[0])
    shade_ellipse(im, 16, 18, 12, 11, ONI)
    for (pts, base) in (([(8.5, 11), (9.5, 3.5), (13, 9.5)], True), ([(23.5, 11), (22.5, 3.5), (19, 9.5)], True)):
        fill_poly(im, pts, CREAM[3])
    for (x, y) in ((9, 4), (9, 5), (10, 7), (23, 4), (22, 5), (21, 7)):
        im.set(x, y, IVORY)
    for (x, y) in ((11, 8), (12, 9), (20, 8), (19, 9)):
        im.set(x, y, CREAM[1])
    # a few dark hair tufts between the horns
    for (x, y) in ((13, 9), (16, 9), (19, 9), (14, 10), (18, 10)):
        im.set(x, y, INDIGO[0])
    # brows
    im.line(8, 12, 13, 14, OUT, 1); im.line(24, 12, 19, 14, OUT, 1)
    sp.eyes(im, eye, 9, 14)
    sp.eyes(im, eye, 19, 14)
    im.hline(6, 8, 20, BLUSH); im.hline(24, 26, 20, BLUSH)
    if mouth == 'open':
        im.rect(13, 21, 19, 24, OUT)
        im.hline(14, 18, 24, RED[3])
        im.set(13, 21, IVORY); im.set(19, 21, IVORY); im.set(14, 22, IVORY); im.set(18, 22, IVORY)
    else:
        im.hline(13, 19, 22, OUT)
        im.set(13, 23, IVORY); im.set(19, 23, IVORY)
    return im if raw else outline(im)


def slime(eye='open', mouth='smile', raw=False):
    im = Img(S, S)

    def drop(x, y):
        """A droplet: round at the bottom, tapering to a point at the top."""
        if y > 29.6 or y < 2:
            return False
        if y >= 12:
            hw = 13.4 * math.sqrt(max(0.0, 1 - ((y - 19.5) / 10.4) ** 2))
        else:
            hw = 1.0 + 8.4 * ((y - 2) / 10.0) ** 1.7
        return abs(x + 0.5 - 16) <= hw
    shade_ellipse(im, 16, 18, 14, 13, SLIME, light=(-0.45, -0.75, 0.5), mask=drop)
    # glossy highlight and a bubble inside
    for (x, y) in ((11, 15), (10, 16), (11, 16), (12, 14), (9, 18)):
        im.set(x, y, SLIME[5])
    for (x, y) in ((23, 22), (24, 22), (23, 23), (24, 23)):
        im.set(x, y, SLIME[4])
    im.set(23, 22, SLIME[5])
    sp.eyes(im, eye, 11, 16, tall=True)
    sp.eyes(im, eye, 19, 16, tall=True)
    im.hline(7, 9, 21, BLUSH2); im.hline(23, 25, 21, BLUSH2)
    if mouth == 'open':
        im.rect(15, 21, 17, 23, OUT)
        im.set(16, 23, RED[3])
    else:
        net._smile(im, 16, 21)
    return im if raw else outline(im)


def ghost(eye='open', mouth='smile', raw=False):
    im = Img(S, S)

    def hem(x, y):
        wave = 27.5 + 1.6 * math.sin((x - 4) / 24.0 * 3 * 2 * math.pi)
        return y <= wave
    shade_ellipse(im, 16, 19, 12, 13.5, GHOST, light=(-0.4, -0.8, 0.5), mask=lambda x, y: hem(x, y) and y >= 3)
    # stubby arms
    for (cx, sgn) in ((5.0, -1), (27.0, 1)):
        shade_ellipse(im, cx, 21, 2.6, 3.4, GHOST, light=(-0.4, -0.8, 0.5), rim=False)
    # a small spirit flame floating beside the head
    fill_poly(im, [(25, 7), (23.4, 4.6), (24.6, 2.4), (26.2, 4.2), (27, 7)], ICE[3])
    im.set(25, 5, ICE[4]); im.set(25, 6, ICE[4]); im.set(26, 6, ICE[2])
    sp.eyes(im, eye, 10, 12)
    sp.eyes(im, eye, 18, 12)
    im.hline(7, 9, 17, PINK[2]); im.hline(23, 25, 17, PINK[2])
    if mouth == 'open':
        im.rect(15, 17, 17, 20, OUT)
        im.hline(15, 17, 20, RED[3])
    else:
        for p in ((15, 17), (16, 17), (17, 17), (15, 18), (17, 18), (15, 19), (16, 19), (17, 19)):
            im.set(*p, OUT)
    return im if raw else outline(im)


# --------------------------------------------------------------------------- the roster
def _daruma(e, m):
    return sp.daruma(e, 'open' if m == 'open' else 'smile')


def _mochi(e, m):
    return sp.mochi(e, 'o' if m == 'open' else 'w')


# key, drawer, eye centres (base coordinates), the eye kind that is its natural "open" look
ROSTER = [
    # id 0..8 : the avatar / character id used by the game
    ('daruma', _daruma, ((12, 14), (20, 14))),
    ('mochi', _mochi, ((12, 14), (20, 14))),
    ('tanuki', lambda e, m: net.tanuki(e, m, raw=True), ((11, 16), (21, 16))),
    ('kitsune', lambda e, m: net.kitsune(e, m, raw=True), ((11, 15), (21, 15))),
    ('neko', lambda e, m: net.maneki(e, m, raw=True), ((11, 17), (20, 17))),
    ('kappa', lambda e, m: net.kappa(e, m, raw=True), ((11, 16), (21, 16))),
    ('oni', lambda e, m: oni(e, m, raw=True), ((11, 16), (21, 16))),
    ('slime', lambda e, m: slime(e, m, raw=True), ((12, 17), (20, 17))),
    ('ghost', lambda e, m: ghost(e, m, raw=True), ((12, 14), (20, 14))),
]


def portrait(draw):
    """The 32x32 avatar: the base with its natural face, outlined."""
    return outline(draw('open', 'smile'))


def avatars():
    return [(key, portrait(draw)) for key, draw, _ in ROSTER]


# --------------------------------------------------------------------------- frame helpers
def embed(base):
    im = Img(W, H)
    im.blit(base, OX, OY, blend=False)
    return im


def body(base, **kw):
    """Transform about the feet, then outline."""
    return outline(transform(embed(base), anchor=FEET, **kw))


def tinted(frame, col, amount):
    """Tint the sprite pixels but keep the outline colour."""
    o = tint(frame, col, amount)
    for y in range(frame.h):
        for x in range(frame.w):
            if frame.p[y][x] == OUT:
                o.p[y][x] = OUT
    return o


def fx(draw_fn):
    im = Img(W, H)
    draw_fn(im)
    return outline(im)


def compose(frame, *fxs):
    o = frame.copy()
    for f in fxs:
        if f is not None:
            o.blit(f, 0, 0)
    return o


# --- small effect drawings (canvas coordinates) ---
def heart(x, y, big=False):
    rows = ["..oo.oo..", ".ooooooo.", ".ooooooo.", "..ooooo..", "...ooo...", "....o...."] if big else \
           [".oo.oo.", "ooooooo", "ooooooo", ".ooooo.", "..ooo..", "...o..."]

    def d(im):
        im.grid(x, y, rows, {'o': RED[4]})
        im.set(x + 1, y + 1, PINK[3])
    return fx(d)


def anger(x, y):
    def d(im):
        for (a, b) in ((0, 0), (1, 0), (0, 1)):
            im.set(x + a, y + b, RED[4])
        for (a, b) in ((4, 0), (3, 0), (4, 1)):
            im.set(x + a, y + b, RED[4])
        for (a, b) in ((0, 4), (1, 4), (0, 3)):
            im.set(x + a, y + b, RED[4])
        for (a, b) in ((4, 4), (3, 4), (4, 3)):
            im.set(x + a, y + b, RED[4])
    return fx(d)


def sweat(x, y, drop=0):
    def d(im):
        im.set(x, y + drop, ICE[2])
        im.set(x - 1, y + 1 + drop, ICE[3]); im.set(x, y + 1 + drop, ICE[3]); im.set(x + 1, y + 1 + drop, ICE[3])
        im.set(x, y + 2 + drop, ICE[3]); im.set(x - 1, y + 2 + drop, ICE[2]); im.set(x + 1, y + 2 + drop, ICE[1])
        im.set(x - 1, y + 1 + drop, ICE[4])
    return fx(d)


def tears(eyes, phase):
    """Two thin streams down from the eyes; the lower pixel alternates."""
    def d(im):
        for (cx, cy) in eyes:
            x, y = cx + OX, cy + OY + 2
            im.vline(x, y, y + 2 + phase, ICE[3])
            im.set(x, y + 3 + phase, ICE[4])
    return fx(d)


def laugh_ticks(phase):
    def d(im):
        o = phase
        for (x, y, dx, dy) in ((8, 8, -1, -1), (31, 8, 1, -1), (5, 14, -1, 0), (34, 14, 1, 0)):
            for k in (1, 2):
                im.set(x + dx * (k + o), y + dy * (k + o) + 8, GOLD[3])
    return fx(d)


def stars(phase, n=3):
    def d(im):
        for i in range(n):
            a = (phase * 0.9 + i / n) * 2 * math.pi
            x = int(round(20 + 9 * math.cos(a)))
            y = int(round(OY + 4 + 2.2 * math.sin(a)))
            im.set(x, y, GOLD[4])
            im.set(x - 1, y, GOLD[3]); im.set(x + 1, y, GOLD[3]); im.set(x, y - 1, GOLD[3]); im.set(x, y + 1, GOLD[3])
    return fx(d)


def slash(stage):
    """A white crescent in front of the character (stage 0 sharp, 1 fading)."""
    def d(im):
        col = IVORY if stage == 0 else ICE[3]
        for t in range(0, 15):
            a = math.radians(-60 + t * 8)
            r = 13 + (stage * 2)
            x = int(round(21 + r * math.cos(a) * 0.55))
            y = int(round(OY + 14 + r * math.sin(a)))
            im.set(x, y, col)
            if stage == 0:
                im.set(x + 1, y, ICE[4])
    return fx(d)


def sparkles(frame_i):
    def d(im):
        pts = [((7, 14), False), ((33, 12), True), ((11, 6), True), ((30, 5), False)]
        for k, ((x, y), big) in enumerate(pts):
            if (k + frame_i) % 2 == 0:
                sp.sparkle(im, x, y + (frame_i % 2), big)
    return fx(d)


# --------------------------------------------------------------------------- animation sets
def idle(d):
    o, c = d('open', 'smile'), d('closed', 'smile')
    return [body(o, shear=-0.04), body(o, sy=1.02, sx=0.99), body(o, shear=0.04), body(c, sy=0.99, sx=1.01)]


def hop(d):
    o = d('open', 'smile')
    return [body(o, sx=1.14, sy=0.86),
            body(o, sx=0.94, sy=1.10, dy=-3),
            body(o, sx=0.92, sy=1.12, dy=-6),
            body(o, sx=0.96, sy=1.06, dy=-3),
            body(d('open', 'smile'), sx=1.12, sy=0.88)]


def place(d):
    o, h = d('open', 'smile'), d('happy', 'open')
    return [body(o, sx=0.88, sy=1.14, dy=-3),
            body(o, sx=1.18, sy=0.80),
            body(o, sx=0.94, sy=1.08),
            body(h, sx=1.05, sy=0.95),
            body(h, sx=0.98, sy=1.03),
            body(d('happy', 'smile'))]


def attack(d):
    o, a = d('open', 'smile'), d('open', 'open')
    return [body(o, dx=-2, shear=-0.12, sx=0.95, sy=1.06),
            body(o, dx=-3, shear=-0.20, sx=0.92, sy=1.10),
            compose(body(a, dx=2, shear=0.14, sx=1.07, sy=0.92), slash(0)),
            compose(body(a, dx=1, shear=0.08, sx=1.05, sy=0.94), slash(1)),
            body(o, dx=1, sx=1.04, sy=0.97)]


def damage(d):
    h = d('hurt', 'open')
    f0 = tinted(body(h, dx=-2, shear=-0.10), IVORY, 0.65)
    f1 = tinted(body(h, dx=2, shear=0.10), RED[3], 0.35)
    f2 = body(h, dx=-1, sx=1.06, sy=0.92)
    f3 = body(d('closed', 'smile'), sy=0.96)
    return [f0, compose(f1, sweat(33, 8)), compose(f2, sweat(33, 10, 1)), compose(f3, sweat(33, 12, 1))]


def victory(d):
    h = d('happy', 'open')
    return [compose(body(h, sx=1.12, sy=0.88), sparkles(0)),
            compose(body(h, sx=0.94, sy=1.10, dy=-4), sparkles(1)),
            compose(body(h, sx=0.92, sy=1.12, dy=-6), sparkles(2)),
            compose(body(h, sx=1.10, sy=0.90), sparkles(3))]


def defeat(d):
    z = d('dizzy', 'open')
    return [compose(body(z, shear=-0.06, sy=0.96), stars(0)),
            compose(body(z, sx=1.08, sy=0.88), stars(0.33)),
            body(d('hurt', 'open'), sx=1.14, sy=0.80, shear=0.0)]


def emote(d, eyes):
    ex = [(x + OX, y + OY) for x, y in eyes]
    love, mad, lol, cry = d('happy', 'smile'), d('open', 'smile'), d('happy', 'open'), d('closed', 'open')
    out = []
    out += [compose(body(love, sx=1.03, sy=0.98), heart(30, 5)),
            compose(body(love, sx=0.99, sy=1.03), heart(30, 2, big=True))]
    out += [compose(body(mad, dx=-1), anger(29, 7)),
            compose(tinted(body(mad, dx=1, sx=1.03, sy=0.97), RED[3], 0.22), anger(29, 5))]
    out += [compose(body(lol, dy=0, sx=1.04, sy=0.96), laugh_ticks(0)),
            compose(body(lol, dy=-2, sx=0.97, sy=1.04), laugh_ticks(1))]
    out += [compose(body(cry, sy=0.97), tears(eyes, 0)),
            compose(body(cry, sy=0.95, sx=1.02), tears(eyes, 1))]
    return out


def character_frames(key):
    draw, eyes = None, None
    for k, dr, ey in ROSTER:
        if k == key:
            draw, eyes = dr, ey
    sets = {'idle': idle(draw), 'hop': hop(draw), 'place': place(draw), 'attack': attack(draw),
            'damage': damage(draw), 'victory': victory(draw), 'defeat': defeat(draw), 'emote': emote(draw, eyes)}
    for name, n in ANIMS:
        assert len(sets[name]) == n, (key, name, len(sets[name]), n)
    return sets


def atlas(key):
    """The whole character as one image: COLS columns x len(ANIMS) rows."""
    sets = character_frames(key)
    img = Img(COLS * W, len(ANIMS) * H)
    for r, (name, n) in enumerate(ANIMS):
        for c, f in enumerate(sets[name]):
            img.blit(f, c * W, r * H, blend=False)
    return img


def atlas_meta():
    return {'w': W, 'h': H, 'cols': COLS,
            'anims': {name: {'row': r, 'frames': n} for r, (name, n) in enumerate(ANIMS)},
            'emotes': EMOTES}
