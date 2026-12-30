extends CharacterBody3D
class_name BaseUnit

## The physics layers from the project settings: the ground with its obstacles, and the units.
const TERRAIN_LAYER: int = 1
const UNIT_LAYER: int = 2
const COMBAT_NUMBER: PackedScene = preload("res://Scenes/Units/combat_number.tscn")
# What each job (see Job) looks for in a target.
const TARGETING_RULES: Dictionary[Job, TargetingRules] = {
	Job.NONE: preload("res://Resources/targeting_rules.tres"),
	Job.FIGHTER: preload("res://Resources/targeting_rules_fighter.tres"),
	Job.HUNTER: preload("res://Resources/targeting_rules_hunter.tres"),
	Job.GUARD: preload("res://Resources/targeting_rules_guard.tres"),
	Job.ASSASSIN: preload("res://Resources/targeting_rules_assassin.tres"),
	Job.DISRUPTER: preload("res://Resources/targeting_rules_disrupter.tres"),
	Job.SUPPORT: preload("res://Resources/targeting_rules_support.tres"),
	Job.RANGED: preload("res://Resources/targeting_rules_ranged.tres"),
}

@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var selected_mesh: MeshInstance3D = $"Selected Mesh"
@onready var health_bar: Sprite3D = $"Health Bar"
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var model_holder: Node3D = $"Model Holder"

## Everything that defines this unit: model, stats and skills.
@export var unit_data: UnitData
## The unit's level: its stats are the ones it has at level 1 plus what it gains per level (see
## Per Level in its UnitBaseStats). The player's units get theirs from the squad.
@export_range(1, LevelingRules.MAX_LEVEL) var level: int = 1
## While the unit just stands idle, it plays its look-around animation at a random
## time between these two values, in seconds. It does not change the unit's
## state, and any other action interrupts it. Set the maximum to 0 to turn it off.
@export var idle_look_min_time: float = 10.0
@export var idle_look_max_time: float = 20.0
## A unit only flinches (plays its hurt animation) when hits take away at least this part of
## its maximum health within flinch_window. 0.15 = 15%, 0 = every hit makes it flinch.
@export_range(0.0, 1.0, 0.01) var flinch_health_ratio: float = 0.15
## How far back hits still count towards a flinch, in seconds. After a flinch the count
## starts again from zero.
@export var flinch_window: float = 1.0
## If true, a flinch plays the hurt animation even mid-swing. A swing cut
## short that way never connects, so no cooldown starts and the unit can attack
## again right after the hurt animation. If false, units finish their swing first.
@export var hurt_interrupts_attack: bool = true
## How long a dead unit stays on screen after its death animation ends.
@export var corpse_linger_time: float = 1.0
## Which team this unit fights for. Who it attacks, who it protects and who it
## ignores is decided by the Diplomacy autoload, never by this script.
## Enemy is the default, so existing enemy scenes keep working untouched.
@export var team: Teams.Id = Teams.Id.ENEMY
## How far this unit looks for hostile targets when it picks a new one, in
## meters. 0 means the whole map (the old behaviour).
@export var aggro_radius: float = 0.0
## How close to the clicked spot a unit with a move order stops, in meters. It stops further
## away when another unit stands there.
@export var move_stop_distance: float = 0.15
## Walk around other units instead of into them. It uses the unit's
## NavigationAgent3D avoidance: its radius, max neighbors, neighbor distance and
## time horizon settings tune how it behaves.
@export var avoid_other_units: bool = true
## How far along its path a walking unit looks for units standing in the way, in
## meters. It walks around them. Only used with Avoid Other Units.
@export var detour_look_ahead: float = 5.0
## Free space to leave when walking around a standing unit, in meters.
@export var detour_gap: float = 0.3
## How much the unit turns toward where it is really moving while it dodges another
## unit: 0 = keeps facing its path and slides sideways, 1 = faces its real movement.
@export_range(0.0, 1.0) var dodge_turn_ratio: float = 0.5
## A unit with a move order that stays on the same spot for this many seconds gives up
## and stops. Walking around whatever blocks it is always tried first.
@export var stuck_time: float = 2.0
## The same for a unit that does move, but gets no closer to where it was sent for this
## many seconds (walking circles around a crowd, for example).
@export var no_progress_time: float = 5.0
## How close a melee unit waits while every spot around its target is taken, in meters
## between the edges of both bodies. Leave enough room for others to walk
## past the attackers.
@export var melee_wait_distance: float = 4.0

## A unit whose target is too close for its main weapon walks away until it is this much
## further than the weapon's minimum range, in meters, so it does not have to move again at once.
@export var back_away_extra: float = 0.5

## How often a unit that acts by itself looks for something to attack while it is idle, in
## seconds.
@export var scan_interval: float = 0.5

## Pushes (see push_along_ground) stop where the ground would rise or drop more than this
## in one physics step, in meters, so a pushed unit never goes up or down a cliff.
@export var push_max_step_height: float = 0.3

@export_group("Statistics")
## A unit that damaged or controlled this one gets an assist when a teammate kills it within this many
## seconds of battle time.
@export var assist_window: float = 10.0

signal damage_dealt
signal damage_taken
signal death_animation_finished

enum UnitState {IDLE, MOVING, ATTACKING, USING_SKILL, DEAD}
var current_state: UnitState = UnitState.IDLE

var selected: bool = false
var paused: bool = false

# This unit's own copy of unit_data.base_stats at its level, made in _ready().
# Change this one during play (health, speed), never the shared resource.
var base_stats: UnitBaseStats
## What the unit did in this battle, for the statistics after it.
var battle_stats: UnitBattleStats

# --- Model and animation -----------------------------------------------------
# The selection ring meshes were designed for a capsule of this radius.
const RING_BASE_RADIUS: float = 0.4
var current_model: UnitModel
var animator: ModelAnimator
var legs: ProceduralLegs  # the model's leg stepping, if it has any
var gun_effects: GunEffects  # the model's bullets and muzzle flashes, if it has any
# True while a one-shot animation (attack, hurt, special, death) is playing.
var action_playing: bool = false
# The one-shot state currently playing ("attack", "hurt", ...), or empty.
var current_action: StringName = &""
# Time this unit has spent in battle (pauses do not count), and the recent hits that count
# towards a flinch: x = when it landed, y = the health it took.
var _battle_time: float = 0.0
var _recent_hits: Array[Vector2] = []
## What the next damage or healing comes from, when its number is a running total: an effect that ticks,
## a passive that repeats or a weapon with several hits. Null = a number of its own.
## Set it right before, because take_damage() and heal() clear it.
var number_source: Object
# Time spent standing idle, and when the next look-around is due.
var _idle_time: float = 0.0
var _next_idle_look: float = 15.0

# --- Movement ----------------------------------------------------------------
var move_target: Vector3
# How far from its destination the unit stops, except for move orders (move_stop_distance):
# the NavigationAgent3D's Target Desired Distance.
var arrive_distance: float
var _path_desired_distance: float
# Points of a path that are this close are skipped, in meters.
const PATH_POINT_DISTANCE: float = 0.3
# True while the unit is going somewhere. Other units walk around it when it is not.
var is_walking: bool = false
# Finds the way around units that stand in the path.
var _detour: DetourPlanner = DetourPlanner.new(self)
# The spot around its target that this unit attacks from (melee units only).
var melee_slot: MeleeSlot = MeleeSlot.new(self)
# A unit on its way somewhere is stuck while it stays this close to one spot, in meters.
const STUCK_DISTANCE: float = 0.5
var _stuck_position: Vector3
# How long it has been stuck. Other units walk around it when this gets too long.
var stuck_seconds: float = 0.0
# The shortest way left to the destination so far, and the time since it got shorter.
var _shortest_way: float = INF
var _no_progress_seconds: float = 0.0
# True while the unit is still turning toward where it wants to go.
var is_turning: bool = false
# True from the moment the path is behind the unit until it faces that path.
var _turning_on_spot: bool = false
# Extra velocity this frame that makes the unit turn around the middle of its
# feet instead of around its own origin.
var _turn_shift: Vector3 = Vector3.ZERO
## What the movement speed is multiplied by from the start of an attack with the main weapon until its
## cooldown ends. Units with a StrafeEffect use the multiplier of that effect.
const ATTACKING_SPEED_MULTIPLIER: float = 0.5

# --- Avoiding other units ----------------------------------------------------
# Units that are moving give way to units that are standing still.
const AVOIDANCE_PRIORITY_MOVING: float = 0.5
const AVOIDANCE_PRIORITY_STANDING: float = 1.0
# A state asked to move during this physics frame.
var _moved_this_frame: bool = false
# A desired velocity was sent to the avoidance and its safe velocity is awaited.
var _avoidance_pending: bool = false
var _avoidance_turn_shift: Vector3 = Vector3.ZERO
# The direction the avoidance last moved the unit in, or zero when it is not dodging.
var _dodge_direction: Vector3 = Vector3.ZERO

# --- Attacking ---------------------------------------------------------------
var attack_target: BaseUnit
# The weapons the unit carries (made in _ready()), and the one it positions itself for. Null
# without any weapon: the unit does not attack then.
var weapons: Array[UnitWeapon] = []
var main_weapon: UnitWeapon
# The weapon of the last attack that plays an animation, and who it is for.
var _swing_weapon: UnitWeapon
var _swing_target: BaseUnit
# True between starting that animation and the moment the attack lands.
var attack_hit_pending: bool = false
# False after an attack with a melee weapon that is not the main one, until the unit is back in
# range for its main weapon. Otherwise it would stay and keep using the melee weapon.
var _may_side_swing: bool = true
# True while the unit walks away from a target that is too close for its main weapon.
var _backing_away: bool = false
# Where it walks to (Vector3.INF = there is nowhere to go), and the time until it looks again.
var _back_away_point: Vector3 = Vector3.INF
var _back_away_timer: float = 0.0
const BACK_AWAY_INTERVAL: float = 0.25
# How much further than needed it aims, in meters, so it does not slow down on the way, and
# the directions it tries, in degrees from straight away.
const BACK_AWAY_AHEAD: float = 1.5
const BACK_AWAY_ANGLES: Array[float] = [0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0]
# How many places around an enemy it looks at to get out of its range (see _keep_away()).
const KEEP_AWAY_DIRECTIONS: int = 16
# See _update_terrain().
var _terrain_effects: Array[SkillEffect] = []
# Time until a unit that acts by itself looks for a target again.
var _scan_timer: float = 0.0
## Set in battles about holding a zone. It decides where the unit goes and who it attacks while the
## unit acts by itself.
var zone_tactics: ZoneTactics
## Whether a victory condition is about this unit: the target to destroy, or the squad's leader.
## The other side prefers to attack it (see prioritizes()).
var is_objective: bool = false
## What the unit does in the battle while it acts by itself. See ObjectiveTactics, which decides it.
## NONE in battles without one.
enum Job { NONE, FIGHTER, HUNTER, GUARD, ASSASSIN, DISRUPTER, SUPPORT, RANGED }
var job: Job = Job.NONE
# What the player reads about each job. Guards also say who they guard.
const JOB_TEXTS: Dictionary[Job, String] = {
	Job.FIGHTER: "fighting",
	Job.HUNTER: "hunting the target",
	Job.GUARD: "guarding",
	Job.ASSASSIN: "hunting vulnerable enemies",
	Job.DISRUPTER: "hindering enemies",
	Job.SUPPORT: "supporting teammates",
	Job.RANGED: "fighting from a distance",
}
## The unit that a guard protects. It may be dead.
var guarded_unit: BaseUnit
## How the victory conditions want the unit to fight while it acts by itself. Set by ObjectiveTactics.
var battle_styles: Array[BattleStyle] = []
# Time until a unit that acts by itself looks for a better target during a fight.
var _fight_timer: float = 0.0
# Who the unit could not get to, which may have been freed, and until when it does not try again, in
# seconds of _battle_time.
var _given_up_target: BaseUnit
var _given_up_until: float = 0.0
const GIVE_UP_TIME: float = 3.0
# Who a taunt or a mark makes the unit go for, or null (see _update_forced_target()). It may have
# been freed.
var _forced_target: BaseUnit
var _forced_timer: float = 0.0
# How often the unit checks that, in seconds.
const FORCED_INTERVAL: float = 0.25
# Who a unit that can shoot on the move faces and shoots at (see _update_strafe()). It may have been freed.
var _strafe_target: BaseUnit
# Whether it is facing that target this frame, so walking does not turn it.
var _is_strafe_aiming: bool = false
# Counts swings so a cancelled swing's fallback timer can't affect a later one.
var swing_serial: int = 0

