# Architecture

Gameplay logic is independent of presentation: `core/` has no `Node`, scene or file-system dependency (except
`SaveData`, which takes a path) and is unit-tested headless.

```
core/                        pure rules (RefCounted classes)
  game_config.gd             mode, size, win length, item amount, demon level, health / energy
  board.gd                   owner / shield / frozen arrays, place, clear, swap, neighbours
  win_detector.gd            N-in-a-row on any size; acting-player tie-break
  turn_manager.gd            current player, extra-move bank: the only place a turn can change hands
  item_types.gd              catalogue: instant vs inventory, costs, names
  item_generator.gd          seeded, spread-out, balanced hidden item map
  combat.gd                  one destruction pipeline: shields, health, events
  match_state.gd             all state of a match (+ private hidden map, JSON round trip incl. RNG state)
  public_view.gd             redacted snapshot for UI and AI (no hidden-item information at all)
  game_controller.gd         THE API: place(), use_item(), valid_targets(), legal_cells()
  save_data.gd               settings, history (50), resume slot; tolerant of corrupt files
  ai/ai_player.gd            CPU: heuristics, minimax on 3x3, 2-ply on bigger boards; sees PublicView only
ui/                          reusable presentation pieces
  layout_calc.gd             pure responsive maths (whole-number scale, viewport, cell size, board position)
  board_view.gd              mat + frame + tiles + characters, animations, cursor, input
  game_hud.gd                turn sign, player cards, inventory slots, log, toast (landscape / portrait)
  item_popup.gd, pause_menu.gd, result_panel.gd, confirm_dialog.gd, beam.gd, pixel_button.gd, seg_row.gd, ...
scenes/                      screens as scripts (extends ScreenBase): menu, mode select, settings, game, ...
autoload/                    Router (screens, wipe, scaling), Settings, SaveManager, AudioManager
```

## The event contract

Every controller call returns `{ok, error, events}`. `events` is an ordered list of dictionaries
(`placed`, `revealed`, `bomb`, `demon`, `destroyed`, `shield_absorbed`, `shield_applied`, `laser`, `swapped`,
`frozen`, `unfrozen`, `extra_turn`, `item_gained`, `hp_changed`, `energy_changed`, `turn_changed`, `pass`, `win`,
`draw`, ...). The game logic has **already finished** when it returns. `scenes/game_screen.gd` plays the list back
as animation and sound, one event at a time, then refreshes the HUD and decides who acts next. Logic never waits for
animation, and the same event list drives tests, the log and the AI.

## Fairness and secrecy

* `MatchState.hidden` is private to `core/`. The UI and AI receive `PublicView.from_state()`.
* The item map is generated per match from `GameConfig.seed_value` (0 = fresh random seed). A saved match stores
  the RNG state, so a reloaded match continues identically (tested).
* Save files do contain the hidden map (needed to resume) but nothing displays it.

## Responsive layout

* `LayoutCalc.scale_for()` picks the largest **whole-number** window scale that leaves a usable viewport
  (480x300 landscape, 320x520 portrait minimum); the viewport then fills the window, so wide, tall and odd
  aspect ratios all work with crisp pixels. `Router` applies it to `Window.content_scale_size`.
* Landscape: HUD columns either side of the board. Portrait: a top bar and a bottom panel; controls grow to
  44 px (`UIKit.touch`, `UIKit.th()`), and board cells grow up to 52 px so phone taps are comfortable.
* Every screen rebuilds its layout from `Router.vp`, so rotating or resizing re-lays it out.

## Art and audio pipeline

`tools/` (Python, standard library only) draws everything: `pxlib.py` (canvas, palette, banded shading, transforms),
`sprites.py` / `art_extra.py` (characters, items, FX, icons), `scene.py` / `art_bg.py` (tea-house pieces and
board), `art_font.py` (hand-authored 5x7 bitmap font + logo), `gen_audio.py` (Karplus-Strong plucks, chiptune
blips, music loops on the Japanese "yo" pentatonic scale). Outputs are committed under `assets/`.

## Tests (`tests/`, run with `tools/run_tests.sh`)

| Suite | Covers |
|---|---|
| `test_board_win.gd` | win detection on rows / columns / diagonals, sizes 3-7, win lengths 3-5, config validation, full Classic game |
| `test_items.gd` | item generation (count, spread, balance, determinism, no leak), Bomb area / edges / shields, Laser validation, Demon counts and randomness, Extra +1/+2, Shield, Swap, Freeze, Mystery Box, energy, health |
| `test_flow.gd` | turn transitions, draws, action cap, win-after-whole-action, no chains, no hidden-item leak |
| `test_ai_save_ui.gd` | AI legality / wins / blocks / never loses Classic, JSON save-load continuing identically, SaveData corruption handling, layout maths, AI speed |
| `test_art_audio.gd` | every script parses, sprite sheets are whole 32x32 frames and pixel-clean, fonts, WAVs |
| `test_ui.gd` | every screen and overlay at 9 viewports (phone, tablet, desktop): on screen, 44 px touch targets, no HUD / board overlap, re-layout on resize |
| `test_soak.gd` | seeded AI-vs-AI (150 or 1,200 matches): invariants after every action, termination |
