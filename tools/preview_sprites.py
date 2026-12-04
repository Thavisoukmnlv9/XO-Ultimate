"""Render a magnified contact sheet of all prototype sprites (for visual review)."""
import os
import sys
sys.path.insert(0, os.path.dirname(__file__))
from pxlib import *
import sprites as sp

out_dir = sys.argv[1]
os.makedirs(out_dir, exist_ok=True)
K = int(sys.argv[2]) if len(sys.argv) > 2 else 5

rows = [
    ('daruma idle', sp.daruma_idle()), ('daruma place', sp.daruma_place()),
    ('mochi idle', sp.mochi_idle()), ('mochi place', sp.mochi_place()),
    ('bomb idle', sp.bomb_idle()), ('bomb act', sp.bomb_act()),
    ('flame idle', sp.flame_idle()), ('flame act', sp.flame_act()),
    ('demon idle', sp.demon_idle()), ('demon act', sp.demon_act()),
    ('chest idle', sp.chest_idle()), ('chest act', sp.chest_act()),
]
cols = 8
sheet = Img(cols * 32 * K // 1 + 8, 0)
W = cols * 33 + 1
H = len(rows) * 33 + 1
img = Img(W, H, WOOD[3])
for r, (name, frames) in enumerate(rows):
    for c, f in enumerate(frames):
        # checker-free: place on tile colour so contrast is judged against the real board
        img.rect(1 + c * 33, 1 + r * 33, c * 33 + 32, r * 33 + 32, WOOD[6])
        img.blit(f, 1 + c * 33, 1 + r * 33)
img.scaled(K).save(os.path.join(out_dir, 'sprites_preview.png'))

ex = [sp.explosion_frame(i) for i in range(8)]
big = Img(4 * 97 + 1, 2 * 97 + 1, WOOD[3])
for i, f in enumerate(ex):
    big.rect(1 + (i % 4) * 97, 1 + (i // 4) * 97, (i % 4) * 97 + 96, (i // 4) * 97 + 96, WOOD[6])
    big.blit(f, 1 + (i % 4) * 97, 1 + (i // 4) * 97)
big.scaled(3).save(os.path.join(out_dir, 'explosion_preview.png'))
print('ok')