# --- Skills ------------------------------------------------------------------
# Skill data, cooldown and mana live in this component (made in _ready()).
var skills: SkillComponent
# Walks around an enemy to push it the right way with a skill.
var push_walk := PushWalk.new(self)
## Where the unit walks to by itself as a support, and how it steps away from enemies as a gunner or bombardier.
var support_walk := SupportWalk.new(self)
# A push has to send an enemy at least this much further from its zone, in meters, to walk around it.
const GOOD_PUSH_DISTANCE: float = 0.5
# The effects that are on this unit right now (made in _ready()).
var statuses: StatusComponent
# The unit chosen for a CHOOSE_UNIT skill.
var skill_target: BaseUnit
# The aimed point of a CHOOSE_AREA skill.
var skill_point: Vector3 = Vector3.ZERO
# Units this unit's pending skill currently marks with the selection ring.
var _skill_highlighted: Array[BaseUnit] = []
# The area of this unit's pending skill, drawn on the ground. Created when first needed.
var _area_preview: SkillAreaPreview
# How far this unit's pending skill reaches, drawn around it. Created when first needed.
var _range_preview: SkillAreaPreview
# How many pending skills (of any unit) currently mark THIS unit.
var _skill_highlight_count: int = 0
# True from the moment a skill is queued until it is completely over.
var _skill_active: bool = false
# True once the cast animation has started (the unit stands still, waiting for
# the moment the effect happens).
var _skill_casting: bool = false
var _skill_effect_done: bool = false
var _skill_anim_done: bool = false
# How long the unit has been walking to the target of its skill, and how long it does that before it
# gives up when it acts by itself, in seconds. Its target may be running away.
var _skill_walk_time: float = 0.0
const MAX_SKILL_WALK_TIME: float = 1.5
# Makes a cancelled cast's fallback timer harmless to a later cast.
var _skill_serial: int = 0
# How often a unit that uses its skill by itself looks for a good moment, in seconds.
# Push along the ground (see push_along_ground): its length, the time left and the
# starting velocity.
var _push_time: float = 0.0
var _push_left: float = 0.0
var _push_velocity: Vector3 = Vector3.ZERO
# Whether the last push was a knockback (see knock_back) and not the unit's own lunge.
var _push_is_knockback: bool = false

const AUTO_CAST_INTERVAL: float = 0.25
var _auto_cast_timer: float = 0.0
# The animation event that marks the moment a skill's effect happens.
const SKILL_CAST_EVENT: String = "cast"

func _ready() -> void:
	arrive_distance = nav_agent.target_desired_distance
	_path_desired_distance = nav_agent.path_desired_distance
	# Movement avoids other units: the avoidance result comes back through this signal.
	nav_agent.avoidance_enabled = avoid_other_units
	nav_agent.velocity_computed.connect(_on_avoidance_velocity_computed)
	damage_taken.connect(check_unit_dead)
	Diplomacy.relations_changed.connect(_on_relations_changed)
	
	if unit_data == null or unit_data.base_stats == null:
		push_error("BaseUnit '%s' needs a Unit Data with Base Stats." % name)
		set_physics_process(false)
		return
	# Every unit gets its own copy of its stats, so units never share health.
	base_stats = unit_data.base_stats.at_level(level)
	battle_stats = UnitBattleStats.new(self)
	
	# Must exist before the skills: a passive can put effects on the unit at once.
	statuses = StatusComponent.new()
	statuses.name = "StatusComponent"
	add_child(statuses)
	statuses.setup(self)
	# The stat changes of the unit's items last the whole battle.
	for item in unit_data.get_items():
		for effect in item.stat_effects:
			if effect != null:
				statuses.add(effect, 0.0)

	for slot in unit_data.get_weapon_slots():
		for side in unit_data.get_weapon_sides(slot):
			var weapon := UnitWeapon.new(self, unit_data.get_item(slot), side,
					unit_data.get_weapon_targeting(slot))
			weapons.append(weapon)
			if slot == unit_data.get_main_weapon_slot():
				main_weapon = weapon

	# Skills. This runs before the health bar below is set up, so a passive that
	# changes the unit's stats (more health, for example) is already counted.
	skills = SkillComponent.new()
	skills.name = "SkillComponent"
	add_child(skills)
	skills.setup(self)
	
	if unit_data.model_scene:
		set_model(unit_data.model_scene)
		if current_model:
			current_model.equip_items(unit_data)
	else:
		_adopt_existing_model()
	
	health_bar.progress_bar.max_value = base_stats.max_health_points
	health_bar.progress_bar.value = base_stats.current_health_points
	# A bar whose maximum is 0 would look full instead of empty.
	health_bar.mana_bar.max_value = maxf(base_stats.max_mana_points, 1.0)
	
	_next_idle_look = randf_range(idle_look_min_time, maxf(idle_look_min_time, idle_look_max_time))
	# Spread the scans out so that all units do not search on the same frame.
	_scan_timer = randf() * scan_interval
	_fight_timer = randf() * scan_interval
	add_to_group("all_units")
	add_to_group(Teams.group_name(team))

func _physics_process(delta: float) -> void:
	_update_terrain()
	health_bar.state_label.text = UnitState.find_key(current_state)
	health_bar.status_label.text = statuses.get_names()
	health_bar.mana_bar.value = base_stats.mana_points
	if not paused:
		_battle_time += delta
		_record_targets(delta)
	is_turning = false
	_moved_this_frame = false
	_update_forced_target(delta)
	if not is_target_forced():
		_update_target_scan(delta)
	_update_auto_cast(delta)
	_update_weapons(delta)
	# A lunging unit (see push_along_ground) does nothing else until the lunge ends, and a
	# stunned or knocked back one until that ends.
	_is_strafe_aiming = false
	if not _update_push(delta) and not is_stunned():
		_update_strafe()
		match current_state:
			UnitState.MOVING: state_moving()
			UnitState.ATTACKING: state_attacking()
			UnitState.USING_SKILL: state_using_skill()
	# Nobody asked to move: tell the avoidance this unit is standing still.
	if not _moved_this_frame:
		if not paused:
			is_walking = false
			_turning_on_spot = false
			_detour.reset()
			_reset_stuck_check()
		_report_standing()
	_update_idle_look(delta)
	_update_animation()

## Whether `unit` still exists and is not dead. Dead units stay in the scene during
## their death animation, so is_instance_valid() is not enough. The parameter has no
## type because passing an already freed unit to a typed one is an error.
static func is_alive(unit: Variant) -> bool:
	return is_instance_valid(unit) and unit.current_state != UnitState.DEAD

## Distance to another unit on the ground (height is ignored), center to center.
func ground_distance_to(other: BaseUnit) -> float:
	var offset := other.global_position - global_position
	offset.y = 0.0
	return offset.length()

## Distance from the edge of this unit's body to the edge of the other's. Height counts too, as the
## gap between the top of the lower one and the feet of the higher one, so it makes no difference
## between units on the same ground. `from` is where the middle of this unit's body would be.
func edge_distance_to(other: BaseUnit, from: Vector3 = global_position) -> float:
	var offset := other.global_position - from
	var ground_gap := Vector2(offset.x, offset.z).length() - get_body_radius() - other.get_body_radius()
	var height_gap := absf(offset.y) - (get_body_height() + other.get_body_height()) / 2.0
	return Vector2(maxf(ground_gap, 0.0), maxf(height_gap, 0.0)).length()

## Whether no terrain or obstacle is between `from` and the middle of the other unit's body. Other units
## do not block the sight. Weapons look from their own place (see UnitWeapon.has_sight()).
func can_see(other: BaseUnit, from: Vector3 = global_position) -> bool:
	if other == self:
		return true
	var query := PhysicsRayQueryParameters3D.create(from, other.global_position, TERRAIN_LAYER)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

## Where the middle of the unit's body would be if it stood at `point` on the ground.
func get_center_at(point: Vector3) -> Vector3:
	return Vector3(point.x, get_ground_height(point) + get_body_height() / 2.0, point.z)

## How much of its health the unit has left: 1 = full, 0 = none.
func get_health_ratio() -> float:
	return base_stats.current_health_points / base_stats.max_health_points

## Waits this many seconds of battle time (time spent paused does not count). Things
## may have changed meanwhile, so check the unit's state again after awaiting it.
func wait_battle_time(seconds: float) -> void:
	var waited: float = 0.0
	# Stops on the closest physics frame, so that several waits in a row do not drift.
	while waited + get_physics_process_delta_time() / 2.0 < seconds:
		await get_tree().physics_frame
		if not is_inside_tree():
			return
		if not paused:
			waited += get_physics_process_delta_time()

## Sends the unit to `point` on the ground. It forgets who it was attacking.
func walk_to(point: Vector3) -> void:
	if is_attack_landing():
		_interrupt_swing()
	nav_agent.target_position = point
	move_target = point
	_reset_stuck_check()
	clear_attack_target()
	change_state(UnitState.MOVING)

func clear_move_target() -> void:
	move_target = Vector3.ZERO
	change_state(UnitState.IDLE)

func set_attack_target(new_attack_target: BaseUnit) -> void:
	if not is_alive(new_attack_target):
		clear_attack_target()
		return
	# Never attack a unit this team is allied with (this includes its own team).
	if Diplomacy.is_allied(team, new_attack_target.team):
		return
	# Without a weapon the unit cannot attack.
	if main_weapon == null:
		return
	# A swing meant for another target must not land on this one.
	if is_attack_landing() and new_attack_target != attack_target:
		_interrupt_swing()
	if new_attack_target != attack_target:
		melee_slot.release()
	attack_target = new_attack_target
	change_state(UnitState.ATTACKING)

func clear_attack_target() -> void:
	attack_target = null
	change_state(UnitState.IDLE)

func change_state(new_state: UnitState) -> void:
	# A dead unit lingers during its death animation; it must never act again.
	if current_state == UnitState.DEAD:
		return
	# Any other order (move, attack...) cancels a skill that has not finished.
	if current_state == UnitState.USING_SKILL and new_state != UnitState.USING_SKILL and _skill_active:
		_reset_skill_flags()
	if new_state != UnitState.ATTACKING:
		melee_slot.release()
	current_state = new_state

func state_moving() -> void:
	if paused or not move_target:
		return
	_steer_to(_detour.get_free_spot(move_target), null, 0.0, move_stop_distance)
	if _has_arrived() or _is_stuck():
		clear_move_target()
		velocity = Vector3.ZERO
	_move_with_avoidance()

# True when the move order is done: the unit is there, or as close as it can get because
# another unit stands on that spot.
func _has_arrived() -> bool:
	if not _detour.active:
		# The end of the path: the destination, or the closest walkable point to it. It is
		# measured on the ground, because the middle of the body is always above it.
		var way_left := nav_agent.get_final_position() - global_position
		if nav_agent.is_navigation_finished() \
				or Vector2(way_left.x, way_left.z).length() <= move_stop_distance:
			return true
	if not avoid_other_units:
		return false
	var occupant := _detour.get_unit_standing_on(move_target)
	return occupant != null and edge_distance_to(occupant) <= detour_gap

