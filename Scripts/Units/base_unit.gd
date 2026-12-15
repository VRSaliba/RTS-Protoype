extends CharacterBody3D
class_name BaseUnit

@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var selected_mesh: MeshInstance3D = $"Selected Mesh"
@onready var attack_cooldown_timer: Timer = $"Attack Cooldown Timer"
@onready var health_bar: Sprite3D = $"Health Bar"
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var model_holder: Node3D = $"Model Holder"

## Everything that defines this unit: model, stats and skills.
@export var unit_data: UnitData
## While the unit just stands idle, it plays its look-around animation at a random
## time between these two values, in seconds. It does not change the unit's
## state, and any other action interrupts it. Set the maximum to 0 to turn it off.
@export var idle_look_min_time: float = 10.0
@export var idle_look_max_time: float = 20.0
## If true, taking damage plays the hurt animation even mid-swing. A swing cut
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
## Walk around other units instead of into them. It uses the unit's
## NavigationAgent3D avoidance: its radius, max neighbors, neighbor distance and
## time horizon settings tune how it behaves.
@export var avoid_other_units: bool = true

enum UnitState {IDLE, MOVING, ATTACKING, USING_SKILL, DEAD}
var current_state: UnitState = UnitState.IDLE

var move_target: Vector3

var can_attack: bool = false
var attack_target: BaseUnit
signal damage_dealt
signal damage_taken
signal death_animation_finished

var selected: bool = false
var paused: bool = false

# This unit's own copy of unit_data.base_stats, made in _ready().
# Change this one during play (health, speed), never the shared resource.
var base_stats: UnitBaseStats
var current_model: UnitModel
# Extra velocity this frame that makes the unit turn around the middle of its
# feet instead of around its own origin.
var _turn_shift: Vector3 = Vector3.ZERO

# --- Avoiding other units ----------------------------------------------------
# Units that are moving give way to units that are standing still.
const AVOIDANCE_PRIORITY_MOVING: float = 0.5
const AVOIDANCE_PRIORITY_STANDING: float = 1.0
# A state asked to move during this physics frame.
var _moved_this_frame: bool = false
# A desired velocity was sent to the avoidance and its safe velocity is awaited.
var _avoidance_pending: bool = false
var _avoidance_turn_shift: Vector3 = Vector3.ZERO
var legs: ProceduralLegs  # the model's leg stepping, if it has any
# Time spent standing idle, and when the next look-around is due.
var _idle_time: float = 0.0
var _next_idle_look: float = 15.0
# True while the unit is still turning toward where it wants to go.
var is_turning: bool = false
var animator: ModelAnimator
# True while a one-shot animation (attack, hurt, special, death) is playing.
var action_playing: bool = false
# The one-shot state currently playing ("attack", "hurt", ...), or empty.
var current_action: StringName = &""
# True between starting an attack and its animation firing the "hit" event.
var attack_hit_pending: bool = false
# True while the half-speed attack slowdown is applied.
var attack_slowdown_active: bool = false
# Counts swings so a cancelled swing's fallback timer can't affect a later one.
var swing_serial: int = 0

# --- Skills ------------------------------------------------------------------
# Skill data, cooldown and mana live in this component (made in _ready()).
var skills: SkillComponent
# The unit chosen for a CHOOSE_UNIT skill.
var skill_target: BaseUnit
# The aimed point of a CHOOSE_AREA skill.
var skill_point: Vector3 = Vector3.ZERO
# Units this unit's pending skill currently marks with the selection ring.
var _skill_highlighted: Array[BaseUnit] = []
# How many pending skills (of any unit) currently mark THIS unit.
var _skill_highlight_count: int = 0
# True from the moment a skill is queued until it is completely over.
var _skill_active: bool = false
# True once the cast animation has started (the unit stands still, waiting for
# the moment the effect happens).
var _skill_casting: bool = false
var _skill_effect_done: bool = false
var _skill_anim_done: bool = false
# Makes a cancelled cast's fallback timer harmless to a later cast.
var _skill_serial: int = 0
# The animation event that marks the moment a skill's effect happens.
const SKILL_CAST_EVENT: String = "cast"

# The selection ring meshes were designed for a capsule of this radius.
const RING_BASE_RADIUS: float = 0.4

