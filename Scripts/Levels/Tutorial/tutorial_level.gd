class_name TutorialLevel
extends BaseBattleLevel
## The tutorial: a training ground where the player reads about one part of the game at a time and
## tries it with a small squad. It is a normal battle without victory conditions, so everything works
## like in the other levels. The units are the ones in Test Squad, and nothing here changes the
## player's own squad.
##
## The texts are in _get_steps(). The lists of weapons, enhancers and skills are read from the
## Squad Catalog, so new ones show up by themselves.

const TUTORIAL_PANEL = preload("res://Scenes/Levels/tutorial_panel.tscn")
const AI_UNIT = preload("uid://bwx4np8cy5ppf")
## The node whose children (Marker3Ds) are the spots where the units of each stage appear.
const STAGE_SPAWNS: Dictionary[TutorialStep.Stage, String] = {
	TutorialStep.Stage.DUMMIES: "Dummy Spawns",
	TutorialStep.Stage.NEUTRALS: "Neutral Spawns",
	TutorialStep.Stage.ENEMIES: "Enemy Spawns",
}

@export_group("Tutorial")
## The items and skills that the lists show.
@export var squad_catalog: SquadCatalog
## The enemies to practice on. They should have no weapon and no skill.
@export var dummy: UnitData
## Dummies repair themselves completely when their health falls below this part of it, so they last.
@export_range(0.05, 0.95, 0.05) var dummy_repair_ratio: float = 0.4
## The neutral units to provoke.
@export var neutral: UnitData
## The enemies of the practice battle, one per spot of Enemy Spawns.
@export var enemies: Array[UnitData] = []

var _panel: TutorialPanel
var _steps: Array[TutorialStep] = []
var _step_index: int = 0
var _stage: TutorialStep.Stage = TutorialStep.Stage.EMPTY
# How the camera was when the step started.
var _start_rotation: float
var _start_zoom: float
# Whether the player selected one of their units by clicking on it, since the step started.
var _has_clicked_unit: bool = false
# The same for Tab and Shift.
var _has_cycled_unit: bool = false


func _ready() -> void:
	super()
	_panel = TUTORIAL_PANEL.instantiate()
	add_child(_panel)
	_panel.back_pressed.connect(_change_step.bind(-1))
	_panel.next_pressed.connect(_change_step.bind(1))
	_steps = _get_steps()
	_show_step()


func _process(delta: float) -> void:
	super(delta)
	_steps[_step_index].update()
	if _stage == TutorialStep.Stage.DUMMIES:
		for unit in _get_units(Teams.Id.ENEMY):
			if unit.get_health_ratio() < dummy_repair_ratio:
				unit.heal(unit.base_stats.max_health_points)


# The tutorial always starts paused, also with the "Auto start battle" setting on.
func _auto_start() -> void:
	pass


# The player gets a new squad when the last unit dies, so the tutorial can always go on.
func on_unit_died(dead_unit: BaseUnit) -> void:
	super(dead_unit)
	if _get_units(Teams.Id.PLAYER).is_empty():
		_spawn_squad()
		update_player_units_array()
		select_unit(player_units_array.current_unit())
		move_camera_to_unit(selected_unit)


func _select_unit_under_mouse() -> void:
	super()
	# A click on the ground or on somebody else leaves no player unit selected.
	if selected_player_unit:
		_has_clicked_unit = true


func _cycle_unit(step: int) -> void:
	super(step)
	_has_cycled_unit = true


func _change_step(change: int) -> void:
	_step_index += change
	if _step_index >= _steps.size():
		_step_index = _steps.size() - 1
		choose_level_pressed.emit()
		return
	_show_step()


func _show_step() -> void:
	var step := _steps[_step_index]
	_set_stage(step.stage)
	# The player gives no orders while Auto is on, and only the practice battle is about it.
	if step.stage != TutorialStep.Stage.ENEMIES:
		battle_ui.auto_button.button_pressed = false
	_start_rotation = camera_origin.rotation_degrees.y
	_start_zoom = camera_origin.camera.position.z
	_has_clicked_unit = false
	_has_cycled_unit = false
	_panel.show_step(step, _step_index, _steps.size())


