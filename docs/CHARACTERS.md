# Characters

Nine characters can be chosen in Party play, locally and on the LAN. They are **purely cosmetic**: a seat's
symbol and colour decide who is who on the board, and the rules never read the character (a test scans the rule
code for it, and another plays the same seeded match with different characters and compares the final state).

| id | key | | id | key | | id | key |
|---|---|---|---|---|---|---|---|
| 0 | Daruma | the stubborn one | 3 | Kitsune | the clever fox | 6 | Oni | the big softie |
| 1 | Mochi | the soft one | 4 | Neko | the lucky cat | 7 | Slime | the wobbler |
| 2 | Tanuki | the trickster | 5 | Kappa | the river imp | 8 | Ghost | the shy spirit |

The id is the avatar id stored in the player's profile and sent over the network, so **ids are never reordered**
and new characters are only appended. (Ids 6 and 7 used to be Tengu and Sakura in the LAN avatar set; they were
replaced by Oni and Slime. A player who had picked one of those will now see the new character.)

Daruma (X) and Mochi (O) are still the two characters of the 1v1 modes, which keep their own animation sheets
(`assets/chars/daruma_idle.png` ...). The party roster uses the atlases described below.

## Animations

Every character has one atlas, `assets/chars/<key>.png`: **8 columns x 8 rows of 40x44 frames** (row = animation).
The extra room above and around the 32x32 figure keeps ears, horns and the slash effect from clipping while the
character hops.

| row | animation | frames | used for |
|---|---|---|---|
| 0 | `idle` | 4 | breathing and a blink (shown as a looping 8-beat cycle) |
| 1 | `hop` | 5 | moving / jumping |
| 2 | `place` | 6 | placing a symbol (stretch, slam, settle, a happy face) |
| 3 | `attack` | 5 | using a Bomb or Laser: wind-up, lunge and a white slash |
| 4 | `damage` | 4 | a white flash, a red flash, a sweat drop |
| 5 | `victory` | 4 | winning: a jump with sparkles |
| 6 | `defeat` | 3 | knocked out: dizzy eyes with stars, then slumped |
| 7 | `emote` | 8 | four emotes of two frames each: `love`, `angry`, `laugh`, `cry` |

In a match the animated character is the **turn portrait** in the HUD. It follows whoever is playing and reacts to
what happens: `place` when a symbol is placed, `attack` for a Bomb or Laser, `damage` for the owner of a destroyed
symbol or a trap victim, `defeat` when knocked out, `victory` for the winner. (Phones in portrait orientation
hide the portrait to make room for the seat chips, so they do not show it.) The four emotes are played inside the
Meme Party popups (see [MEME.md](MEME.md)).

The **character select** (`ui/character_picker.gd`) opens when you tap your own row in the LAN lobby or a seat's
portrait in the local party setup. Every character idles in its tile; tap one to see it perform and read its
title and blurb, then PICK. Characters used by other seats are greyed out with that seat's symbol (unless the
room allows copies) and cannot be picked.

## How the art is made

`tools/art_chars.py` draws each character once as a raw 32x32 base (`draw(eye, mouth)`, eye kinds `open closed
happy hurt dizzy`, mouth kinds `smile open`), then derives all 39 frames by squash / stretch / tilt / hop
transforms about the character's feet, adds a 1 px outline, and finally adds small effects that carry their own
outline (hearts, an anger mark, sweat, tears, sparkles, stars, a slash). Nothing is hand-edited and nothing is
downloaded. `tools/build_game_art.py` writes the atlases and the `chars` section of `assets/meta.json`; the
portraits (`assets/ui/avatars.png`, 9 frames) come from the same base drawings.

## Adding a character

1. Draw it in `tools/art_chars.py` (a function with the same `(eye, mouth, raw)` signature as `oni`) and append it
   to `ROSTER` with its eye centres (they place the tears).
2. Append a `CharacterDef` to `CharacterRegistry.all()` and raise `COUNT`. `NetProtocol.AVATARS` follows.
3. Run `python3 -I tools/build_game_art.py`, then `godot --headless --path . --import`, then the tests.

## Abilities

`CharacterDef.ability` exists as a hook for per-character abilities and is empty for every character; a test
asserts that. Giving a character an ability would be a rules change and needs a deliberate design pass.
