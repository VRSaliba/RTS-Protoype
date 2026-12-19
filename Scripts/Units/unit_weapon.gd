class_name UnitWeapon
extends RefCounted
## One weapon a unit carries, during a battle: its cooldown, and the hits of the attack that
## is landing. BaseUnit makes one for every weapon in its UnitData. Each weapon works on its
## own, so the unit can attack with several at the same time.
##
## The main weapon attacks the unit's target, and the unit walks to where it can. The others
## pick their own targets: guns and artillery fire at any hostile unit in range, whatever the
## unit is doing, like a turret. A melee weapon is used while the unit is in a fight.

## The animation of the model for an attack with a weapon of each slot. Without it, a gun or
## artillery weapon fires at once.
const ANIMATION_STATES: Dictionary[ItemData.Slot, StringName] = {
	ItemData.Slot.MELEE: &"attack",
	ItemData.Slot.GUN: &"gun_attack",
	ItemData.Slot.ARTILLERY: &"artillery_attack",
}
## The unit's stat that a weapon of each slot uses.
const ATTACK_STATS: Dictionary[ItemData.Slot, UnitBaseStats.AttackStat] = {
	ItemData.Slot.MELEE: UnitBaseStats.AttackStat.MELEE,
	ItemData.Slot.GUN: UnitBaseStats.AttackStat.GUN,
	ItemData.Slot.ARTILLERY: UnitBaseStats.AttackStat.ARTILLERY,
}
## The attack cooldown reduction stat cannot take away more than this part of a cooldown.
const MAX_COOLDOWN_REDUCTION: float = 0.9
## Seconds between two searches for a target, for weapons that are not the main one.
const SEARCH_INTERVAL: float = 0.2

var item: ItemData
var cooldown_left: float = 0.0

var _unit: BaseUnit
# Who the weapon attacks when it picks its own target.
var _targeting: ActiveSkillData.AutoTargetOrder
# The attack that is landing: who it hits, how many hits are left and the time to the next.
var _target: BaseUnit
var _hits_left: int = 0
var _hit_timer: float = 0.0
# Spread out, so that all units do not search on the same frame.
var _search_timer: float = randf() * SEARCH_INTERVAL

func _init(unit: BaseUnit, weapon_item: ItemData, targeting: ActiveSkillData.AutoTargetOrder) -> void:
	_unit = unit
	item = weapon_item
	_targeting = targeting

func is_melee() -> bool:
	return item.slot == ItemData.Slot.MELEE

func get_animation_state() -> StringName:
	return ANIMATION_STATES[item.slot]

## Whether the weapon can start an attack.
func is_ready() -> bool:
	return cooldown_left <= 0.0 and not is_landing()

## Whether an attack still has hits left to land.
func is_landing() -> bool:
	return _hits_left > 0

func is_in_range(target: BaseUnit) -> bool:
	var distance := _unit.edge_distance_to(target)
	return distance >= item.min_range and distance <= item.max_range

## Counts the time. Only call it while the battle is not paused.
func update(delta: float) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)
	_search_timer -= delta
	_hit_timer -= delta
	if is_landing() and _hit_timer <= 0.0:
		_land_hit()

## The moment an attack lands: deals the first hit and starts the cooldown, which counts from
## the last one.
func land_attack(target: BaseUnit) -> void:
	_target = target
	_hits_left = item.hits
	_hit_timer = 0.0
	cooldown_left = get_cooldown() + _get_hit_interval() * (item.hits - 1)
	_land_hit()

## The hits that have not landed yet are lost.
func cancel() -> void:
	_hits_left = 0

## Seconds between two attacks, after the unit's attack cooldown reduction.
func get_cooldown() -> float:
	var reduction := clampf(_unit.base_stats.attack_cooldown_reduction, 0.0, MAX_COOLDOWN_REDUCTION)
	return maxf(item.cooldown * (1.0 - reduction), 0.01)

