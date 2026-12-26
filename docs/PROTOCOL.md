# Online friend games: protocol 1

The server decides legality, clocks and results. The app shows what the server says. All times are milliseconds since
1970 (UTC) by the server's clock unless a name ends in `Ms` and describes a duration. All bodies are JSON in UTF-8.

## Identity

A guest has three values, all made by the server and given out once, when the guest is created.

| Value | Form | Use |
|---|---|---|
| `playerId` | 32 characters `0-9a-f` | Finds the guest. Never shown to another player |
| `secret` | 43 characters, base64url | Proves it is them. The server keeps only its SHA-256 |
| `deletionCode` | 16 characters of the code alphabet, shown as `XXXX-XXXX-XXXX-XXXX` | Deletes everything from the web, without the app |

`playerId` is the first 32 hex characters of SHA-256(`chess-player:` + deletion code without dashes). The code leads to
the player, the player id does not lead back to the code, and the server never stores the code.

Signed-in requests carry `Authorization: Bearer <playerId>.<secret>`. Secrets never go in a URL.

**Code alphabet:** `23456789ABCDEFGHJKMNPQRSTUVWXYZ` (no 0, 1, I, L, O). Codes are read without regard to case, spaces
or dashes.

**Names and avatars** come from the fixed lists in `server/src/presets.json`. There is no free text anywhere.

## HTTP

Request bodies are at most 1,024 bytes. Errors are `{"error": "<code>"}` with the status below.

| Request | Body | Answer |
|---|---|---|
| `POST /v1/guests` | `{name, avatar}` | 201 `{playerId, secret, deletionCode}` |
| `PUT /v1/me` | `{name, avatar}` | 200 `{}`. Used in new games only |
| `DELETE /v1/me` | | 200 `{}`. Deletes all online data |
| `POST /v1/delete` | `{deletionCode}` | 200 `{}`. The same, not signed in |
| `POST /v1/games` | `{id, time: {initialMs, incrementMs}, side: "white"\|"black"\|"random"}` | 201 `{gameId, link, expiresAt}` |
| `GET /v1/invites/<code>` | | 200 `{from: {name, avatar}, time, side, expiresAt}`; `side` is what the friend would play |
| `POST /v1/invites/<code>/join` | | 200 `{gameId, side}` |
| `DELETE /v1/games/<gameId>` | | 200 `{}`. Cancels a game that has not started. With `?only=open` not when a friend has joined already |
| `GET /v1/games/<gameId>/socket?ply=<n>` | | 101, the live game |

Pages: `GET /i/<code>` (invite link; a phone with the app opens it there instead), `GET /invite.jpg` (its picture),
`GET /.well-known/assetlinks.json` (tells Android that the app may open invite links), `GET /delete` and its form `POST /delete` (deletion code).

- `initialMs` is 60,000 to 10,800,000 in whole seconds, `incrementMs` 0 to 60,000 in whole seconds. Every online game
  has a clock.
- The invite code **is** the game id. Knowing it does not open the game: only the two seated players can connect.
- Retries are safe. `POST /v1/games` with the same `id` gives the same game. Joining again as the same player gives the
  same answer. Cancelling or deleting again gives `not_found` or `unauthorized`, which both mean it is already gone.
  Only `POST /v1/guests` makes something new each time.

| Error | Status | Meaning |
|---|---|---|
| `bad_request` | 400 | Malformed or not allowed |
| `unauthorized` | 401 | Unknown guest, wrong secret, or deleted |
| `not_found` | 404 | No such thing, no longer there, expired, or not yours. Deliberately not told apart |
| `own_invite` | 409 | You cannot join your own invite |
| `invite_used` | 409 | Somebody else has joined already |
| `already_started` | 409 | Cancel came too late; resign instead |
| `game_over` | 409 | Nothing to cancel: the game has ended |
| `too_large` | 413 | Body over the limit |
| `rate_limited` | 429 | Wait a minute |
| `unavailable` | 503 | Try again shortly |

## Life of a game

```
open ──friend joins──> starting ──both connected──> playing ──> finished
  └────── 24 h / cancelled / a player deleted ──────> gone          └── 30 days ──> gone
```

- **open**: waiting for a friend. Valid 24 hours, joined once.
- **starting**: both seats taken. White's clock starts when both players are connected for the first time, so a friend
  who taps the link an hour later does not find a lost game. It still ends 24 hours after the invite was made
  (15 minutes after acceptance for a rematch).
- **playing**: one clock is always running. Only after a restart of our own server no clock runs (`running` is null)
  until the player to move is back, for at most 45 seconds.
- **finished**: kept for 30 days, then erased.

## Live game

Text frames only. The client sends `ping` (the plain word) every 15 seconds; the server answers `pong` without waking
up. Everything else is one JSON object per frame.

### Server to client

**state**: sent on connecting and after every change. Every field is complete except `moves`, which starts at `fromPly`.

```
{ "t": "state", "version": 12, "now": 1766700000000, "gameId": "K7M2QX4P", "you": "white",
  "status": "playing", "time": {"initialMs": 300000, "incrementMs": 3000},
  "players": {"white": {"name": "Quiet Rook", "avatar": "otter"}, "black": {"name": null, "avatar": null}},
  "fromPly": 7, "moves": ["g8f6"],
  "clock": {"white": 291000, "black": 288500, "running": "white"},
  "away": {"white": null, "black": 1766699990000},
  "drawOffer": null, "canClaimDraw": false,
  "rematch": {"offer": null, "gameId": null},
  "result": null, "expiresAt": null }
```