# True when a move order is not going to work out: the unit has been on the same spot
# for stuck_time, or got no closer to the destination for no_progress_time.
func _is_stuck() -> bool:
	# A longer way around leads away from the destination first.
	if not _detour.long_way or _turning_on_spot:
		_no_progress_seconds += get_physics_process_delta_time()
	if _detour.way_left < _shortest_way - STUCK_DISTANCE:
		_shortest_way = _detour.way_left
		_no_progress_seconds = 0.0
	return stuck_seconds >= stuck_time or (avoid_other_units and _no_progress_seconds >= no_progress_time)

func _reset_stuck_check() -> void:
	_stuck_position = global_position
	stuck_seconds = 0.0
	_shortest_way = INF
	_no_progress_seconds = 0.0

func state_attacking() -> void:
	if not is_alive(attack_target):
		attack_best_target()
		return
	if paused:
		return
	var in_range: bool
	if _is_side_swinging():
		# Hitting somebody with a melee weapon that is not the main one: stand and face them.
		in_range = main_weapon.can_reach(attack_target)
		if is_alive(_swing_target):
			_steer_to(_swing_target.global_position, _swing_target, _swing_weapon.item.max_range)
	else:
		in_range = _walk_into_attack_range()
	if in_range or _is_side_swinging():
		velocity = Vector3.ZERO
	_move_with_avoidance()
	if in_range and main_weapon.is_in_arc(attack_target) and _can_attack_with(main_weapon):
		attack(main_weapon, attack_target)
	var is_cornered := is_rooted() or (_backing_away and _back_away_point == Vector3.INF)
	if in_range or is_cornered:
		_may_side_swing = true
	for weapon in weapons:
		if weapon != main_weapon and weapon.is_melee() and _may_side_swing and _can_attack_with(weapon):
			var target := weapon.find_target()
			if target:
				_may_side_swing = false
				attack(weapon, target)

# Sets `velocity` to walk to where the main weapon can attack the target from. True once the
# unit is there.
func _walk_into_attack_range() -> bool:
	if not main_weapon.is_melee():
		return _walk_into_firing_range()
	
	var margin := main_weapon.item.max_range
	melee_slot.update(attack_target, get_physics_process_delta_time())
	if melee_slot.reached:
		_steer_to(attack_target.global_position, attack_target, margin)
		return true
	if melee_slot.taken:
		_detour.preferred_side = melee_slot.get_detour_side()
		_steer_to(melee_slot.get_walk_position(), null, 0.0, MeleeSlot.REACHED_DISTANCE)
		_detour.preferred_side = 0
		return false
	if melee_slot.long_way:
		_steer_to(attack_target.global_position, attack_target, margin if main_weapon.has_sight(attack_target) else 0.0)
		return false
	# Every spot is taken: wait close by.
	_steer_to(attack_target.global_position, attack_target, melee_wait_distance)
	if edge_distance_to(attack_target) <= melee_wait_distance:
		velocity = Vector3.ZERO
	return false

# The same for guns and artillery: closer when the target is too far away or out of sight, further
# when it is too close.
func _walk_into_firing_range() -> bool:
	var weapon := main_weapon.item
	var distance := edge_distance_to(attack_target)
	var far_enough := minf(weapon.min_range + back_away_extra, (weapon.min_range + weapon.max_range) / 2.0)
	var has_sight := main_weapon.has_sight(attack_target)
	if is_rooted() or not has_sight:
		_backing_away = false
	elif distance < weapon.min_range:
		_backing_away = true
	elif distance >= far_enough:
		_backing_away = false
	if not _backing_away:
		_back_away_timer = 0.0
	elif _walk_away_from(attack_target, far_enough):
		return false
	_steer_to(attack_target.global_position, attack_target, weapon.max_range if has_sight else 0.0)
	if distance > weapon.max_range or not has_sight:
		# The end of the path, still out of range or sight: the target cannot be reached.
		if nav_agent.is_navigation_finished() and not _detour.active:
			velocity = Vector3.ZERO
		return false
	# With nowhere to go, the unit waits and faces a target that is too close.
	velocity = Vector3.ZERO
	return distance >= weapon.min_range

# Sets `velocity` to walk away from `target`, to about `distance` from it. False when there is
# nowhere to go.
func _walk_away_from(target: BaseUnit, distance: float) -> bool:
	_back_away_timer -= get_physics_process_delta_time()
	if _back_away_timer <= 0.0:
		_back_away_timer = BACK_AWAY_INTERVAL
		_back_away_point = find_point_away_from(target, distance)
	if _back_away_point == Vector3.INF:
		return false
	_steer_to(_back_away_point, null, 0.0, move_stop_distance)
	return true

## The first place away from `target` the unit can walk straight to, or Vector3.INF.
func find_point_away_from(target: BaseUnit, distance: float) -> Vector3:
	var away := global_position - target.global_position
	away.y = 0.0
	if away.length() < 0.01:
		away = -global_transform.basis.z
	var step := away.normalized() * (distance - edge_distance_to(target) + BACK_AWAY_AHEAD)
	for angle in BACK_AWAY_ANGLES:
		var wanted := global_position + step.rotated(Vector3.UP, deg_to_rad(angle))
		var point := get_ground_below(wanted)
		if Vector2(point.x - wanted.x, point.z - wanted.z).length() > 0.1 or not is_way_free(point):
			continue
		var route := get_route_to(point)
		var length := 0.0
		for i in range(1, route.size()):
			length += route[i - 1].distance_to(route[i])
		# A longer route goes around a wall or a ledge, maybe past the target.
		if length <= step.length() * 1.5:
			return point
	return Vector3.INF

## Whether the unit fights right next to its target, on a spot of its own (see MeleeSlot).
func fights_in_melee() -> bool:
	return main_weapon != null and main_weapon.is_melee()

## Whether the unit can shoot its main weapon while it moves and turns (see StrafeEffect).
func is_strafing() -> bool:
	return main_weapon != null and not main_weapon.is_melee() and statuses.get_strafe() != null

# Turns a strafing unit to its target and shoots, whether it is moving, attacking or idle.
func _update_strafe() -> void:
	if paused or not is_strafing() or _is_side_swinging() \
			or current_state in [UnitState.USING_SKILL, UnitState.DEAD]:
		return
	_strafe_target = _find_strafe_target()
	if _strafe_target == null:
		return
	_is_strafe_aiming = true
	var offset := _strafe_target.global_position - global_position
	_turn_toward(atan2(offset.x, offset.z))
	if main_weapon.can_reach(_strafe_target) and main_weapon.is_in_arc(_strafe_target) \
			and _can_attack_with(main_weapon):
		attack(main_weapon, _strafe_target)

# The attack target if it is in reach. Otherwise the last target, for as long as it is, or another one.
func _find_strafe_target() -> BaseUnit:
	if is_alive(attack_target) and _can_aim_at(attack_target):
		return attack_target
	var last: BaseUnit = null
	if is_alive(_strafe_target) and Diplomacy.is_hostile(team, _strafe_target.team) \
			and _can_aim_at(_strafe_target):
		last = _strafe_target
	if last and main_weapon.is_in_range(last):
		return last
	var found := main_weapon.find_target(true)
	return found if found else last

# Whether the main weapon reaches `target`, or would if it were not too close.
func _can_aim_at(target: BaseUnit) -> bool:
	return edge_distance_to(target) <= main_weapon.item.max_range and main_weapon.has_sight(target)

# Counts the time of every weapon. Guns and artillery that are not the main weapon also aim and
# fire by themselves here, whatever the unit is doing and without turning it.
func _update_weapons(delta: float) -> void:
	if paused or current_state == UnitState.DEAD:
		return
	for weapon in weapons:
		weapon.update(delta)
		if weapon == main_weapon or weapon.is_melee() or is_stunned() or is_disarmed():
			continue
		if weapon.aim(delta):
			weapon.start_cooldown()
			weapon.land_attack(weapon.get_target())

## Whether this unit decides by itself who to attack and when to use its skill. AI units
## always do, player units while Auto is on.
func _acts_by_itself() -> bool:
	return false

## Whether the unit gets its orders from the battle's ZoneTactics right now.
func follows_zone_tactics() -> bool:
	return zone_tactics != null and _acts_by_itself() and not is_target_forced()

## What the unit does while it acts by itself, for the player to read. Empty when it has no job.
func describe_job() -> String:
	if zone_tactics:
		return "fighting for the zone"
	if job == Job.GUARD:
		# Until ObjectiveTactics gives it another job, a guard whose unit died just fights.
		return "%s %s" % [JOB_TEXTS[job], guarded_unit.unit_data.display_name] if is_alive(guarded_unit) \
				else JOB_TEXTS[Job.FIGHTER]
	return JOB_TEXTS.get(job, "")

# --- Taunts and marks (see TauntEffect and MarkEffect) ---------------------------

## Whether a taunt or a mark decides who the unit goes for right now.
func is_target_forced() -> bool:
	return is_alive(_forced_target)

## Makes the unit check at once whether it was taunted.
func check_forced_target() -> void:
	_forced_timer = 0.0

# Goes for the unit that taunted this one, or else for a marked one. When it cannot get to them, or
# the effect ends, it picks a target the normal way. An attack or a skill it has started is not cut off.
func _update_forced_target(delta: float) -> void:
	if paused or current_state == UnitState.DEAD:
		return
	_forced_timer -= delta
	if _forced_timer > 0.0 or is_stunned() or is_attack_landing() or current_state == UnitState.USING_SKILL:
		return
	_forced_timer = FORCED_INTERVAL
	var old: BaseUnit = _forced_target if is_target_forced() else null
	var taunter := statuses.get_taunter()
	var marked := _find_marked_unit()
	_forced_target = null
	if taunter and _can_get_to(taunter):
		_forced_target = taunter
	elif marked and _can_get_to(marked):
		_forced_target = marked
		# The player can give other orders during a mark.
		if not _acts_by_itself() and (marked == old or current_state == UnitState.MOVING):
			return
	if _forced_target:
		if attack_target != _forced_target or current_state != UnitState.ATTACKING:
			set_attack_target(_forced_target)
		return
	if old == null or attack_target != old or current_state != UnitState.ATTACKING:
		return
	if old != taunter and old != marked:
		attack_best_target()
		return
	# The effect is still on, but something keeps the unit from getting there.
	_forced_timer = GIVE_UP_TIME
	_give_up_on(old)
	var other := find_best_target([old])
	if other:
		set_attack_target(other)

# The closest unit that somebody on this unit's side marked, at any distance.
func _find_marked_unit() -> BaseUnit:
	var closest: BaseUnit = null
	if not _follows_marks():
		return null
	for other_team in Diplomacy.teams_hostile_to(team):
		for unit in get_living_units(other_team):
			if unit.statuses.is_marked_for(team) \
					and (closest == null or ground_distance_to(unit) < ground_distance_to(closest)):
				closest = unit
	return closest

func _follows_marks() -> bool:
	return true

# Whether the main weapon can attack `target` from here or from somewhere the unit can walk to.
func _can_get_to(target: BaseUnit) -> bool:
	if main_weapon == null:
		return false
	# During a fight, a melee unit only attacks from a spot of its own, even when it is in range.
	if fights_in_melee() and target == attack_target and current_state == UnitState.ATTACKING \
			and melee_slot.is_full:
		return false
	if main_weapon.can_reach(target):
		return true
	if is_rooted():
		return false
	if target == attack_target and _is_kept_from_target():
		return false
	if fights_in_melee():
		return melee_slot.has_free_spot(target)
	var route := get_route_to(target.global_position)
	if route.is_empty():
		return false
	var end := get_center_at(route[-1])
	return edge_distance_to(target, end) <= main_weapon.item.max_range and main_weapon.has_sight(target, end)

# Whether the terrain keeps the unit from getting close enough to `target`, like a flying unit over water.
# Units that are only in the way do not count.
func _is_out_of_reach(target: BaseUnit) -> bool:
	if main_weapon == null or main_weapon.can_reach(target):
		return false
	var route := get_route_to(target.global_position)
	if route.is_empty():
		return false
	# A melee unit needs a spot of its own there (see MeleeSlot).
	var reach := main_weapon.item.max_range * (MeleeSlot.RANGE_PART if fights_in_melee() else 1.0)
	return edge_distance_to(target, get_center_at(route[-1])) > reach

