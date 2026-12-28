class_name TargetingRules
extends Resource
## How units that act by themselves choose who to attack. Every enemy gets a score in meters, and
## the lowest one wins: how far the unit has to walk before its main weapon reaches the enemy, less
## the bonuses below. A bonus of 5 means "worth walking 5 m further for". The victory conditions can
## add to that for the player's units (see BattleStyle).
## Units with a job (see ObjectiveTactics) use Resources/targeting_rules_<job>.tres, and all the others
## use Resources/targeting_rules.tres.

@export_group("Objective Unit")
## For the unit a victory condition is about: the target to destroy, or the squad's leader. Only
## the Player and Enemy teams go for the other side's one, so only they get the bonuses of this group.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var objective_bonus: float = 15.0
## For enemies close to the objective unit: all of it right next to it, less the further away.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var near_objective_bonus: float = 5.0
## From this far away from the objective unit, edge to edge, there is no Near Objective Bonus.
@export_range(0.5, 50.0, 0.5, "or_greater", "suffix:m") var near_objective_distance: float = 10.0

@export_group("Goal Zone")
## For enemies that are close to a goal zone of their own, to escape there or to hold it: all of it at
## the zone, less the further away.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var near_goal_bonus: float = 10.0
## From this far away from the edge of that zone, there is no Near Goal Bonus.
@export_range(0.5, 100.0, 0.5, "or_greater", "suffix:m") var near_goal_distance: float = 15.0

## Instead of the bonus above, for the objective unit of the other side while it is on its way to its
## zone: all of it at the zone, less the further away.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var escape_bonus: float = 30.0
## From this far away from the edge of its zone, there is no Escape Bonus.
@export_range(0.5, 100.0, 0.5, "or_greater", "suffix:m") var escape_distance: float = 30.0

@export_group("Any Enemy")
## For enemies that are attacking the unit.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var attacker_bonus: float = 5.0
## For hurt enemies: nothing at full health, almost all of it when they are about to die.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var low_health_bonus: float = 5.0
## For the enemy the unit is already attacking, so that it does not change targets all the time.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var current_target_bonus: float = 3.0

## For enemies that a teammate is attacking, so that units finish them together.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var teammate_target_bonus: float = 0.0
## For vulnerable enemies, by the health and defenses they have left: nothing for the toughest one,
## almost all of it for one that is about to die.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var vulnerable_bonus: float = 0.0

## Only for supports: they leave enemies further than this from all their teammates alone, unless they
## attack somebody of the team or are already in weapon range.
@export_range(1.0, 50.0, 0.5, "or_greater", "suffix:m") var stay_together_range: float = 8.0

@export_group("Guards")
## Only for guards: for enemies that are attacking the guarded unit.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var guarded_attacker_bonus: float = 0.0
## Only for guards: for enemies close to the guarded unit. All of it right next to it, nothing from
## Guard Range on.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var near_guarded_bonus: float = 0.0
## Guards leave enemies further away from the guarded unit alone, unless they attack it or the guard,
## or are already in weapon range.
@export_range(1.0, 50.0, 0.5, "or_greater", "suffix:m") var guard_range: float = 10.0
## With nobody to fight, guards walk back when they are further away from the guarded unit than this.
@export_range(0.5, 20.0, 0.5, "or_greater", "suffix:m") var follow_distance: float = 4.0

@export_group("Choosing Who To Guard")
## Only for tanks without a leader or a target to guard: they protect a teammate in danger. The one
## with the lowest score wins, which is how far away it is, less these bonuses. This one is for
## vulnerable teammates, by the health and defenses they have left: nothing for the toughest one.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var ward_vulnerable_bonus: float = 0.0
## For every enemy that attacks the teammate.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var ward_attacker_bonus: float = 0.0
## For the teammate the tank already guards, so that it does not change all the time. As much counts
## against one that another tank guards.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:m") var ward_change_margin: float = 0.0
