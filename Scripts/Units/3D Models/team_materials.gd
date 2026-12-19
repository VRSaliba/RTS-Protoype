class_name TeamMaterials
extends Resource
## The materials a model wears for each team other than the player's, so every team has its
## own colors. The player's team keeps the model's own materials, except those in its list.
##
## Each list maps the name of one of the model's own materials (the name it has in Blender, for
## example "Trim_pink" or "Material.008") to the material that replaces it. Materials that are
## not in a list stay as they are. Put this resource in the model's UnitModel, under Team Colors.

## Only for items that any unit can carry: their "Weapon_trim" gets this unit's color here.
@export var player: Dictionary[String, Material]
@export var ally: Dictionary[String, Material]
@export var neutral: Dictionary[String, Material]
@export var enemy: Dictionary[String, Material]

## The replacements for `team`.
func get_replacements(team: Teams.Id) -> Dictionary[String, Material]:
	match team:
		Teams.Id.PLAYER:
			return player
		Teams.Id.ALLY:
			return ally
		Teams.Id.NEUTRAL:
			return neutral
		Teams.Id.ENEMY:
			return enemy
	return {}
