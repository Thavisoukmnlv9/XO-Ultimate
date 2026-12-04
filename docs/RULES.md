# PIXEL XO rules

Every rule below is enforced by `core/game_controller.gd` and covered by the tests in `tests/`.

## Players and turns

* Player 1 is **X (Daruma)** and always moves first. Player 2 is **O (Mochi)**, human or CPU.
* One **move** is: optionally use **one** inventory item, then place a symbol on an empty cell.
* After a placement the turn passes to the other player, unless the mover has banked **extra moves**.
  The turn changes hands in exactly one place (`TurnManager`), so extra turns can never skip or duplicate a turn.
* A player whose only empty cells are frozen against them **passes**; their extra moves are forfeited.

## Winning, draws and ties

* A player wins with the configured number of their symbols in a row (horizontal, vertical or diagonal).
  A longer run also wins. Lines never wrap around the board edge.
* The win check runs **once, after the whole action** (placement plus any item effect). A line destroyed by
  your own bomb does not count.
* If both players hold a line after an action (a Swap, say), **the player who acted wins**. A swap that only
  builds the opponent's line makes the opponent win.
* Battle with health: a player whose health reaches 0 loses immediately.
* **Draw**: the board is full with no line, or the action limit (cells x 4) is reached, which guarantees
  every match ends. Party matches can break the tie instead (see below).
* Destroyed cells are empty and can be played again straight away.

## Modes

| | Classic | Advanced | Battle |
|---|---|---|---|
| Board | 3x3 | 4x4 to 7x7 | 4x4 to 7x7 |
| Win line | 3 | 3, 4 or 5 (never more than the board) | 3, 4 or 5 |
| Items | none | Bomb, Extra +1, Extra +2, Laser, Demon, Shield | all of Advanced + Swap, Freeze, Mystery Box |
| Health / energy | no | no | optional |

| | Party |
|---|---|
| Players | 2-8, any mix of humans (one device, passed around) and CPUs |
| Board | 3x3 to 20x20 (recommended: 2 players 3x3-7x7, 3: 7x7, 4-5: 10x10, 6-7: 14x14, 8: 20x20) |
| Win line | 3, 4 or 5 |
| Items | a pool you configure (all 10 items, per-item settings), spawning during the match |
| Extras | obstacles, health, energy, tie-break, presets |

## Hidden items

* Items are generated separately for **every match** from a seed, about **15 %** of the cells in Advanced and
  **22 %** in Battle, scaled by the *Items* setting (few 0.6x, normal, lots 1.5x), at least 1 and at most a
  third of the board.
* Placement is **spread out**: no two items touch where the board allows it. Item **kinds** come from a shuffled
  bag that is cycled, so the count of each kind differs by at most one (fair, with a mix of helpful and risky items).
* Items live only in empty cells. They are revealed when a player **occupies** the cell, and consumed.
* Nobody can see them: the UI, the AI, the log and match history only ever see a `PublicView`, which contains no
  trace of unrevealed items (not even how many remain). Tests build two matches that differ only in their secret
  items and assert that their public views are identical.
* **No chains.** Effects never reveal or trigger other items: items sit only in empty cells, so a bomb or demon
  cannot reach one. A Mystery Box turns into a random other item (never another box), resolved once.

## Items

| Item | When | Effect |
|---|---|---|
| **Bomb** | instant | Destroys the 8 surrounding cells (clipped at the edge), X and O alike. Your symbol in the centre stays. |
| **Extra Turn +1 / +2** | instant | Move once / twice more. The bank is capped at 3. |
| **Demon** | instant | Eats some of **your own** symbols (never the one you just placed): Mild 1, Wicked 2, Chaos 1 or 2 at random; fewer if you have fewer. |
| **Mystery Box** | instant | Becomes a random other item. |
| **Laser Gun** | inventory | Destroys one **enemy** symbol. Empty cells and your own symbols are refused. |
| **Shield** | inventory | Protects one of your symbols from the next destruction (it then disappears). |
| **Swap** | inventory | Swaps an X and an O. Shields travel with their symbols. |
| **Freeze** | inventory | Locks one empty cell for everyone else until your next turn starts (with two players: your opponent's whole next turn, extra moves included). |
| **Black Hole** | inventory (Party) | Pick an empty cell: the 4 symbols beside it (up, down, left, right) are destroyed, then the hole stays 2 rounds, blocking the cell and swallowing one neighbour each round. Shields absorb it. Energy 3, rare, 2-turn cooldown. |

* A **Shield** absorbs the next destruction of that symbol from any source (bomb, laser or demon).
* The inventory holds 4 items; a fifth is lost.
* **Confirmation**: Laser and Swap ask "are you sure?" first (can be turned off in Settings).
* Invalid targets are refused with a reason and no cost.

## Party (2-8 players)

* **Seats.** Seat 1 plays first, then 2, 3, ... in a circle. Every seat has its own symbol **and** colour:
  1 red X, 2 blue O, 3 green triangle, 4 gold square, 5 purple star, 6 orange diamond, 7 pink heart,
  8 teal moon (never colour alone). Characters are chosen separately and never change the rules.
* **Board.** The host may pick any size from 3x3 to 20x20; a board needs at least players x (win + 1) cells.
  Big boards zoom (pinch, mouse wheel, +/- buttons) and pan (drag). On a touch screen a tap on a board shown
  very small zooms in first; the next tap plays.
* **Turns.** Extra moves work as in two-player games. Knocked-out seats are skipped. A **round** ends when
  play comes back to the first seat still in; obstacles and new items appear between rounds.
* **Winning.** The first line of the win length wins at once. After any action the acting player's lines are
  checked first, then everyone else's in turn order (a Swap or Bomb can complete someone else's line; the
  next seat in turn order wins it).