func _ready() -> void:
	# Movement avoids other units: the avoidance result comes back through this signal.
	nav_agent.avoidance_enabled = avoid_other_units
	nav_agent.velocity_computed.connect(_on_avoidance_velocity_computed)
	attack_cooldown_timer.timeout.connect(on_attack_cooldown_timer_timeout)
	damage_taken.connect(check_unit_dead)
	Diplomacy.relations_changed.connect(_on_relations_changed)
	
	if unit_data == null or unit_data.base_stats == null:
		push_error("BaseUnit '%s' needs a Unit Data with Base Stats." % name)
		set_physics_process(false)
		return
	# Every unit gets its own copy of its stats, so units never share health.
	base_stats = unit_data.base_stats.duplicate() as UnitBaseStats
	
	# Skills. This runs before the health bar below is set up, so a passive that
	# changes the unit's stats (more health, for example) is already counted.
	skills = SkillComponent.new()
	skills.name = "SkillComponent"
	add_child(skills)
	skills.setup(self)
	
	if unit_data.model_scene:
		set_model(unit_data.model_scene)
	else:
		_adopt_existing_model()
	
	health_bar.progress_bar.max_value = base_stats.max_health_points
	health_bar.progress_bar.value = base_stats.current_health_points
	
	_next_idle_look = randf_range(idle_look_min_time, maxf(idle_look_min_time, idle_look_max_time))
	add_to_group("all_units")
	add_to_group(Teams.group_name(team))

func _physics_process(_delta: float) -> void:
	health_bar.state_label.text = UnitState.find_key(current_state)
	is_turning = false
	_moved_this_frame = false
	match current_state:
		UnitState.IDLE: state_idle()
		UnitState.MOVING: state_moving()
		UnitState.ATTACKING: state_attacking()
		UnitState.USING_SKILL: state_using_skill()
		UnitState.DEAD: state_dead()
	# Nobody asked to move: tell the avoidance this unit is standing still.
	if not _moved_this_frame:
		_report_standing()
	_update_idle_look(get_physics_process_delta_time())
	_update_animation()

func set_move_target(new_move_target: Vector3) -> void:
	move_target = new_move_target

func clear_move_target() -> void:
	move_target = Vector3.ZERO
	change_state(UnitState.IDLE)

func set_attack_target(new_attack_target: BaseUnit) -> void:
	# Ignore missing or dead targets (a dead unit lingers during its death animation).
	if not is_instance_valid(new_attack_target) or new_attack_target.current_state == UnitState.DEAD:
		clear_attack_target()
		return
	# Never attack a unit this team is allied with (this includes its own team).
	if Diplomacy.is_allied(team, new_attack_target.team):
		return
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
	current_state = new_state

func state_idle() -> void:
	pass

func state_moving() -> void:
	if move_target:
		var next_path_pos := nav_agent.get_next_path_position()
		can_attack = false
		if not paused:
			var direction = global_position.direction_to(next_path_pos)
			velocity = _steer(direction, global_position.distance_to(next_path_pos))
			
			if nav_agent.is_navigation_finished():
				clear_move_target()
				velocity = Vector3.ZERO
			
			_move_with_avoidance()

func state_attacking() -> void:
	if is_instance_valid(attack_target) and attack_target.current_state != UnitState.DEAD:
		nav_agent.target_position = attack_target.position
		var next_path_pos := nav_agent.get_next_path_position()
		can_attack = false
		if not paused:
			var direction = global_position.direction_to(next_path_pos)
			velocity = _steer(direction, global_position.distance_to(next_path_pos))
			
			if nav_agent.is_navigation_finished() or _in_attack_range():
				if attack_cooldown_timer.is_stopped() and current_action != &"hurt" and not attack_hit_pending:
					can_attack = true
				velocity = Vector3.ZERO
			
			_move_with_avoidance()
	else:
		find_new_random_attack_target()
	if can_attack:
		attack()

## Moves the unit with the velocity a state has just worked out (in `velocity`).
## With avoidance on, that velocity is only what the unit WANTS: it is sent to the
## NavigationAgent3D, and the corrected "safe" velocity that comes back in
## _on_avoidance_velocity_computed() is what actually moves the unit.
func _move_with_avoidance() -> void:
	_moved_this_frame = true
	if not nav_agent.avoidance_enabled or current_state == UnitState.DEAD:
		velocity += _turn_shift
		move_and_slide()
		return
	var desired := velocity
	if desired.length() < 0.05:
		# Standing still, or turning on the spot: nobody pushes this unit around.
		_report_standing()
		velocity = _turn_shift
		move_and_slide()
		return
	_avoidance_pending = true
	_avoidance_turn_shift = _turn_shift
	nav_agent.avoidance_priority = AVOIDANCE_PRIORITY_MOVING
	nav_agent.max_speed = maxf(base_stats.movement_speed, 0.1)
	nav_agent.velocity = desired

