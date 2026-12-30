class_name Squad
extends RefCounted
## The units the player takes into the next battle, and what each roster unit carries.
## GameManager keeps one for as long as the game runs, so the choices made in Squad Setup
## stay when the player goes back to the title screen. The Save button in Squad Setup writes it to
## FILE_PATH, which is loaded when the game starts.
##
## A loadout is the unit's own UnitData copied, with the skills and items the player chose, the role
## that comes from them (see RoleRules), and the unit's level and experience.
## Battles read it like any other UnitData. A roster unit keeps its loadout while it is out
## of the squad, so putting it back brings back what it carried.

const FILE_PATH: String = "user://squad.cfg"
const ROLE_RULES: RoleRules = preload("res://Resources/role_rules.tres")

## What a unit got for a victory, for the end screen.
class ExperienceGain:
	var unit_name: String
	var amount: int
	var old_level: int
	var new_level: int

## The roster units in the squad, in the order of the level's spawn points. Each one only once.
var members: Array[UnitData] = []

## The roster unit the player picked as leader. Use get_leader(), because it may have left the
## squad since.
var picked_leader: UnitData

# Roster unit -> its loadout. Made when a unit's loadout is first needed.
var _loadouts: Dictionary[UnitData, UnitData] = {}

## What `roster_unit` carries. Change its skills and items to change the unit.
func get_loadout(roster_unit: UnitData) -> UnitData:
	if not _loadouts.has(roster_unit):
		# A shallow copy: the stats, skills and items stay the shared files, and only the
		# copy's choice of them changes.
		var loadout := roster_unit.duplicate() as UnitData
		# These hold choices of the player, so they cannot be shared with the file.
		loadout.enhancer_passives = loadout.enhancer_passives.duplicate()
		loadout.weapon_targeting = loadout.weapon_targeting.duplicate()
		_loadouts[roster_unit] = loadout
	return _loadouts[roster_unit]

func has_member(roster_unit: UnitData) -> bool:
	return members.has(roster_unit)

## Adds `roster_unit` at the end of the squad, unless it holds `max_size` units already.
func add_member(roster_unit: UnitData, max_size: int) -> void:
	if not members.has(roster_unit) and members.size() < max_size:
		members.append(roster_unit)

func remove_member(roster_unit: UnitData) -> void:
	members.erase(roster_unit)

## The unit that leads the squad: the one the player picked, or the first one when that one is not
## in the squad. Null for an empty squad.
func get_leader() -> UnitData:
	if members.has(picked_leader):
		return picked_leader
	return members.front() if not members.is_empty() else null

## Makes the squad fit a level that takes `max_size` units: units past that number leave it,
## and an empty squad gets the first units of `roster`.
func fit_to(max_size: int, roster: Array[UnitData]) -> void:
	if members.size() > max_size:
		members.resize(max_size)
	if members.is_empty():
		for roster_unit in roster:
			add_member(roster_unit, max_size)

## Gives every unit of `roster` its experience for winning a battle whose kills were worth `reward`, and returns
## what each one got. Units that fought get all of it, even if they died.
func give_experience(reward: int, optional_completed: bool, roster: Array[UnitData],
		rules: LevelingRules) -> Array[ExperienceGain]:
	var squad_amount: float = reward
	if optional_completed:
		squad_amount *= 1.0 + rules.optional_objective_bonus / 100.0
	var gains: Array[ExperienceGain] = []
	for roster_unit in roster:
		var loadout := get_loadout(roster_unit)
		var share := 1.0 if has_member(roster_unit) else rules.left_out_share / 100.0
		var gain := ExperienceGain.new()
		gain.unit_name = loadout.display_name
		gain.old_level = loadout.level
		gain.amount = roundi(squad_amount * share) if loadout.level < LevelingRules.MAX_LEVEL else 0
		rules.add_experience(loadout, gain.amount)
		gain.new_level = loadout.level
		gains.append(gain)
	return gains

## The loadouts of the squad's units, in order, for the level to spawn.
func get_battle_units() -> Array[UnitData]:
	var result: Array[UnitData] = []
	for roster_unit in members:
		result.append(get_loadout(roster_unit))
	return result

## Saves the units in the squad, its leader, and the level, experience and loadout of every unit
## of `roster`. Items and skills are saved as the paths of their files. Returns whether it worked.
func save_to_file(roster: Array[UnitData]) -> bool:
	var config := ConfigFile.new()
	config.set_value("squad", "members", members.map(_get_path))
	config.set_value("squad", "leader", _get_path(get_leader()))
	for roster_unit in roster:
		var loadout := get_loadout(roster_unit)
		var section := roster_unit.resource_path
		config.set_value(section, "level", loadout.level)
		config.set_value(section, "experience", loadout.experience)
		config.set_value(section, "active_skill", _get_path(loadout.active_skill))
		config.set_value(section, "passive_skill", _get_path(loadout.passive_skill))
		var items := {}
		for slot: ItemData.Slot in ItemData.Slot.values():
			items[slot] = _get_path(loadout.get_item(slot))
		config.set_value(section, "items", items)
		var passives := {}
		for slot in loadout.enhancer_passives:
			passives[slot] = _get_path(loadout.enhancer_passives[slot])
		config.set_value(section, "enhancer_passives", passives)
		config.set_value(section, "preferred_weapon", loadout.preferred_weapon)
		config.set_value(section, "weapon_targeting", Dictionary(loadout.weapon_targeting, TYPE_NIL, &"", null, TYPE_NIL, &"", null))
	var error := config.save(FILE_PATH)
	if error != OK:
		push_error("Could not save the squad to %s (error %d)." % [FILE_PATH, error])
	return error == OK

