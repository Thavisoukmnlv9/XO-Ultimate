# Architecture

Gameplay logic is independent of presentation: `core/` has no `Node`, scene or file-system dependency (except
`SaveData`, which takes a path) and is unit-tested headless.

```
core/                        pure rules (RefCounted classes)
  game_config.gd             mode (CLASSIC / ADVANCED / BATTLE / PARTY), players 2-8, size 3-20, pools, spawn controls
  board.gd                   owner / shield / frozen_by / cell_kind / cell_timer / zone arrays, is_open, can_place
  win_detector.gd            N-in-a-row on any size; incremental check through touched cells on big boards
  turn_manager.gd            N seats, extra-move bank, knocked-out seats: the only place a turn changes hands
  item_types.gd              thin facade over the item registry (names, costs, art keys)
  items/item_def.gd          one class per item: category, cost, targets, spawn defaults, use()
  items/item_registry.gd     id -> ItemDef; a new item is one new file
  obstacles.gd               obstacle catalogue + rules (locked, temp block, poison, black hole, zone, trap)
  spawn_director.gd          Party: weighted, capped, interval-timed, fairness-filtered spawning each round
  rules/rule_set.gd          room rules in 9 groups + share codes; 6 built-in presets
  rules/preset_store.gd      user://presets.json: save, load, duplicate, reset, delete
  item_generator.gd          seeded, spread-out, balanced hidden item map
  combat.gd                  one destruction pipeline: shields, health, events
  match_state.gd             all state of a match (+ private hidden map, JSON round trip incl. RNG state)
  public_view.gd             redacted snapshot for UI and AI (no hidden-item information at all)
  game_controller.gd         THE API: place(), use_item(), valid_targets(), legal_cells()
  save_data.gd               settings, history (50), resume slot; tolerant of corrupt files
  ai/ai_player.gd            CPU: heuristics, minimax on 3x3, 2-ply on bigger boards; sees PublicView only
  ai/party_ai.gd             Party CPU: one window pass for all seats, threat weighting by turn order
net/                         LAN multiplayer (see MULTIPLAYER.md): no UI code, screens listen to signals
  net_protocol.gd            ports, validation, discovery packets, privacy guard (no hidden / rng / seed keys)
  match_host.gd              host-authoritative wrapper around GameController (seats, turns, forfeits)
  match_mirror.gd            client copy rebuilt from public snapshots (empty hidden map)
  net_session.gd             ENet host / client, handshake, lobby, relay, reconnect; lan_discovery.gd, tournament.gd
ui/                          reusable presentation pieces
  layout_calc.gd             pure responsive maths (whole-number scale, viewport, cell size, board position)
  board_view.gd              mat + frame + tiles + characters, animations, cursor, input
  game_hud.gd                turn sign, player cards, inventory slots, log, toast (landscape / portrait)
  party_board.gd             Party board: draws visible cells from per-zoom sheets, zoom / pan / pinch / tap
  party_hud.gd               2-8 seat chips, turn sign, items, zoom buttons (landscape / portrait)
  ranking_panel.gd           full ranking at the end of a party match
  scroll_form.gd, stepper.gd drag-to-scroll forms that remember their place; [-] value [+]
  seat_style.gd              the 8 seat symbols and colours
  item_popup.gd, pause_menu.gd, result_panel.gd, confirm_dialog.gd, beam.gd, pixel_button.gd, seg_row.gd, ...
scenes/                      screens as scripts (extends ScreenBase): menu, mode select, settings, game, ...
autoload/                    Router (screens, wipe, scaling), Settings, SaveManager, AudioManager, Net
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

## LAN play

The host runs the real `GameController` inside `MatchHost`; clients send intents and receive
`{seq, events, snapshot}` batches. The game screen for LAN (`scenes/net_game_screen.gd`) extends the local one
through a few hooks (`_submit_place`, `_submit_item`, `_is_local_turn`, `_status_text`, `_make_pause_menu`,
`_quit_from_pause`, `_autosave`). It applies each snapshot to a `MatchMirror` before animating the events, so the
same event contract drives local and networked play. Details, protocol and security model:
[MULTIPLAYER.md](MULTIPLAYER.md).

**Party rooms** reuse the same host / mirror design for 2-8 seats. `NetSession` gains seats, characters, CPU seats
(`PartyAI` planning on the public view, played through `MatchHost` like a person), a synced countdown and rule /
seat locking. In a party `MatchHost` is *compact*: board arrays travel as `PackedByteArray`, batches carry only the
changed cells plus a hash, and every 20th batch (and each resync) is a full snapshot; `MatchMirror.merge_delta`
rebuilds the full snapshot on the client so the screens still receive `{seq, events, snapshot}`.
`scenes/net_party_screen.gd` extends the local `party_game_screen.gd` the way `net_game_screen.gd` extends the 1v1
screen. `net/qr_code.gd` is a self-contained QR encoder for the join link.

## Characters

`core/characters/` holds the roster as data (`CharacterDef`, `CharacterRegistry`): purely cosmetic, never read by the
rules. `ui/character_sprite.gd` plays an animation from a character's atlas (`assets/chars/<key>.png`, 8x8 frames)
and `ui/character_picker.gd` is the character select overlay; `PartyHud` shows the turn portrait and `react()`s to
game events. Details, atlas layout and how to add a character: [CHARACTERS.md](CHARACTERS.md).

## Meme Party

`core/meme/meme_director.gd` decides when a character speaks (pure, seedable, no clock); `core/meme/voice_babbler.gd`
turns a line into babble from per-character syllable banks; `ui/meme_layer.gd` shows the popup over the board area
and ignores all input; `ui/thai_shaper.gd` + `ui/pixel_text.gd` draw Thai from the generated `assets/fonts/thai.png`.
The match screens only call `_meme(event, seat)` where the event already happened, so rules never see memes
(`core/` outside `core/meme/` is scanned by a test). The room's meme and audio settings ride in `RoomSettings`.
`AudioManager` has Music / SFX / Voice buses, voice priority and music ducking. Details: [MEME.md](MEME.md).

## Developer tools (`tools/dev/`)

`profile_logic.gd` (headless rules / AI timing), `profile_screen.tscn` (windowed frame time, nodes, memory),
`leak_meme.tscn` (popup layer), `thai_sheet.tscn` (renders every Thai line and the consonant table to a PNG for
reviewing the generated font). Results: [PERFORMANCE.md](PERFORMANCE.md).

## Responsive layout

* `LayoutCalc.scale_for()` picks the largest **whole-number** window scale that leaves a usable viewport
  (480x300 landscape, 320x520 portrait minimum); the viewport then fills the window, so wide, tall and odd
  aspect ratios all work with crisp pixels. `Router` applies it to `Window.content_scale_size`.
* Landscape: HUD columns either side of the board. Portrait: a top bar and a bottom panel; controls grow to
  44 px (`UIKit.touch`, `UIKit.th()`), and board cells grow up to 52 px so phone taps are comfortable.
* Every screen rebuilds its layout from `Router.vp`, so rotating or resizing re-lays it out.

## Party board rendering

A 20x20 board would need 400 tile nodes plus pieces. `PartyBoard` instead draws only the visible cells
from pre-rendered sheets (`assets/board/tiles_N`, `tokens_N`, `obstacles_N` for N = 12...52). Zooming switches to the
sheet of the next size instead of scaling, so pixels stay crisp; the camera keeps the point under the pointer
fixed and clamps panning to the board. Two-player modes keep the original `BoardView` with its characters.

## Art and audio pipeline

`tools/` (Python, standard library only) draws everything: `pxlib.py` (canvas, palette, banded shading, transforms),
`sprites.py` / `art_extra.py` (characters, items, FX, icons), `scene.py` / `art_bg.py` (tea-house pieces and
board), `art_chars.py` (the 9-character roster: bases, derived animation atlases, effects), `art_party.py` (seat tokens, small tiles, obstacles, Black Hole and Trap art), `art_font.py` (hand-authored 5x7 bitmap font + logo), `gen_audio.py` (Karplus-Strong plucks, chiptune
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
| `test_party.gd` | 2-8 seat rotation, wins in every direction on 3-20 boards, incremental vs full win scan, tie-breaks, knock-outs, concede, item registry, every item and obstacle, spawn weights vs normalised weights, caps, fairness, determinism, privacy, save v2 + old saves, presets and share codes, party AI wins / blocks / speed, a full 8-player 20x20 match |
| `test_party_ui.gd` | party setup, every room-editor tab and party matches (2-8 seats) at 9 viewports: on screen, 44 px touch, HUD never over the board; board camera (fit, zoom about a point, pan limits, tap vs drag, touch zoom-in, follow); scroll forms |
| `test_soak.gd` | seeded AI-vs-AI (150 or 1,200 matches) and party CPU matches over every preset and 2-8 seats (36 or 240): invariants after every action, termination, complete rankings |
| `test_characters.gd` | roster and ids, meta vs registry, atlases (whole frames, no anti-aliasing, 1 px margin, spare columns empty, frames differ), the sprite player and emotes, the picker at 9 viewports and taken characters, rules never read characters, same seed = same match for any characters |
| `test_meme.gd` | Meme Party: director rules (language, frequency, cooldowns, priority queue), voices, Thai shaper, popups at 9 viewports (never take input), per-player mutes, room sync, memes never change a match, audio buses and voice priority |
| `test_net_core.gd` | room codes, settings, passwords, protocol validation, host authority, hidden-item privacy, mirrors, tournaments |
| `test_net_live.gd` | real ENet in one process: handshake, full rooms, full match vs mirrors, forged intents, reconnect, forfeit, host loss, latency, tournament, kick |
| `test_net_party.gd` | party room settings, privacy guard (`trap*`, `spawn*`), compact snapshots and deltas rebuilt over whole matches, hostile deltas, forfeit-elimination, QR structure and decode (macOS Vision) |
| `test_net_party_live.gd` | real ENet in one process: seats, unique characters, countdown (+ cancel), CPU seats vs mirrors, forfeit elimination, resync, 8 seats |
| `tools/net_test.sh` | separate game processes driven by `tests/net_bot.gd`: discovery, room code, LAN IP, `kill -9` reconnect, host crash, tournament, latency, **party8** (8 seats), party latency and party reconnect |
