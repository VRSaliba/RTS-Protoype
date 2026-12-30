class_name UnitTypes
## The two categories every unit belongs to: its role and how it moves. A UnitData has one of
## each, and every skill lists which of them can equip it (see SkillData). The order matters:
## the check boxes in SkillData follow it, and .tres files save the numbers. Add new values at
## the end, here and in SkillData.

enum Role { TANK, FIGHTER, ASSASSIN, DISRUPTER, SUPPORT, GUNNER, BOMBARDIER }
enum Movement { GROUND, FLYING }

## What each role does by default while it acts by itself (see ObjectiveTactics), for the player to read.
const ROLE_DESCRIPTIONS: Dictionary[Role, String] = {
	Role.TANK: "On Auto, it protects the teammate in danger that needs it most.",
	Role.FIGHTER: "On Auto, it fights, and prefers the enemies its teammates attack.",
	Role.ASSASSIN: "On Auto, it goes for vulnerable enemies.",
	Role.DISRUPTER: "On Auto, it hinders the enemies that threaten its teammates most.",
	Role.SUPPORT: "On Auto, it stays close to its teammates, heals them and avoids enemies.",
	Role.GUNNER: "Deals a lot of damage with guns. On Auto, it steps away from enemies that reach it.",
	Role.BOMBARDIER: "Deals a lot of damage with artillery. On Auto, it steps away from enemies that reach it.",
}

## The role's name for the player to read, like "Tank".
static func get_role_name(role: Role) -> String:
	return Role.find_key(role).capitalize()

## The role's name and what it does, for tooltips.
static func get_role_tooltip(role: Role) -> String:
	return "%s\n%s" % [get_role_name(role), ROLE_DESCRIPTIONS[role]]
