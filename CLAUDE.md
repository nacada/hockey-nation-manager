# Working on Hockey Nation Manager

Godot 4 GDScript, phone portrait. The owner tests on the Godot Android editor, so every build
must load without parse errors.

## Versions
The version only goes up when the owner says "new version". Until then every change is
pushed as part of the current version (same number), and its CHANGELOG entry grows.

## Every push
1. Add what changed, in player terms, to the current version's entry at the top of `CHANGELOG.md`.
2. Update `ROADMAP.md`: move shipped items out, add new ideas and known limits.
3. Set `BUILD` in `scripts/core/build_info.gd` to the current date and time (shown next to the
   version so the owner can tell which copy is on the phone).
4. Commit as "vNN: short summary" (current number) and push to `main`
   (`git -c push.negotiate=false push origin main`; tag pushes are refused by the proxy).
5. If the owner wants a zip: folder `hockeynationmanager_vNN`, file `vNN_HockeyNationManager.zip`.

## When the owner says "new version"
Bump `config/name` ("Hockey Nation Manager vNN") and `config/version` ("vNN") in `project.godot`,
and start a new `## vNN (date)` entry at the top of `CHANGELOG.md`.

## Before pushing (no Godot binary here, so check statically)
- No `var x := ...` where the value is untyped (for-each variables over untyped arrays,
  dictionary values, `min`/`max`): give the type (`var x: bool = ...`) or cast. This broke v12.
- No `_calls` to functions that don't exist; tabs only, no space indentation; balanced brackets.
- Don't shadow built-ins (`name`, `round`, `log`, `size` on Controls); no lambdas inside dict literals.
- New world-state keys must be added to `save_game_manager._build_world_section`.

## Read first
`ROADMAP.md` (what's next and fixed design rules), `CHANGELOG.md`, `SAVE_FILE_STRUCTURE.md`.
