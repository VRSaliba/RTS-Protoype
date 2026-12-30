class_name UnitWeapon
extends RefCounted
## One weapon a unit carries, during a battle: its cooldown, and the hits of the attack that
## is landing. BaseUnit makes one for every weapon in its UnitData. Each weapon works on its
## own, so the unit can attack with several at the same time.
##
## The main weapon attacks the unit's target, and the unit walks to where it can. The others
## pick their own targets: guns and artillery fire at any hostile unit in range, whatever the
## unit is doing, like a turret. A melee weapon is used while the unit is in a fight.
## They leave neutral units alone, except the one the player ordered the unit to attack.
##
## Guns and artillery that are not the main weapon turn to their target by themselves, wherever
## the body faces, and fire once they point at it. A gun is then two weapons, one on each side of
## the unit: each has its own target and half of the damage, and only shoots at its own side.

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
## Seconds between two searches for a target, for weapons that are not the main one.
const SEARCH_INTERVAL: float = 0.2
## A weapon points at its target when it is at most this far off, in radians.
const AIM_TOLERANCE: float = 0.05

var item: ItemData
## Which of the guns on the unit's sides this is.
var side: ItemData.MountSide
var cooldown_left: float = 0.0
## How many attacks have landed. The damage number of a weapon with several
## hits starts again when it changes.
var attack_count: int = 0

var _unit: BaseUnit
# Who the weapon attacks when it picks its own target.
var _targeting: ActiveSkillData.AutoTargetOrder
# Who the weapon aims at, or hits with the attack that is landing.
var _target: BaseUnit
# Where the weapon points: the angle from the front of the body, in radians. Left is positive.
var _aim_angle: float
# See _get_tip_height(). INF = not measured yet.
var _tip_height: float = INF
# The attack that is landing: how many hits are left and the time to the next.
var _hits_left: int = 0
var _hit_timer: float = 0.0
# Spread out, so that all units do not search on the same frame.
var _search_timer: float = randf() * SEARCH_INTERVAL

func _init(unit: BaseUnit, weapon_item: ItemData, weapon_side: ItemData.MountSide,
		targeting: ActiveSkillData.AutoTargetOrder) -> void:
	_unit = unit
	item = weapon_item
	side = weapon_side
	_targeting = targeting
	_aim_angle = item.get_rest_angle(side)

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

## Whether nothing blocks the way of an attack on the target: from the height of the weapon's tip to
## the middle of the target, like the bullets fly. Shells fly over everything, so they do not need to
## see it. `from` is where the middle of the unit's body would be.
func has_sight(target: BaseUnit, from: Vector3 = _unit.global_position) -> bool:
	if is_melee():
		return _unit.can_see(target, from)
	if item.shot == ItemData.Shot.SHELL:
		return true
	# A gun on a side sees from where it is mounted. That does not move when the gun turns.
	if side != ItemData.MountSide.BOTH and _unit.current_model:
		var mount := _unit.current_model.get_item_model(item.slot, side)
		if mount:
			from.x = mount.global_position.x
			from.z = mount.global_position.z
	return _unit.can_see(target, from + Vector3.UP * _get_tip_height())

## Whether the weapon can hit the target from here: it is in range, and in sight if it has to be.
func can_reach(target: BaseUnit) -> bool:
	return is_in_range(target) and has_sight(target)

## Whether the target is where the weapon can turn to. Only guns are limited (see Max Angle in
## ItemData). Touching the edge of the arc with its body is enough.
func is_in_arc(target: BaseUnit) -> bool:
	if item.slot != ItemData.Slot.GUN:
		return true
	var angle := _get_angle_to(target, _unit.global_position)
	var distance := maxf(_unit.ground_distance_to(target), 0.01)
	var body_angle := asin(minf(target.get_body_radius() / distance, 1.0))
	return absf(angle_difference(_get_nearest_aim(angle), angle)) <= body_angle

## Where the weapon can turn to: the two ends of its arc, as angles from the front of the body in
## radians. Left is positive. Weapons that are not guns reach all the way around.
func get_arc() -> Vector2:
	if item.slot != ItemData.Slot.GUN:
		return Vector2(-PI, PI)
	var rest := item.get_rest_angle(side)
	var limit := deg_to_rad(item.max_angle)
	var arc := Vector2(rest - limit, rest + limit)
	# A gun on a side never shoots across the body.
	match side:
		ItemData.MountSide.LEFT: return arc.clampf(0.0, PI)
		ItemData.MountSide.RIGHT: return arc.clampf(-PI, 0.0)
	return arc