## A unit that is not walking still has to tell the avoidance where it is
## (velocity zero), so walking units go around it. It also gets the highest
## priority, so the others give way to it.
func _report_standing() -> void:
	_avoidance_pending = false
	if nav_agent.avoidance_enabled and current_state != UnitState.DEAD:
		nav_agent.avoidance_priority = AVOIDANCE_PRIORITY_STANDING
		nav_agent.velocity = Vector3.ZERO

## The avoidance has worked out a velocity that steers clear of the other units.
## The unit keeps FACING the way _steer turned it (toward its path), so when the
## safe velocity points somewhere else the unit sidesteps while still looking at
## where it is going, instead of turning to walk that way.
func _on_avoidance_velocity_computed(safe_velocity: Vector3) -> void:
	if not _avoidance_pending or current_state == UnitState.DEAD:
		return
	_avoidance_pending = false
	if paused:
		return
	# Dodging never makes the unit faster than its normal walking speed.
	var flat := Vector3(safe_velocity.x, 0.0, safe_velocity.z)
	if flat.length() > base_stats.movement_speed:
		flat = flat.normalized() * base_stats.movement_speed
	velocity = Vector3(flat.x, safe_velocity.y, flat.z) + _avoidance_turn_shift
	move_and_slide()

## Turns the unit toward `direction` at the stat turn_speed and returns the velocity to
## move with. The unit moves the way it is FACING, so it curves through corners
## instead of snapping to the path. If it has to turn the stat turn_in_place_angle or more
## it turns on the spot first. Only the flat (ground) part of the direction is
## used for turning, so a path point below the unit can't flip the heading.
func _steer(direction: Vector3, distance: float) -> Vector3:
	is_turning = false
	_turn_shift = Vector3.ZERO
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length() < 0.01:
		return Vector3.ZERO
	
	var target_yaw := atan2(flat.x, flat.z)
	var difference := angle_difference(rotation.y, target_yaw)
	# The unit never turns faster than its legs can follow.
	var pace := legs.get_pace() if legs else 1.0
	var turn_rate := base_stats.turn_speed * pace
	var delta := maxf(get_physics_process_delta_time(), 0.0001)
	var step := turn_rate * delta
	var yaw_before := rotation.y
	rotation.y += clampf(difference, -step, step)
	
	# Insects turn around the middle of their legs, not around the middle of the
	# body, so the feet on either side swing evenly. Turning about the unit's own
	# origin instead would make the legs behind it sweep wide arcs and bunch up.
	var pivot := legs.get_turn_pivot_local() if legs else Vector3.ZERO
	_turn_shift = (Basis(Vector3.UP, yaw_before) * pivot - Basis(Vector3.UP, rotation.y) * pivot) / delta
	is_turning = absf(difference) > deg_to_rad(3.0)
	
	var limit := deg_to_rad(base_stats.turn_in_place_angle)
	var factor := 0.0
	if absf(difference) < limit:
		factor = lerpf(1.0, base_stats.min_turn_move_ratio, absf(difference) / maxf(limit, 0.001))
	
	var facing := global_transform.basis.z
	facing.y = 0.0
	var speed := base_stats.movement_speed * factor
	# Never move faster than the unit can still turn toward the point it is
	# heading for. Otherwise a point behind it, or close to it, sits inside the
	# unit's turning circle and it just circles around it forever.
	var bearing := maxf(sin(absf(difference)), 0.05)
	speed = minf(speed, turn_rate * distance * 0.8 / (2.0 * bearing))
	var result := facing.normalized() * speed
	# Keep the vertical part of the path direction, so the unit settles on the ground.
	result.y = direction.normalized().y * base_stats.movement_speed
	return result

## Queues the active skill. `target` is the unit chosen for a CHOOSE_UNIT skill and
## `point` the aimed ground point of a CHOOSE_AREA skill; automatic skills need
## neither. The unit walks to a chosen target if it is out of range, plays the
## animation and applies the effect. Like attack orders, nothing happens while the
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
	_skill_casting = false
	_skill_effect_done = false
	_skill_anim_done = false
	return true

func is_using_skill() -> bool:
	return _skill_active

