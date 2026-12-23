class_name LevelingRules
extends Resource
## How units level up: the experience each level needs, and who gets how much for a victory.
## Edit Resources/leveling_rules.tres to change it. What each stat gains per level is in the
## unit's own UnitBaseStats.

const MAX_LEVEL: int = 50

@export_group("Experience Needed")
## Experience to go from level 1 to level 2. Every next level needs:
## (what the level before needed + Flat Increase) x Multiplier.
@export_range(1, 1000, 1, "or_greater") var first_level: int = 100
@export_range(0, 1000, 1, "or_greater") var flat_increase: int = 20
@export_range(1.0, 2.0, 0.01, "or_greater") var multiplier: float = 1.1

@export_group("Rewards")
## Added to the level's Experience Reward when its optional objective was completed.
@export_range(0.0, 200.0, 1.0, "or_greater", "suffix:%") var optional_objective_bonus: float = 50.0
## How much of the squad's experience the units left out of the battle get.
@export_range(0.0, 100.0, 1.0, "suffix:%") var left_out_share: float = 75.0

## The experience a unit of `level` needs to reach the next level.
func get_needed(level: int) -> int:
	var needed: float = first_level
	for i in level - 1:
		needed = (needed + flat_increase) * multiplier
	return roundi(needed)

## Gives `amount` experience to a loadout, which may go up several levels. At the maximum level
## it keeps none.
func add_experience(unit: UnitData, amount: int) -> void:
	unit.experience += amount
	while unit.level < MAX_LEVEL and unit.experience >= get_needed(unit.level):
		unit.experience -= get_needed(unit.level)
		unit.level += 1
	if unit.level >= MAX_LEVEL:
		unit.experience = 0
