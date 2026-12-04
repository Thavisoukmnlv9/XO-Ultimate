# LAN multiplayer

PIXEL XO can be played between devices on the same Wi-Fi or Ethernet network. No internet connection, cloud
service or separate server is needed: one device **hosts** a room and is the authority, everybody else **joins** it.

| Mode | Where |
|---|---|
| 2 players on one device (hot-seat) | PLAY > 2 PLAYERS |
| Against the CPU | PLAY > VS CPU |
| LAN room: 2 players + up to 6 spectators | PLAY > LAN PLAY > CREATE ROOM (format MATCH) |
| LAN tournament: 3 to 8 players, single elimination | PLAY > LAN PLAY > CREATE ROOM (format TOURNEY) |
| **LAN party**: 2-8 players free-for-all (people and CPU seats) on boards up to 20x20, plus watchers | PLAY > LAN PLAY > CREATE ROOM (format PARTY) |

The web build has no LAN play (browsers cannot open UDP sockets), so the option is hidden there.

## Playing

1. **Host**: LAN PLAY, pick a name and avatar, then CREATE ROOM. Choose the room name, an optional password, the
   format, the room size (2-8 people), whether spectators are allowed, and the match rules (Classic / Advanced /
   Battle, board 4x4-7x7, win line, hidden items off / few / normal / lots, demon, health, energy).
2. **Others**: LAN PLAY > JOIN ROOM. Rooms on the network appear by themselves within a second. If none appear
   (some routers block broadcasts), type the host's **address** (`192.168.1.20`) or **room code** (`ABCD-EFG`),
   both shown at the top of the host's lobby. ENTER ROOM CODE goes straight to that field. Choose PLAY or WATCH.
3. **Lobby**: everyone sees avatars, names, seats (X, O, watching, in the bracket), ready marks and connection
   bars. Players tap READY. Only the host can tap a person to change their seat or remove them, change the
   settings, and START.
4. **Match**: the usual game. Spectators see everything players see, live. Only the player whose turn it is can
   act.
5. **After the match**: the host picks PLAY AGAIN or LOBBY (tournaments: BRACKET, then NEXT MATCH).

**Tournaments**: every player in the room except spectators enters. The bracket is single elimination, seeded
randomly. Top seeds get byes when the count is not a power of two, and winners advance automatically. A draw is
replayed with sides swapped; after three draws in a row, a coin toss decides and the result screen says so. A player
who leaves forfeits the match they are playing (if any) and loses their remaining matches by walkover. If both
finalists leave, the tournament ends with no champion.

## Party rooms (free-for-all, 2-8 seats)

Format **PARTY** in CREATE ROOM. Everything in [RULES.md](RULES.md#party-2-8-players) applies (knock-outs, obstacles,
spawning, tie-breaks); this section covers what is different on the network.

**Hosting**

