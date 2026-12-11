@tool
class_name SkillPowerStrike
extends ActiveSkillData
## EXAMPLE active skill: one hit that deals extra damage to the chosen enemy.
## As made, the player picks an enemy (CHOOSE_UNIT + Enemy).

@export var damage_multiplier: float = 2.0

func _init() -> void:
	target_mode = TargetMode.CHOOSE_UNIT
	choose_side = ChooseSide.ENEMY

func execute(caster: BaseUnit, targets: Array[BaseUnit], _point: Vector3) -> void:
	for unit in targets:
		# hit_unit applies defense, counts as aggression and triggers passives.
		caster.hit_unit(unit, int(caster.base_stats.attack * damage_multiplier))
