# RTS Prototype

Experimental RTS-like game in Godot 4.8 (GDScript, Forward Plus, Jolt Physics).
The player commands a few units in real time and can pause whenever they want to
give orders. Battles start paused.

## Running the game

Godot is not on PATH. Use the normal exe; the `_console.exe` fails on this machine
(error 193).

```powershell
$godot = "$env:USERPROFILE\Desktop\Godot All Versions\Godot_v4.8\Godot_v4.8-stable_win64.exe"
$p = Start-Process $godot -ArgumentList '--headless','--path','.','--quit-after','300' -RedirectStandardOutput "$env:TEMP\gd_out.txt" -RedirectStandardError "$env:TEMP\gd_err.txt" -PassThru -WindowStyle Hidden
$p.WaitForExit(90000); Get-Content "$env:TEMP\gd_out.txt","$env:TEMP\gd_err.txt"
```

- Run it from the project root after changing scripts or scenes, and read the errors.
- It shows script and scene errors only. Battles start paused, so it does not test
  combat, and it cannot check visuals. Ask the user to playtest those.
- `Shader type not supported in Dummy renderer` is normal in headless mode.
- There are no automated tests.

## Layout

- `Scripts/Globals/`: autoloads `GlobalSignals` and `Diplomacy`, plus `GameManager`
  (root of the main scene, `Scenes/Levels/game_manager.tscn`, which loads Level 1).
- `Scripts/Levels/`: `BaseBattleLevel` (selection, orders, aiming, pause, camera
  switching) and the battle UI. Levels extend `BaseBattleLevel`.
- `Scripts/Units/`: `BaseUnit`, with `PlayerUnit` and `AIUnit` extending it.
- `Scripts/Units/Skills/`, `Threat system/`, `3D Models/`: skills, neutral warnings,
  model animation and procedural legs.
- `Scripts/base resources/`: the Resource classes (`UnitData`, `UnitBaseStats`, `SkillData`).
- `Resources/Units/`: the `.tres` files holding unit and skill numbers.
- `addons/dialogic/`: third-party. Don't edit it.

## How things fit together

- **Teams:** `Teams.Id` is PLAYER, ALLY, NEUTRAL or ENEMY. Always ask `Diplomacy`
  (`is_hostile`, `is_allied`, `get_stance`) how teams relate; never compare teams to
  decide who fights. Neutral teams can be provoked into temporary grudges.
- **Finding units:** use the groups from `Teams.group_name(team)`, or `all_units`.
- **Unit data:** a `UnitData` holds the model, stats and skills. Each unit duplicates its
  stats and skills in `_ready()`, so use `unit.base_stats`, never the shared resource.
- **States:** change state with `change_state()`. Dead units stay in the scene during
  their death animation, so check units with `BaseUnit.is_alive()`, not just `is_instance_valid()`.
- **Damage and healing:** use `hit_unit()` and `heal()`. `hit_unit()` also applies
  defense, reports aggression to `Diplomacy` and triggers passives.
- **Pause:** it is custom, not `get_tree().paused`. The level calls `pause()` and
  `resume()` on units. Anything that counts time must stop while `paused` is true.
- **Skills:** a skill is a `.tres` made in the inspector (`ActiveSkillData` or
  `PassiveSkillData`) and put in a `UnitData`. What it does is its list of `SkillEffect`s
  (`DamageEffect`, `HealEffect`, `StatEffect`), each with its own strength, duration,
  chance and choice of who it affects. For something new, extend `SkillEffect` (start the
  file with `@tool`), not the skill classes. Units share effects, so effects never store
  battle state. `SkillTargeting.resolve()` is the only place that decides who a skill hits.
- **Acting by itself:** a unit picks targets and uses its skill by itself when
  `_acts_by_itself()` is true: always for AI units, and for the whole player team while the
  Auto button is on (`PlayerUnit.auto_mode`). That behaviour lives in `BaseUnit`, so both
  share it. `SkillAutoCast` decides when a skill is worth using.
- **Lasting effects:** `StatusComponent` (`unit.statuses`) runs effects that stay on a unit
  and works changed stats out again from their normal values. Change stats with a
  `StatEffect`, because writing to `unit.base_stats` can be overwritten. Current health and
  mana are the exception.
- **Models:** the scene root uses `UnitModel`, with a `ModelAnimator` that maps generic
  states (`walk`, `attack`, `hurt`...) to animations. Animations fire `hit` and `cast`
  events; without them, units fall back to a fixed delay.
- **Movement:** units move through `_steer()` and `_move_with_avoidance()`, which handle
  turning, leg pacing and avoiding other units. Don't call `move_and_slide()` directly.
- **Distances** between units are measured on the ground (ignore Y) and usually from
  body edge to body edge, using `get_body_radius()`.

## Conventions

- Tabs, static types, snake_case files, `class_name` on reusable scripts.
- Code, comments and notes are in English.
- Write the simplest code that solves the current task. Reuse existing project code and
  Godot's built-in features first, and don't add systems or options for possible future
  needs. Prefer clear code over clever or shorter code. Never drop safety checks, such as
  `UnitState.DEAD`, to make code shorter.
- `##` comments document classes and exported variables for the inspector, in plain
  language. Keep them up to date when behaviour changes.
- Put tunable numbers in `@export` variables or `.tres` files, not in the code.
- Scripts preload by `uid://`. When moving or renaming a file, move its `.uid` (or
  `.import`) file with it, and never invent UIDs.
- The user often has the Godot editor open. Say so when you change a `.tscn`, `.tres` or
  `project.godot`, so they reload it instead of saving over it.
- Ignore `.godot/` and the `*.tmp` files in `Scenes/`.

## Design notes (Obsidian)

Vault: `E:\Dev de Jogos\GDDs\RTS Prototype`

- Design decisions and their reasons go in the vault. How the code works goes in code
  comments, or here if it affects the whole project.
- `Old Notes/` is the earlier exploration. Read it for background, but don't edit it
  unless asked. If it disagrees with the code or the user, ask.
- Chosen direction: free movement, changeable skills, real time with pause on demand.
  This replaced an earlier idea of a mandatory pause every few seconds.
- The user is reorganising the vault, so ask before creating new folders in it.
- Link notes with `[[wikilinks]]`. Don't touch `.obsidian/` or `.trash/`.
- The vault is not in git. Make small edits, and never delete or overwrite a note
  without asking.
