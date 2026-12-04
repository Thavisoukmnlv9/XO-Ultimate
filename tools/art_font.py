"""Hand-authored 5x7 pixel font, exported as BMFont (.fnt + .png) in four flavours, plus the logo."""
import os
from pxlib import *
import sprites as sp

G = {
 'A': "01110 10001 10001 11111 10001 10001 10001", 'B': "11110 10001 10001 11110 10001 10001 11110",
 'C': "01110 10001 10000 10000 10000 10001 01110", 'D': "11110 10001 10001 10001 10001 10001 11110",
 'E': "11111 10000 10000 11110 10000 10000 11111", 'F': "11111 10000 10000 11110 10000 10000 10000",
 'G': "01110 10001 10000 10111 10001 10001 01111", 'H': "10001 10001 10001 11111 10001 10001 10001",
 'I': "01110 00100 00100 00100 00100 00100 01110", 'J': "00111 00010 00010 00010 00010 10010 01100",
 'K': "10001 10010 10100 11000 10100 10010 10001", 'L': "10000 10000 10000 10000 10000 10000 11111",
 'M': "10001 11011 10101 10101 10001 10001 10001", 'N': "10001 11001 10101 10011 10001 10001 10001",
 'O': "01110 10001 10001 10001 10001 10001 01110", 'P': "11110 10001 10001 11110 10000 10000 10000",
 'Q': "01110 10001 10001 10001 10101 10010 01101", 'R': "11110 10001 10001 11110 10100 10010 10001",
 'S': "01111 10000 10000 01110 00001 00001 11110", 'T': "11111 00100 00100 00100 00100 00100 00100",
 'U': "10001 10001 10001 10001 10001 10001 01110", 'V': "10001 10001 10001 10001 10001 01010 00100",
 'W': "10001 10001 10001 10101 10101 11011 10001", 'X': "10001 10001 01010 00100 01010 10001 10001",
 'Y': "10001 10001 01010 00100 00100 00100 00100", 'Z': "11111 00001 00010 00100 01000 10000 11111",
 '0': "01110 10001 10011 10101 11001 10001 01110", '1': "00100 01100 00100 00100 00100 00100 01110",
 '2': "01110 10001 00001 00010 00100 01000 11111", '3': "11110 00001 00001 01110 00001 00001 11110",
 '4': "00010 00110 01010 10010 11111 00010 00010", '5': "11111 10000 11110 00001 00001 10001 01110",
 '6': "00110 01000 10000 11110 10001 10001 01110", '7': "11111 00001 00010 00100 01000 01000 01000",
 '8': "01110 10001 10001 01110 10001 10001 01110", '9': "01110 10001 10001 01111 00001 00010 01100",
 '.': "00000 00000 00000 00000 00000 01100 01100", ',': "00000 00000 00000 00000 01100 00100 01000",
 '!': "00100 00100 00100 00100 00100 00000 00100", '?': "01110 10001 00001 00010 00100 00000 00100",
 ':': "00000 01100 01100 00000 01100 01100 00000", ';': "00000 01100 01100 00000 01100 00100 01000",
 '-': "00000 00000 00000 11111 00000 00000 00000", '+': "00000 00100 00100 11111 00100 00100 00000",
 '/': "00001 00001 00010 00100 01000 10000 10000", "'": "00100 00100 01000 00000 00000 00000 00000",
 '"': "01010 01010 00000 00000 00000 00000 00000", '(': "00010 00100 01000 01000 01000 00100 00010",
 ')': "01000 00100 00010 00010 00010 00100 01000", '=': "00000 00000 11111 00000 11111 00000 00000",
 '*': "00000 10101 01110 11111 01110 10101 00000", '%': "11001 11010 00010 00100 01000 01011 10011",
 '<': "00010 00100 01000 10000 01000 00100 00010", '>': "01000 00100 00010 00001 00010 00100 01000",
 '_': "00000 00000 00000 00000 00000 00000 11111", '#': "01010 11111 01010 01010 11111 01010 00000",
 '&': "01100 10010 10100 01000 10101 10010 01101", '~': "00000 00000 01001 10110 00000 00000 00000",
 '^': "00100 01010 10001 00000 00000 00000 00000", '·': "00000 00000 00000 00100 00000 00000 00000",
}
W, H = 5, 7


def glyph_img(ch, fill, outline_col=None):
    rows = G[ch].split()
    pad = 1 if outline_col else 0
    im = Img(W + 2 * pad, H + 2 * pad)
    for j, row in enumerate(rows):
        for i, c in enumerate(row):
            if c == '1':
                im.set(pad + i, pad + j, fill)
    if outline_col:
        # 8-neighbour outline keeps diagonals closed
        o = im.copy()
        for y in range(im.h):
            for x in range(im.w):
                if im.p[y][x][3]:
                    continue
                for dx in (-1, 0, 1):
                    for dy in (-1, 0, 1):
                        if im.get(x + dx, y + dy)[3]:
                            o.p[y][x] = outline_col
        return o
    return im


