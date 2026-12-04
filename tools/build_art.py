"""Build the PIXEL XO prototype art into assets/proto/ (PNG sheets, scene layers).

usage: python3 -I tools/build_art.py [out_dir] [--review review_dir]
"""
import json
import os
import sys
sys.path.insert(0, os.path.dirname(__file__))
from pxlib import *
import sprites as sp
import scene as sc

out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), '..', 'assets', 'proto')
os.makedirs(out, exist_ok=True)

sheets = {
    'daruma_idle': sp.daruma_idle, 'daruma_place': sp.daruma_place,
    'mochi_idle': sp.mochi_idle, 'mochi_place': sp.mochi_place,
    'bomb_idle': sp.bomb_idle, 'bomb_act': sp.bomb_act,
    'flame_idle': sp.flame_idle, 'flame_act': sp.flame_act,
    'demon_idle': sp.demon_idle, 'demon_act': sp.demon_act,
    'chest_idle': sp.chest_idle, 'chest_act': sp.chest_act,
}
meta = {}
for name, fn in sheets.items():
    frames = fn()
    strip(frames).save(os.path.join(out, name + '.png'))
    meta[name] = {'frames': len(frames), 'w': 32, 'h': 32}
strip([sp.explosion_frame(i) for i in range(8)]).save(os.path.join(out, 'fx_explosion.png'))
meta['fx_explosion'] = {'frames': 8, 'w': 96, 'h': 96}
sp.shadow().save(os.path.join(out, 'shadow.png'))
strip([sc.tile(s, 0) for s in ('normal', 'hover', 'selected', 'invalid', 'frozen', 'win')]).save(os.path.join(out, 'tiles.png'))
meta['tiles'] = {'frames': 6, 'w': sc.CELL, 'h': sc.CELL, 'order': ['normal', 'hover', 'selected', 'invalid', 'frozen', 'win']}

import ui
ui_img, ui_layout = ui.sheet()
ui_img.save(os.path.join(out, 'ui_skin.png'))
meta['ui_skin'] = {'w': ui_img.w, 'h': ui_img.h, 'layout': ui_layout}

base, full, placements, origin = sc.compose()
# animated-overlay layers for the canvas: base without pieces, lanterns baked into base
layer = base.copy()
sc.lantern(layer, 250, 0)
sc.lantern(layer, 406, 0)
layer.save(os.path.join(out, 'scene_base.png'))
full.save(os.path.join(out, 'scene_full.png'))
sc.glow(0).save(os.path.join(out, 'glow_a.png'))
sc.glow(1).save(os.path.join(out, 'glow_b.png'))
sc.vignette().save(os.path.join(out, 'vignette.png'))
meta['scene'] = {'w': sc.W, 'h': sc.H, 'board_origin': origin, 'cell': sc.CELL, 'gap': sc.GAP, 'frame': sc.FRAME,
                 'placements': placements}
with open(os.path.join(out, 'meta.json'), 'w') as f:
    json.dump(meta, f, indent=1)

if '--review' in sys.argv:
    rd = sys.argv[sys.argv.index('--review') + 1]
    os.makedirs(rd, exist_ok=True)
    full.scaled(2).save(os.path.join(rd, 'scene_x2.png'))
    layer.scaled(2).save(os.path.join(rd, 'base_x2.png'))
print('built', len(meta), 'entries ->', os.path.abspath(out))
