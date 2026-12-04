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
  every match ends.
* Destroyed cells are empty and can be played again straight away.

## Modes

| | Classic | Advanced | Battle |
|---|---|---|---|
| Board | 3x3 | 4x4 to 7x7 | 4x4 to 7x7 |
| Win line | 3 | 3, 4 or 5 (never more than the board) | 3, 4 or 5 |
| Items | none | Bomb, Extra +1, Extra +2, Laser, Demon, Shield | all of Advanced + Swap, Freeze, Mystery Box |
| Health / energy | no | no | optional |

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
| **Freeze** | inventory | Locks one empty cell for your opponent through their whole next turn, including extra moves. |

* A **Shield** absorbs the next destruction of that symbol from any source (bomb, laser or demon).
* The inventory holds 4 items; a fifth is lost.
* **Confirmation**: Laser and Swap ask "are you sure?" first (can be turned off in Settings).
* Invalid targets are refused with a reason and no cost.

## Battle: health and energy

* **Health** (3, 5 or 7, or off): each of your symbols destroyed by your **opponent** costs you 1. Losing your own
  symbols to your own bomb or demon costs nothing.
* **Energy** (optional): you start with 1 (player 2 gets theirs on their first turn), gain +1 at the start of
  each of your turns, up to 5. Laser costs 2, Shield 1, Swap 3, Freeze 2.

## CPU opponent

The CPU sees only the public view. **Easy** plays mostly at random. **Normal** scores lines one move ahead and uses
items when they clearly help. **Hard** is perfect minimax on 3x3 (it never loses Classic) and looks two moves ahead
with sharper item use on larger boards.
