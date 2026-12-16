@tool
@abstract
class_name SkillData
extends Resource
## Base of every skill. It only holds what the player sees. The two kinds of
## skill extend it:
##   ActiveSkillData  - used on purpose (the Skill button), has a cooldown and a cost.
##   PassiveSkillData - always on, reacts to things that happen to the unit.
##
## Every skill is a .tres file made in the inspector. What it does is its list of
## SkillEffects. See Resources/Units/Skills for samples.

@export var display_name: String
@export var icon: Texture2D
@export_multiline var description: String