# Takes the units of the last stage away and brings the ones of `stage`.
func _set_stage(stage: TutorialStep.Stage) -> void:
	if stage == _stage:
		return
	_stage = stage
	_leave_attack_mode_if_active()
	_reset_action()
	for unit: AIUnit in _get_units(Teams.Id.ENEMY) + _get_units(Teams.Id.NEUTRAL):
		unit.leave_battle()
	# Nobody holds a grudge from the last stage. This also starts the grudge time again.
	Diplomacy.reset()
	Diplomacy.paused = game_paused
	for unit in _get_units(Teams.Id.PLAYER):
		unit.heal(unit.base_stats.max_health_points)
	match stage:
		TutorialStep.Stage.DUMMIES:
			_spawn_units([dummy], Teams.Id.ENEMY)
		TutorialStep.Stage.NEUTRALS:
			_spawn_units([neutral], Teams.Id.NEUTRAL)
		TutorialStep.Stage.ENEMIES:
			_spawn_units(enemies, Teams.Id.ENEMY)
	update_target_units_array()


# Puts one unit on each spot of the stage. The list starts again when there are more spots than units.
func _spawn_units(units: Array[UnitData], team: Teams.Id) -> void:
	var spawns := get_node(STAGE_SPAWNS[_stage]).get_children()
	for i in spawns.size():
		var unit: AIUnit = AI_UNIT.instantiate()
		unit.unit_data = units[i % units.size()]
		unit.team = team
		unit.name = unit.unit_data.display_name
		unit.transform = global_transform.affine_inverse() * (spawns[i] as Node3D).global_transform
		add_unit(unit)
		if game_paused:
			unit.pause()


# --- What the tasks check -----------------------------------------------------

func _get_units(team: Teams.Id) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	result.assign(get_tree().get_nodes_in_group(Teams.group_name(team)))
	return result


func _is_selected_unit_moving() -> bool:
	return selected_player_unit != null and selected_player_unit.current_state == BaseUnit.UnitState.MOVING


func _is_choosing_attack() -> bool:
	return selected_player_unit != null \
			and selected_player_unit.combat_action_selected == PlayerUnit.ActionSelected.ATTACK


# Whether a player unit is attacking somebody with a main weapon of `slot`.
func _is_attacking_with(slot: ItemData.Slot) -> bool:
	return _get_units(Teams.Id.PLAYER).any(func(unit: BaseUnit) -> bool:
		return unit.current_state == BaseUnit.UnitState.ATTACKING and unit.main_weapon.item.slot == slot \
				and unit.main_weapon.cooldown_left > 0.0)


# Whether a weapon of `slot` that is not the main one is firing by itself.
func _is_firing_by_itself(slot: ItemData.Slot) -> bool:
	return _get_units(Teams.Id.PLAYER).any(func(unit: BaseUnit) -> bool:
		return unit.weapons.any(func(weapon: UnitWeapon) -> bool:
			return weapon != unit.main_weapon and weapon.item.slot == slot and weapon.cooldown_left > 0.0))


# Whether a player unit just used a skill of that kind.
func _has_used_skill(mode: ActiveSkillData.TargetMode) -> bool:
	return _get_units(Teams.Id.PLAYER).any(func(unit: BaseUnit) -> bool:
		return unit.skills.active_skill.target_mode == mode and unit.skills.cooldown_left > 0.0)


# --- Texts --------------------------------------------------------------------

# The name and description of each item or skill. Untyped, because they share no class.
func _list(choices: Array) -> String:
	var lines: PackedStringArray = []
	for choice: Resource in choices:
		var line := "[b]%s:[/b] %s" % [choice.name,
				choice.get_full_description() if choice is SkillData else choice.description]
		if choice is ItemData and choice.is_weapon():
			line += " %d %s per attack, each %s." % [choice.hits, "hit" if choice.hits == 1 else "hits",
					choice.describe_hit_formula(false)]
		lines.append(line)
	return "\n\n".join(lines)