## Who the weapon aims at, or is hitting.
func get_target() -> BaseUnit:
	return _target

## Picks who to aim at and turns the weapon there, or back to its starting angle without a
## target. Returns whether it can fire now. Only for guns and artillery that are not the main
## weapon, and while the battle is not paused.
func aim(delta: float) -> bool:
	if not is_landing():
		if _target != null and not BaseUnit.is_alive(_target):
			# Look for the next one at once.
			_target = null
			_search_timer = 0.0
		if _search_timer <= 0.0:
			_target = find_target()
	var has_target := BaseUnit.is_alive(_target)
	var wanted := _get_aim_angle(_target) if has_target else item.get_rest_angle(side)
	var step := deg_to_rad(item.aim_speed) * delta
	if side == ItemData.MountSide.BOTH:
		_aim_angle = rotate_toward(_aim_angle, wanted, step)
	else:
		# Not the shortest way around, which could go through the body.
		_aim_angle = move_toward(_aim_angle, wanted, step)
	if _unit.current_model:
		_unit.current_model.aim_item(item.slot, side, _aim_angle)
	return has_target and is_ready() and _may_attack(_target) and is_in_arc(_target) \
			and absf(angle_difference(_aim_angle, wanted)) <= AIM_TOLERANCE and can_reach(_target)

## Counts the time. Only call it while the battle is not paused.
func update(delta: float) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)
	_search_timer -= delta
	_hit_timer -= delta
	if is_landing() and _hit_timer <= 0.0:
		_land_hit()

## An attack starts, and with it the cooldown: the swing before the first hit is part of it.
func start_cooldown() -> void:
	cooldown_left = get_cooldown()

## The attack was cut short before its first hit, so the weapon can attack again at once.
func reset_cooldown() -> void:
	cooldown_left = 0.0

## The moment an attack lands: deals the first hit. The others follow by themselves.
func land_attack(target: BaseUnit) -> void:
	_target = target
	attack_count += 1
	_hits_left = item.hits
	_hit_timer = 0.0
	_land_hit()

## The hits that have not landed yet are lost.
func cancel() -> void:
	_hits_left = 0

## What the speed of this weapon's attacks is multiplied by right now: its share of the unit's
## attack speed (see Attack Speed Ratio in ItemData). Its animation plays at this speed, with the "hit"
## event, and its cooldown and burst are divided by it.
func get_attack_speed() -> float:
	return item.get_attack_speed_factor(_unit.base_stats.get_attack_speed_factor(),
			StatusComponent.get_slow_factor(_unit.statuses.get_stat_effects()))

## Seconds from the start of an attack to the start of the next, at the current attack speed.
func get_cooldown() -> float:
	return maxf(item.cooldown / get_attack_speed(), 0.01)

func get_damage_per_second() -> float:
	return item.get_hit_damage(_unit.base_stats.get_attack(ATTACK_STATS[item.slot]),
			side != ItemData.MountSide.BOTH) * item.hits / maxf(get_cooldown(), _get_hit_interval() * (item.hits - 1))

## The best unit in reach for a weapon that is not the main one: a hostile unit, or the neutral
## unit the player ordered an attack on. Null when there is none, or when it is not time to
## search yet. With `may_turn`, the unit can turn to its target, so it does not have to be in the arc.
func find_target(may_turn: bool = false) -> BaseUnit:
	if _search_timer > 0.0:
		return null
	_search_timer = SEARCH_INTERVAL
	var order := _targeting
	if order == ActiveSkillData.AutoTargetOrder.CURRENT_TARGET:
		if BaseUnit.is_alive(_unit.attack_target) and (may_turn or is_in_arc(_unit.attack_target)) \
				and can_reach(_unit.attack_target):
			return _unit.attack_target
		order = ActiveSkillData.AutoTargetOrder.CLOSEST
	var candidates := _unit.get_hostile_units()
	# Units never pick a target that is not hostile by themselves, so this one is an order from
	# the player. The rest of its team is left alone until it is provoked.
	if BaseUnit.is_alive(_unit.attack_target) \
			and not Diplomacy.is_hostile(_unit.team, _unit.attack_target.team):
		candidates.append(_unit.attack_target)
	var best: BaseUnit = null
	for candidate in candidates:
		if not (may_turn or is_in_arc(candidate)) or not can_reach(candidate):
			continue
		if _unit.prioritizes(candidate):
			return candidate
		if best == null or SkillTargeting.comes_first(_unit, candidate, best, order):
			best = candidate
	return best