func state_using_skill() -> void:
	if not _skill_active:
		_end_skill()
		return
	# Until the effect happens, keep showing who the skill would affect.
	if not _skill_effect_done:
		_update_skill_highlights()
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
		if not _in_skill_range(skill_target):
			# Walk toward the target, the same way an attack does.
			nav_agent.target_position = skill_target.position
			var next_path_pos := nav_agent.get_next_path_position()
			var direction := global_position.direction_to(next_path_pos)
			velocity = _steer(direction, global_position.distance_to(next_path_pos))
			_move_with_avoidance()
			return
	_begin_skill_cast()

# True when the target is within the skill's cast_range (measured from the edge
# of both bodies, on the ground).
func _in_skill_range(target: BaseUnit) -> bool:
	var offset := target.global_position - global_position
	offset.y = 0.0
	var reach: float = get_body_radius() + target.get_body_radius() + skills.active_skill.cast_range
	return offset.length() <= reach

func _begin_skill_cast() -> void:
	# Time has passed since the skill was queued, so check again.
	if not skills.can_use_active(skill_target, skill_point):
		_end_skill()
		return
	var skill: ActiveSkillData = skills.active_skill
	_skill_casting = true
	velocity = Vector3.ZERO
	
	if animator and animator.has_state(skill.animation_state):
		_play_action(skill.animation_state)
		# Preferred: the animation fires a "cast" event at the right moment.
		if animator.has_event(skill.animation_state, SKILL_CAST_EVENT):
			return
		# Fallback for models without that event: wait a fixed delay.
		_apply_skill_effect_after(skill.effect_delay)
	else:
		# No animation to wait for: the skill takes effect at once.
		_skill_anim_done = true
		_apply_skill_effect()

# Waits `delay` seconds of battle time (not counting pauses), then applies the effect.
func _apply_skill_effect_after(delay: float) -> void:
	var my_serial: int = _skill_serial
	var waited: float = 0.0
	while waited < delay:
		await get_tree().physics_frame
		if not is_inside_tree() or current_state == UnitState.DEAD or my_serial != _skill_serial:
			return
		if not paused:
			waited += get_physics_process_delta_time()
	if my_serial != _skill_serial:
		return
	_apply_skill_effect()

# The moment the skill takes effect: pays the cost, runs the skill's own code,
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
	_clear_skill_highlights()
	skills.commit_active_use(result.units, result.point)
	_try_finish_skill()

# The skill is over once its effect has happened AND its animation has ended.
func _try_finish_skill() -> void:
	if _skill_active and _skill_effect_done and _skill_anim_done:
		_end_skill()

func _end_skill() -> void:
	_reset_skill_flags()
	if current_state != UnitState.USING_SKILL:
		return
	# Back to what the unit was doing before: keep attacking, or stand idle.
	if is_instance_valid(attack_target) and attack_target.current_state != UnitState.DEAD:
		change_state(UnitState.ATTACKING)
	else:
		change_state(UnitState.IDLE)

func _reset_skill_flags() -> void:
	_skill_active = false
	_skill_casting = false
	_skill_effect_done = false
	_skill_anim_done = false
	skill_target = null
	_clear_skill_highlights()
	_skill_serial += 1

# --- Skill highlights: the selection ring on every unit a pending skill affects ---

func _update_skill_highlights() -> void:
	var result: SkillTargeting.Result = SkillTargeting.resolve(
			skills.active_skill, self, skill_target, skill_point)
	for unit in _skill_highlighted.duplicate():
		if not is_instance_valid(unit) or not result.units.has(unit):
			_skill_highlighted.erase(unit)
			if is_instance_valid(unit):
				unit.remove_skill_highlight()
	for unit in result.units:
		if not _skill_highlighted.has(unit):
			_skill_highlighted.append(unit)
			unit.add_skill_highlight()

func _clear_skill_highlights() -> void:
	for unit in _skill_highlighted:
		if is_instance_valid(unit):
			unit.remove_skill_highlight()
	_skill_highlighted.clear()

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

func state_dead() -> void:
	pass