func _get_steps() -> Array[TutorialStep]:
	const DUMMIES := TutorialStep.Stage.DUMMIES
	var weapons := squad_catalog.items.filter(func(item: ItemData) -> bool: return item.is_weapon())
	var enhancers := squad_catalog.items.filter(func(item: ItemData) -> bool: return not item.is_weapon())
	return [
		TutorialStep.new("Welcome", """You command a small squad in real time, and you can pause whenever you want to think and give orders.

This is a training ground. Each page explains one part of the game, and some have tasks to try. [b]Next[/b] goes on, [b]Skip[/b] leaves a task for later and [b]Back[/b] returns to the last page.

[b]Esc[/b] opens the menu, where you can leave the tutorial at any time. Nothing you do here changes your own squad."""),

		# Controls
		TutorialStep.new("Camera", """Move the camera with [b]W A S D[/b] or the [b]arrow keys[/b].

Turn it with [b]Q[/b] and [b]E[/b], or hold the [b]middle mouse button[/b] and move the mouse, which also tilts it.

Zoom with the [b]mouse wheel[/b]. The further away the camera is, the faster it moves.""")
			.with_task("Move the camera", func() -> bool:
				return Input.get_vector("left", "right", "up", "down") != Vector2.ZERO)
			.with_task("Turn the camera", func() -> bool:
				return absf(camera_origin.rotation_degrees.y - _start_rotation) > 10.0)
			.with_task("Zoom in or out", func() -> bool:
				return absf(camera_origin.camera.position.z - _start_zoom) > 1.0),
		TutorialStep.new("Selecting units", """[b]Left click[/b] a unit to select it. You can look at the units of every team, but only yours take orders. One unit is selected at a time.

[b]Tab[/b] selects your next unit and [b]Shift[/b] the previous one. The camera goes to it and follows it until you move the camera with the keys.

[b]Y[/b] makes the camera go back to the selected unit.""")
			.with_task("Press Tab to go to your next unit", func() -> bool: return _has_cycled_unit)
			.with_task("Left click another of your units", func() -> bool: return _has_clicked_unit),
		TutorialStep.new("The selected unit", """The panel at the bottom left shows everything about the selected unit.

[b]Health[/b] is the green bar, and [b]mana[/b], which pays for its skill, the blue one.

[b]Attack:[/b] there is one attack stat for each kind of weapon: melee, gun and artillery.
[b]Attack Speed:[/b] changes how often all its weapons attack. At 0% each one has its normal speed and cooldown, and at +20% it attacks 20% more often.
[b]Crit Chance[/b] and [b]Crit Damage:[/b] how often a hit is critical, and how much more it hurts.
[b]Defense:[/b] physical and magic defense reduce the damage of their kind.
[b]Skill Power:[/b] how strong its skills are.
[b]Cooldown Reduction:[/b] changes the cooldowns of its skill and its passives. With +20% they are 20% shorter, and with -20% they are 20% longer.
[b]Move Speed:[/b] how fast it walks.

The icons on the right are its skills. Hold the mouse over one to read what it does.""",
				TutorialStep.Stage.EMPTY, battle_ui.unit_info_panel),
		TutorialStep.new("Pause", """[b]Space[/b] pauses the battle and starts it again. Every battle starts paused.

While it is paused, all time stops: movement, attacks, cooldowns and effects. You can still move the camera, look at units and give orders to every unit. They carry them out when time goes on.

Pause often. It is how you control several units at once.

The [b]Speed[/b] button, next to Auto, makes the battle run twice as fast. Press it again for the normal speed.

In the settings, [b]Auto start battle[/b] makes battles start running and with Auto on. The tutorial ignores it.""")
			.with_task("Press Space to let time run", func() -> bool: return not game_paused)
			.with_task("Press Space again to pause", func() -> bool: return game_paused),
		TutorialStep.new("Moving", """[b]Right click[/b] the ground to send the selected unit there. A green circle marks the place.

Units find their own way around obstacles and other units. A unit that cannot get there stops after a moment.

A new order replaces the old one: a unit told to move forgets who it was attacking.""")
			.with_task("Right click the ground to send a unit there", _is_selected_unit_moving)
			.with_task("Let time run (Space) so it walks", func() -> bool: return not game_paused),

		# Fighting
		TutorialStep.new("Attacking", """Three training dummies are here. They are enemies, but they cannot fight, and they repair themselves.

Press the [b]Attack[/b] button. The camera goes to the closest target. Change target with [b]Tab[/b] and [b]Shift[/b], then press [b]Confirm Target[/b]. [b]Right click[/b] cancels.

The unit walks to where it can attack, and goes on until the target is destroyed. Then it looks for the next enemy by itself.""",
				DUMMIES, battle_ui.attack_button)
			.with_task("Press Attack", _is_choosing_attack)
			.with_task("Press Confirm Target", func() -> bool:
				return selected_player_unit != null \
						and selected_player_unit.current_state == BaseUnit.UnitState.ATTACKING)
			.with_task("Let time run until it attacks", func() -> bool:
				return ItemData.Slot.values().any(_is_attacking_with)),
		TutorialStep.new("Damage", """The numbers over a unit show what happens to its health:

[color=#ff9933]Orange[/color] is physical damage, reduced by [b]physical defense[/b].
[color=#bf80ff]Purple[/color] is magic damage, reduced by [b]magic defense[/b].
[color=#59ff73]Green[/color] is healing.
A bigger number with a [b]![/b] is a critical hit.
The hits of one attack with a weapon that hits several times, and damage and healing over time, add up in one number each. It goes away after 1.5 seconds without a change. The number of a weapon starts again with every attack.

An attack can deal both kinds at once. Every point of defense helps, but less than the one before: 100 defense takes away half of the damage, and 300 three quarters.

A unit that loses a lot of health at once flinches, and the attack it was about to land is lost.""", DUMMIES),

		# Weapons
		TutorialStep.new("How weapons work", """A unit has three slots, and each one can hold a weapon: [b]Melee[/b], [b]Gun[/b] and [b]Artillery[/b].

Every weapon has its own damage, range and cooldown, so a unit with several attacks with all of them. The cooldown counts from the start of an attack to the start of the next one. An attack that is interrupted before it hits can start again at once. Its damage comes from the unit's attack stat for that kind of weapon, times the weapon's own strength. Some weapons split it between several hits, and passives that react to damage react to every hit. [b]Attack speed[/b] makes every weapon attack more often, but some gain more from it than others: usually guns the most and artillery the least.

One of them is the [b]main weapon[/b]. It attacks the target you choose, and the unit walks to where it can use it. The others find their own targets.

A unit moves at half speed from the start of an attack with its main weapon until that weapon is ready again.

A unit without any weapon does not attack.""", DUMMIES),
		TutorialStep.new("Weapon ranges", """When you select one of your units or an ally, the ground around it shows where each of its weapons can hit:

[color=#ff8040]Orange[/color] is melee: a small circle around the unit.
[color=#ffffff]White[/color] is a gun: the arc it can turn in. Side guns have one area on each side.
[color=#bf73ff]Purple[/color] is artillery: a large ring all the way around.

Enemies in the empty middle of a gun or artillery area are too close to hit. At the outer edge, touching it with the body is enough. The areas move and turn with the unit, so you can see which enemies its guns will cover.

Height counts too: an enemy far above or below the unit is further away than it looks on the ground.

While you use a skill, or hold the mouse over it, they hide and the [color=#4d9fff]blue[/color] range of the skill shows instead. Enemies and neutral units do not show their ranges.""", DUMMIES)
			.with_task("Select A-Geeto, who carries all three weapons", func() -> bool:
				return BaseUnit.is_alive(selected_player_unit) and selected_player_unit.weapons.any(
						func(weapon: UnitWeapon) -> bool: return weapon.item.slot == ItemData.Slot.ARTILLERY))
			.with_task("Select Y-ite and hold the mouse over its skill", func() -> bool:
				return _range_preview.visible),
		TutorialStep.new("Melee weapons", """Melee weapons only hit what is right next to the unit. K-buto fights with its horn.

As the [b]main weapon[/b], the unit walks up to its target and takes a free spot around it. When every spot is taken, it waits close by, so do not send everybody at the same enemy.

As a [b]second weapon[/b], it hits enemies that come close while the unit is in a fight.""", DUMMIES)
			.with_task("Attack a dummy with K-buto", _is_attacking_with.bind(ItemData.Slot.MELEE)),
		TutorialStep.new("Guns", """Guns hit from a distance, at once. Y-ite fights with one.

As the [b]main weapon[/b], the gun points forward. The unit turns to its target and keeps its distance: it comes closer when the target is too far, and backs away when it is too close.

A gun needs to [b]see[/b] its target. Terrain and obstacles block the shot, but other units do not. Melee attacks and skills that pick a single unit need it too. When something is in the way, the unit walks to where it can see the target.

As a [b]second weapon[/b], there is a gun on each side of the unit. Each turns, picks its own target and fires by itself, even while the unit walks, but with half of the damage. Each only covers an arc on its own side, so where the unit faces matters.

A-Geeto carries side guns. Walk it past the dummies to see them fire.""", DUMMIES)
			.with_task("Attack a dummy with Y-ite", _is_attacking_with.bind(ItemData.Slot.GUN))
			.with_task("Move A-Geeto close to the dummies, until its side guns fire",
				_is_firing_by_itself.bind(ItemData.Slot.GUN)),
		TutorialStep.new("Artillery", """Artillery reaches the furthest, but it cannot hit anybody who is close. It stands on top of the unit and turns all the way around.

A-Geeto carries a [b]Mortar Cannon[/b] as a second weapon, so it fires by itself at whoever is in range.

Mortar shells fly in an arc and land where the target [b]stood[/b]. Units that keep moving can avoid them. The explosion hurts everybody there who is not on your side, neutral units included. They also fly over obstacles, so the cannon does not need to see its target. Neither do skills with an area.

Other artillery, like the Long Rifle, hits a single target at once, and needs to see it like a gun.""", DUMMIES)
			.with_task("Keep A-Geeto far from the dummies, until its cannon fires",
				_is_firing_by_itself.bind(ItemData.Slot.ARTILLERY)),
		TutorialStep.new("Who the other weapons attack", """In Squad Setup you choose who each weapon that is not the main one attacks: the [b]closest[/b] or [b]furthest[/b] enemy, the one with the [b]highest[/b] or [b]lowest health[/b], or the [b]same as the main weapon[/b].

They only attack enemies in their range. They leave neutral units alone, unless you order the unit to attack one.

You also choose which weapon is the main one there. The same unit with a gun or a melee weapon as its main weapon fights in a completely different way.""", DUMMIES),
		TutorialStep.new("All weapons", _list(weapons), DUMMIES),

		# Skills
		TutorialStep.new("Active skills", """Every unit has an [b]active skill[/b], which you use by pressing its icon in the panel.

It costs [b]mana[/b], which comes back over time, and then needs its [b]cooldown[/b] before you can use it again. The icon shows it.

Hold the mouse over the icon to read the skill and to see its range on the ground.

There are three kinds: the ones where you choose a unit, the ones you aim at the ground, and the ones that find their targets by themselves. Try one of each on the next pages.""",
				DUMMIES, battle_ui.skill_button),
		TutorialStep.new("Skills on a unit", """K-buto's [b]Horn Sweep[/b] needs a target.

Select K-buto and press its skill. Then choose like with an attack: [b]Tab[/b] and [b]Shift[/b] change the target, [b]Confirm Target[/b] uses the skill and [b]Right click[/b] cancels.

When the target is too far away, the unit walks to it first.""", DUMMIES, battle_ui.skill_button)
			.with_task("Use K-buto's skill on a dummy",
				_has_used_skill.bind(ActiveSkillData.TargetMode.CHOOSE_UNIT)),
		TutorialStep.new("Skills on an area", """Y-ite carries [b]Snare Field[/b] here, which you aim at the ground.

Select Y-ite and press its skill. The area follows the mouse, and the units it would hit are marked. [b]Left click[/b] uses it and [b]Right click[/b] cancels.

It is easier to aim while the battle is paused. If you let time run before you click, the aim is cancelled.""", DUMMIES, battle_ui.skill_button)
			.with_task("Use Y-ite's skill",
				_has_used_skill.bind(ActiveSkillData.TargetMode.CHOOSE_AREA)),
		TutorialStep.new("Automatic skills", """A-Geeto carries [b]Overdrive[/b] here, which needs no target. Skills like this affect the unit itself, or find who to hit or heal.

Select A-Geeto, press its skill and then [b]Confirm Target[/b].

Nothing happens when a skill would be useless, like healing somebody who is not hurt.""", DUMMIES, battle_ui.skill_button)
			.with_task("Use A-Geeto's skill",
				_has_used_skill.bind(ActiveSkillData.TargetMode.AUTO_CAST)),
		TutorialStep.new("Passive skills", """[b]Passive skills[/b] work by themselves. Some last the whole battle. Others happen when the unit deals damage, when it is damaged, or every few seconds. Some of them have a cooldown. Cooldown reduction makes it shorter too, but does not change what happens every few seconds.

Every unit has one passive skill of its own, and some items add more. They are shown apart in the panel, as [b]From items[/b]. Select Y-ite to see one.""",
				DUMMIES, battle_ui.unit_info_panel),
		TutorialStep.new("Effects", """Skills can leave effects on a unit. They are shown above the panel, green for good ones and red for bad ones, with the time they have left. Units also glow while some of them last.

Some effects stop a unit from doing things:

[b]Stun:[/b] it can do nothing.
[b]Root:[/b] it cannot walk, but still turns, attacks and uses its skill.
[b]Silence:[/b] it cannot use its active skill.
[b]Disarm:[/b] it cannot attack.
[b]Knockback:[/b] it is pushed away, and stunned meanwhile.
[b]Taunt:[/b] it has to attack the unit that taunted it.
[b]Mark:[/b] everybody on the other side goes for it.

Others change stats, or burn, poison or heal over time, 5 times per second. Some can stack.""", DUMMIES),
		TutorialStep.new("All active skills", _list(squad_catalog.active_skills), DUMMIES),
		TutorialStep.new("All passive skills", _list(squad_catalog.passive_skills), DUMMIES),

		# Teams and Auto
		TutorialStep.new("Teams and neutral units", """There can be four teams in a battle: [b]yours[/b], [b]allies[/b], who fight on your side by themselves, [b]enemies[/b] and [b]neutral[/b] units.

Neutral units leave you alone until somebody attacks them or stays too close for too long. A [b]![/b] over them warns you, and turns red. Then their whole team attacks your side. They calm down when nobody has hit anybody for %d seconds.

[b]Alt[/b] shows and hides how close you can get. There is a neutral unit at the far end of the training ground.""" % roundi(Diplomacy.calm_down_time),
				TutorialStep.Stage.NEUTRALS)
			.with_task("Press Alt until the circle around it shows", func() -> bool: return ThreatZone.zones_visible)
			.with_task("Provoke it: stand in the circle, or attack it", func() -> bool:
				return Diplomacy.is_hostile(Teams.Id.NEUTRAL, Teams.Id.PLAYER)),
		TutorialStep.new("Auto", """The [b]Auto[/b] button makes all your units fight and use their skills by themselves. They look for good targets: close, hurt, attacking them, or important to win.

While Auto is on you cannot give orders. Turn it off at any moment to take control again.

Without Auto, your units do not go after enemies until you order it, not even when they are attacked. Only their second guns and artillery fire by themselves.

Every unit has a [b]role[/b], shown in Squad Setup, which decides how it fights on Auto. In most battles the panel shows its [b]job[/b]: what it does on Auto in that battle, like guarding a teammate. It is dimmed while Auto is off.

These enemies fight back. Defeat them with Auto, with your own orders, or with both. If you lose every unit, you get a new squad.""",
				TutorialStep.Stage.ENEMIES, battle_ui.auto_button)
			.with_task("Turn Auto on", func() -> bool: return PlayerUnit.auto_mode)
			.with_task("Defeat the enemies", func() -> bool: return _get_units(Teams.Id.ENEMY).is_empty()),

		# Between battles
		TutorialStep.new("Equipment", """Each of the three slots of a unit holds one item: [b]Melee[/b], [b]Gun[/b] and [b]Artillery[/b]. A slot can also be empty.

There are two types of items. A [b]weapon[/b] is one more way to attack. An [b]enhancer[/b] takes the place of a weapon and gives one more passive skill: some have their own, and in others you choose it.

Both can change the unit's stats, for better and for worse, for as long as it carries them. So every slot is a choice between more attacks and a stronger unit.

Items change how the unit looks, so you can see what an enemy carries."""),
		TutorialStep.new("All enhancers", _list(enhancers)),
		TutorialStep.new("Squad Setup", """After you pick a level, Squad Setup lets you prepare your units:

[b]Squad:[/b] tick the units to bring. Each level takes a number of them. Some levels also ask for a leader.
[b]Skills:[/b] choose the active and the passive skill of each unit.
[b]Items:[/b] choose what goes in each slot, the main weapon, and who the others attack. The stats show what your items and passives change for the whole battle, in green or red. Changes that need something to happen first, like being hit, are not counted. Each weapon shows its [b]attacks per second[/b], with the attack speed of the unit.

Not everything fits every unit. A unit can only carry some of the items. Skills can depend on its role (Tank, Fighter, Assassin, Disrupter, Support, Gunner or Bombardier), on whether it walks or flies, and on the weapons it carries. Some only belong to one unit. Items and skills can also need a level or a stat.

The role follows how you set the unit up: other enhancers, skills or another kind of main weapon can change it. You are asked first when that would unequip a skill.

[b]Save[/b] keeps your squad for the next time you open the game."""),
		TutorialStep.new("Levels and experience", """Every enemy and neutral unit that dies is worth experience, more the higher its level. Your units get it when you win, also the ones you left out, who get less. Losing gives nothing.

Units go up to level %d. Each level raises their stats, by different amounts for each unit, and unlocks some items and skills.

Save in Squad Setup to keep the levels too.""" % LevelingRules.MAX_LEVEL),
		TutorialStep.new("Winning and losing", """The top right corner shows the time and what you have to do. Every level has one main objective:

[b]Destroy all enemies.[/b]
[b]Destroy a target:[/b] an arrow marks it. In some levels it tries to escape.
[b]Secure a zone:[/b] have more units than the enemy in the circle. The more you are ahead, the faster it goes.

Some levels can also be lost in other ways: when the time runs out, when your leader dies, or when enemies reach or hold a zone. Losing all your units is always a defeat.

An [b]optional objective[/b] gives more experience.

[b]Enemies wait[/b] in groups until you come close or hit one of them. Then the other groups come for you too, one after the other, the closest ones first. In some battles they come for you by themselves. Press Alt to see how close you can get.

[b]Reinforcements[/b] can join either side. A countdown shows when and where. Press it to look at the place.""",
				TutorialStep.Stage.EMPTY, battle_ui.objectives_list),
		TutorialStep.new("You are ready", """That is everything. A few last tips:

Pause when something changes, and give every unit an order.
Keep guns and artillery away from the enemy, with somebody strong in front of them.
Use stuns and pushes to stop enemies when they are about to use a skill.
Change skills and items before you try a hard level again.

You can come back to the tutorial from the title screen at any time."""),
	]
