@tool
class_name StatEffect
extends SkillEffect
## Changes one or more stats of a unit: a slow, weaker armor, more attack... Without a
## duration the changes last for the whole battle.

## The stats an effect can change. The names match the variables in UnitBaseStats. Skill
## files store the position in this list, so only add new ones at the end.
enum Stat { PHYSICAL_ATTACK, PHYSICAL_DEFENSE, MOVEMENT_SPEED, TURN_SPEED, ATTACK_COOLDOWN,
		ATTACK_SPEED, ATTACK_RANGE_MARGIN, MAX_HEALTH_POINTS, MANA_REGEN, SKILL_COOLDOWN_REDUCTION,
		MAGIC_ATTACK, MAGIC_DEFENSE, CRIT_CHANCE, CRIT_DAMAGE }

@export_group("Strength")
## Added to each stat first, one entry per stat. Negative numbers lower it.
## Crit chance and crit damage are already percentages: 10 here adds 10% to them.
@export var flat_changes: Dictionary[Stat, float]
## Then each stat goes up by this many percent, one entry per stat. Negative numbers lower
## it (-40 = 40% less). The same stat can be in both lists.
@export var percent_changes: Dictionary[Stat, float]

## Every stat this effect changes, each one once.
func get_changed_stats() -> Array[Stat]:
	var stats: Array[Stat] = []
	stats.assign(flat_changes.keys())
	for stat: Stat in percent_changes:
		if not stats.has(stat):
			stats.append(stat)
	return stats

# A stat change always stays on the unit: StatusComponent undoes it when its time is up.
func stays_on_unit() -> bool:
	return true

# The change is there the whole time, so there are no ticks.
func get_tick_interval() -> float:
	return 0.0

func _validate_property(property: Dictionary) -> void:
	if property.name == "tick_interval":
		property.usage = PROPERTY_USAGE_NO_EDITOR

# An effect that also improves a stat counts as helpful: more attack for less defense is
# something a unit does to itself on purpose.
func is_harmful() -> bool:
	var harmful: bool = false
	for stat in get_changed_stats():
		var total: float = flat_changes.get(stat, 0.0) + percent_changes.get(stat, 0.0)
		# A longer attack cooldown is the only higher stat that is bad for the unit.
		if stat == Stat.ATTACK_COOLDOWN:
			total = -total
		if total > 0.0:
			return false
		harmful = harmful or total < 0.0
	return harmful