## The best hostile unit in range for a weapon that is not the main one. Null when there is
## none, or when it is not time to search yet.
func find_target() -> BaseUnit:
	if _search_timer > 0.0:
		return null
	_search_timer = SEARCH_INTERVAL
	var order := _targeting
	if order == ActiveSkillData.AutoTargetOrder.CURRENT_TARGET:
		if BaseUnit.is_alive(_unit.attack_target) and is_in_range(_unit.attack_target):
			return _unit.attack_target
		order = ActiveSkillData.AutoTargetOrder.CLOSEST
	var best: BaseUnit = null
	for candidate in _unit.get_hostile_units():
		if is_in_range(candidate) \
				and (best == null or SkillTargeting.comes_first(_unit, candidate, best, order)):
			best = candidate
	return best

func _get_hit_interval() -> float:
	return item.hit_interval / _unit.get_attack_speed()

func _land_hit() -> void:
	if not BaseUnit.is_alive(_target):
		cancel()
		return
	_hits_left -= 1
	_hit_timer += _get_hit_interval()
	var amount := _unit.base_stats.get_attack(ATTACK_STATS[item.slot]) * item.damage_multiplier \
			/ float(item.hits)
	if is_melee():
		_hit(_target, amount)
	elif item.shot == ItemData.Shot.SHELL:
		_fire_shell(amount)
	else:
		if _unit.gun_effects:
			_unit.gun_effects.shoot(_target.global_position, item.slot, item.shot_speed)
		if item.area_of_effect:
			_hit_area(_unit.get_ground_below(_target.global_position),
					_target.global_position - _unit.global_position, amount)
		else:
			_hit(_target, amount)

# Launches a shell at the spot where the target stands now. The damage comes when it lands.
func _fire_shell(amount: float) -> void:
	var shell := item.shell_scene.instantiate() as WeaponShell if item.shell_scene else null
	if shell == null:
		push_warning("The weapon '%s' needs a Shell Scene with the WeaponShell script on its root." % item.name)
		return
	var start := _unit.global_position
	var has_muzzle: bool = _unit.gun_effects != null and _unit.gun_effects.has_muzzle(item.slot)
	if has_muzzle:
		start = _unit.gun_effects.next_muzzle(item.slot)
	# Added to the level, so it keeps flying when this unit moves or dies.
	_unit.get_parent().add_child(shell)
	shell.launch(self, _target, start, _unit.get_ground_below(_target.global_position), amount)
	if has_muzzle:
		_unit.gun_effects.flash(start, shell.get_velocity())

## A shell hits the ground at `point` after flying in `direction`: damages everyone in its area,
## or just `target` if it is still standing there.
func land_shell(target: BaseUnit, point: Vector3, direction: Vector3, amount: float) -> void:
	# The shooter died long enough ago to be gone from the scene: nobody is left to deal damage.
	if not is_instance_valid(_unit):
		return
	if item.area_of_effect:
		_hit_area(point, direction, amount)
	elif BaseUnit.is_alive(target) and _is_standing_on(target, point):
		_hit(target, amount)

# Damages every unit in the weapon's area around `point`, and shows its effect there.
func _hit_area(point: Vector3, direction: Vector3, amount: float) -> void:
	var flat_direction := SkillTargeting.area_direction(Vector3.ZERO, direction, Vector3.FORWARD)
	for victim in SkillTargeting.units_in_weapon_area(item, _unit, point, flat_direction):
		_hit(victim, amount)
	if item.impact_visual:
		# A cone or rectangle starts at the point, so its effect goes in the middle of it.
		var is_circle: bool = item.area_shape == ActiveSkillData.AreaShape.CIRCLE
		var radius := item.area_radius if is_circle else item.area_length / 2.0
		if not is_circle:
			point += Vector3(flat_direction.x, 0.0, flat_direction.y) * radius
		SkillVisual.spawn(item.impact_visual, _unit.get_parent(), point, radius)

static func _is_standing_on(unit: BaseUnit, point: Vector3) -> bool:
	var offset := unit.global_position - point
	return Vector2(offset.x, offset.z).length() <= unit.get_body_radius()

func _hit(victim: BaseUnit, amount: float) -> void:
	_unit.hit_unit(victim, amount, item.physical_percent / 100.0)
