class_name UnitData
extends Resource

@export var display_name: String
@export var icon: Texture2D
@export var model_scene: PackedScene
@export var base_stats: UnitBaseStats

@export_group("Skills")
## Used with the Skill button.
@export var active_skill: ActiveSkillData
## Always on.
@export var passive_skill: PassiveSkillData
