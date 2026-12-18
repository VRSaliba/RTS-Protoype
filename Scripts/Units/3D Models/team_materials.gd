class_name TeamMaterials
extends Resource
## The materials a model wears for each team other than the player's, so every team has its
## own colors. The player's team always keeps the model's own materials.
##
## Each list maps the name of one of the model's own materials (the name it has in Blender, for
## example "Trim_pink" or "Material.008") to the material that replaces it. Materials that are
## not in a list stay as they are. Put this resource in the model's UnitModel, under Team Colors.

@export var ally: Dictionary[String, Material]
@export var neutral: Dictionary[String, Material]
@export var enemy: Dictionary[String, Material]

## The replacements for `team`. Empty for the player's team.
func get_replacements(team: Teams.Id) -> Dictionary[String, Material]:
	match team:
		Teams.Id.ALLY:
			return ally
		Teams.Id.NEUTRAL:
			return neutral
		Teams.Id.ENEMY:
			return enemy
	return {}