* CREATE ROOM > FORMAT PARTY. Set **PEOPLE** (the room's capacity, 2-12: seated players plus watchers), **SEATS**
  (2-8), **BOARD** (3-20) and **IN A ROW** (3-5). **EDIT RULES** opens the same room editor as local Party (items,
  obstacles, spawning, tie-break, presets) and returns to the host screen.
* The lobby shows one row per seat: character portrait, name, symbol and colour, ready check, connection bars.
  Empty seats read OPEN. Tap an OPEN seat to sit there, tap your own row to open the **character select** (9 characters, greyed out when someone else has them).
* **Characters are unique** among everyone seated (people and CPUs). A joining player gets the first free one;
  tapping yours skips to the next free one. The host can switch on **duplicates allowed** in the settings.
* **CPU seats** (host only): tap an OPEN seat and pick EASY, NORMAL or HARD to put a CPU there (or SIT to take it
  yourself); tap a CPU to cycle its LEVEL, change its LOOK (character) or REMOVE it. Tapping a person (host) offers
  WATCH (move them to the audience) or REMOVE. CPUs run **on the host**, play through exactly the same path as people (the
  host plans on the public view, so it has no hidden-item knowledge), and are marked CPU everywhere.
* **Watchers**: anyone who joins as WATCH, or is bumped from a seat, sees the whole match live. Tap an OPEN seat
  to sit down (before the countdown starts).
* **QR**: the QR button shows a code for `pixelxo://join/<ip>:<port>/<ROOMCODE>`, the address and the room
  code. A phone camera reads it as text/link; type the code or address in JOIN ROOM (the game itself does not
  scan, see [KNOWN_ISSUES.md](../KNOWN_ISSUES.md)). JOIN ROOM > ENTER ROOM CODE also accepts a pasted
  `pixelxo://` link, `ip:port`, or a plain address.
* **RULES** shows the room's rules in plain words. Once the host taps START the rules and seats are **locked**
  (lock icon in the lobby strip): the host's settings, seat changes and character changes are refused until the
  match ends.

**Starting**

START needs every person seated and ready, at least 2 seats filled and a valid rule set. It then runs a synced
**3-2-1 countdown** (broadcast by the host, so everyone sees the same number). The countdown is cancelled, with
everyone returned to the lobby, if a seated person leaves or un-readies, or the host taps CANCEL.

**During the match**

* Turn order, items, obstacles and spawns are host-side; clients send intents (`place`, `item`) and the host
  answers with batches. A move out of turn, on a cell that is not open, or with a bad target is rejected with a
  reason and nothing changes.
* A player who **leaves, is kicked or does not return within 60 s is eliminated** (their symbols stay as neutral
  stones) and the match goes on while two or more seats remain. The same grace period and automatic rejoin as in
  1v1 apply: a person who drops pauses the match for everyone for up to 60 s.
* **Result**: a full ranking panel on every device. The host chooses PLAY AGAIN (same seats, same rules, new
  countdown) or LOBBY; everyone else sees WAITING FOR THE HOST.

### Party wire format

Two-player rooms keep the original full-snapshot batches. Party rooms send smaller messages:

| Message | Contents |
|---|---|
| `_c_match` | match info (`names`, `mids`, `avatars`, `cpu`, `players`, `party:true`) and a **full compact snapshot** |
| `_c_batch` | `{seq, events, hash, delta}` with `delta = {idx, vals, rest}` or, every 20th batch and at the end of the match, a full `snapshot` |
| `_c_countdown(n)` | the synced countdown |

* The six board arrays (owner, shield, frozen_by, cell_kind, cell_timer, zone) are **PackedByteArray**s.
* A delta holds only the cells that changed since the previous batch (`idx` as PackedInt32Array, six bytes per
  cell in `vals`), plus `rest`: everything else in the snapshot that is not board data.
* `hash` is the first 16 hex characters of a SHA-256 over the board bytes and the turn state. After merging, the
  client recomputes it. A mismatch, or a gap in `seq`, makes the client drop deltas and request a resync; the
  host answers with a full snapshot (`resync:true`). Screens never see any of this: the mirror rebuilds the
  same `{seq, events, snapshot}` batch as 1v1.
* Measured over three 10x10 / 8-seat matches: **average 1.5 kB, largest 2.6 kB per batch**, a full snapshot of a
  20x20 board with every rule on is under 10 kB.
* The room's Meme Party and audio settings travel inside the room settings (`meme`, `audio`), are clamped on
  arrival (`RoomSettings.clean_meme` / `clean_audio`) and are presentation only. A player's own mute for meme
  voices and sounds is local and never sent. Rooms from older builds have memes off.
* The privacy guard now also refuses any payload with a `trap*` or `spawn*` key (as well as `hidden*`, `rng*`,
  `seed*`). Traps stay hidden until stepped on; the spawn director's state never leaves the host.

## What happens when the connection breaks

| Situation | Result |
|---|---|
| A **player** drops mid-match (Wi-Fi blip, app killed) | The match **pauses** for everyone with a 60 s countdown. If they come back (automatically, or by restarting the game and using REJOIN on the LAN menu), they get their seat and the current board back. If not, they **forfeit**. |
| A **spectator** drops | Nothing pauses. They can rejoin within 60 s. |
| Someone comes back **after the match ended** | They see the finished board and the result, not a stale one. |
| A player comes back **after their 60 s** | They are let in again as a new member (a spectator during a match) and told their seat was given up. |
| The client reconnects to the same address but the host has **restarted** the room | Treated as the host leaving: *HOST LEFT - MATCH CANCELLED*. |
| A player **leaves** on purpose during a match | Immediate forfeit. |
| The **host** closes the room | Everyone is told and returns to the LAN menu. |
| The **host** vanishes (crash, battery, out of range) | Clients try to reconnect for 20 s, then show *HOST LEFT - MATCH CANCELLED*. The match is never continued without the host, and no result is recorded. There is no host migration, because only the host knows where the hidden items are. |
| Someone joins **during** a match | They join as a spectator (if the room allows it) and see the current board. |
| A full room, wrong password, missing password, or different game version | The join is refused with that reason. |

## Architecture

```
net/                         networking, no UI code (screens only listen to signals)
  net_protocol.gd            constants, ports, input validation, discovery packets, the privacy guard
  room_settings.gd           what the host chose; to_public() has no password hash and no seed
  room_code.gd               IPv4 + port slot <-> 7-character code ("ABCD-EFG")
  match_host.gd              the host's authoritative match (wraps GameController): seats, turns, forfeits
  match_mirror.gd            a client's copy, rebuilt from the host's public snapshots (no hidden map); party deltas
  qr_code.gd                 QR encoder (byte mode, versions 1-5) for the join link
  tournament.gd              single-elimination bracket with byes, replays, walkovers
  lan_discovery.gd           UDP query / reply room discovery
  net_session.gd             ENet host / client: handshake, roster, lobby, relay, grace, reconnect
autoload/net.gd              the app's NetSession + discovery browser + the player's LAN profile
scenes/play_menu.gd          2 players / vs CPU / LAN
scenes/lan_menu.gd           name, avatar, create / join / room code / rejoin
scenes/lan_create.gd         room settings (also used by the host to edit them from the lobby)
scenes/lan_join.gd           room browser, address / code entry, password, play or watch
scenes/lan_lobby.gd          members, seats, ready, host controls
scenes/lan_bracket.gd        tournament bracket
scenes/net_game_screen.gd    the 1v1 game screen, driven by the host's batches
scenes/net_party_screen.gd   the party game screen (zoomable board, seat chips), driven by the host's batches
ui/qr_panel.gd, info_panel.gd   QR / rules overlays;  ui/lan_lobby_rules.gd  a room's rules in words
scenes/net_screen.gd         shared lobby / bracket behaviour (follow the room's phase, dialogs, toasts)
ui/conn_indicator.gd         signal bars + round-trip time
ui/net_dialog.gd             "lost connection" / "reconnecting" overlay with a countdown
```

### Transport

* **Godot 4 high-level multiplayer** with `ENetMultiplayerPeer` (reliable, ordered UDP). Each `NetSession` installs
  its own `SceneMultiplayer` at its parent, so the RPC path is always `<parent>/Session`, and several sessions
  can run in one process (the in-process tests do this). `server_relay` is off: clients can only talk to the host.
* Ports: slot *k* uses **ENet port 47150 + 2k** and **discovery port 47151 + 2k** (k = 0..3), so up to four rooms
  can be hosted on one machine. The room code includes the slot.
* ENet timeouts are 3-8 s, so a vanished peer is noticed within a few seconds.

### Discovery

Query / reply over UDP. A host binds its discovery port and answers queries by unicast. A browser binds a random
port and, every second, sends a small JSON query to `255.255.255.255`, to each interface's `x.y.z.255` and to
`127.0.0.1`, on all four discovery ports. Replies are listed and expire after 4 s. Because browsers never bind a
fixed port, any number of game windows can browse on one machine, and phones only need to *receive unicast*
replies. Discovery packets are size-limited, parsed with a quiet JSON parser, and every field is clamped.

### Handshake (before a peer may send any RPC)

Uses `SceneMultiplayer` authentication, so an unauthenticated peer cannot call anything and is dropped after 5 s:

```
host   -> {t: "challenge", nonce, locked}
client -> {t: "hello", game, v, name, avatar, token, proof, spectate}
host   -> {t: "ok"}  |  {t: "no", reason}
```

`proof = sha256(nonce + sha256(password))`: the password itself is never sent, and a captured proof is useless
for the next connection. The **token** is a random secret the host gives each member. Presenting it again
reconnects to the same member and seat.

### Messages after the handshake

| Direction | RPC | Purpose |
|---|---|---|
| client -> host | `_h_ready(on)`, `_h_place(cell)`, `_h_item(slot, targets)`, `_h_resync()`, `_h_leave()` | intents only |
| client -> host | `_h_seat(seat)`, `_h_avatar(n)` | party: sit / change character (refused when locked or taken) |
| host -> clients | `_c_welcome`, `_c_state` (roster, phase, bracket, result, public room) | lobby / room state |
| host -> clients | `_c_match` (match info + snapshot), `_c_batch` (`{seq, events, snapshot}`) | the match |
| host -> clients | `_c_countdown(n)` | party: the synced 3-2-1 |
| host -> clients | `_c_paused`, `_c_pings`, `_c_notice`, `_c_rejected`, `_c_kicked`, `_c_closed` | everything else |

### Authority

* A client never names its seat. The host maps the **sender's peer id** to a member and the member to a seat in
  the current match, so a spectator or the waiting player cannot move, and forged arguments are rejected
  (`NetProtocol.valid_cell`, `valid_targets`, type checks).
* Every action goes through `MatchHost`, which wraps the same `GameController` used offline. The host's own
  clicks take the same path as remote ones.
* Clients play back the host's event list as animation, but first replace their state with the host's
  snapshot, and afterwards snap the board to it (`BoardView.sync_from`). If a batch is ever missing or
  malformed, the client takes the next snapshot as-is or asks for a resync. It never guesses.

### Hidden-item secrecy

* The hidden map and the RNG (which could regenerate it) live only in the host's `MatchState` inside
  `MatchHost`. Nothing serialises that object onto the network.
* Snapshots are built from `PublicView`, which has no hidden-item information, not even how many items remain.
  The config's `seed_value` is removed.
* Events describe only what happened. A `revealed` event names the stepped-on cell and its item, which every
  player sees anyway, exactly as in local play.
* **Every broadcast passes `NetProtocol.forbidden_path()`**, which refuses any payload containing a `hidden*`,
  `rng*`, `seed*`, `spawn*` or `trap*` key or an object. Tests check that snapshots are byte-identical when the hidden map is
  changed, and the multi-process test checks every received batch.
* The host's own screen is also driven by the public snapshot, so the host has no visual advantage.

### What is not protected

A LAN room trusts its network. Traffic is not encrypted, so someone capturing packets sees moves and chat-level
data, but **not** hidden items, because those never leave the host. There is no rate limiting: a hostile peer on
the LAN can flood the host with invalid intents (each is rejected cheaply). Passwords keep casual people out,
not determined attackers.

## Testing

```bash
tools/run_tests.sh       # unit + in-process networking tests (real ENet on 127.0.0.1)
tools/net_test.sh        # separate game processes: discovery, room code, LAN IP, reconnect, crashes, tournament
```

* `tests/test_net_core.gd` covers room codes, settings, password proofs and protocol validation. It checks host
  authority (wrong seat, out of turn, off board, bad types, paused, after the end), forfeits and privacy (whole
  seeded Battle and Advanced matches checked batch by batch). It also checks that client mirrors equal the host
  at every step, and runs tournaments for 3-8 players (byes, draws, coin toss, walkovers, a player leaving
  mid-match, both finalists leaving).
* `tests/test_net_live.gd` runs one host and up to four clients over real ENet in one process. It covers
  passwords, a full room and a spectators-off room, nobody listening, a full Battle match with every mirror
  compared to the host after every action, forged and out-of-turn intents, a late spectator, rejoining by token
  after a drop, rejoining during the result screen, forfeit after the grace period, the host closing or vanishing,
  150 ms latency, a 4-player tournament, an entrant leaving in the middle of a bracket match, and kicking.
* `tests/test_net_party.gd` (no sockets): party room settings and discovery entry, the privacy guard, snapshot
  size, a delta stream rebuilt into the host's board over three whole matches (including hash checks, bad and
  hostile deltas), nothing hidden in deltas, forfeit eliminating one seat, and the QR encoder: structure plus a
  **decode of seven generated codes with macOS Vision** (`tools/qr_verify.swift`; skipped where `swift` is missing).
