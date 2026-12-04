# Known issues

Honest list of what is **not** verified or not done. Anything marked tested is covered by `tools/run_tests.sh`.

## Not verified

* **Exports.** Web, macOS, Windows and Linux builds export successfully with `tools/export.sh` (output in `build/`).
  Only two were actually run: the **web build** was played in a browser (menus, starting a match, placing a symbol,
  the CPU replying), and the **macOS app** launches and exits cleanly. The **Windows** and **Linux** builds were
  exported but never run. The macOS app is **unsigned and not notarised**, so Gatekeeper will warn on other Macs
  (right-click > Open).
* **Real phones and tablets.** Portrait layout, 44 px touch targets and whole-number scaling are tested with
  simulated viewports (and screenshots in a desktop window), but not on an actual iOS or Android device. Android
  and iOS export are not configured.
* **Audio quality.** The sounds and music loops are generated and checked structurally (valid, audible, long
  enough), but nobody has listened to them yet: loudness balance and taste are unreviewed.
* **Gamepad.** Bindings exist (D-pad, A, X/Y/L1/R1 for items, Start) but were not tried with a physical pad.
* **Web build** specifics (audio autoplay policy, virtual keyboard for names) are untested.

## Limitations by design or time

* **No online multiplayer.** Hot-seat and CPU only. The core is deterministic and event-based, so a server-side
  version is feasible, but it was not built.
* **Large boards cover the wall.** On a 640x360 viewport a 7x7 board is 320 px tall, so it hides most of the
  background decoration behind it.
* **CPU on large boards** is a two-move-lookahead heuristic. It plays sensibly but is beatable; only 3x3 is
  perfect. It uses items by simple rules.
* **Bitmap font is upper case only** (5x7 glyphs), with no accents or non-Latin text.
* **No screen-reader support**, and colour is not the only cue for X vs O (shape and character differ) but
  health / energy rows rely on icons.
* **Window resizing mid-animation** defers the re-layout until the animation finishes.
* The item inventory is a panel in the game screen, not a separate screen. Both players' inventories are public
  knowledge (only unrevealed items are hidden).
* Match history keeps the last 50 matches; there are no statistics or replays.
* The Battle "health" rule (only attacks by your opponent cost health) is a design choice documented in
  `docs/RULES.md`; it can be tuned in `core/combat.gd`.
