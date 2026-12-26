# The chess school

A course inside the app, from "how does a rook move" to famous games. It works without the internet. One file per chapter:
`packages/game_app/assets/school/<chapter>.json`. The reader is `packages/game_app/lib/src/school/school.dart`; it is strict,
so a wrong move or a misspelt word is an error, never a broken lesson on somebody's phone.

Check a chapter, from `packages/game_app`:

```
dart run tool/check_school.dart tactics            # rules, then Stockfish (about a minute)
dart run tool/check_school.dart tactics --no-engine
dart run tool/check_school.dart tactics --all      # also the engine's opinion of every position, to compare with the text
```

## Who it is for
Somebody who has never played, or who plays a little and wants to understand which moves are good and why. Adults and
children from about 9. A lesson takes two to five minutes: read a little, then do something on the board.

## How to write
- Say what to look at and why, in everyday words. Explain a chess word when it first comes. Short sentences, `you`.
- One idea in each step. At most 220 characters in a text, 40 in a title, 80 in an `about`, 40 in the `words` of an answer.
- Friendly and calm: no exclamation marks in a row, no praise that says nothing, no jokes that cannot be translated.
- After a wrong answer say what goes wrong, not only that it is wrong.
- Text only says what is true on the board shown. The checker cannot read; whoever writes compares each sentence with
  `--all`. No "wins" where it is only a little better.
- Moves in a text stand in braces, exactly as on a score sheet: `{Nf3}`, `{O-O}`, `{exd5}`, `{Qxf7#}`. The app shows the piece
  letters of the language. Squares alone are written plainly: e4. Never write a piece letter outside braces.
- Positions are our own or from a real game that is named. Nothing copied from books, courses or websites.
- Real people and games: only facts that are certain (names, place, year). When unsure, leave it out.
- Every text is an object with the language as key: `{"en": "..."}`. `de`, `hr` and `sr` (Serbian, Cyrillic) are added later.

## The file

```json
{
  "id": "tactics",
  "title": {"en": "Tactics"},
  "about": {"en": "Small tricks that win pieces"},
  "lessons": [
    {
      "id": "fork",
      "title": {"en": "The fork"},
      "about": {"en": "One piece attacks two at once"},
      "side": "white",
      "puzzles": "fork",
      "steps": []
    }
  ]
}
```

- `side` is yours and stands at the bottom; `white` when left out.
- `puzzles` is optional: the name of a `PuzzleTheme` in `lib/src/puzzles.dart` (`any`, `mate`, `fork`, `pin`, `discovered`, `sacrifice`,
  `defence`, `endgame`). The last page of the lesson then offers more of the same.
- An `id` is small letters, digits and hyphens. The player's progress is kept under it, so it never changes later.

Every step has `type` and `text`, and may have:
- `fen`: the position. Without it the step goes on where the one before ended (after the right moves).
- `arrows`: `["c7e8", "d8h4?"]`. With `?` it is a threat (red), otherwise a suggestion.
- `mark`: one square to look at. In `show` also `piece`: a piece whose moves are shown as dots. It must be its side's turn.

| type | what happens | its own fields |
|---|---|---|
| `show` | read, look, Next | `piece` |
| `play` | the board plays the moves by itself, then the text is read | `moves`: `["e4", "e5"]` |
| `find` | the player finds the move | see below |
| `choose` | two or three moves, which is best? | `options` |
| `ask` | a question answered in words | `answers` |
| `collect` | one piece captures everything, the others stand still | `piece`, `moves`, `right` |

**find.** `answer`: `["Nc7+", "Kd8", "Nxa8"]`: the player's move, the reply, the player's move, and so on; it ends with the
player's move. The last one may have equals: `"Rd8#|Rc8#"`. The app accepts every checkmate by itself. `hint`: helps without
giving the move away. `right`: said at the end. `wrong` (optional): what to say to likely wrong first moves,
`{"Qxd5": {"en": "..."}}`; other wrong moves get "Not that one". The right move must be clearly better than every other:
the checker complains when another is less than 0.9 pawns worse.

**choose.** Each option: `move`, `text` (why it is good or bad), `reply` (moves that show what happens then), and `"good": true` for
exactly one. The good one is clearly better than the others.

**ask.** Two to four `answers`: `words` (the answer), `text` (what is said then), and `"good": true` for exactly one.

**collect.** For learning how pieces move. The position has no kings. `piece` is the square of the player's piece, `moves` the
fewest moves that capture everything without stopping where it could be taken. `right` is said at the end. The next step needs
its own `fen`.

## The course

| Chapter | Lessons |
|---|---|
| `pieces` The pieces | board, rook, bishop, queen, knight, pawn, king, value |
| `rules` The rules | check, checkmate, stalemate, castling, promotion, en-passant, draws |
| `good-moves` Good and bad moves | centre, develop, king-safety, free-pieces, their-plan, counting, trades, before-you-move |
| `tactics` Tactics | fork, pin, skewer, discovered, double-check, remove-guard, deflection, sacrifice, trapped, in-between |
| `mates` Checkmates | two-rooks, queen-and-helper, queen-and-king, rook-and-king, back-rank, smothered, scholars-mate, legal |
| `openings` Openings | plan, italian, spanish, queens-gambit, london, sicilian, french-caro-kann, kings-indian |
| `endgames` Endgames | active-king, square, opposition, king-and-pawn, bridge, third-row |
| `famous` Famous games and moves | opera, immortal, evergreen, gold-coins, saavedra, reti, century, kasparov-topalov |