func attack() -> void:
	can_attack = false
	_begin_attack_slowdown()
	swing_serial += 1
	var my_swing := swing_serial
	var anim_speed := get_attack_speed()
	_play_action(&"attack", anim_speed)
	attack_hit_pending = true
	
	# Preferred: the attack animation fires a "hit" event at the moment of contact.
	# The cooldown starts when that hit connects (see _apply_attack_hit).
	if animator and animator.has_event(&"attack", "hit"):
		return
	
	# Fallback for models without a hit event: wait a fixed delay.
	# Time only counts while the game is not paused.
	var hit_delay := base_stats.attack_hit_delay / anim_speed
	var waited: float = 0.0
	while waited < hit_delay:
		await get_tree().physics_frame
		if not is_inside_tree() or current_state == UnitState.DEAD:
			return
		if my_swing != swing_serial or not attack_hit_pending:
			return  # this swing was cancelled
		if not paused:
			waited += get_physics_process_delta_time()
	if my_swing != swing_serial or not attack_hit_pending:
		return
	attack_hit_pending = false
	_apply_attack_hit()

# The swing was cut short before it connected: no hit, no cooldown. The unit
# gets its normal speed back and can attack again once it recovers.
func _cancel_pending_attack() -> void:
	attack_hit_pending = false
	_end_attack_slowdown()

# Units move at half speed from the start of a swing until its cooldown ends.
func _begin_attack_slowdown() -> void:
	if not attack_slowdown_active:
		attack_slowdown_active = true
		base_stats.movement_speed = base_stats.movement_speed / 2

func _end_attack_slowdown() -> void:
	if attack_slowdown_active:
		attack_slowdown_active = false
		base_stats.movement_speed = base_stats.movement_speed * 2

func _on_animator_event(event: String) -> void:
	if event == "hit" and attack_hit_pending:
		attack_hit_pending = false
		if current_state != UnitState.DEAD:
			_apply_attack_hit()
	elif event == SKILL_CAST_EVENT and _skill_casting and not _skill_effect_done:
		_apply_skill_effect()

## Radius of this unit's body (from its model).
func _find_legs(node: Node) -> ProceduralLegs:
	for child in node.get_children():
		if child is ProceduralLegs:
			return child
		var found := _find_legs(child)
		if found:
			return found
	return null


func get_body_radius() -> float:
	return current_model.radius if current_model else 0.4

# True when the target is close enough to strike. Uses flat (ground) distance
# and both body sizes, so bigger models don't get stuck outside their reach.
func _in_attack_range() -> bool:
	if not is_instance_valid(attack_target):
		return false
	var offset := attack_target.global_position - global_position
	offset.y = 0.0
	var reach := get_body_radius() + attack_target.get_body_radius() + base_stats.attack_range_margin
	return offset.length() <= reach

func _apply_attack_hit() -> void:
	# The hit connected: the cooldown starts now.
	attack_cooldown_timer.start(get_attack_cooldown())
	deal_damage()
	if attack_target:
		if attack_target.current_state == UnitState.DEAD:
			clear_attack_target()
			find_new_random_attack_target()
	else:
		clear_attack_target()

## Playback speed of the attack animation (stat attack_speed).
## The "hit" event and the fallback delay both scale with it automatically.
func get_attack_speed() -> float:
	return maxf(base_stats.attack_speed, 0.1)

## Seconds between a hit connecting and the unit being able to attack again
## (stat attack_cooldown).
func get_attack_cooldown() -> float:
	return maxf(base_stats.attack_cooldown, 0.01)

func deal_damage() -> void:
	if is_instance_valid(attack_target) and attack_target.current_state != UnitState.DEAD:
		hit_unit(attack_target, base_stats.attack)
	else:
		find_new_random_attack_target()

## Damages `victim` with an attack value of `amount` (the victim's defense
## reduces it, see take_damage). Normal attacks and skills should both use this,
## because it also reports the aggression (which can make a neutral team turn
## hostile) and lets passives react.
func hit_unit(victim: BaseUnit, amount: int) -> void:
	if not is_instance_valid(victim) or victim.current_state == UnitState.DEAD:
		return
	victim.take_damage(amount, self)
	# Only a hit that connected counts as aggression.
	Diplomacy.report_attack(team, victim.team)
	if skills:
		skills.notify_damage_dealt(victim, amount)
	damage_dealt.emit()

## Restores health, never above the maximum.
func heal(amount: float) -> void:
	if current_state == UnitState.DEAD or amount <= 0.0:
		return
	base_stats.current_health_points = minf(
			base_stats.current_health_points + amount, base_stats.max_health_points)
	health_bar.progress_bar.value = base_stats.current_health_points

