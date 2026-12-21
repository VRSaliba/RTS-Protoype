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
  switching), the battle UI and the camera (`CameraControl`). Levels extend `BaseBattleLevel`.
- `Scripts/Ui/`: what is drawn over units: health bar, damage numbers (`CombatNumber`) and
  crowd control visuals (`ControlVisual`).
- `Scripts/Units/Base Scripts/`: `BaseUnit`, with `PlayerUnit` and `AIUnit` extending it.
- `Scripts/Units/Combat/`: `UnitWeapon`, `MeleeSlot`, `Teams` and `BuffGlow`.
- `Scripts/Units/Pathfind/`: `DetourPlanner` (walking around other units).
- `Scripts/Units/Skills/`, `Threat system/`, `3D Models/`: skills, neutral warnings,
  and models (`UnitModel`, animation, procedural legs, gun effects, `WeaponShell`).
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
- **Damage and healing:** use `hit_unit()` and `heal()`. `hit_unit()` also rolls critical
  hits, applies physical or magic defense, reports aggression to `Diplomacy` and triggers
  passives. Damage over time uses `take_damage()` directly, so it never crits. Both pop up a
  `CombatNumber` above the health bar, so never change health directly.
- **Pause:** it is custom, not `get_tree().paused`. The level calls `pause()` and
  `resume()` on units. Anything that counts time must stop while `paused` is true.
- **Skills:** a skill is a `.tres` made in the inspector (`ActiveSkillData` or
  `PassiveSkillData`) and put in a `UnitData`. What it does is its list of `SkillEffect`s
  (`DamageEffect`, `HealEffect`, `StatEffect`, `KnockbackEffect`, `LungeEffect`, and the crowd control
  `StunEffect`, `RootEffect`, `SilenceEffect`, `DisarmEffect`), applied in
  order, each with its own strength, duration and choice of who it affects. Every effect is its
  own `.tres` file that several skills can share. The list holds `SkillEffectEntry`s: an effect
  file, its chance to work in that skill, and a Wait After time before the next effects
  (`SkillEffectEntry.apply_all()` runs the list). Active skill files are named
  `active_skill_<skill name>.tres`.
  For something new, extend `SkillEffect` (start the file with `@tool`), not the skill
  classes. Every new kind of effect gets its own script, never an option added to an existing
  one. Units share effects, so effects never store battle state: anything that lasts lives in
  the unit (like `push_along_ground()`) or in `StatusComponent`.
  `SkillTargeting.resolve()` is the only place that decides who a skill hits.
  An active skill's optional `visual` scene (root: `SkillVisual`, in `Scenes/Skill Visuals/`)
  is spawned where it takes effect, and an effect's own `visual` (used by passives) on every unit it
  lands on; the level pauses them through the `SkillVisual.GROUP` group. A buff or debuff that lasts sets its
  effect's `glow_color`, and `BuffGlow` makes the unit glow until it ends.
- **Acting by itself:** a unit picks targets and uses its skill by itself when
  `_acts_by_itself()` is true: always for AI units, and for the whole player team while the
  Auto button is on (`PlayerUnit.auto_mode`). That behaviour lives in `BaseUnit`, so both
  share it. `SkillAutoCast` decides when a skill is worth using.
- **Lasting effects:** `StatusComponent` (`unit.statuses`) runs effects that stay on a unit
  and works changed stats out again from their normal values. Change stats with a
  `StatEffect`, because writing to `unit.base_stats` can be overwritten. Current health and
  mana are the exception.
- **Crowd control:** a `ControlEffect` on the unit is the only record of it. Ask `unit.is_stunned()`,
  `is_rooted()`, `is_silenced()` or `is_disarmed()`; never store it in the unit or fake it with a stat
  change. The one exception is a knockback (`knock_back()`), which also counts as stunned until the push
  ends. A unit's own lunge uses `push_along_ground()` and does not.
- **Models:** the scene root uses `UnitModel`, with a `ModelAnimator` that maps generic
  states (`walk`, `attack`, `hurt`...) to animations. Animations fire `hit` and `cast`
  events; without them, units fall back to a fixed delay. Team colors come from the model's
  `TeamMaterials` resource (material name -> replacement, per team), applied by
  `UnitModel.apply_team()`; the Player team keeps the model's own materials.
- **Attacking:** every weapon a unit carries is a `UnitWeapon` (`unit.weapons`) with its own
  cooldown and hits. The unit positions itself for `unit.main_weapon` (null = it never attacks);
  the others pick their own targets, and guns and artillery aim and fire in any state, like
  turrets (`UnitWeapon.aim()` turns the item model on its mount). A gun that is not the main weapon
  is two `UnitWeapon`s, one per side (`ItemData.MountSide`), each with half the damage. A gun only
  shoots inside its arc: `max_angle` to both sides of `starting_angle`, or of the front for a main gun.
  Damage comes from the unit's attack stat of the weapon's slot (melee, gun or artillery
  attack) times the weapon's `damage_multiplier`, split into physical and magic by the weapon. A ranged shot is instant or a shell
  (`WeaponShell`, which lands where the target stood), and can hit an area: every unit that is
  not allied with the shooter, neutrals included.