# Walks out of range of the closest enemy that can hit this unit from where it cannot be reached, so that
# nobody can stay over water and shoot at units that only stand there. False when there is no need, or
# nowhere to go.
func _keep_away() -> bool:
	var threat: BaseUnit = null
	var threat_range := 0.0
	for unit in get_hostile_units():
		var unit_range := 0.0
		for weapon in unit.weapons:
			unit_range = maxf(unit_range, weapon.item.max_range)
		if edge_distance_to(unit) <= unit_range + back_away_extra and _is_out_of_reach(unit) \
				and (threat == null or edge_distance_to(unit) < edge_distance_to(threat)):
			threat = unit
			threat_range = unit_range
	if threat == null:
		return false
	# The place around the enemy that is the shortest walk away.
	var distance := threat_range + BACK_AWAY_AHEAD + get_body_radius() + threat.get_body_radius()
	var best := Vector3.INF
	var shortest := INF
	for i in KEEP_AWAY_DIRECTIONS:
		var wanted := threat.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / KEEP_AWAY_DIRECTIONS) * distance
		var route := get_route_to(get_ground_below(wanted))
		if route.is_empty() or Vector2(route[-1].x - wanted.x, route[-1].z - wanted.z).length() > 0.5 \
				or not is_spot_free(route[-1]):
			continue
		var length := 0.0
		for j in range(1, route.size()):
			length += route[j - 1].distance_to(route[j])
		if length < shortest:
			shortest = length
			best = route[-1]
	if best == Vector3.INF:
		return false
	walk_to(best)
	return true

# Idle units that act by themselves keep looking for hostile units. This also covers a
# neutral unit whose team has just been provoked, and units that were ready before the
# other team had spawned.
func _update_target_scan(delta: float) -> void:
	if paused or not _acts_by_itself() or follows_zone_tactics():
		return
	if push_walk.is_active():
		push_walk.update()
		return
	if (job == Job.SUPPORT or job == Job.RANGED) and support_walk.update():
		return
	if is_guarding():
		_update_guard(delta)
		return
	if current_state == UnitState.ATTACKING:
		_update_fight(delta)
		return
	if current_state != UnitState.IDLE:
		return
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = scan_interval
		attack_best_target()
		if job == Job.SUPPORT and current_state == UnitState.IDLE:
			support_walk.follow_team()

## Whether `unit` matters more to this unit than the others: units of the Player and Enemy teams that
## act by themselves care about the objective unit of the other side. During a taunt or a mark, only
## the unit it makes them attack does.
func prioritizes(unit: BaseUnit) -> bool:
	if is_target_forced():
		return unit == _forced_target
	return unit.is_objective and _acts_by_itself() \
			and (team == Teams.Id.PLAYER or team == Teams.Id.ENEMY) \
			and Diplomacy.is_hostile(team, unit.team)

## How good `target` is for this unit, in meters: the lower, the better (see TargetingRules).
func get_target_score(target: BaseUnit) -> float:
	var rules := TARGETING_RULES[job if _acts_by_itself() else Job.NONE]
	var score := _get_walk_distance(target)
	if _acts_by_itself():
		for style in battle_styles:
			score *= style.walk_factor
	if prioritizes(target):
		score -= rules.objective_bonus
	else:
		for unit in get_hostile_units():
			if prioritizes(unit):
				score -= rules.near_objective_bonus * _get_closeness(
						unit.edge_distance_to(target), rules.near_objective_distance)
	if prioritizes(target) and target.is_heading_for_goal():
		score -= rules.escape_bonus * _get_closeness(target.get_distance_to_goal(), rules.escape_distance)
	else:
		score -= rules.near_goal_bonus * _get_closeness(
				target.get_distance_to_goal(), rules.near_goal_distance)
	if target.is_attacking(self):
		score -= rules.attacker_bonus
	score -= rules.low_health_bonus * (1.0 - target.get_health_ratio())
	if target == attack_target:
		score -= rules.current_target_bonus
	if is_guarding():
		if target.is_attacking(guarded_unit):
			score -= rules.guarded_attacker_bonus
		score -= rules.near_guarded_bonus * _get_closeness(
				guarded_unit.edge_distance_to(target), rules.guard_range)
	if rules.teammate_target_bonus > 0.0 and get_teammates().any(
			func(unit: BaseUnit) -> bool: return unit.is_attacking(target)):
		score -= rules.teammate_target_bonus
	if rules.vulnerable_bonus > 0.0:
		score -= rules.vulnerable_bonus * target.get_vulnerability(get_hostile_units())
	if _acts_by_itself():
		for style in battle_styles:
			score -= style.low_health_bonus * (1.0 - target.get_health_ratio())
			if is_alive(target.attack_target) and target.is_attacking(target.attack_target) \
					and get_teammates().has(target.attack_target):
				score -= style.save_teammate_bonus * (1.0 - target.attack_target.get_health_ratio())
	return score

## How vulnerable the unit is compared to the toughest of `others`, by the health and defenses it has
## left: 0 = as tough as that one, almost 1 = about to die.
func get_vulnerability(others: Array[BaseUnit]) -> float:
	var toughest := 0.0
	for unit in others:
		toughest = maxf(toughest, unit.get_effective_health())
	return clampf(1.0 - get_effective_health() / toughest, 0.0, 1.0) if toughest > 0.0 else 0.0

func get_effective_health() -> float:
	return base_stats.get_effective_health(base_stats.current_health_points)

## The other living units of its team.
func get_teammates() -> Array[BaseUnit]:
	return get_living_units(team).filter(func(unit: BaseUnit) -> bool: return unit != self)

## Whether the unit is attacking `target`, or on its way to do it.
func is_attacking(target: BaseUnit) -> bool:
	return current_state == UnitState.ATTACKING and attack_target == target

# From 1 at no distance to 0 at `full_distance` or further.
func _get_closeness(distance: float, full_distance: float) -> float:
	return clampf(1.0 - distance / full_distance, 0.0, 1.0)

## How far the unit is from the edge of the zone it wants to get to, or INF without one. Another
## point than where it stands can be measured too.
func get_distance_to_goal(_from: Vector3 = global_position) -> float:
	return INF

## Whether the unit still has to get to a zone of its own.
func is_heading_for_goal() -> bool:
	var distance := get_distance_to_goal()
	return distance > 0.0 and distance < INF

## Whether the unit runs after the objective unit of the other side, which is on its way to its zone.
func is_chasing() -> bool:
	return current_state == UnitState.ATTACKING and is_alive(attack_target) \
			and attack_target.is_walking and attack_target.is_heading_for_goal() \
			and prioritizes(attack_target) and not main_weapon.can_reach(attack_target)

## Sends the unit around its target, if that one stopped on the way to its zone, to push it away from
## there with its skill (see PushWalk). Returns whether it is going.
func go_to_push_spot() -> bool:
	# Walking there clears attack_target.
	var target := attack_target
	return push_walk.try_start(
			func(enemy: BaseUnit) -> bool:
				return enemy == target and enemy.is_heading_for_goal() and not enemy.is_walking,
			func(enemy: BaseUnit, end: Vector3) -> bool:
				return enemy.get_distance_to_goal(end) >= enemy.get_distance_to_goal() + GOOD_PUSH_DISTANCE,
			func(_spot: Vector3) -> bool: return true)

## Whether the unit would fit on `spot`, also when the units on their way somewhere are there.
func is_spot_free(spot: Vector3) -> bool:
	for other: BaseUnit in get_tree().get_nodes_in_group("all_units"):
		if other == self or not is_alive(other):
			continue
		var place := other.move_target if other.current_state == UnitState.MOVING else other.global_position
		if place.distance_to(spot) < get_body_radius() + other.get_body_radius():
			return false
	return true

## Seconds of battle time since the unit joined.
func get_battle_time() -> float:
	return _battle_time

# How far the unit has to walk before its main weapon reaches `target`. For a target in range but out
# of sight, that can be all the way.
func _get_walk_distance(target: BaseUnit) -> float:
	if main_weapon == null:
		return ground_distance_to(target)
	if main_weapon.can_reach(target):
		return 0.0
	var route := get_route_to(target.global_position)
	var length := 0.0
	for i in range(1, route.size()):
		length += route[i - 1].distance_to(route[i])
	var reach := 0.0 if main_weapon.is_in_range(target) else main_weapon.item.max_range
	return maxf(length - reach - get_body_radius() - target.get_body_radius(), 0.0)

## The hostile unit with the best score that this unit can get to, leaving out the ones in
## `excluded`. The closest of equally good ones. Null when there is none.
func find_best_target(excluded: Array[BaseUnit] = []) -> BaseUnit:
	var scores: Dictionary[BaseUnit, float] = {}
	for unit in get_hostile_units():
		if not excluded.has(unit) and not _has_given_up_on(unit):
			scores[unit] = get_target_score(unit)
	var targets := scores.keys()
	targets.sort_custom(func(a: BaseUnit, b: BaseUnit) -> bool:
		if is_equal_approx(scores[a], scores[b]):
			return ground_distance_to(a) < ground_distance_to(b)
		return scores[a] < scores[b])
	for target: BaseUnit in targets:
		if _can_get_to(target):
			return target
	return null

# Who to attack when the unit decides by itself.
func _find_target() -> BaseUnit:
	var excluded: Array[BaseUnit] = []
	if is_guarding():
		excluded = get_hostile_units().filter(func(unit: BaseUnit) -> bool: return not _is_threat(unit))
	elif _stays_together():
		excluded = get_hostile_units().filter(func(unit: BaseUnit) -> bool: return not _is_near_team(unit))
	return find_best_target(excluded)

# Whether a victory condition or its job keeps the unit from chasing enemies far from its teammates.
func _stays_together() -> bool:
	return _get_stay_range() < INF and not get_teammates().is_empty()

# How far from its teammates it goes for enemies, or INF for anywhere.
func _get_stay_range() -> float:
	var stay_range := INF
	if not _acts_by_itself():
		return stay_range
	for style in battle_styles:
		if style.stay_together_range > 0.0:
			stay_range = minf(stay_range, style.stay_together_range)
	# Supports follow the others. Without anybody else to go first, they fight like them.
	if job == Job.SUPPORT and get_teammates().any(func(unit: BaseUnit) -> bool: return unit.job != Job.SUPPORT):
		stay_range = minf(stay_range, TARGETING_RULES[job].stay_together_range)
	return stay_range

# Whether a unit that stays with its team may go for `unit`: it attacks one of them, is close to a
# teammate, or can be attacked from here.
func _is_near_team(unit: BaseUnit) -> bool:
	if unit.is_attacking(self) or (main_weapon != null and main_weapon.can_reach(unit)):
		return true
	var stay_range := _get_stay_range()
	return get_teammates().any(func(teammate: BaseUnit) -> bool:
		return unit.is_attacking(teammate) or teammate.edge_distance_to(unit) <= stay_range)

# --- Guards (see ObjectiveTactics) -------------------------------------------------

## Whether the unit protects its guarded unit right now.
func is_guarding() -> bool:
	return job == Job.GUARD and _acts_by_itself() and is_alive(guarded_unit)

# Whether a guard should fight `unit`: it attacks one of them, comes close to the guarded unit, or
# the guard can attack it from here.
func _is_threat(unit: BaseUnit) -> bool:
	return unit.is_attacking(guarded_unit) or unit.is_attacking(self) \
			or guarded_unit.edge_distance_to(unit) <= TARGETING_RULES[Job.GUARD].guard_range \
			or (main_weapon != null and main_weapon.can_reach(unit))

