class_name Teams
extends RefCounted
## Shared team and stance definitions. This script only holds enums and helpers,
## it is never instanced. Use it like: @export var team: Teams.Id

## The four teams that can exist in a battle.
## PLAYER:  the human controls these units.
## ALLY:    same relations as PLAYER, but the human cannot control them.
## NEUTRAL: peaceful until threatened or attacked.
## ENEMY:   the player's rival.
enum Id { PLAYER, ALLY, NEUTRAL, ENEMY }

## How one team treats another.
## HOSTILE: attacks on sight.
## NEUTRAL: ignores them.
## ALLIED:  friendly, never attacks them.
enum Stance { HOSTILE, NEUTRAL, ALLIED }

## Why a team was provoked.
## ATTACK: one of its units was hit.
## THREAT: someone stood too close to one of its units for too long.
enum Provocation { ATTACK, THREAT }

## Name of the scene-tree group every unit of this team belongs to,
## e.g. "team_player", "team_enemy".
static func group_name(team: Id) -> StringName:
	return StringName("team_" + str(Id.find_key(team)).to_lower())
