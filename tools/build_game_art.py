"""Build every game asset into assets/ (PNG sheets, 9-slices, fonts, backgrounds).

usage: python3 -I tools/build_game_art.py [--review review_dir]
All art is generated: nothing is downloaded and nothing is hand-edited after the fact.
"""
import json
import os
import sys
sys.path.insert(0, os.path.dirname(__file__))
from pxlib import *
import sprites as sp
import art_extra as ex
import art_font
import art_bg as bg
import ui

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets')
meta = {'sheets': {}, 'single': {}}


def put(sub, name, img, frames=None, fw=None):
    d = os.path.join(ROOT, sub)
    os.makedirs(d, exist_ok=True)
    img.save(os.path.join(d, name + '.png'))
    key = sub + '/' + name
    if frames:
        meta['sheets'][key] = {'frames': frames, 'w': img.w // frames, 'h': img.h}
    else:
        meta['single'][key] = {'w': img.w, 'h': img.h}


def sheet(sub, name, frames):
    put(sub, name, strip(frames), frames=len(frames))


review = []

# ---------------------------------------------------------------- characters
for who, mod in (('daruma', 'd'), ('mochi', 'm')):
    if who == 'daruma':
        anims = {'idle': sp.daruma_idle(), 'place': sp.daruma_place(), 'hit': ex.daruma_hit(),
                 'cheer': ex.daruma_cheer(), 'sad': ex.daruma_sad()}
    else:
        anims = {'idle': sp.mochi_idle(), 'place': sp.mochi_place(), 'hit': ex.mochi_hit(),
                 'cheer': ex.mochi_cheer(), 'sad': ex.mochi_sad()}
    for a, frames in anims.items():
        sheet('chars', '%s_%s' % (who, a), frames)
        review.append(('%s %s' % (who, a), frames))

# ---------------------------------------------------------------- items
items = {
    'bomb': (sp.bomb_idle, sp.bomb_act), 'extra': (sp.flame_idle, sp.flame_act),
    'laser': (ex.laser_idle, ex.laser_act), 'demon': (sp.demon_idle, sp.demon_act),
    'shield': (ex.shield_idle, ex.shield_act), 'swap': (ex.swap_idle, ex.swap_act),
    'freeze': (ex.freeze_idle, ex.freeze_act), 'mystery': (sp.chest_idle, sp.chest_act),
}
for name, (idle, act) in items.items():
    fi, fa = idle(), act()
    sheet('items', name + '_idle', fi)
    sheet('items', name + '_act', fa)
    review.append((name + ' idle', fi))
    review.append((name + ' act', fa))

# ---------------------------------------------------------------- fx
put('fx', 'explosion', strip([sp.explosion_frame(i) for i in range(8)]), frames=8)
sheet('fx', 'puff', [sp.puff(i) for i in range(6)])
sheet('fx', 'dust', [sp.dust(i) for i in range(4)])
sheet('fx', 'shield_fx', [ex.shield_fx(i) for i in range(4)])
sheet('fx', 'frost_fx', [ex.frost_fx(i) for i in range(5)])
sheet('fx', 'sparkle', ex.spark_frames())
put('fx', 'petals', ex.petals(), frames=6)
put('fx', 'shadow', sp.shadow())
put('fx', 'card_back', ex.card_back())
put('fx', 'card_front', ex.card_front())

# ---------------------------------------------------------------- ui
for st in ('normal', 'hover', 'pressed', 'disabled'):
    put('ui', 'plaque_' + st, ui.plaque(48, 24, st))
put('ui', 'panel_wood', ui.plaque(48, 48, 'normal'))
put('ui', 'panel_paper', ui.paper(48, 48))
put('ui', 'stamp', ui.stamp())
put('ui', 'sign', ui.sign())
for k, im in ex.icons().items():
    put('ui', 'icon_' + k, im)
put('ui', 'logo', art_font.logo())
put('ui', 'icon', outline(sp.daruma_idle()[0] if False else sp.daruma('open')))
art_font.build_all(os.path.join(ROOT, 'fonts'))

# ---------------------------------------------------------------- background + board
put('bg', 'wall_tile', bg.wall_tile())
put('bg', 'wainscot', bg.wainscot())
put('bg', 'table_tile', bg.table_tile())
put('bg', 'lip', bg.lip())
put('bg', 'window', bg.window())
put('bg', 'doorway', bg.doorway())
put('bg', 'shelf', bg.shelf())
put('bg', 'lantern', bg.lantern())
put('bg', 'glow_a', bg.glow(0))
put('bg', 'glow_b', bg.glow(1))
put('bg', 'ghost', __import__('scene').ghost())
put('bg', 'sign', bg.sign())
put('bg', 'tea_set', bg.tea_set())
put('bg', 'sake_set', bg.sake_set())
put('board', 'frame9', bg.board_frame9())
put('board', 'mat9', bg.mat9())
for s in bg.TILE_SIZES:
    put('board', 'tiles_%d' % s, bg.tile_sheet(s), frames=9)

with open(os.path.join(ROOT, 'meta.json'), 'w') as f:
    json.dump(meta, f, indent=1, sort_keys=True)

if '--review' in sys.argv:
    rd = sys.argv[sys.argv.index('--review') + 1]
    os.makedirs(rd, exist_ok=True)
    K = 3
    cols = 8
    rows_n = len(review)
    img = Img(cols * 33 + 1, rows_n * 33 + 1, WOOD[3])
    for r, (name, frames) in enumerate(review):
        for c, f in enumerate(frames[:cols]):
            img.rect(1 + c * 33, 1 + r * 33, c * 33 + 32, r * 33 + 32, WOOD[6])
            img.blit(f, 1 + c * 33, 1 + r * 33)
    img.scaled(K).save(os.path.join(rd, 'all_sprites.png'))
    print('rows', [n for n, _ in review])
print('assets written:', len(meta['sheets']), 'sheets,', len(meta['single']), 'single images')
