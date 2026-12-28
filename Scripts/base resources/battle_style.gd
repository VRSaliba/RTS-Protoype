class_name BattleStyle
extends Resource
## How a victory condition changes who the player's units on Auto go for, on top of the rules of their
## job (see TargetingRules). A condition names its own in BattleCondition.get_player_style(), and the
## styles of several conditions add up. Units with a job about a leader or a target ignore them, and so
## do battles about holding a zone. The files are Resources/battle_style_<condition>.tres.

@export_group("Attacking")
## How much the way to an enemy counts: 1 = normal, 0.5 = units go twice as far for the same reasons.
@export_range(0.1, 2.0, 0.05) var walk_factor: float = 1.0
## For hurt enemies, on top of the job's Low Health Bonus: nothing at full health, almost all of it
## when they are about to die.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var low_health_bonus: float = 0.0

@export_group("Protecting")
## For enemies that attack a hurt teammate: nothing when that one is at full health, almost all of it
## when it is about to die.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var save_teammate_bonus: float = 0.0
## Units leave enemies further than this from all their teammates alone, unless they attack somebody of
## the team or are already in weapon range. 0 = they go anywhere.
@export_range(0.0, 50.0, 0.5, "or_greater", "suffix:m") var stay_together_range: float = 0.0
## Tanks already guard a teammate when an enemy is this close to it. 0 = only once it is attacked.
@export_range(0.0, 50.0, 0.5, "or_greater", "suffix:m") var early_guard_range: float = 0.0