# Fights the threats, and stays close to the guarded unit while there are none.
func _update_guard(delta: float) -> void:
	if current_state == UnitState.ATTACKING and is_alive(attack_target) and _is_threat(attack_target):
		_update_fight(delta)
		return
	_scan_timer -= delta
	if _scan_timer > 0.0 or is_attack_landing() or current_state == UnitState.USING_SKILL:
		return
	_scan_timer = scan_interval
	var target := _find_target()
	if target:
		set_attack_target(target)
	elif _keep_away():
		return
	elif edge_distance_to(guarded_unit) > TARGETING_RULES[Job.GUARD].follow_distance \
			or (current_state == UnitState.MOVING and guarded_unit.is_walking):
		walk_to(_get_guard_spot())
	elif current_state == UnitState.ATTACKING:
		clear_attack_target()

# On the unit's own side of the guarded unit, half of Follow Distance away from it. While that one
# walks, it is measured from where it will be in a second, so that the guard does not stop on the way.
func _get_guard_spot() -> Vector3:
	var center := guarded_unit.global_position
	if guarded_unit.is_walking:
		center += guarded_unit.velocity
	var direction := center.direction_to(global_position)
	var distance := guarded_unit.get_body_radius() + get_body_radius() \
			+ TARGETING_RULES[Job.GUARD].follow_distance / 2.0
	return get_ground_below(center + direction * distance + Vector3.UP)

# During a fight: changes to another target when there is a better one, or when the unit cannot get to
# its own, which it then leaves alone for a while. With something in the way it only changes to
# somebody closer.
func _update_fight(delta: float) -> void:
	_fight_timer -= delta
	if _fight_timer > 0.0 or is_attack_landing() or not is_alive(attack_target):
		return
	_fight_timer = scan_interval
	var target := _find_target()
	if target == null and _is_out_of_reach(attack_target):
		attack_best_target()
		return
	if target == null or target == attack_target:
		return
	if not _can_get_to(attack_target):
		if _is_kept_from_target() and ground_distance_to(target) >= ground_distance_to(attack_target):
			return
		_give_up_on(attack_target)
	set_attack_target(target)

# Whether something is in the way to the attack target.
func _is_kept_from_target() -> bool:
	return not main_weapon.can_reach(attack_target) and (is_way_blocked() \
			or stuck_seconds >= DetourPlanner.JAMMED_TIME \
			or (_backing_away and _back_away_point == Vector3.INF))

func _give_up_on(target: BaseUnit) -> void:
	_given_up_target = target
	_given_up_until = _battle_time + GIVE_UP_TIME

func _has_given_up_on(target: BaseUnit) -> bool:
	return target == _given_up_target and _battle_time < _given_up_until

# Sets `velocity` to walk toward `destination`, around units that stand in the way.
# When walking to a unit, `target` is that unit and `margin` how close the edges of both
# bodies have to get. Otherwise `stop_distance` is how close to the destination it stops.
func _steer_to(destination: Vector3, target: BaseUnit = null, margin: float = 0.0,
		stop_distance: float = arrive_distance) -> void:
	var goal := destination
	if target != null and edge_distance_to(target) <= margin:
		# Close enough: turn straight to it, because the path may lead around a cliff.
		_detour.reset()
		_reset_stuck_check()
		velocity = _steer(global_position.direction_to(destination), global_position.distance_to(destination))
		return
	if avoid_other_units:
		# How close to the destination the unit stops.
		var reach := stop_distance
		if target != null:
			reach = get_body_radius() + target.get_body_radius() + margin
		goal = _detour.get_goal(destination, target, reach, get_physics_process_delta_time())
	# The agent stops a little before its goal, but a detour has to be walked to the end.
	nav_agent.target_desired_distance = DetourPlanner.POINT_REACHED_DISTANCE if _detour.active else stop_distance
	# The agent also stops when it is this close to the last point of its path.
	nav_agent.path_desired_distance = minf(_path_desired_distance, stop_distance)
	nav_agent.target_position = goal
	var next_path_pos := _get_next_path_point()
	velocity = _steer(global_position.direction_to(next_path_pos), global_position.distance_to(next_path_pos))
	
	if not _turning_on_spot:
		stuck_seconds += get_physics_process_delta_time()
	if global_position.distance_to(_stuck_position) > STUCK_DISTANCE:
		_stuck_position = global_position
		stuck_seconds = 0.0
	# No way around the unit in front: wait instead of pushing against it.
	if is_alive(_detour.blocked_by) and stuck_seconds >= DetourPlanner.JAMMED_TIME \
			and edge_distance_to(_detour.blocked_by) <= detour_gap:
		velocity = Vector3.ZERO

# Where to walk next on the path. Points the unit already stands on are skipped, and so is
# the first one: it is the walkable point closest to the middle of the body, which on a
# slope is a bit uphill, and walking there would turn the unit the wrong way.
func _get_next_path_point() -> Vector3:
	var next_point := nav_agent.get_next_path_position()
	var path := nav_agent.get_current_navigation_path()
	for i in range(maxi(nav_agent.get_current_navigation_path_index(), 1), path.size()):
		next_point = path[i]
		if Vector2(next_point.x - global_position.x, next_point.z - global_position.z).length() > PATH_POINT_DISTANCE:
			break
	return next_point

## Whether the unit found no way around the units standing in its way.
func is_way_blocked() -> bool:
	return _detour.blocked_by != null

## The path to `destination`, as if no units were in the way.
func get_route_to(destination: Vector3, from: Vector3 = global_position) -> PackedVector3Array:
	return _detour.get_route_to(destination, from)

## Whether no standing unit is in the way to `destination`.
func is_way_free(destination: Vector3) -> bool:
	return _detour.is_way_free(destination)

