# Texts and languages

Every text a player can see, or a screen reader can say, stands in one class for each language. There are no loose texts
in the pages; `packages/game_app/test/no_loose_texts_test.dart` searches for them.

| File in `packages/game_app/lib/src/text` | What is in it |
|---|---|
| `texts.dart` | `Texts`: the list of all texts, grouped by page. And `texts`, the ones in use now |
| `texts_en.dart` | English |
| `languages.dart` | which languages exist, and which one fits the phone |
| `move_text.dart` | `moveText`, `withMoves` and `MoveParts`, for moves |

`Texts` also contains `ReviewWords` (review_core, the sentences of `explainMove`) and `BoardWords` (board_api, the squares
and pieces for screen readers). Those packages do not know the app, so they have their own interface with English as the
default. Setting `texts` sets `boardWords` too; `explainMove` gets `texts` as a parameter.

## How a text is used

    Text(texts.newGame)
    Text(texts.hintFrom(Role.knight, Square.g1))

- Read `texts` at the moment the text is shown. Never keep a text in a field, or it stays in the old language: keep what
  it is about (an enum, an `OnlineError`), or a function that gives the text.
- When the language changes, `ChessApp` builds every page again, also the covered ones. Nothing has to listen for it.
- Moves are kept in English notation. Whatever is shown goes through `moveText`: `Nf3` becomes `Sf3` in German.
- Names of players, computer players and the app, licence texts and `debugPrint` are not translated.

## A new text

1. Add a getter or a method to `Texts`, in the group of its page.
2. The program does not compile until every language has it.

A method gets values (`Role`, `Square`, `Side`, a name, a number) and gives the whole sentence. Never hand it a piece of
a sentence, and never build one from two texts: other languages need another order, case or gender. Only sentences that
stand for themselves may follow each other. Two places with the same English word get two texts when they mean different
things, like `next` and `continueGame`.

A name that is `null` belongs to a friend who is not known by name: "Your friend".

## A new language

1. Write `texts_xx.dart` with `class TextsXx implements Texts`. Do not extend `TextsEn`: then a forgotten text would be
   English without anybody noticing.
2. Add it to `languages` in `languages.dart`. That is the only place. The settings page shows the choice as soon as there
   are two languages.
3. For a language that is not in `enum Language` yet, add it there (settings.dart) and to `languageFor`.
4. `languageCode` decides the dates and Flutter's own words ("Back"). `pieceLetters` needs all five pieces.
5. Petrona and Saira Condensed have no Cyrillic. `Look.font` therefore gives Alegreya Sans for Serbian; another language
   in Cyrillic has to be added there.
6. Look at the pages with long words: `SHOTS=folder flutter test test/screens_test.dart`.

English, German, Croatian and Serbian (Cyrillic) exist. Every other phone gets English.

## Lessons

The chess school has its texts in `packages/game_app/assets/school`, all languages side by side; see SCHOOL.md. Moves stand
in them as `{Nf3}`; `withMoves` shows them with the letters of the language, and `texts.languageCode` picks the text.