* **Health** (optional): every symbol of yours an opponent destroys costs 1. At 0 you are **knocked out**:
  your symbols stay on the board as dead stones (they block, but count for nobody), your items are gone and
  your turns are skipped. The **last player standing** wins.
* **Full board / no moves** with the **RANKED** tie-break (default with 3+ players): the longest line wins,
  then the most symbols on the board; a tie at the top is a shared draw between those players. With
  **SHARED**, everyone still in shares the draw.
* **Ranking.** The winner first, then everyone still in by tie-break score, then knocked-out players (last
  knocked out first).
* **Laser** may hit any opponent; **Swap** exchanges two symbols of different owners; **Freeze** blocks a cell
  for everyone but the freezer until the freezer's next turn.
* **Cooldown.** An item you just used may need some of your own turns before you can use that kind again.

### Spawning (Party)

Hidden items and obstacles are laid out at the start and **topped up every round**, by three controls:

1. **Density**: the share of empty cells holding hidden items (and of the board for obstacles).
2. **Weight**: which kind appears. Weights (times rarity: common 1, uncommon 0.5, rare 0.2) are shared out over
   the kinds that are **on, weighted above 0, under their limit and past their interval**. Off, zero-weight and
   capped kinds never appear and never skew the others.
3. **Limits**: most active per kind, and overall.

Each kind also has a min / max interval (rounds between appearances). **Fairness**: nothing spawns on a cell
where any player could complete a line next move, Extra Turn items never spawn next to such a cell, and
nothing spawns on symbols, obstacles, frozen cells or other hidden things. Hidden items and traps stay secret
exactly as in two-player games.

### Obstacles (Party)

| Obstacle | Seen? | Lasts | Play there? | Effect |
|---|---|---|---|---|
| **Locked Cell** | yes | always | no | breaks lines through it |
| **Temporary Block** | yes | a few rounds | no | as Locked, then vanishes |
| **Poison Cell** | yes | always | yes | the symbol counts for lines, but crumbles after 2 of its owner's turns (a shield absorbs it) |
| **Black Hole** | yes | a few rounds | no | each round destroys one neighbouring symbol (a shield absorbs it) |
| **Destruction Zone** | yes (3x3 marked) | 2 rounds | yes | when the countdown ends, every unshielded symbol inside is destroyed |
| **Trap Cell** | **no** | until triggered | yes | the symbol placed on it is destroyed (no health lost); the trap is spent |

Obstacles never appear on symbols (a Zone may cover them: it is announced). A blocking obstacle that appears
on a cell with something hidden underneath swallows it. Destruction by poison, a black hole or a zone costs
health like an attack.

### Presets

Room rules can be saved, loaded, duplicated, reset (built-ins) and deleted, and shared as a code
(`PXO1-...`, letters and digits only, case does not matter) that another player pastes into IMPORT. Imported
codes are fully validated. Built-ins: **Classic Battle, Chaos Party, No Mercy, Item Madness, Meme Party (presentation only: see [MEME.md](MEME.md)),
Strategic Battle**.

## Battle: health and energy

* **Health** (3, 5 or 7, or off): each of your symbols destroyed by your **opponent** costs you 1. Losing your own
  symbols to your own bomb or demon costs nothing.
* **Energy** (optional): you start with 1 (player 2 gets theirs on their first turn), gain +1 at the start of
  each of your turns, up to 5. Laser costs 2, Shield 1, Swap 3, Freeze 2.

## CPU opponent

The CPU sees only the public view. In Party matches every CPU seat uses a faster planner that scores every line
for every player at once, weighs threats by how soon each opponent moves, and plays a 20x20 move in a few
milliseconds. **Easy** plays mostly at random. **Normal** scores lines one move ahead and uses
items when they clearly help. **Hard** is perfect minimax on 3x3 (it never loses Classic) and looks two moves ahead
with sharper item use on larger boards.

## LAN play

* The **host** decides everything: every move from another device is checked by the host before it happens, and
  only the player whose turn it is can act. Spectators only watch.
* Hidden items stay on the host. Other devices learn an item only when someone steps on it, exactly as in local
  play. Inventories are public, as in local play.
* **Disconnects**: a player who drops mid-match has **60 seconds** to come back (the match pauses for everyone).
  After that, or if they leave on purpose, they **forfeit** and the opponent wins. If the **host** disappears,
  the match is **cancelled** and no result counts.
* **LAN party** (format PARTY, 2-8 seats): the Party rules above, run by the host. People and **CPU seats** (added by
  the host, played on the host) share the seats; each seat has its own symbol, colour and a **unique character**
  (unless the host allows duplicates). The rules and seats are **locked** when the host taps START, followed by a
  synced 3-2-1 that is cancelled if anyone leaves or un-readies. A player who leaves, is removed, or does not
  return within 60 s is **knocked out** (their symbols stay as stones) and the match continues while two or more
  seats remain; the result is a full ranking. Watchers see everything players see.
* **Tournaments** (3-8 players): single elimination with random seeding; top seeds get byes. Side "A" of each
  bracket match plays X and moves first. A **draw is replayed with sides swapped**; after three draws in a row a
  coin toss decides. Players who leave forfeit the match they are in and lose their remaining matches by
  walkover; if both finalists leave, there is no champion.
