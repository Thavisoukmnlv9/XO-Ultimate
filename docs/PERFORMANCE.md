# Performance

Measured on the development Mac (Apple silicon, 120 Hz display, Godot 4.7.2) with the tools in `tools/dev/`. These
are numbers from one machine, not from phones or old PCs.

## What was measured

Worst case for the party mode: **8 seats, 20x20 board**, all CPUs, every built-in preset, Hard CPUs
(`tools/dev/profile_logic.gd`, headless, full rules + spawn director + AI):

| Preset | AI decision (avg / max) | Rules + batch per action (p50 / p95 / max) | Match length |
|---|---|---|---|
| Chaos Party | 3.0-4.0 / 5.3 ms | 0.8 / 10-13 / 15 ms | 52-270 actions |
| No Mercy | 3.8-4.2 / 6.5 ms | 0.8 / 10.6 / 15 ms | 166-217 |
| Item Madness | 4.0 / 5.7 ms | 0.8 / 10.5 / 14 ms | 235-253 |
| Strategic Battle | 4.3 / 6.1 ms | 0.8 / 9-9.6 / 13.7 ms | 229-248 |

The plan's budget was about 100 ms per AI decision on 20x20 with 8 players: the real figure is **under 7 ms**.
(The candidate-cell and local-window design from milestone 1 is what makes this cheap.) The 10-15 ms p95 of the
rules is the turn on which the spawn director places items and obstacles. A full snapshot of a 20x20 board is about
**7 kB**; deltas average 1.5 kB, largest 2.7 kB (see MULTIPLAYER.md).

Frame time while a 20x20, 8-seat CPU match plays on screen (`tools/dev/profile_screen.tscn`, 1280x720, 180 s, memes
on, 220-250 actions):

| | |
|---|---|
| Frame time | average 8.4 ms (the 120 Hz display's limit), p99 9.1 ms, worst single frame 17-33 ms |
| Nodes | about 200 (the board does not use a node per cell in party mode) |
| Draw calls | about 200 normally, spikes to about 500 while explosions and popups overlap |
| Memory growth | resources 106 -> 112, orphan nodes 0, about 4 MB static memory over 3 minutes (the voice cache, which is capped at 200 lines) |

A popup-layer leak check (`tools/dev/leak_meme.tscn`, 600 popups) shows the object count settling (+192, then +52,
then +23 per 200 popups): caches, not a leak.

## Limits that exist for speed

* The party AI looks only at cells within 2 of a symbol and at local windows through each cell, so it does not slow
  down on big boards. Items are scored for the top candidates only.
* Win detection is incremental (only lines through changed cells).
* Network batches are deltas of changed cells, and boards travel as byte arrays.
* The party board draws only the visible tiles and clamps zoom steps to whole pixel scales.
* Sound effects are capped at 3 copies per sound, voices at 1 at a time, the voice cache at 200 lines.

## Re-measuring

```bash
godot --headless --path . --script res://tools/dev/profile_logic.gd -- size=20 seats=8 preset="CHAOS PARTY" matches=3 level=2
godot --path . res://tools/dev/profile_screen.tscn --resolution 1280x720 -- seconds=60 memes     # windowed
godot --path . res://tools/dev/profile_screen.tscn --resolution 390x844 -- seconds=60           # phone-shaped window
```

The test suite keeps guards for the AI decision time (under 150 ms) and a whole 8-player 20x20 CPU match.

## Not measured

* **Phones and low-end devices.** Everything above is a fast desktop. A phone GPU with a 400-cell board and 500
  draw calls is the most likely place to find slowness; the first thing to try would be lowering the draw-call
  spikes (fewer simultaneous effects) rather than anything in the rules.
* The Web export (no LAN there anyway) and Windows / Linux builds were never run.
