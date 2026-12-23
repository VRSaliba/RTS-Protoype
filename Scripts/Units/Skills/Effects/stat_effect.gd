@tool
class_name StatEffect
extends SkillEffect
## Changes one or more stats of a unit: a slow, weaker armor, more attack... Without a
## duration the changes last for the whole battle.

## The stats an effect can change. The names match the variables in UnitBaseStats. Skill
## files store these numbers, so only add new ones at the end. 4 belonged to a stat that is gone.
enum Stat { MELEE_ATTACK, PHYSICAL_DEFENSE, MOVEMENT_SPEED, TURN_SPEED,
		ATTACK_SPEED = 5, GUN_ATTACK, MAX_HEALTH_POINTS, MANA_REGEN, SKILL_COOLDOWN_REDUCTION,
		SKILL_POWER, MAGIC_DEFENSE, CRIT_CHANCE, CRIT_DAMAGE, ARTILLERY_ATTACK }

@export_group("Strength")
## Added to each stat first, one entry per stat. Negative numbers lower it.
## Crit chance, crit damage and attack speed are already percentages: 10 here adds 10% to them. Skill
## cooldown reduction is a fraction: 0.1 here makes cooldowns 10% shorter, and -0.1 makes them 10% longer.
@export var flat_changes: Dictionary[Stat, float]
## Then each stat goes up by this many percent, one entry per stat. Negative numbers lower
## it (-40 = 40% less). The same stat can be in both lists. Attack speed goes in the
## list above, where a negative number is a slow: -25 always takes away a quarter of the unit's
## attacks, after its bonuses, and several slows multiply.
@export var percent_changes: Dictionary[Stat, float]

## The name of a stat, for the player to read.
static func get_stat_label(stat: Stat) -> String:
	return (Stat.find_key(stat) as String).capitalize().to_lower()

## Whether the stat is a percentage itself, so a change to it reads like "+10%".
static func is_percentage(stat: Stat) -> bool:
	return stat in [Stat.CRIT_CHANCE, Stat.CRIT_DAMAGE, Stat.ATTACK_SPEED, Stat.SKILL_COOLDOWN_REDUCTION]

## A value of the stat, or a change to it, as the player reads it: skill cooldown reduction is a
## fraction, so 0.1 becomes 10 (%).
static func get_shown_value(stat: Stat, value: float) -> float:
	return value * 100.0 if stat == Stat.SKILL_COOLDOWN_REDUCTION else value

## Every stat this effect changes, each one once.
func get_changed_stats() -> Array[Stat]:
	var stats: Array[Stat] = []
	stats.assign(flat_changes.keys())
	for stat: Stat in percent_changes:
		if not stats.has(stat):
			stats.append(stat)
	return stats

# The name of a stat gives how much it changes. In both lists, the one in Flat Changes counts.
func get_description_value(value_name: String) -> Variant:
	var stat: Variant = Stat.get(value_name.to_upper())
	if stat == null:
		return super(value_name)
	return flat_changes.get(stat, percent_changes.get(stat))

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
		if total > 0.0:
			return false
		harmful = harmful or total < 0.0
	return harmful
