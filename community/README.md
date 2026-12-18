# Community rosters and logos

The game's **Roster > Browse** page reads `index.json` here and downloads packs from `packs/`.

## Sharing a pack
1. In the game: Roster > Share Mine, pick a save. Every player you created or edited goes into a
   pack, which is installed and copied as text.
2. Paste that text into a new file in `packs/` (for example `packs/my_pack.json`).
3. Add an entry to `index.json` with its name, author, kind (`roster` or `logos`), a short
   description and the file's raw URL.

## Pack format
```
{"format": 1, "kind": "roster", "name": "...", "author": "...", "description": "...",
 "players": [{"nation", "first", "last", "position", "hand", "hometown", "age", "face", "stats"}]}
```
`stats` holds the six core stats (20-99); `face` is the face recipe from the creator and can be
left out for a random face. Nations must be spelled as in the game. Logo packs (`"logos": {...}`)
can be listed already; the game will use them once team logos exist.

The repository must be public for the game to download packs.
