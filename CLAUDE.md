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
  (root of the main scene, `Scenes/Levels/game_manager.tscn`, which starts at the title screen).
- `Scripts/Levels/`: `BaseBattleLevel` (selection, orders, aiming, pause, camera
  switching), the battle UI and the camera (`CameraControl`). Levels extend `BaseBattleLevel`.
  `Conditions/` holds the victory conditions, checked by `BattleObjectives`.
  `Terrain/` holds the water and mud. `Tutorial/` holds the tutorial (`TutorialLevel`). Its texts are in `_get_steps()`: update them when the controls or a mechanic they explain changes.
- `Scripts/Ui/`: what is drawn over units: health bar, damage numbers (`CombatNumber`) and
  crowd control visuals (`ControlVisual`).
- `Scripts/Units/Base Scripts/`: `BaseUnit`, with `PlayerUnit` and `AIUnit` extending it.
- `Scripts/Units/Combat/`: `UnitWeapon`, `WeaponRangePreview`, `MeleeSlot`, `Teams` and `BuffGlow`.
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
- **Levels and experience:** a unit's stats are `UnitBaseStats.at_level(level)`: the level 1 stats plus the
  `..._per_level` ones. Units in a level have their own `level` (`BaseUnit`, `Reinforcements.unit_level`), and the player's
  get theirs from their loadout. `Squad.give_experience()` rewards the whole roster when the level emits
  `battle_won`, with what the enemies and neutrals that died were worth (`BaseBattleLevel.get_kill_experience()`, no matter who killed them). The formula and the shares are in `Resources/leveling_rules.tres` (`LevelingRules`). Items and skills can
  need a level and stats, checked in Squad Setup, and for skills also when a save is loaded (`UnitData.get_missing_requirements()`, items' changes not counted).
- **Roles:** the `role` in a unit's file is its natural one. The `role` of a loadout follows its setup: `RoleRules` (`Resources/role_rules.tres`)
  adds up points for the natural role, another kind of main weapon and the `role_points` of its items and skills. After changing any of them, set it again
  (`Squad.ROLE_RULES.get_role()`), and once more after every skill that the new role takes away, because that skill counted too. Squad Setup asks first when that unequips a skill. Units placed in a level keep the role in their file.
- **States:** change state with `change_state()`. Dead units stay in the scene during
  their death animation, so check units with `BaseUnit.is_alive()`, not just `is_instance_valid()`.
- **Damage and healing:** use `hit_unit()` and `heal()`. `hit_unit()` also rolls critical
  hits, applies physical or magic defense, reports aggression to `Diplomacy` and triggers
  passives. Damage over time uses `take_damage()` directly, so it never crits. Both pop up a
  `CombatNumber` above the health bar, so never change health directly. Ticks, repeating
  passives and weapons with several hits set `number_source`, which adds them up in one running total per source.
- **Battle statistics:** everything that damages, heals or controls a unit passes a `credit` (`UnitBattleStats.Source`: the weapon or
  skill, from `unit.battle_stats.get_source()`), so a new effect must hand on the one it gets in `apply()`. The level keeps every
  unit's `UnitBattleStats` in `unit_stats`, and `BattleStatistics` shows them from the end screen.
- **Pause:** it is custom, not `get_tree().paused`. The level calls `pause()` and
  `resume()` on units. Anything that counts time must stop while `paused` is true.
- **Skills:** a skill is a `.tres` made in the inspector (`ActiveSkillData` or
  `PassiveSkillData`) and put in a `UnitData`. What it does is its list of `SkillEffect`s
  (`DamageEffect`, `HealEffect`, `StatEffect`, `KnockbackEffect`, `LungeEffect`, `RetreatEffect`, `MarkEffect`, `DamageTakenEffect`,
  `DamageDealtEffect`, `StrafeEffect`, `MissingHealthDamageEffect`, `MaxHealthDamageEffect`, `SplashDamageEffect`, `PullEffect`, `CleanseEffect`, `HealAuraEffect`, `StatAuraEffect`, and the crowd control
  `StunEffect`, `RootEffect`, `SilenceEffect`, `DisarmEffect`, `TauntEffect`), applied in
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
  A passive's cooldown can be one per target (`cooldown_per_target`), and `melee_only` keeps it to the melee weapon and
  the skills that hit chosen units with the melee attack (`PassiveSkillData.reacts_to()`).
  Skill descriptions never hold typed numbers, but placeholders (`{cast_range}`, `{1.duration}` = first effect in the list, see
  `SkillData.description`). `{1.result}` adds what the damage or healing comes to with the stats given to `get_description(stats)`.
  Always show that, never `description`.
  An active skill's optional `visual` scene (root: `SkillVisual`, in `Scenes/Skill Visuals/`)
  is spawned where it takes effect (for cones and rectangles: at the caster, with its +Z side turned to the aimed point), and an effect's own `visual` (used by passives) on every unit it
  lands on; the level pauses them through the `SkillVisual.GROUP` group. Build visuals from the shared shaders in
  `Resources/shaders/skills/` (guns: `weapons/`, crowd control: `status/`), at the level of detail of `shock_field_visual.tscn`, not from flat
  dots or pictures. They never use `TIME`, which runs on during the pause: `SkillVisual` gives them `age`. `VfxWarmup` draws every scene and shader in those folders once
  at startup, so they don't stutter on first use, and `Settings` lowers their particles for weaker PCs (`get_particle_amount()`). A buff or debuff that lasts sets its
  effect's `glow_color`, and `BuffGlow` makes the unit glow until it ends.
- **Victory conditions:** a level's `main_condition` (`MainCondition`) is what the player must do
  to win, and its `extra_conditions` (`ExtraCondition`) are rules that lose the battle when
  broken. Each kind is its own script. `BattleObjectives` copies them when the battle starts, so
  they may store battle state, and checks them while the battle is not paused, defeats first.
  A level can also have an `optional_objective` (`OptionalObjective`), which only gives more experience for winning. It is not
  in `get_conditions()`.
  Conditions are resources, which cannot point at nodes, so units they need are fields of the
  level (`target_enemy`, `zone`). A `BattleZone` is a circle on the ground: ask it who is inside
  (`has_unit()`, `count_team()`) and how holding it progresses (`advance_hold()`). Losing every player unit is always a defeat.
  With `ProtectLeaderCondition`, the squad has a leader (`level.leader`, `Squad.get_leader()`): Squad Setup only
  asks for one when `level.needs_leader()`.
- **Goal zone:** an `AIUnit` with a `goal_zone` walks there first and only stops for a while to fight
  back. Then it holds the zone, or leaves the battle if `escapes_at_goal` is on
  (`GlobalSignals.unit_escaped`). A unit that escaped counts as dead for `is_alive()`.
- **Reinforcements:** a `Reinforcements` node in a level, placed where the units appear, sends waves of any team
  but the player's. Its `trigger` (`ReinforcementTrigger`, in `Scripts/Levels/Reinforcements/`, one script per kind)
  starts the first wave, and the map and the battle UI count down `warning_time` before each one. Triggers are shared
  resources, so they never store battle state. Units that join a battle go in through `level.add_unit()`.
- **Sections:** the units of a level wait in `UnitSection`s, as its children. While `unit.is_waiting` they do nothing (`_acts_by_itself()` is
  false, `get_hostile_units()` is empty). When the player or an ally comes within the `aggro_range` of any section, or a waiting unit is
  damaged, that section wakes up, and the others follow one by one, the closest first, each after its `wake_delay` (-1 = never because of an alarm elsewhere; at once if somebody
  gets to them sooner). Allies wait too, with range 0, and wake up with the first section.
  A section with `starts_after` comes by itself after that time, without an alarm (levels 2, 4, 5 and 7). Units in
  a section are not direct children of the level, so always use `global_position` for units, never `position`. Neutrals and reinforcements never wait.
- **Level maps:** each level has its own Terrain3D data and baked navigation in `Resources/Terrain/<Level N>/`: bake it again after changing the
  terrain. Walls, pillars and boulders are scenes in `Scenes/Levels/Props/`, under the `NavigationRegion3D`. The enemies' and neutrals' `UnitData`s are in
  `Resources/Units/Level Units/` by rank (Rusty, Soldiers, Elites, Commanders, Wild), and are not in the player's catalog.
- **Zone tactics:** in levels about holding a zone, `ZoneTactics` (made by the level) commands the enemies
  and the player's units on Auto as teams. While `unit.follows_zone_tactics()` is true, it decides where the
  unit goes and who it attacks, not the unit's own scan. Units with a `goal_zone` are left out.
  With few enemies close (the zone's `crowd_size`), ranged units hold the zone and melee units go a little way out
  (`melee_chase_distance`) to fight, or further for enemies that hit a teammate in the zone from there (the last unit of a side does that too, leaving the zone empty). With many, ranged units retreat and melee units fight for the zone.
  It also tells `SkillAutoCast` what a skill is worth because of the zone (like pushing an enemy out of it).
- **Knockbacks and zones:** `PushWalk` (`unit.push_walk`) is the only code that walks a unit around an enemy to push it the
  right way. `ZoneTactics` uses it to push out of the zone, and `BaseUnit.go_to_push_spot()` to push an objective unit away
  from its `goal_zone`. `SkillAutoCast` never uses a knockback that sends an enemy closer to its own `goal_zone`.
- **Acting by itself:** a unit picks targets and uses its skill by itself when
  `_acts_by_itself()` is true: always for AI units, and for the whole player team while the
  Auto button is on (`PlayerUnit.auto_mode`). That behaviour lives in `BaseUnit`, so both
  share it. `SkillAutoCast` decides when a skill is worth using. Conditions about a unit (the target to
  destroy, the leader) set its `is_objective`: enemies and player units on Auto prefer the other side's one
  (`unit.prioritizes()`).
- **Choosing a target:** `BaseUnit.get_target_score()` is the only place that says how good an enemy is, in meters
  (lowest wins): the walk to it less the bonuses in `Resources/targeting_rules.tres` (`TargetingRules`).
  `find_best_target()` skips who the unit cannot get to, and units check again during fights (`_update_fight()`).
  `ZoneTactics` adds its zone rules on top. To change who units prefer, add a bonus there, not another rule.
- **Jobs:** `ObjectiveTactics` (made by the level) gives the units of both sides a `job`. In battles about a unit, some are
  HUNTER (goes for the other side's objective unit) or GUARD (protects its own, `guarded_unit`). The rest, which is everybody in
  other battles, do what their role does by default: tanks GUARD the teammate in danger that needs it most (checked all the
  time, `_find_ward()`), assassins are ASSASSIN (go for vulnerable enemies), disrupters DISRUPTER (`SkillAutoCast` hinders who threatens their
  teammates first), supports SUPPORT (`SupportWalk` decides when they walk to heal, step away or follow), gunners and bombardiers RANGED (`SupportWalk` only steps them away from enemies that reach them) and the others FIGHTER. Battles about holding a
  zone have no default jobs. It works hunters and guards of objective units out at the start and when a unit dies, escapes or joins, never because of Auto: units have a job without Auto, but only
  act on it while `_acts_by_itself()`. Each job has its own `Resources/targeting_rules_<job>.tres`, and only guards (`BaseUnit._update_guard()`),
  supports and RANGED units move differently. `objective_job_share` of the level says how many hunt or guard.
  When the hunted unit is heading for its `goal_zone`, units faster than it hunt first.
- **Battle styles:** a condition changes how the player's units with a default job fight on Auto by returning a `BattleStyle`
  (`Resources/battle_style_<condition>.tres`) in `get_player_style()`. The styles of all conditions add up in
  `get_target_score()`. Optional objectives have none on purpose: Auto ignores them.
- **Taunts and marks:** `BaseUnit._update_forced_target()` is the only place that decides whether a `TauntEffect` (attack
  the caster) or a `MarkEffect` (the caster's side attacks the marked unit) picks the target. They go before the
  objective unit, zone tactics and the normal scan, and are skipped while the unit cannot get to that target. Ask
  `unit.is_target_forced()`. A taunt also overrides the player's orders; a mark does not.
- **Lasting effects:** `StatusComponent` (`unit.statuses`) runs effects that stay on a unit
  and works changed stats out again from their normal values. Change stats with a
  `StatEffect`, because writing to `unit.base_stats` can be overwritten. Current health and
  mana are the exception.
- **Crowd control:** a `ControlEffect` on the unit is the only record of it. Ask `unit.is_stunned()`,
  `is_rooted()`, `is_silenced()` or `is_disarmed()`; never store it in the unit or fake it with a stat
  change. The one exception is a knockback (`knock_back()`), which also counts as stunned until the push
  ends. `KnockbackEffect` adds a normal stun on top, for its push time plus `extra_stun_time`. A unit's own lunge uses `push_along_ground()` and does not.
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
  attack) times the weapon's `damage_multiplier`, split into physical and magic by the weapon. The `attack_speed` stat
  is a percent modifier for all the weapons of a unit (0 = normal; change it with flat changes: bonuses add up, negative ones are slows and multiply): their cooldown is divided by
  `weapon.get_attack_speed()` (20% = 1.2), which also speeds up the animation and bursts. An item's `attack_speed_ratio` is how
  much of the bonuses it gets; slows always count fully. The cooldown counts from the start of
  the swing, and `_drop_swing()` gives it back when the swing is cut short before its hit. A ranged shot is instant or a shell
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
  pointing straight ahead (`UnitModel.melee_mount_tilt` tilts melee items to the unit's mount, like K-buto's horn, or backward for H-achi's stinger),
  with scenes in `Scenes/Imported 3D Models/Weapons/`. A gun's tip is a `Marker3D` named
  `Muzzle`, which `UnitModel` hands to `GunEffects`. A weapon uses material names the body's
  `TeamMaterials` already lists, so it changes color with the unit. A weapon made for every unit
  uses `Weapon_trim`, which each unit's `TeamMaterials` lists for all teams, the player's included.
- **Squad:** Play opens the level select screen, then Squad Setup (`Scripts/Menus/squad_setup.gd`), where the player picks
  units from the roster and changes their skills, items and main weapon. What they can pick from is
  `Resources/squad_catalog.tres`, and a unit is only offered the items in its `UnitData`'s
  `item_choices` (never make an item name a unit back: the files would load each other).
  Skills limit units instead: a skill ticks the roles, movements (`UnitTypes`) and carried weapons
  that can equip it, and a unit must match all three (`UnitData.can_equip_skill()`). An
  `exclusive` skill only allows its `exclusive_unit`, which is a file path for the same reason.
  `GameManager` keeps the `Squad` while the game runs and loads
  the saved one at startup. Only Squad Setup's Save button writes it (`Squad.save_to_file()`, `user://squad.cfg`), so a new
  choice in a loadout must be added to its save and load functions. A unit's loadout is a copy of its `UnitData`, so the battle reads it like any
  other. A level's player units are spawned on the `Marker3D`s under its `Player Spawns` node,
  whose count is how many units the level takes. Played on its own from the editor, a level
  uses its `test_squad`. `GameManager`'s `levels` are the ones the
  level select screen (`LevelSelect`) offers, by the name of each scene's root node.
- **Movement:** units move through `_steer()` and `_move_with_avoidance()`, which handle
  turning, leg pacing and avoiding other units. Don't call `move_and_slide()` directly.
- **Shooting on the move:** units normally stand and face their target to attack with the main weapon, and are slowed until its
  cooldown ends (`ATTACKING_SPEED_MULTIPLIER`). With a `StrafeEffect` and a ranged main weapon (`unit.is_strafing()`, T-ombo's passive),
  `_update_strafe()` picks a target, faces it and shoots in any state, `_steer()` moves the unit without turning it, and the
  effect's `speed_multiplier` is used instead. `is_attack_landing()` ignores those shots, so nothing waits for them.
- **Physics interpolation** is on: units move in physics steps and are drawn between them.
  Anything moved outside `_physics_process` (camera, ground previews, threat zones, bullets,
  leg targets) sets `physics_interpolation_mode` to OFF, and anything drawn on a unit uses
  `get_global_transform_interpolated()`, not `global_position`.
- **Distances** between units usually go from body edge to body edge (`edge_distance_to()`), where height counts as
  the gap between the two bodies: 0 on the same ground. All ranges use it, and skill and weapon areas count height
  the same way. `ground_distance_to()` ignores height, for things that are not a range.
- **Line of sight:** `BaseUnit.can_see()` is the only check: a ray to the middle of the target's body,
  blocked by terrain and obstacles, never by units. It starts in the middle of the unit, and for a ranged
  weapon at the height of its tip (`UnitWeapon.has_sight()`, side guns from their own mount), so it follows the bullets. Melee, instant shots and skills that pick single units need it;
  shells and skills with an area do not. Ask `UnitWeapon.can_reach()` or `SkillTargeting.can_reach()` (range and sight
  together), not only the range.
- **Shapes on the ground:** everything painted on the ground (ranges, skill areas, zones, threat zones, the move marker) is a
  `GroundShape`, whose shader finds the ground in the depth buffer, so it follows any terrain. Never use a flat mesh for it.
  `set_heights()` makes height count like the rule it shows. Units are left out by a stencil mark that `UnitModel.apply_team()`
  puts on their materials, so a unit or weapon material must be a `BaseMaterial3D` (or write the same stencil itself).
- **Terrains:** water and mud are `TerrainArea`s: closed `Path3D` outlines placed in a level (`water_area.tscn`, `mud_area.tscn`), each
  kind its own script. Ask `has_point()` who is inside, and override `get_effect()` to put an effect on units
  while they are inside (mud: `effect_muddy.tres`, a slow and its debuff; `BaseUnit._update_terrain()`). Only flying units (`unit.is_flying()`) cross water: in levels with a `WaterArea`, `TerrainNavigation` bakes the ground again
  when the level starts, and flying units get a navigation map of their own. So always find ways and walkable points through the unit
  (`get_route_to()`, `get_ground_below()`, or its `nav_agent.get_navigation_map()`), never through the map of the world.
- **Out of reach:** units that act by themselves don't stand around under fire from an enemy that the terrain keeps out of their reach, like a
  flying unit over water (`BaseUnit._is_out_of_reach()`): they fight somebody else, or leave its range (`_keep_away()`).
- **Physics layers:** 1 is the terrain with its obstacles, 2 the units (`BaseUnit.TERRAIN_LAYER`, `UNIT_LAYER`). Everything on
  layer 1 blocks the sight and counts as floor.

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
- The GDD's History section lists the major changes to the game's mechanics by date. Add to it only
  when a change is significant: a new or reworked mechanic, or a new unit, item or skill (by name,
  not its numbers). Skip bug fixes, balance numbers, visuals, code cleanup and test skills.
  Use the entry for that date, or copy the template at the end of the section. The "My notes" boxes
  are the user's: leave them empty and never edit them.
- `Old Notes/` is the earlier exploration. Read it for background, but don't edit it
  unless asked. If it disagrees with the code or the user, ask.
- Chosen direction: free movement, changeable skills, real time with pause on demand.
  This replaced an earlier idea of a mandatory pause every few seconds.
- The user is reorganising the vault, so ask before creating new folders in it.
- Link notes with `[[wikilinks]]`. Don't touch `.obsidian/` or `.trash/`.
- The vault is not in git. Make small edits, and never delete or overwrite a note
  without asking.
