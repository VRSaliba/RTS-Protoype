@tool
class_name SkillAreaDamage
extends ActiveSkillData
## EXAMPLE area skill: damages every enemy inside the area. As made, the player
## aims a circle on the ground (CHOOSE_AREA). Try the other target modes and
## shapes in the inspector: a cone in front of the caster, a circle around the
## closest enemy, the 3 closest enemies...

@export var damage_multiplier: float = 1.0

func _init() -> void:
	target_mode = TargetMode.CHOOSE_AREA
	area_shape = AreaShape.CIRCLE
	cast_range = 8.0
	affects_enemies = true

func execute(caster: BaseUnit, targets: Array[BaseUnit], _point: Vector3) -> void:
	for unit in targets:
		caster.hit_unit(unit, int(caster.base_stats.attack * damage_multiplier))