func take_damage(incoming_attack_stat: int, attacker: BaseUnit = null) -> void:
	if current_state == UnitState.DEAD:
		return
	#print("self base stats: " + str(base_stats))
	#print("enemy base stats: " + str(enemy_unit_target.base_stats))
	# Every point of defense counts for less than the one before: 0 takes full
	# damage, 100 takes half, 300 a quarter. Damage is never negative.
	var defense := maxf(base_stats.defense, 0.0)
	var damage_taken_amount := maxf(incoming_attack_stat * 100.0 / (defense + 100.0), 0.0)
	base_stats.current_health_points -= damage_taken_amount
	health_bar.progress_bar.value = base_stats.current_health_points
	if base_stats.current_health_points > 0:
		var can_flinch := animator != null and animator.has_state(&"hurt")
		var mid_swing := current_action == &"attack"
		# A skill being cast is either cancelled by the hit or, if it cannot be
		# interrupted, finishes without the unit flinching.
		if _skill_casting:
			if skills.active_skill.interruptible:
				_end_skill()
			else:
				can_flinch = false
		if can_flinch and (hurt_interrupts_attack or not mid_swing):
			if attack_hit_pending:
				_cancel_pending_attack()
			_play_action(&"hurt")
	if skills:
		skills.notify_damage_taken(attacker, damage_taken_amount)
	damage_taken.emit()

func check_unit_dead() -> void:
	if current_state == UnitState.DEAD:
		return
	if base_stats.current_health_points <= 0:
		change_state(UnitState.DEAD)
		_on_death_started()
		_play_action(&"death")
		GlobalSignals.unit_died.emit(self)

# The unit stays in the scene while its death animation plays, so switch off
# everything that would make it behave like a living unit.
func _on_death_started() -> void:
	# Dead units must not be picked as targets while the death animation plays.
	remove_from_group(Teams.group_name(team))
	_reset_skill_flags()
	if skills:
		skills.notify_death()
	velocity = Vector3.ZERO
	can_attack = false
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
	# Time only counts while the battle is not paused.
	var waited: float = 0.0
	while waited < corpse_linger_time:
		await get_tree().physics_frame
		if not is_inside_tree():
			return
		if not paused:
			waited += get_physics_process_delta_time()
	queue_free()

func on_attack_cooldown_timer_timeout() -> void:
	can_attack = true
	_end_attack_slowdown()

## Picks a random target among the living units this team is hostile to
## (within aggro_radius, if it is above 0). With none available, the unit
## drops its target and goes idle.
func find_new_random_attack_target() -> void:
	var candidates := get_hostile_units()
	if candidates.is_empty():
		clear_attack_target()
		return
	candidates.shuffle()
	set_attack_target(candidates.front())

## Every living unit that this unit's team is hostile to right now.
func get_hostile_units() -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	for other_team in Diplomacy.teams_hostile_to(team):
		for node in get_tree().get_nodes_in_group(Teams.group_name(other_team)):
			var other := node as BaseUnit
			if other == null or other.current_state == UnitState.DEAD:
				continue
			if aggro_radius > 0.0:
				var offset := other.global_position - global_position
				offset.y = 0.0
				if offset.length() > aggro_radius:
					continue
			result.append(other)
	return result

## Whether the unit may keep attacking this target after the relations changed.
## Player units keep manual orders unless the target became an ally.
## AI units override this to stop as soon as the target is no longer hostile.
func _may_keep_attacking(target: BaseUnit) -> bool:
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
	attack_cooldown_timer.paused = true
	if animator:
		animator.set_paused(true)

func resume() -> void:
	paused = false
	attack_cooldown_timer.paused = false
	if animator:
		animator.set_paused(false)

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
	legs = _find_legs(model)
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
	
	var standing := current_state == UnitState.IDLE and not paused and not is_turning \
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
		and (velocity.length() > 0.1 or is_turning)
	if moving and animator.has_state(&"walk"):
		animator.play(&"walk")
	else:
		animator.play(&"idle")

func _play_action(state: StringName, speed: float = 1.0) -> void:
	if animator and animator.has_state(state):
		attack_hit_pending = false
		action_playing = true
		current_action = state
		animator.play(state, speed, true)

func _on_action_finished(state: StringName) -> void:
	action_playing = false
	if _skill_active and _skill_casting and state == skills.active_skill.animation_state:
		_skill_anim_done = true
		_try_finish_skill()
	current_action = &""
	if state == &"attack" and attack_hit_pending \
			and animator and animator.has_event(&"attack", "hit"):
		_cancel_pending_attack()  # swing ended without ever firing "hit"
	if state == &"death":
		death_animation_finished.emit()
