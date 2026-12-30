class_name UnitBattleStats
extends RefCounted
## What one unit did in a battle, for the statistics after it. BaseUnit makes one for itself, and the
## level keeps them all, so they are still there when the unit is gone.
##
## What a unit does to others is recorded per Source: the weapon or skill it came from. Every hit,
## heal and effect carries its Source along as its `credit`. The totals are the sum of the sources.
## Damage is the health really lost and healing the health really restored.

enum Fate { SURVIVED, DIED, ESCAPED }

## What one weapon or skill of the unit did.
class Source:
	## The ItemData or SkillData.
	var resource: Resource
	var physical_damage: float = 0.0
	var magic_damage: float = 0.0
	## The ticks of damage over time are not hits.
	var hits: int = 0
	var crits: int = 0
	var biggest_hit: float = 0.0
	var healing: float = 0.0
	var kills: int = 0
	## Seconds of crowd control put on others, by its name ("Stun", "Root"...).
	var control: Dictionary[String, float] = {}
	## Seconds of lowered stats put on others (a slow, weaker armor...). Several at once from here count once.
	var debuff_time: float = 0.0

	# Weak, because the unit's stats hold this source.
	var _unit_stats: WeakRef

	func _init(unit_stats: UnitBattleStats, from: Resource) -> void:
		_unit_stats = weakref(unit_stats)
		resource = from

	## The stats of the unit this source belongs to. Null once the battle is gone.
	func get_unit_stats() -> UnitBattleStats:
		return _unit_stats.get_ref()

	func get_damage() -> float:
		return physical_damage + magic_damage

	func get_control_time() -> float:
		var total := 0.0
		for time: float in control.values():
			total += time
		return total

	func has_done_something() -> bool:
		return hits > 0 or get_damage() > 0.0 or healing > 0.0 or not control.is_empty() \
				or debuff_time > 0.0

	func add_hit(health_lost: float, is_crit: bool) -> void:
		if not _is_recording():
			return
		hits += 1
		if is_crit:
			crits += 1
		biggest_hit = maxf(biggest_hit, health_lost)

	func add_healing(amount: float) -> void:
		if _is_recording():
			healing += amount

	func _is_recording() -> bool:
		var stats := get_unit_stats()
		return stats != null and stats.is_recording


var unit_name: String
var icon: Texture2D
var level: int
var team: Teams.Id
var role: UnitTypes.Role
## Turned off when the battle is decided: nothing after that counts.
var is_recording: bool = true

var fate: Fate = Fate.SURVIVED
## When the unit joined the battle, in seconds since it started: 0, except for reinforcements. The level sets it.
var joined_at: float = 0.0
## When the unit died or escaped, in seconds since the battle started. The level sets it.
var left_at: float = 0.0

var physical_taken: float = 0.0
var magic_taken: float = 0.0
## The damage that the unit's defenses took off the hits.
var physical_blocked: float = 0.0
var magic_blocked: float = 0.0
var healing_received: float = 0.0
## Seconds other units had this one as a target, added up: 3 of them for 10 s are 30 s.
var targeted_time: float = 0.0
var assists: int = 0
## How many times the unit used its active skill.
var skill_uses: int = 0

var _sources: Dictionary[Resource, Source] = {}
# The last source that damaged the unit: the one that kills it, if it dies.
var _last_attacker: Source
# The sources that damaged or controlled this unit -> when they last did, in its battle time. Sources and
# not units: two units that fought would keep each other in memory forever.
var _attackers: Dictionary[Source, float] = {}


func _init(unit: BaseUnit) -> void:
	unit_name = unit.unit_data.display_name
	icon = unit.unit_data.icon
	level = unit.level
	team = unit.team
	role = unit.unit_data.role


## The record of one of the unit's weapons (an ItemData) or skills (a SkillData).
func get_source(resource: Resource) -> Source:
	if not _sources.has(resource):
		_sources[resource] = Source.new(self, resource)
	return _sources[resource]


func get_sources() -> Array[Source]:
	return _sources.values()


## The sum of a value of all sources, by its name ("hits", "physical_damage"...).
func get_total(value_name: StringName) -> float:
	var total := 0.0
	for source: Source in _sources.values():
		total += source.get(value_name)
	return total


## All the damage the unit dealt, physical and magic.
func get_damage() -> float:
	return get_total("physical_damage") + get_total("magic_damage")


## How long the unit was alive in a battle of `battle_time` seconds. Escaping is not dying.
func get_time_alive(battle_time: float) -> float:
	return (left_at if fate == Fate.DIED else battle_time) - joined_at


func get_control_time() -> float:
	var total := 0.0
	for source: Source in _sources.values():
		total += source.get_control_time()
	return total


## Seconds of crowd control put on others, by its name.
func get_control_by_name() -> Dictionary[String, float]:
	var result: Dictionary[String, float] = {}
	for source: Source in _sources.values():
		for control_name in source.control:
			result[control_name] = result.get(control_name, 0.0) + source.control[control_name]
	return result


func get_biggest_hit() -> float:
	var biggest := 0.0
	for source: Source in _sources.values():
		biggest = maxf(biggest, source.biggest_hit)
	return biggest


## The unit lost health: `health_lost` is its physical (x) and magic (y) part. `blocked` is what its
## defenses took off, and `time` its battle time. `credit` is null for damage nobody caused.
func add_damage_taken(health_lost: Vector2, blocked: Vector2, credit: Source, time: float) -> void:
	if not is_recording:
		return
	physical_taken += health_lost.x
	magic_taken += health_lost.y
	physical_blocked += blocked.x
	magic_blocked += blocked.y
	_last_attacker = credit
	if credit:
		credit.physical_damage += health_lost.x
		credit.magic_damage += health_lost.y
		_remember_attacker(credit, time)


## Somebody put `seconds` more of a crowd control on the unit.
func add_control_taken(control_name: String, seconds: float, credit: Source, time: float) -> void:
	if not is_recording or credit == null or credit.get_unit_stats() == self:
		return
	credit.control[control_name] = credit.control.get(control_name, 0.0) + seconds
	_remember_attacker(credit, time)


## Somebody lowered the unit's stats for `seconds` more.
func add_debuff_taken(seconds: float, credit: Source) -> void:
	if is_recording and credit != null and credit.get_unit_stats() != self:
		credit.debuff_time += seconds


func add_healing_received(amount: float, credit: Source) -> void:
	if not is_recording:
		return
	healing_received += amount
	if credit:
		credit.add_healing(amount)


func add_targeted(seconds: float) -> void:
	if is_recording:
		targeted_time += seconds


func add_skill_use() -> void:
	if is_recording:
		skill_uses += 1


## The unit died. Whoever damaged it last gets the kill. The killer's teammates that damaged or controlled
## it in the last `assist_window` seconds get an assist.
func add_death(time: float, assist_window: float) -> void:
	if not is_recording:
		return
	fate = Fate.DIED
	var killer := _last_attacker.get_unit_stats() if _last_attacker else null
	if killer == null or killer == self:
		return
	_last_attacker.kills += 1
	var helpers: Array[UnitBattleStats] = []
	for source in _attackers:
		var other := source.get_unit_stats()
		if other != null and other != killer and not helpers.has(other) \
				and time - _attackers[source] <= assist_window \
				and Diplomacy.is_allied(other.team, killer.team):
			helpers.append(other)
			other.assists += 1


func add_escape() -> void:
	if is_recording:
		fate = Fate.ESCAPED


func _remember_attacker(credit: Source, time: float) -> void:
	if credit.get_unit_stats() != self:
		_attackers[credit] = time
