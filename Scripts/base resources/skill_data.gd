@tool
@abstract
class_name SkillData
extends Resource
## Base of every skill. It only holds what the player sees. The two kinds of
## skill extend it:
##   ActiveSkillData  - used on purpose (by pressing its icon), has a cooldown and a cost.
##   PassiveSkillData - always on, reacts to things that happen to the unit.
##
## Every skill is a .tres file made in the inspector. What it does is its list of
## SkillEffects, each one a .tres file of its own. See Resources/Units/Skills for samples.

## The name shown to the player.
@export var name: String
## Shown in the information of the unit. Without one, the first letters of the name are used.
@export var icon: Texture2D
## Everything about the skill, for the player to read.
@export_multiline var description: String