* `tests/test_net_party_live.gd` (real ENet in one process): lobby seats and character uniqueness / duplicates,
  the countdown and its cancellation, a match with CPU seats compared with every mirror after every batch,
  forfeit elimination, resync recovery after dropped deltas, and a full **8-seat** room.
* `tests/test_party_ui.gd` also builds the LAN party lobby, QR / rules overlays, host screen and net party screen
  at 9 viewports.
* `tests/test_ui.gd` builds every LAN screen and overlay at 9 viewports (phones, tablets, desktops) and checks
  that controls stay on screen and touch targets are 44 px tall in portrait.
* `tools/net_test.sh` starts **3-5 separate headless game processes** with a scripted player
  (`tests/net_bot.gd`, launched by `-- --netbot=<json>`). The bots use the real screens and "click" through the
  game screen. Scenarios:
  * **match**: host, a player who finds the room by UDP discovery (at the machine's real LAN address) and a
    spectator who joins by room code. Two matches.
  * **reconnect**: the player's process is killed with `kill -9` mid-match, restarted, and rejoins with its
    token.
  * **hostcrash**: the host is killed mid-match; the client must cancel.
  * **full**: wrong password, missing password, full room.
  * **tournament**: 4 processes play a whole bracket.
  * **latency**: the match scenario with 150 ms added on every process.
  * **party8**: host plus 3 player processes (found by discovery, room code and plain address) and 4 CPU seats:
    an **8-seat** 10x10 Battle-style party with obstacles, ranked tie-break, then a rematch. Every process must
    end with the same ranking and boards, receive every batch in order with no resync, and the board on screen
    must equal the host's state after every batch.
  * **partylatency**: party8 with 120 ms added on every process.
  * **partyreconnect**: a party player is `kill -9`ed mid-match, restarts and rejoins its seat and the full
    ranking is still produced (no knock-out).

  `tools/net_check.py` then checks the logs. Every process must reach the same final boards, receive every batch
  in order, and receive no hidden-item data. After every batch, the **board on screen** must equal the host's
  state.

### Manual test on two or more devices

Use builds from `tools/export.sh macos` / `windows` / `linux`, or run from the editor. All devices must be on the
same network (guest Wi-Fi often isolates devices: use the main network).

1. **Firewall**: the first time you host, macOS asks whether PIXEL XO may accept incoming connections. Click
   Allow. Windows Defender asks the same: allow it on **Private** networks. On Linux, open UDP 47150-47157.
2. Device A: LAN PLAY > CREATE ROOM, Battle 5x5, room size 3, password `TEA`. Note the room code and address
   in the lobby.
3. Device B: JOIN ROOM. The room should appear within ~2 s with a lock icon. Tap it without a password: *THIS
   ROOM NEEDS A PASSWORD*. Type `TEA` and tap it again: you are in the lobby as O.
4. Device C (or a second window on A or B): ENTER ROOM CODE, type the code, choose WATCH, JOIN.
5. B taps READY, A taps START. Play a few moves with items. Check that C sees every move, item and explosion,
   and that tapping on C does nothing.
6. **Turn validation**: on B, tap a cell during A's turn. Nothing happens.
7. **Reconnect**: during B's turn, turn B's Wi-Fi off for ~10 s. A and C show *B LOST CONNECTION* with a
   countdown. Turn Wi-Fi back on: B returns to the match with the same board.
8. **Forfeit**: quit the game on B entirely and wait 60 s. A wins by forfeit.
9. **Rejoin**: start a new match, force-quit B, reopen it within 60 s, go to LAN PLAY and tap **REJOIN**. B is
   back in its seat.
10. **Host loss**: force-quit A mid-match. B and C show *LOST THE HOST. RECONNECTING...* and, after 20 s,
    *HOST LEFT - MATCH CANCELLED*.
11. **Full room**: with room size 2 and spectators off, a third device is refused with *ROOM IS FULL*.
12. **Party**: host CREATE ROOM > PARTY, 6 seats, 10x10. Three devices JOIN. Check that each gets a different
    character, tap an OPEN seat to move, add two CPUs (tap an OPEN seat > NORMAL). Tap QR and read it with a phone camera. START with someone
    not ready: refused. Everyone READY, START: the same 3-2-1 on every device; tapping CANCEL (host) or leaving
    returns everyone to the lobby. Play: pinch / wheel to zoom, drag to pan, the board follows the last move.
    Force-quit one device and wait 60 s: that seat is eliminated and the others play on. At the end every device
    shows the same ranking; the host taps PLAY AGAIN.
13. **Meme Party**: in the room rules (MEME tab) turn memes on, language MIX, frequency HIGH. Play a party
    round. Every device should show popups at the top of the board without ever blocking taps; a win and a
    knock-out always get one. On one device open SETTINGS and switch MEME VOICES off: that device stays silent
    for voices while the others keep talking. Set the room's ALLOW VOICES to NO and check nobody hears voices.
    (Listen to the voices: they were never heard by a person before this step.)
14. **Tournament**: create a TOURNEY room with 3-8 devices or windows. Everyone readies, START, play through
    the bracket. Check that winners advance and the champion is shown on every device.

Several windows on one computer also work: start the game twice (`godot --path .` in two terminals). Each
window can host or join (up to four hosts per machine).

## Platform notes

* **macOS / Windows / Linux**: supported. Allow the firewall prompt (see above).
* **Android** (not set up in this project yet): add an Android export preset with the **INTERNET**,
  **ACCESS_NETWORK_STATE**, **ACCESS_WIFI_STATE** and **CHANGE_WIFI_MULTICAST_STATE** permissions. Discovery
  needs only outgoing broadcasts and unicast replies, but if a phone hosts and others cannot see it, join by
  address or room code instead. Some phones' power saving drops Wi-Fi in the background: the reconnect
  handling covers short gaps.
* **Web**: no LAN play (browsers have no UDP). The option is hidden.