def build_font(path_base, fill, outline_col, scale):
    chars = list(G.keys())
    pad = 1 if outline_col else 0
    gw, gh = (W + 2 * pad) * scale, (H + 2 * pad) * scale
    cols = 16
    rows = (len(chars) + cols - 1) // cols
    atlas = Img(cols * gw, rows * gh)
    lines = []
    base_h = (H + pad) * scale
    adv = (W + 1) * scale
    entries = []
    for n, ch in enumerate(chars):
        g = glyph_img(ch, fill, outline_col)
        if scale > 1:
            g = g.scaled(scale)
        x, y = (n % cols) * gw, (n // cols) * gh
        atlas.blit(g, x, y, blend=False)
        entries.append((ord(ch), x, y, gw, gh))
        if ch.isalpha():
            entries.append((ord(ch.lower()), x, y, gw, gh))
    # space
    entries.append((32, 0, 0, 0, 0))
    atlas.save(path_base + '.png')
    name = os.path.basename(path_base)
    line_h = (H + 2 * pad + 2) * scale
    out = ['info face="%s" size=%d bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=0 padding=0,0,0,0 spacing=0,0 outline=0' % (name, gh),
           'common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=1 packed=0' % (line_h, base_h, atlas.w, atlas.h),
           'page id=0 file="%s.png"' % name,
           'chars count=%d' % len(entries)]
    for (cid, x, y, w, h) in entries:
        if cid == 32:
            out.append('char id=32 x=0 y=0 width=0 height=0 xoffset=0 yoffset=0 xadvance=%d page=0 chnl=15' % (adv - scale))
        else:
            out.append('char id=%d x=%d y=%d width=%d height=%d xoffset=%d yoffset=%d xadvance=%d page=0 chnl=15' %
                       (cid, x, y, w, h, 0, 0, adv))
    with open(path_base + '.fnt', 'w') as f:
        f.write('\n'.join(out) + '\n')


def build_all(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    build_font(os.path.join(out_dir, 'font_light'), CREAM[4], OUT, 1)
    build_font(os.path.join(out_dir, 'font_dark'), WOOD[1], None, 1)
    build_font(os.path.join(out_dir, 'font_light2'), CREAM[4], OUT, 2)
    build_font(os.path.join(out_dir, 'font_dark2'), WOOD[1], None, 2)
    build_font(os.path.join(out_dir, 'font_gold2'), GOLD[4], OUT, 2)


def text_img(text, fill, outline_col, scale, spacing=1):
    """Render a string to an Img (used for the logo)."""
    glyphs = []
    for ch in text.upper():
        if ch == ' ':
            glyphs.append(Img(4, H + 2))
        else:
            glyphs.append(glyph_img(ch, fill, outline_col))
    w = sum(g.w - 2 + spacing for g in glyphs) + 2
    im = Img(w, H + 2)
    x = 0
    for g in glyphs:
        im.blit(g, x, 0)
        x += g.w - 2 + spacing
    return im.scaled(scale)


def logo():
    """PIXEL + Daruma (the X) + Mochi (the O)."""
    scale = 3
    # chunky gold letters with a red under-shadow and chocolate outline
    base = Img(32, 12)
    cur = 0
    for ch in "PIXEL":
        g = glyph_img(ch, GOLD[3], None)
        base.blit(g, cur + 1, 1)
        cur += 6
    big = base.scaled(scale)
    # two-tone: lower half orange, plus red drop shadow
    out = Img(big.w + 8, big.h + 8)
    sh = Img(out.w, out.h)
    for y in range(big.h):
        for x in range(big.w):
            c = big.p[y][x]
            if c[3]:
                tone = GOLD[4] if y < 7 else (GOLD[3] if y < 15 else (GOLD[2] if y < 22 else ORANGE[1]))
                big.p[y][x] = tone
                sh.set(x + 3, y + 3, RED[2])
    out.blit(sh, 2, 2)
    out.blit(big, 2, 2)
    out = outline(outline(out, OUT, diag=True), OUT, diag=True)
    d = sp.finish(sp.transform(sp.daruma('open'), sx=1, sy=1))
    m = sp.finish(sp.transform(sp.mochi('open'), sx=1, sy=1))
    lg = Img(out.w + 2 + 64 + 66, 66)
    lg.blit(out, 0, 9)
    lg.blit(d.scaled(2), out.w + 2, 1)
    lg.blit(m.scaled(2), out.w + 2 + 64, 1)
    return lg