- `version` goes up by at least one with every change. States of one connection come in order.
- `moves` are UCI. Castling is the king's own move (`e1g1`); the server also reads king takes rook (`e1h1`) but always
  writes the king's move. Moves are only ever added while a connection lasts.
  Start every connection with `ply=0` and take that state as it is: a server that was set back to a copy of its data may
  know fewer or other moves. If `fromPly` is more than you have, send `sync` with `ply`.
- `clock` is what each side had left at `now`. When `running` is a side, its time goes down from there.
- `away` is when a side was last heard from, or null while connected. The opponent may be claimed against from
  `away + 60000`.
- `players.<side>` is null in an empty seat. A deleted player has null `name` and `avatar`.
- `rematch.gameId` appears when both have agreed: connect to that game.
- `result` is `{"winner": "white"|"black"|null, "end": <end>}`. Ends have the names of `GameEnd` in `chess_core`.
- `expiresAt` is set while open or starting.

**ack** / **nack**: the one answer to a command: `{"t": "ack", "id", "now"}` or `{"t": "nack", "id", "now", "error"}`.
The state that includes the command is always sent before its ack.

**error**: `{"t": "error", "error": "bad_message"}` for something that could not be read.

### Client to server

`{"t": "cmd", "id": "<8-40 characters A-Za-z0-9_->", "c": "<command>", ...}`, at most 512 characters.

| `c` | Extra | Allowed when |
|---|---|---|
| `move` | `ply`, `uci` | Your turn, and `ply` is the number of moves already played |
| `resign` | | playing |
| `offerDraw` | | playing, once for each move you have made. If the other side has an offer open, this accepts it |
| `acceptDraw`, `declineDraw` | | the other side has an offer open |
| `claimDraw` | | the position is there for the third time, or fifty moves passed without a capture or pawn move |
| `claimAbandoned` | | the other side has been away for 60 seconds |
| `offerRematch` | | finished, and the other player has not deleted their data. If the other side has offered, this accepts it |
| `declineRematch` | | the other side has offered; also takes back your own offer |
| `sync` | `ply` | always. Sends a state with the moves from `ply` |

**Ids.** The server remembers the outcome of each player's last 64 commands. The same id again gives the same ack or
nack and changes nothing. A client keeps a command until it is answered and sends it again, with the same id, after
every reconnection. A move that is already on the board at that `ply` is acknowledged even if its id was forgotten.
`sync` changes nothing and is not remembered.

| nack | Meaning |
|---|---|
| `game_over` | It had ended already, which includes your time running out before this arrived |
| `not_started` | Not playing yet |
| `stale` | `ply` is in the past and a different move is there |
| `out_of_order` | `ply` is in the future |
| `not_your_turn`, `illegal_move` | |
| `no_offer` | Nothing to accept or decline |
| `offer_too_soon` | You have offered since your last move |
| `no_claim` | The claim is not true (yet) |
| `not_finished` | Rematch before the end |
| `opponent_gone` | The other player deleted their data |

### Rules the server follows

- Before anything else, every handler settles the clock and then presence. If a side's time ran out, the game ended at
  that moment, whatever has just arrived. Time is up when nothing is left: a move at exactly zero is too late.
- When time runs out, or an away player is claimed against, and the winner could never give mate, it is a draw
  (`timeoutDraw`; for a claim `abandoned` without a winner).
- A draw offer ends when it is declined, or when the player who got it makes a move.
- A move adds the increment after the time used is taken off.
- Automatic ends, in this order: checkmate, stalemate, insufficient material, fivefold repetition, 75 moves.
- A player is away from the moment their connection closes. A connection that has been silent for 40 seconds is closed
  and counts as away since it was last heard from.
- A rematch has the same time and the colours swapped.

### Close codes

| Code | Meaning | Client |
|---|---|---|
| 4000 | The same player connected again | Stop; the newer connection has the game |
| 4001 | Silent too long | Reconnect |
| 4004 | The game is gone (expired, cancelled, erased, or you deleted your data) | Stop |
| 4008 | Too many messages | Reconnect with a longer wait |
| 1003, 1009 | Not text, or too long | Client bug |
| other | Network or server restart | Reconnect |

A refused connection answers the upgrade with an HTTP status: 401 and 404 are final, everything else may be retried.
Waits start at 0.5 seconds, double up to 20 seconds, and are spread randomly between half and the full value.

## Limits

| What | Limit |
|---|---|
| New guests | 10 a minute per address |
| Looking up, joining and cancelling invites; making games; connecting | 60 a minute per address |
| Deletion codes | 5 a minute per address |
| New games | 30 an hour per guest |
| Live messages | 20 at once, then 5 a second |
| One HTTP body / live message | 1,024 bytes / 512 characters |

## Deletion

Deleting removes the guest record, and takes the player out of every game they are in. A game that has not started is
erased. A running game ends at once and the opponent wins (`abandoned`). In a finished game the moves and result stay for
the opponent for the rest of the 30 days, with no name, avatar or id. When both players are gone, so is the game.
From the first moment of a deletion the secret no longer works. A deletion that is interrupted finishes by itself.