## Loads what save_to_file() saved, if there is a save. An item or skill that is not in the game
## any more is replaced by the one the unit starts with, and so is a skill the unit cannot equip any more.
func load_from_file(catalog: SquadCatalog) -> void:
	var config := ConfigFile.new()
	if config.load(FILE_PATH) != OK:
		return
	for path: String in config.get_value("squad", "members", []):
		var member: UnitData = _find(catalog.roster, path, null)
		if member != null and not members.has(member):
			members.append(member)
	picked_leader = _find(catalog.roster, config.get_value("squad", "leader", ""), null)
	for roster_unit in catalog.roster:
		var section := roster_unit.resource_path
		# A unit added to the game after the save.
		if not config.has_section(section):
			continue
		var loadout := get_loadout(roster_unit)
		loadout.level = clampi(config.get_value(section, "level", 1), 1, LevelingRules.MAX_LEVEL)
		loadout.experience = config.get_value(section, "experience", 0)
		loadout.active_skill = _find(catalog.active_skills, config.get_value(section, "active_skill", ""),
				roster_unit.active_skill)
		loadout.passive_skill = _find(catalog.passive_skills, config.get_value(section, "passive_skill", ""),
				roster_unit.passive_skill)
		var items: Dictionary = config.get_value(section, "items", {})
		for slot: ItemData.Slot in items:
			loadout.set_item(slot, _find(roster_unit.item_choices, items[slot], roster_unit.get_item(slot)))
		var passives: Dictionary = config.get_value(section, "enhancer_passives", {})
		loadout.enhancer_passives.clear()
		for slot: ItemData.Slot in passives:
			var passive: PassiveSkillData = _find(catalog.passive_skills, passives[slot], null)
			if passive != null:
				loadout.enhancer_passives[slot] = passive
		loadout.preferred_weapon = config.get_value(section, "preferred_weapon", loadout.preferred_weapon)
		var targeting: Dictionary = config.get_value(section, "weapon_targeting", {})
		for slot: ItemData.Slot in targeting:
			loadout.weapon_targeting[slot] = targeting[slot]
		# Skills count for the role, so without one of them it can be another one.
		loadout.role = ROLE_RULES.get_role(roster_unit, loadout)
		while _remove_locked_skills(roster_unit, loadout):
			loadout.role = ROLE_RULES.get_role(roster_unit, loadout)

# Who can equip a skill may have changed since the save. Runs after the items are loaded, because
# a skill can need a weapon or a role. Returns whether it removed any.
func _remove_locked_skills(roster_unit: UnitData, loadout: UnitData) -> bool:
	var removed := false
	if _is_locked(loadout.active_skill, roster_unit, loadout):
		loadout.active_skill = roster_unit.active_skill
		removed = true
	if _is_locked(loadout.passive_skill, roster_unit, loadout):
		loadout.passive_skill = roster_unit.passive_skill
		removed = true
	for slot: ItemData.Slot in loadout.enhancer_passives.keys():
		if _is_locked(loadout.enhancer_passives[slot], roster_unit, loadout):
			loadout.enhancer_passives.erase(slot)
			removed = true
	return removed

# The skills a unit starts with are always fine.
func _is_locked(skill: SkillData, roster_unit: UnitData, loadout: UnitData) -> bool:
	if skill == null or skill == roster_unit.active_skill or skill == roster_unit.passive_skill:
		return false
	return not roster_unit.can_equip_skill(skill, loadout) \
			or loadout.get_missing_requirements(skill.required_level, skill.required_stats) != ""

## Goes back to a new game: every unit at level 1 with its starting loadout, and no save.
func reset() -> void:
	members.clear()
	picked_leader = null
	_loadouts.clear()
	if FileAccess.file_exists(FILE_PATH):
		var error := DirAccess.remove_absolute(FILE_PATH)
		if error != OK:
			push_error("Could not delete %s (error %d)." % [FILE_PATH, error])

# An empty path is a place with nothing in it.
func _get_path(resource: Resource) -> String:
	return resource.resource_path if resource else ""

# The one of `choices` saved as `path`, or `starting` when it is not there.
func _find(choices: Array, path: String, starting: Resource) -> Resource:
	if path.is_empty():
		return null
	for choice: Resource in choices:
		if choice != null and choice.resource_path == path:
			return choice
	return starting