## The walkable point straight below `point` (a position at body height), or the closest
## one when there is none.
func get_ground_below(point: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point_to_segment(nav_agent.get_navigation_map(),
			point, point + Vector3.DOWN * nav_agent.height)

## How high the floor is at `point`, which can be at body height: the middle of a unit, or a
## unit under the mouse. For things drawn on the floor, because the navigation mesh floats
## too far above it.
func get_ground_height(point: Vector3) -> float:
	var ground := find_ground(point, 0.1, 10.0)
	return ground.y if ground != Vector3.INF else point.y

## The first floor straight below a spot `above` meters over `point`, down to `below` meters under
## it. Vector3.INF when there is none.
func find_ground(point: Vector3, above: float, below: float) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(
			point + Vector3.UP * above, point + Vector3.DOWN * below, TERRAIN_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"] if hit else Vector3.INF

## Slides the unit along the ground by `offset` (only its flat part counts) over `time`
## seconds of battle time, starting fast and slowing to a stop. Used by LungeEffect and RetreatEffect, and
## by knock_back(). The unit keeps its state but does nothing else until the push ends.
func push_along_ground(offset: Vector3, time: float) -> void:
	if current_state == UnitState.DEAD:
		return
	offset.y = 0.0
	_push_time = maxf(time, 0.01)
	_push_left = _push_time
	# The speed falls evenly to zero, so it starts at twice the average speed.
	_push_velocity = offset * 2.0 / _push_time
	_push_is_knockback = false

## Pushes the unit against its will (see push_along_ground). It acts as if stunned for the whole
## `time`, even when an edge or a wall stops it earlier. Used by KnockbackEffect.
func knock_back(offset: Vector3, time: float) -> void:
	if current_state == UnitState.DEAD:
		return
	interrupt()
	push_along_ground(offset, time)
	_push_is_knockback = true

## Whether the unit is being knocked back right now, also while something holds it in place.
func is_knocked_back() -> bool:
	return _push_is_knockback and _push_left > 0.0

# Moves the unit during a push. Returns whether the unit is being pushed.
func _update_push(delta: float) -> bool:
	if _push_left <= 0.0:
		return false
	if current_state == UnitState.DEAD:
		_push_left = 0.0
		return false
	if paused:
		return true
	var speed_ratio := _push_left / _push_time
	_push_left = maxf(_push_left - delta, 0.0)
	var step := _push_velocity * speed_ratio * delta
	var ground_now := get_ground_below(global_position)
	var ground_next := get_ground_below(global_position + step)
	var walkable_step := Vector3(ground_next.x - global_position.x, 0.0, ground_next.z - global_position.z)
	var is_cliff := absf(ground_next.y - ground_now.y) > push_max_step_height
	if is_cliff or walkable_step.distance_to(step) > 0.05:
		# The edge of the map, a wall or a cliff. A lunge ends here. A knockback goes on for its
		# whole time, moving the unit only as far as the walkable ground allows.
		if not _push_is_knockback:
			_push_left = 0.0
		if is_cliff or not _push_is_knockback:
			velocity = Vector3.ZERO
			return true
		step = walkable_step.limit_length(step.length())
	velocity = step / delta
	velocity.y = (ground_next.y - ground_now.y) / delta
	move_and_slide()
	return true

## Moves the unit with the velocity a state has just worked out (in `velocity`).
## With avoidance on, that velocity is only what the unit WANTS: it is sent to the
## NavigationAgent3D, and the corrected "safe" velocity that comes back in
## _on_avoidance_velocity_computed() is what actually moves the unit.
func _move_with_avoidance() -> void:
	_moved_this_frame = true
	if is_rooted():
		velocity = Vector3.ZERO
		_turn_shift = Vector3.ZERO
		# Not moving is no reason to give up a move order.
		_reset_stuck_check()
	is_walking = velocity.length() >= 0.05
	if not nav_agent.avoidance_enabled or current_state == UnitState.DEAD:
		velocity += _turn_shift
		move_and_slide()
		return
	var desired := velocity
	if not is_walking:
		# Standing still, or turning on the spot: nobody pushes this unit around.
		_report_standing()
		velocity = Vector3.ZERO
		move_and_slide()
		return
	_avoidance_pending = true
	_avoidance_turn_shift = _turn_shift
	nav_agent.avoidance_priority = AVOIDANCE_PRIORITY_MOVING
	nav_agent.max_speed = maxf(get_movement_speed(), 0.1)
	nav_agent.velocity = desired

## A unit that is not walking still has to tell the avoidance where it is
## (velocity zero), so walking units go around it. It also gets the highest
## priority, so the others give way to it.
func _report_standing() -> void:
	_avoidance_pending = false
	_dodge_direction = Vector3.ZERO
	if nav_agent.avoidance_enabled and current_state != UnitState.DEAD:
		nav_agent.avoidance_priority = AVOIDANCE_PRIORITY_STANDING
		nav_agent.velocity = Vector3.ZERO

## The avoidance has worked out a velocity that steers clear of the other units.
## When that velocity points away from the path, _steer() turns the unit partly toward
## it (see dodge_turn_ratio), so it does not slide sideways.
func _on_avoidance_velocity_computed(safe_velocity: Vector3) -> void:
	if not _avoidance_pending or current_state == UnitState.DEAD:
		return
	_avoidance_pending = false
	if paused:
		return
	# Dodging never makes the unit faster than its normal walking speed.
	var flat := Vector3(safe_velocity.x, 0.0, safe_velocity.z)
	if flat.length() > get_movement_speed():
		flat = flat.normalized() * get_movement_speed()
	# With nobody to dodge, the safe velocity is the one that was asked for.
	var wanted := Vector3(nav_agent.velocity.x, 0.0, nav_agent.velocity.z)
	var is_dodging := flat.distance_to(wanted) > 0.1
	flat = _keep_on_navmesh(flat)
	_dodge_direction = flat if is_dodging and flat.length() > 0.5 else Vector3.ZERO
	velocity = Vector3(flat.x, safe_velocity.y, flat.z) + _avoidance_turn_shift
	move_and_slide()

# Dodging and cutting corners know nothing about walls and ledges, so this bends a
# velocity that would carry the unit off the walkable ground along its edge instead.
func _keep_on_navmesh(flat_velocity: Vector3) -> Vector3:
	var delta := maxf(get_physics_process_delta_time(), 0.0001)
	var next_position := global_position + flat_velocity * delta
	var walkable := get_ground_below(next_position)
	walkable.y = next_position.y
	if walkable.distance_to(next_position) < 0.01:
		return flat_velocity
	return ((walkable - global_position) / delta).limit_length(flat_velocity.length())

## Turns the unit toward `direction` at the stat turn_speed and returns the velocity to
## move with. The unit moves the way it is FACING, so it curves through corners
## instead of snapping to the path. If it has to turn the stat turn_in_place_angle or more
## it turns on the spot first. Only the flat (ground) part of the direction is
## used for turning, so a path point below the unit can't flip the heading.
func _steer(direction: Vector3, distance: float) -> Vector3:
	_turn_shift = Vector3.ZERO
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length() < 0.01:
		return Vector3.ZERO
	if is_strafing():
		return _strafe(direction, distance)
	
	var target_yaw := atan2(flat.x, flat.z)
	if _dodge_direction:
		target_yaw = lerp_angle(target_yaw, atan2(_dodge_direction.x, _dodge_direction.z), dodge_turn_ratio)
	var turn_rate := _get_turn_rate()
	var delta := maxf(get_physics_process_delta_time(), 0.0001)
	var yaw_before := rotation.y
	var difference := _turn_toward(target_yaw)
	
	# Turning on the spot: the unit stays exactly where it is until it faces its path.
	var limit := deg_to_rad(base_stats.turn_in_place_angle)
	if absf(difference) >= limit:
		_turning_on_spot = true
	elif absf(difference) <= deg_to_rad(base_stats.turn_in_place_end_angle):
		_turning_on_spot = false
	if _turning_on_spot:
		return Vector3.ZERO
	var factor := lerpf(1.0, base_stats.min_turn_move_ratio, absf(difference) / maxf(limit, 0.001))
	
	# While walking, insects turn around the middle of their legs, not around the middle
	# of the body, so the feet on either side swing evenly. Turning about the unit's own
	# origin instead would make the legs behind it sweep wide arcs and bunch up.
	var pivot := legs.get_turn_pivot_local() if legs else Vector3.ZERO
	_turn_shift = (Basis(Vector3.UP, yaw_before) * pivot - Basis(Vector3.UP, rotation.y) * pivot) / delta
	
	var facing := global_transform.basis.z
	facing.y = 0.0
	var speed := get_movement_speed() * factor
	# Never move faster than the unit can still turn toward the point it is
	# heading for. Otherwise a point behind it, or close to it, sits inside the
	# unit's turning circle and it just circles around it forever.
	var bearing := maxf(sin(absf(difference)), 0.05)
	speed = minf(speed, turn_rate * distance * 0.8 / (2.0 * bearing))
	var result := facing.normalized() * speed
	# Keep the vertical part of the path direction, so the unit settles on the ground.
	result.y = direction.normalized().y * get_movement_speed()
	return result

# The velocity to go straight toward `direction`, whatever way the unit faces. It turns that way only
# while it has no target to face.
func _strafe(direction: Vector3, distance: float) -> Vector3:
	_turning_on_spot = false
	if not _is_strafe_aiming:
		_turn_toward(atan2(direction.x, direction.z))
	var flat := Vector3(direction.x, 0.0, direction.z).normalized()
	# Not past the point it is heading for.
	var delta := maxf(get_physics_process_delta_time(), 0.0001)
	var result := flat * minf(get_movement_speed(), distance / delta)
	# Keep the vertical part of the path direction, so the unit settles on the ground.
	result.y = direction.normalized().y * get_movement_speed()
	return result

# Turns the unit toward `yaw`, as far as it can in this frame. Returns how far off it was, in radians.
func _turn_toward(yaw: float) -> float:
	var difference := angle_difference(rotation.y, yaw)
	var step := _get_turn_rate() * maxf(get_physics_process_delta_time(), 0.0001)
	rotation.y += clampf(difference, -step, step)
	is_turning = absf(difference) > deg_to_rad(3.0)
	return difference

# In radians per second. The unit never turns faster than its legs can follow.
func _get_turn_rate() -> float:
	return base_stats.turn_speed * (legs.get_pace() if legs else 1.0)

## Queues the active skill. `target` is the unit chosen for a CHOOSE_UNIT skill and
## `point` the aimed ground point of a CHOOSE_AREA skill; automatic skills need
## neither. The unit walks to a chosen target if it is out of range or sight, turns to face where
## the skill will hit, plays the animation and applies the effect. Like attack orders, nothing happens while the
## battle is paused. Returns false when the skill cannot be used (cooldown, mana,
## nobody to affect...). SkillComponent's get_use_block_reason() tells why.
func use_active_skill(target: BaseUnit = null, point: Vector3 = Vector3.ZERO) -> bool:
	if current_state == UnitState.DEAD or skills == null or _skill_active:
		return false
	if not skills.can_use_active(target, point):
		return false
	var skill: ActiveSkillData = skills.active_skill
	# Changing state first, so it cannot cancel the skill that is about to start.
	change_state(UnitState.USING_SKILL)
	skill_target = target if skill.needs_unit_choice() else null
	skill_point = SkillTargeting.clamp_aim_point(skill, self, point)
	_skill_active = true
	_skill_walk_time = 0.0
	_skill_casting = false
	_skill_effect_done = false
	_skill_anim_done = false
	return true

## Whether this unit uses its active skill by itself.
func _casts_by_itself() -> bool:
	return _acts_by_itself()

# Uses the skill by itself at a good moment (see SkillAutoCast). It never interrupts a
# move order, an attack that has not fully landed yet, or a flinch.
func _update_auto_cast(delta: float) -> void:
	if paused or is_stunned() or not _casts_by_itself():
		return
	_auto_cast_timer -= delta
	if _auto_cast_timer > 0.0 or is_attack_landing() or current_action == &"hurt" \
			or not current_state in [UnitState.IDLE, UnitState.ATTACKING]:
		return
	_auto_cast_timer = AUTO_CAST_INTERVAL
	SkillAutoCast.try_cast(self)

func is_using_skill() -> bool:
	return _skill_active

# --- Crowd control (see ControlEffect) -----------------------------------------

## Whether the unit can do nothing: a stun is on it, or it is being knocked back.
func is_stunned() -> bool:
	return statuses.has_kind(StunEffect) or is_knocked_back()

func is_rooted() -> bool:
	return statuses.has_kind(RootEffect)

func is_silenced() -> bool:
	return statuses.has_kind(SilenceEffect)

func is_disarmed() -> bool:
	return statuses.has_kind(DisarmEffect)

## Stops the attack or skill the unit is in the middle of. An order it has not started yet
## stays. A skill that did not take effect yet costs nothing.
func interrupt() -> void:
	if _skill_casting:
		_end_skill()
	_interrupt_swing()
	for weapon in weapons:
		weapon.cancel()
	velocity = Vector3.ZERO

## Stops the attack the unit is in the middle of. The hits that are left are lost.
func cancel_attack() -> void:
	if attack_hit_pending:
		_interrupt_swing()
	for weapon in weapons:
		weapon.cancel()

## Gives up the skill the unit was ordered to use, unless it already took effect.
func cancel_skill() -> void:
	if not _skill_active or _skill_effect_done:
		return
	if _skill_casting:
		# Its animation ends too.
		_interrupt_swing()
	_end_skill()

func state_using_skill() -> void:
	if not _skill_active:
		_end_skill()
		return
	# The target may have died and left the scene meanwhile.
	if not is_instance_valid(skill_target):
		skill_target = null
	# Until the effect happens, keep showing who and where the skill would hit.
	if not _skill_effect_done:
		_update_skill_preview()
	if _skill_casting:
		# Standing still while the cast animation plays.
		velocity = Vector3.ZERO
		return
	if paused:
		return
	
	var skill: ActiveSkillData = skills.active_skill
	if skill.needs_unit_choice():
		if not SkillTargeting.is_valid_choice(skill, self, skill_target):
			_end_skill()
			return
		if not SkillTargeting.can_reach(skill, self, skill_target):
			# Walk toward the target, the same way an attack does.
			_steer_to(skill_target.global_position, skill_target, skill.get_range() if can_see(skill_target) else 0.0)
			_move_with_avoidance()
			_skill_walk_time += get_physics_process_delta_time()
			# Something keeps it from getting there, or the target gets away.
			if stuck_seconds >= stuck_time or (_acts_by_itself() and _skill_walk_time >= MAX_SKILL_WALK_TIME):
				_end_skill()
			return
	if _turn_to_skill_point():
		_begin_skill_cast()

# Turns on the spot toward the place the skill will hit. Returns whether the unit faces it. A
# skill on the unit itself, or on the ground under it, needs no turning.
func _turn_to_skill_point() -> bool:
	var skill: ActiveSkillData = skills.active_skill
	var offset := SkillTargeting.resolve(skill, self, skill_target, skill_point).point - global_position
	offset.y = 0.0
	if offset.length() <= get_body_radius():
		return true
	# A dodge from the walk here would turn the unit past its target.
	_dodge_direction = Vector3.ZERO
	_steer(offset, offset.length())
	velocity = Vector3.ZERO
	_move_with_avoidance()
	return not is_turning

func _begin_skill_cast() -> void:
	# Time has passed since the skill was queued, so check again.
	if not skills.can_use_active(skill_target, skill_point):
		_end_skill()
		return
	var skill: ActiveSkillData = skills.active_skill
	_skill_casting = true
	velocity = Vector3.ZERO
	
	if animator == null or not animator.has_state(skill.animation_state):
		# No animation to wait for: the skill takes effect at once.
		_skill_anim_done = true
		_apply_skill_effect()
		return
	_play_action(skill.animation_state)
	# Preferred: the animation fires a "cast" event at the right moment.
	if animator.has_event(skill.animation_state, SKILL_CAST_EVENT):
		return
	# Fallback for models without that event: wait a fixed delay.
	var my_serial := _skill_serial
	await wait_battle_time(skill.effect_delay)
	if is_inside_tree() and my_serial == _skill_serial:
		_apply_skill_effect()

# The moment the skill takes effect: pays the cost, applies the skill's effects,
# starts the cooldown.
func _apply_skill_effect() -> void:
	if not _skill_active or _skill_effect_done or current_state == UnitState.DEAD:
		return
	var skill: ActiveSkillData = skills.active_skill
	# Who is affected is decided now, at the moment the skill fires.
	var result: SkillTargeting.Result = SkillTargeting.resolve(skill, self, skill_target, skill_point)
	if result.units.is_empty() and not skill.needs_area_aim():
		# Nobody left to affect (the target died, or nobody is in range any more):
		# nothing happens and nothing is spent. An aimed area may be empty.
		_end_skill()
		return
	_skill_effect_done = true
	_clear_skill_preview()
	skills.commit_active_use(result.targets)
	_show_skill_visual(skill, result.point)
	_try_finish_skill()

# Shows the skill's visual effect (if it has one) on the floor at `point`, sized to its area.
func _show_skill_visual(skill: ActiveSkillData, point: Vector3) -> void:
	if skill.visual == null:
		return
	var radius: float = get_body_radius()
	if skill.is_area() and skill.area_shape == ActiveSkillData.AreaShape.CIRCLE:
		radius = skill.area_radius
	elif is_alive(skill_target):
		radius = skill_target.get_body_radius()
	var direction := Vector3.ZERO
	if skill.is_area() and skill.area_shape != ActiveSkillData.AreaShape.CIRCLE:
		# Cones and rectangles start at the unit and point to where it aims.
		var aim := SkillTargeting.area_direction(global_position, point, global_transform.basis.z)
		direction = Vector3(aim.x, 0.0, aim.y)
		point = global_position
		radius = skill.area_length
	# The point can be the middle of a unit's body.
	point.y = get_ground_height(point)
	# Added to the level, so it stays where the skill landed even if this unit moves or dies.
	SkillVisual.spawn(skill.visual, get_parent(), point, radius, direction)

# The skill is over once its effect has happened AND its animation has ended.
func _try_finish_skill() -> void:
	if _skill_active and _skill_effect_done and _skill_anim_done:
		_end_skill()

func _end_skill() -> void:
	_reset_skill_flags()
	if current_state != UnitState.USING_SKILL:
		return
	# Back to what the unit was doing before: keep attacking, or stand idle.
	if is_alive(attack_target):
		change_state(UnitState.ATTACKING)
	else:
		change_state(UnitState.IDLE)

func _reset_skill_flags() -> void:
	_skill_active = false
	_skill_casting = false
	_skill_effect_done = false
	_skill_anim_done = false
	skill_target = null
	_clear_skill_preview()
	_skill_serial += 1

# --- Skill preview: the area of a pending skill, and the selection ring on every unit it affects ---

func _update_skill_preview() -> void:
	var skill: ActiveSkillData = skills.active_skill
	var result: SkillTargeting.Result = SkillTargeting.resolve(skill, self, skill_target, skill_point)
	update_highlights(_skill_highlighted, result.units)
	_update_skill_range_preview(skill)
	if not skill.is_area():
		return
	if _area_preview == null:
		_area_preview = SkillAreaPreview.new()
		add_child(_area_preview)
	# An automatic area that affects nobody will not happen.
	_area_preview.visible = skill.needs_area_aim() or not result.units.is_empty()
	_area_preview.update_area(skill, self, result.point)

# The blue circle of how far the pending skill reaches, around this unit. A skill whose area
# is centered on the unit itself has no separate range to show.
func _update_skill_range_preview(skill: ActiveSkillData) -> void:
	var radius: float = SkillTargeting.range_radius(skill, self)
	var on_self: bool = skill.target_mode == ActiveSkillData.TargetMode.AUTO_CAST \
			and skill.auto_target_side == ActiveSkillData.AutoTargetSide.SELF
	if radius <= 0.0 or on_self:
		if _range_preview:
			_range_preview.visible = false
		return
	if _range_preview == null:
		_range_preview = SkillAreaPreview.new_range_preview()
		add_child(_range_preview)
	_range_preview.visible = true
	_range_preview.update_range(skill, self, radius)

func _clear_skill_preview() -> void:
	update_highlights(_skill_highlighted, [])
	if _area_preview:
		_area_preview.visible = false
	if _range_preview:
		_range_preview.visible = false

## Makes `units` the only units marked with a skill ring in the list `highlighted`:
## marks the new ones, unmarks the ones that left, and updates the list.
static func update_highlights(highlighted: Array[BaseUnit], units: Array[BaseUnit]) -> void:
	for unit in highlighted:
		if is_instance_valid(unit) and not units.has(unit):
			unit.remove_skill_highlight()
	for unit in units:
		if not highlighted.has(unit):
			unit.add_skill_highlight()
	highlighted.assign(units)

## Shows this unit's selection ring because a skill will affect it. Several skills
## can mark the same unit; the ring stays until all of them let go.
func add_skill_highlight() -> void:
	_skill_highlight_count += 1
	_refresh_selected_visual()

func remove_skill_highlight() -> void:
	_skill_highlight_count = maxi(_skill_highlight_count - 1, 0)
	_refresh_selected_visual()

func _refresh_selected_visual() -> void:
	selected_mesh.visible = selected or _skill_highlight_count > 0

## Attacks `target` with `weapon`. The attack lands when the animation says so.
func attack(weapon: UnitWeapon, target: BaseUnit) -> void:
	var state := weapon.get_animation_state()
	if not weapon.is_melee() and (animator == null or not animator.has_state(state)):
		# The model has no animation for this gun: it just fires.
		weapon.start_cooldown()
		weapon.land_attack(target)
		return
	swing_serial += 1
	var my_swing := swing_serial
	var anim_speed := weapon.get_attack_speed()
	_swing_weapon = weapon
	_swing_target = target
	_play_action(state, anim_speed)
	attack_hit_pending = true
	weapon.start_cooldown()
	
	# Preferred: the attack animation fires a "hit" event at the moment of contact, or of the
	# first shot.
	if animator and animator.has_event(state, "hit"):
		return
	
	# Fallback for models without a hit event: wait a fixed delay.
	await wait_battle_time(base_stats.attack_hit_delay / anim_speed)
	if not is_inside_tree() or current_state == UnitState.DEAD:
		return
	if my_swing != swing_serial or not attack_hit_pending:
		return  # this swing was cancelled
	_land_swing()

# Whether `weapon` can start an attack right now. Attacks with an animation wait for the one
# that is playing, because the body can only do one at a time.
func _can_attack_with(weapon: UnitWeapon) -> bool:
	if is_disarmed() or not weapon.is_ready() or current_action == &"hurt" or attack_hit_pending:
		return false
	return not (_is_attack_animation(current_action) and _swing_weapon != weapon)

# Whether an attack animation of a melee weapon that is not the main one is playing.
func _is_side_swinging() -> bool:
	return _swing_weapon != null and _swing_weapon != main_weapon \
			and (attack_hit_pending or _is_attack_animation(current_action))

static func _is_attack_animation(state: StringName) -> bool:
	return UnitWeapon.ANIMATION_STATES.values().has(state)

## Whether an attack has started and not landed completely. Other guns firing by themselves
## do not count, nor do the shots of a strafing unit: nothing has to wait for them.
func is_attack_landing() -> bool:
	return attack_hit_pending or (main_weapon != null and main_weapon.is_landing() and not is_strafing())

# Ends a swing that has not connected yet, which gives its weapon the cooldown back.
func _drop_swing() -> void:
	if attack_hit_pending:
		attack_hit_pending = false
		_swing_weapon.reset_cooldown()

# The attack was cut short. Before it connected there is no hit and no cooldown, so the unit
# can attack again once it recovers. After that it only loses the hits that are left.
func _cancel_pending_attack() -> void:
	_drop_swing()
	if main_weapon:
		main_weapon.cancel()

# Cancels an attack that has not fully landed yet and stops its animation, so the unit
# can do something else at once.
func _interrupt_swing() -> void:
	_cancel_pending_attack()
	action_playing = false
	current_action = &""

## How fast the unit moves right now: the stat movement_speed, and only a part of that
## from the start of an attack with the main weapon until its cooldown ends.
func get_movement_speed() -> float:
	if not _is_slowed_by_attack():
		return base_stats.movement_speed
	return base_stats.movement_speed \
			* (statuses.get_strafe().speed_multiplier if is_strafing() else ATTACKING_SPEED_MULTIPLIER)

# The effects of the terrain the unit is on, like mud, are on it until it leaves.
func _update_terrain() -> void:
	var effects: Array[SkillEffect] = []
	for area: TerrainArea in get_tree().get_nodes_in_group(TerrainArea.GROUP):
		var effect := area.get_effect(self)
		if effect and not effects.has(effect) and area.has_point(global_position):
			effects.append(effect)
	for effect in _terrain_effects:
		if not effects.has(effect):
			statuses.remove(effect)
	for effect in effects:
		if not _terrain_effects.has(effect):
			statuses.add(effect, 0.0)
	_terrain_effects = effects

## Whether the unit flies: it crosses water, and mud does not slow it.
func is_flying() -> bool:
	return unit_data.movement == UnitTypes.Movement.FLYING

## Makes the unit find its way on another navigation map than the one of the level (see
## TerrainNavigation).
func use_navigation_map(map: RID) -> void:
	nav_agent.set_navigation_map(map)
	# That also moved it to another map for avoiding units, where it would only avoid the ones there.
	NavigationServer3D.agent_set_map(nav_agent.get_rid(), get_world_3d().navigation_map)

func _is_slowed_by_attack() -> bool:
	if main_weapon == null:
		return false
	return main_weapon.cooldown_left > 0.0 or (attack_hit_pending and _swing_weapon == main_weapon)

func _on_animator_event(event: String) -> void:
	if event == "hit" and attack_hit_pending:
		if current_state != UnitState.DEAD:
			_land_swing()
	elif event == SKILL_CAST_EVENT and _skill_casting and not _skill_effect_done:
		_apply_skill_effect()

## Radius of this unit's body (from its model).
func get_body_radius() -> float:
	return current_model.radius if current_model else 0.4

## Height of this unit's body (from its model). Its position is in the middle of it.
func get_body_height() -> float:
	return current_model.height if current_model else 1.5

# The moment an attack animation connects.
func _land_swing() -> void:
	attack_hit_pending = false
	_swing_weapon.land_attack(_swing_target)

## Damages `victim` with an attack value of `amount`, which can be a critical hit.
## `physical_part` of it (0 to 1) is physical and the rest magic, each reduced by the victim's
## defense against it. Normal attacks and skills should both use this, because it also reports
## the aggression (which can make a neutral team turn hostile) and lets passives react.
## `is_direct` is false for damage dealt by a passive: it triggers no other passives and does
## not make the victim flinch.
## With a `source`, the damage number is a running total (see number_source).
## `credit` is the weapon or skill it came from, for the statistics.
func hit_unit(victim: BaseUnit, amount: float, physical_part: float, credit: UnitBattleStats.Source,
		is_direct: bool = true, source: Object = null) -> void:
	if not is_alive(victim):
		return
	var is_crit := randf() * 100.0 < base_stats.crit_chance
	if is_crit:
		amount *= 1.0 + base_stats.crit_damage / 100.0
	amount *= statuses.get_damage_dealt_factor()
	victim.number_source = source
	var health := victim.base_stats.current_health_points
	var damage := victim.take_damage(amount, physical_part, credit, self, is_direct, is_crit)
	credit.add_hit(minf(damage, health), is_crit)
	# Only a hit that connected counts as aggression.
	Diplomacy.report_attack(team, victim.team)
	if skills and is_direct:
		skills.notify_damage_dealt(victim, damage, credit.resource)
	damage_dealt.emit()

## Restores health, never above the maximum. `credit` is the skill it came from, for the statistics.
func heal(amount: float, credit: UnitBattleStats.Source = null) -> void:
	if current_state == UnitState.DEAD or amount <= 0.0:
		return
	amount = minf(amount, base_stats.max_health_points - base_stats.current_health_points)
	base_stats.current_health_points += amount
	health_bar.progress_bar.value = base_stats.current_health_points
	battle_stats.add_healing_received(amount, credit)
	_show_number(amount, CombatNumber.Kind.HEALING)
	number_source = null

## Changes the unit's maximum health. When it goes up, the unit gains the same amount of
## health. When it goes down, the unit only loses what is above the new maximum.
func set_max_health(value: float) -> void:
	var gained := maxf(value - base_stats.max_health_points, 0.0)
	base_stats.max_health_points = maxf(value, 1.0)
	base_stats.current_health_points = minf(
			base_stats.current_health_points + gained, base_stats.max_health_points)
	health_bar.progress_bar.max_value = base_stats.max_health_points
	health_bar.progress_bar.value = base_stats.current_health_points

## Takes damage, reduced by the unit's defenses (see hit_unit for `physical_part`), and
## returns how much it really was. `is_direct` is false for damage over time and damage from
## passives: the unit does not flinch, what it is doing is not interrupted, and its own
## passives do not react. `is_crit` only changes how the damage number looks. `credit` is the weapon or skill
## it came from, for the statistics.
func take_damage(amount: float, physical_part: float, credit: UnitBattleStats.Source,
		attacker: BaseUnit = null, is_direct: bool = true, is_crit: bool = false) -> float:
	if current_state == UnitState.DEAD:
		return 0.0
	var reduced := base_stats.reduce_damage(amount, physical_part)
	var damage := reduced * statuses.get_damage_taken_factor()
	_show_number(damage.x, CombatNumber.Kind.PHYSICAL, is_crit)
	_show_number(damage.y, CombatNumber.Kind.MAGIC, is_crit)
	number_source = null
	var damage_taken_amount := damage.x + damage.y
	_record_damage(damage, Vector2(amount * physical_part, amount * (1.0 - physical_part)) - reduced, credit)
	base_stats.current_health_points -= damage_taken_amount
	health_bar.progress_bar.value = base_stats.current_health_points
	if base_stats.current_health_points > 0 and is_direct:
		var can_flinch := _count_towards_flinch(damage_taken_amount) \
				and animator != null and animator.has_state(&"hurt")
		var mid_swing := _is_attack_animation(current_action)
		# A skill being cast is either cancelled by the hit or, if it cannot be
		# interrupted, finishes without the unit flinching.
		if _skill_casting:
			if skills.active_skill.interruptible:
				_end_skill()
			else:
				can_flinch = false
		if can_flinch and (hurt_interrupts_attack or not mid_swing):
			_cancel_pending_attack()
			_play_action(&"hurt")
	if skills and is_direct:
		skills.notify_damage_taken(attacker, damage_taken_amount)
	damage_taken.emit()
	return damage_taken_amount

# Only the health the unit still had counts as lost.
func _record_damage(damage: Vector2, blocked: Vector2, credit: UnitBattleStats.Source) -> void:
	var total := damage.x + damage.y
	if total > 0.0:
		damage *= clampf(base_stats.current_health_points / total, 0.0, 1.0)
	battle_stats.add_damage_taken(damage, blocked, credit, _battle_time)

## Somebody put a crowd control on the unit, or made one last `seconds` longer. For the statistics.
func record_control(control_name: String, seconds: float, credit: UnitBattleStats.Source) -> void:
	battle_stats.add_control_taken(control_name, seconds, credit, _battle_time)

# Tells the units this one is fighting that they are targeted, for the statistics. Each one once, however many
# of the weapons are aimed at it.
func _record_targets(delta: float) -> void:
	if current_state == UnitState.DEAD:
		return
	var targets: Array[BaseUnit] = []
	if current_state in [UnitState.ATTACKING, UnitState.USING_SKILL] and is_alive(attack_target):
		targets.append(attack_target)
	for weapon in weapons:
		# The main weapon attacks attack_target.
		if weapon == main_weapon or not is_alive(weapon.get_target()):
			continue
		var target := weapon.get_target()
		if weapon.can_reach(target) and not targets.has(target):
			targets.append(target)
	for target in targets:
		target.battle_stats.add_targeted(delta)

# Pops up a number above the health bar, or adds to the running total of number_source.
# Nothing for an amount of 0. It is not part of the health bar, which disappears at once when the unit dies.
func _show_number(amount: float, kind: CombatNumber.Kind, is_crit: bool = false) -> void:
	if amount <= 0.0:
		return
	if number_source:
		for child in get_children():
			if child is CombatNumber and child.is_total_of(number_source, kind):
				child.add_to_total(amount, is_crit, number_source)
				return
	var number: CombatNumber = COMBAT_NUMBER.instantiate()
	add_child(number)
	number.position = health_bar.position
	if number_source:
		number.start_total(number_source, kind)
		number.add_to_total(amount, is_crit, number_source)
	else:
		number.show_amount(amount, kind, is_crit)

# Adds a hit to the recent ones. True when together they are enough to make the unit flinch.
func _count_towards_flinch(damage: float) -> bool:
	_recent_hits.append(Vector2(_battle_time, damage))
	while _battle_time - _recent_hits[0].x > flinch_window:
		_recent_hits.pop_front()
	var health_lost := 0.0
	for hit in _recent_hits:
		health_lost += hit.y
	if health_lost < base_stats.max_health_points * flinch_health_ratio:
		return false
	_recent_hits.clear()
	return true

func check_unit_dead() -> void:
	if current_state == UnitState.DEAD:
		return
	if base_stats.current_health_points <= 0:
		change_state(UnitState.DEAD)
		battle_stats.add_death(_battle_time, assist_window)
		_on_death_started()
		_play_action(&"death")
		GlobalSignals.unit_died.emit(self)

# The unit stays in the scene while its death animation plays, so switch off
# everything that would make it behave like a living unit.
func _on_death_started() -> void:
	# Dead units must not be picked as targets while the death animation plays.
	remove_from_group(Teams.group_name(team))
	_reset_skill_flags()
	velocity = Vector3.ZERO
	set_selected_false()
	health_bar.hide()
	nav_agent.avoidance_enabled = false
	collision_shape.set_deferred("disabled", true)

## Call this instead of queue_free() when a unit dies.
## Waits for the death animation (and a short linger), then removes the unit.
func free_after_death() -> void:
	if animator and animator.has_state(&"death"):
		await death_animation_finished
		if not is_inside_tree():
			return
	await wait_battle_time(corpse_linger_time)
	queue_free()

## Attacks the best target (see find_best_target()), or the closest one when the unit cannot get to
## anybody. With none available, the unit drops its target and goes idle. A unit that acts by itself
## stays away from enemies that the terrain keeps out of its reach.
func attack_best_target() -> void:
	if follows_zone_tactics():
		set_attack_target(zone_tactics.find_target(self))
		return
	var target := _find_target()
	# A guard does not go after somebody who is no threat, nor a unit that stays with its team after
	# somebody far away.
	if target == null and not is_guarding() and not _stays_together():
		target = find_closest_target()
	if target and _acts_by_itself() and _is_out_of_reach(target):
		# Only waiting for room around somebody makes sense.
		target = null
		for unit in get_hostile_units():
			if not _is_out_of_reach(unit) \
					and (target == null or ground_distance_to(unit) < ground_distance_to(target)):
				target = unit
	set_attack_target(target)
	if target == null and _acts_by_itself() and not is_guarding():
		_keep_away()

## The closest unit this team is hostile to (within aggro_radius, if it is above 0), whether this unit
## can get to it or not. Null when there is none.
func find_closest_target() -> BaseUnit:
	var closest: BaseUnit = null
	for unit in get_hostile_units():
		if closest == null or ground_distance_to(unit) < ground_distance_to(closest):
			closest = unit
	return closest

## Every living unit that this unit's team is hostile to right now (within
## aggro_radius, if it is above 0).
func get_hostile_units() -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	for other_team in Diplomacy.teams_hostile_to(team):
		for unit in get_living_units(other_team):
			if aggro_radius <= 0.0 or ground_distance_to(unit) <= aggro_radius:
				result.append(unit)
	return result

## Every living unit of a team.
func get_living_units(of_team: Teams.Id) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	for unit: BaseUnit in get_tree().get_nodes_in_group(Teams.group_name(of_team)):
		if is_alive(unit):
			result.append(unit)
	return result

## Whether the unit may keep attacking this target after the relations changed.
## Units keep the player's orders unless the target became an ally. Units that act by
## themselves stop as soon as the target is no longer hostile, for example when a provoked
## neutral team has calmed down.
func _may_keep_attacking(target: BaseUnit) -> bool:
	if _acts_by_itself():
		return Diplomacy.is_hostile(team, target.team)
	return not Diplomacy.is_allied(team, target.team)

func _on_relations_changed() -> void:
	# Only interrupt units that are actually attacking (not mid-skill, moving...).
	if current_state != UnitState.ATTACKING:
		return
	if is_instance_valid(attack_target) and not _may_keep_attacking(attack_target):
		clear_attack_target()

func pause() -> void:
	paused = true
	velocity = Vector3.ZERO
	if animator:
		animator.set_paused(true)
	if gun_effects:
		gun_effects.set_paused(true)

func resume() -> void:
	paused = false
	if animator:
		animator.set_paused(false)
	if gun_effects:
		gun_effects.set_paused(false)

func set_selected_true() -> void:
	selected = true
	_refresh_selected_visual()

func set_selected_false() -> void:
	selected = false
	_refresh_selected_visual()

# --- Model -------------------------------------------------------------------

## Replaces the current model. Can also be called at runtime.
func set_model(scene: PackedScene) -> void:
	for child in model_holder.get_children():
		child.queue_free()
	var instance := scene.instantiate()
	if not instance is UnitModel:
		push_error("BaseUnit: the root of '%s' must use unit_model.gd" % scene.resource_path)
		instance.queue_free()
		return
	model_holder.add_child(instance)
	_apply_model(instance)

# Lets you drop a model scene into Model Holder by hand in the editor instead
# of using the Unit Data model.
func _adopt_existing_model() -> void:
	for child in model_holder.get_children():
		if child is UnitModel:
			_apply_model(child)
			return
	push_warning("BaseUnit '%s' has no model." % name)

func _apply_model(model: UnitModel) -> void:
	current_model = model
	model.apply_team(team)
	legs = model.find_children("*", "ProceduralLegs", true, false).pop_front()
	gun_effects = model.find_children("*", "GunEffects", true, false).pop_front()
	animator = model.animator
	action_playing = false
	current_action = &""
	if animator:
		# The unit decides what plays next, not the animator.
		animator.fallback_state = &""
		if not animator.state_finished.is_connected(_on_action_finished):
			animator.state_finished.connect(_on_action_finished)
		if not animator.event_fired.is_connected(_on_animator_event):
			animator.event_fired.connect(_on_animator_event)
	_fit_to_model(model)

## Resizes everything that depends on the model's size.
## The unit's origin is the center of the collision capsule.
## Subclasses can override this (call super first) to fit extra nodes.
func _fit_to_model(model: UnitModel) -> void:
	var half_height := model.height / 2.0
	
	# New shape each time so units never share (and resize) the same resource.
	var capsule := CapsuleShape3D.new()
	capsule.radius = model.radius
	capsule.height = model.height
	collision_shape.shape = capsule
	
	# The model's origin is at its feet, so put it at the bottom of the capsule.
	model_holder.position.y = -half_height
	
	nav_agent.radius = model.radius
	nav_agent.height = model.height
	health_bar.position.y = half_height + model.health_bar_gap
	_fit_ring(selected_mesh, model)
	for child in get_children():
		if child is ControlVisual:
			child.fit_to_model(model)

## Places a selection ring at the model's feet and scales it to its width.
func _fit_ring(ring: MeshInstance3D, model: UnitModel) -> void:
	var ring_scale := model.radius / RING_BASE_RADIUS
	ring.position.y = -model.height / 2.0 + model.ring_ground_offset
	ring.scale = Vector3(ring_scale, 1.0, ring_scale)

# --- Animation ---------------------------------------------------------------

# Plays the look-around animation now and then while the unit stays idle. It is
# only an animation: the unit's state does not change.
func _update_idle_look(delta: float) -> void:
	# Cut the look-around short as soon as the unit does anything else.
	if current_action == &"idle_look" and current_state != UnitState.IDLE:
		action_playing = false
		current_action = &""
		_idle_time = 0.0
		return
	
	var standing := current_state == UnitState.IDLE and not paused and not is_stunned() and not is_turning and not _is_strafe_aiming \
		and current_action == &"" and animator != null and idle_look_max_time > 0.0
	if not standing:
		_idle_time = 0.0
		return
	
	_idle_time += delta
	if _idle_time >= _next_idle_look:
		_idle_time = 0.0
		_next_idle_look = randf_range(idle_look_min_time, maxf(idle_look_min_time, idle_look_max_time))
		_play_action(&"idle_look")

func _update_animation() -> void:
	if animator == null or action_playing or paused or current_state == UnitState.DEAD:
		return
	var moving := current_state in [UnitState.MOVING, UnitState.ATTACKING] \
		and (velocity.length() > 0.1 or is_turning) and not is_stunned()
	if moving and animator.has_state(&"walk"):
		animator.play(&"walk")
	else:
		animator.play(&"idle")

func _play_action(state: StringName, speed: float = 1.0) -> void:
	if animator and animator.has_state(state):
		_drop_swing()
		action_playing = true
		current_action = state
		animator.play(state, speed, true)

func _on_action_finished(state: StringName) -> void:
	action_playing = false
	if _skill_active and _skill_casting and state == skills.active_skill.animation_state:
		_skill_anim_done = true
		if not _skill_effect_done and animator.has_event(state, SKILL_CAST_EVENT):
			_apply_skill_effect()  # the animation ended without ever firing "cast"
		_try_finish_skill()
	current_action = &""
	if _is_attack_animation(state) and attack_hit_pending and animator and animator.has_event(state, "hit"):
		_cancel_pending_attack()  # swing ended without ever firing "hit"
	if state == &"death":
		death_animation_finished.emit()