# Whether the weapon may still attack a target it picked a moment ago. The relations between the
# teams and the player's order can change meanwhile.
func _may_attack(target: BaseUnit) -> bool:
	return target == _unit.attack_target or Diplomacy.is_hostile(_unit.team, target.team)

# How far the tip of the weapon is above the middle of the unit's body. Measured once, so that
# animations do not change what the unit can see.
func _get_tip_height() -> float:
	if is_inf(_tip_height):
		_tip_height = _unit.gun_effects.get_tip_height(_unit, item.slot, side) if _unit.gun_effects else 0.0
	return _tip_height

# The angle to `target` as seen from `from`, measured from the front of the unit's body.
func _get_angle_to(target: BaseUnit, from: Vector3) -> float:
	var offset := target.global_position - from
	return angle_difference(_unit.global_rotation.y, atan2(offset.x, offset.z))

# Where the weapon has to point to hit `target`, seen from its mount on the model.
func _get_aim_angle(target: BaseUnit) -> float:
	var item_model: Node3D = null
	if _unit.current_model:
		item_model = _unit.current_model.get_item_model(item.slot, side)
	var from := item_model.global_position if item_model else _unit.global_position
	return _get_nearest_aim(_get_angle_to(target, from))

# The closest a gun can point to `angle`: at most Max Angle away from its starting angle, and
# never across the body. Artillery stands on top of the unit and turns all the way around.
func _get_nearest_aim(angle: float) -> float:
	if item.slot != ItemData.Slot.GUN:
		return angle
	var rest := item.get_rest_angle(side)
	var arc := get_arc()
	return clampf(rest + angle_difference(rest, angle), arc.x, arc.y)

func _get_hit_interval() -> float:
	return item.hit_interval / get_attack_speed()

func _land_hit() -> void:
	if not BaseUnit.is_alive(_target):
		cancel()
		return
	# The body turned away in the middle of the attack, or something is in the way now: the hits that
	# are left are lost.
	if not is_in_arc(_target) or not has_sight(_target):
		cancel()
		return
	_hits_left -= 1
	_hit_timer += _get_hit_interval()
	var amount := item.get_hit_damage(_unit.base_stats.get_attack(ATTACK_STATS[item.slot]),
			side != ItemData.MountSide.BOTH)
	if is_melee():
		_hit(_target, amount)
	elif item.shot == ItemData.Shot.SHELL:
		_fire_shell(amount)
	else:
		if _unit.gun_effects:
			_unit.gun_effects.shoot(_target.global_position, item, side)
		if item.area_of_effect:
			_hit_area(_target.global_position,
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
	var has_muzzle: bool = _unit.gun_effects != null and _unit.gun_effects.has_muzzle(item.slot, side)
	if has_muzzle:
		start = _unit.gun_effects.next_muzzle(item.slot, side)
	# Added to the level, so it keeps flying when this unit moves or dies.
	_unit.get_parent().add_child(shell)
	var end := _target.global_position
	end.y = _unit.get_ground_height(end)
	shell.launch(self, _target, start, end, amount)
	if has_muzzle:
		_unit.gun_effects.flash(start, shell.get_velocity(), item.shot_color)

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

# Damages every unit in the weapon's area around `point`, and shows its effect on the floor there.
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
		point.y = _unit.get_ground_height(point)
		SkillVisual.spawn(item.impact_visual, _unit.get_parent(), point, radius)

static func _is_standing_on(unit: BaseUnit, point: Vector3) -> bool:
	var offset := unit.global_position - point
	return Vector2(offset.x, offset.z).length() <= unit.get_body_radius()

func _hit(victim: BaseUnit, amount: float) -> void:
	# The hits of one attack add up in one number.
	_unit.hit_unit(victim, amount, item.physical_percent / 100.0, _unit.battle_stats.get_source(item), true,
			self if item.hits > 1 else null)