- **Items:** items are changeable equipment, so they are never part of a body model. An item is
  a weapon or an enhancer (one more passive: its own, or a slot the player fills). Every
  skeleton has slot bones `Slot.Melee`, `Slot.Artillery` and `Slot.MachineGun` (or a `.L`/`.R`
  pair, like `Slot.Melee.L`). In Blender, slot bones point straight up with no roll, so Godot
  sees them with no rotation. A slot bone's parent is the bone its weapon moves with (K-buto's
  `Slot.Melee` follows `Horn.003`, Y-ite's follows `Proboscis`), and a body part that is a
  weapon (horn tip, proboscis, pincers) is not in the body model. Each has an empty `BoneAttachment3D` in the model scene
  (`Slot Melee L`...). An item is an `ItemData` `.tres` in `Resources/Weapons/` (its type, slot, model
  scene and `StatEffect`s), and a `UnitData` names one per slot. `UnitModel.equip_items()` puts
  the weapon scenes in the slots (mirrored with X scale -1 on `.R`), and `BaseUnit` puts the
  items' stat effects on the unit for the whole battle. Weapon models are their own `.glb` in
  `Resources/3d models/Weapons/<Melee|Gun|Artillery>/<weapon>/`, modeled for the left side with the origin at the mount and
  pointing straight ahead (`UnitModel.melee_mount_tilt` tilts melee items to the unit's mount, like K-buto's horn),
  with scenes in `Scenes/Imported 3D Models/Weapons/`. A gun's tip is a `Marker3D` named
  `Muzzle`, which `UnitModel` hands to `GunEffects`. A weapon uses material names the body's
  `TeamMaterials` already lists, so it changes color with the unit. A weapon made for every unit
  uses `Weapon_trim`, which each unit's `TeamMaterials` lists for all teams, the player's included.
- **Squad:** Play opens Squad Setup (`Scripts/Menus/squad_setup.gd`), where the player picks
  units from the roster and changes their skills, items and main weapon. What they can pick from is
  `Resources/squad_catalog.tres`, and a unit is only offered the items in its `UnitData`'s
  `item_choices` (never make an item name a unit back: the files would load each other).
  Skills limit units instead: a skill ticks the roles, movements (`UnitTypes`) and carried weapons
  that can equip it, and a unit must match all three (`UnitData.can_equip_skill()`). An
  `exclusive` skill only allows its `exclusive_unit`, which is a file path for the same reason.
  `GameManager` keeps the `Squad` while the game runs (not saved
  to disk yet). A unit's loadout is a copy of its `UnitData`, so the battle reads it like any
  other. A level's player units are spawned on the `Marker3D`s under its `Player Spawns` node,
  whose count is how many units the level takes. Played on its own from the editor, a level
  uses its `test_squad`.
- **Movement:** units move through `_steer()` and `_move_with_avoidance()`, which handle
  turning, leg pacing and avoiding other units. Don't call `move_and_slide()` directly.
- **Physics interpolation** is on: units move in physics steps and are drawn between them.
  Anything moved outside `_physics_process` (camera, ground previews, threat zones, bullets,
  leg targets) sets `physics_interpolation_mode` to OFF, and anything drawn on a unit uses
  `get_global_transform_interpolated()`, not `global_position`.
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
- All UI must scale with the screen. The stretch settings in `project.godot` (`canvas_items`
  mode, `expand` aspect, base 1920x1080) already scale every Control and font, while 3D
  renders at the monitor's real resolution. Design at
  1920x1080 with anchors and containers. Never place UI at fixed positions or by reading the
  window size in code. Size large panels with anchors (a share of the screen), so they also
  use the extra room on screens that aren't 16:9.
- Scripts preload by `uid://`. When moving or renaming a file, move its `.uid` (or
  `.import`) file with it, and never invent UIDs.
- The user often has the Godot editor open. Say so when you change a `.tscn`, `.tres` or
  `project.godot`, so they reload it instead of saving over it.
- Ignore `.godot/` and the `*.tmp` files in `Scenes/`.

## Design notes (Obsidian)

Vault: `E:\Dev de Jogos\GDDs\RTS Prototype`

- Design decisions and their reasons go in the vault (`RTS Prototype GDD.md`). How the code
  works goes in code comments, or here if it affects the whole project.
- `RTS Prototype Code Docs.md` in the vault is the user's overview of the code (systems,
  how they connect, where to change things). Update it when a system is added, removed or
  rewired; small changes don't need it.
- `Old Notes/` is the earlier exploration. Read it for background, but don't edit it
  unless asked. If it disagrees with the code or the user, ask.
- Chosen direction: free movement, changeable skills, real time with pause on demand.
  This replaced an earlier idea of a mandatory pause every few seconds.
- The user is reorganising the vault, so ask before creating new folders in it.
- Link notes with `[[wikilinks]]`. Don't touch `.obsidian/` or `.trash/`.
- The vault is not in git. Make small edits, and never delete or overwrite a note
  without asking.
