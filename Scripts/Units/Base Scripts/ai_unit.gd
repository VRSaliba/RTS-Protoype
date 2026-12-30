extends BaseUnit
class_name AIUnit
## AI-controlled unit. It serves every team the human does not control:
## set `team` to Ally, Neutral or Enemy in the editor.

## Emitted when a foreign team starts standing inside this unit's threat radius.
## Hook an animation, a sound or a "!" icon to it.
signal threat_warning_started(threat_team: Teams.Id)
## Emitted on EVERY unit of a team the moment that team turns hostile because of
## a threat (the unit that triggered it and all its teammates). It comes right
## before threat_warning_ended on the unit that triggered it. Also when the alarm wakes up a waiting enemy.
signal threat_triggered(threat_team: Teams.Id)
## Emitted when that warning ends, either because the intruders left or because
## the warning ran out and the unit's team turned hostile.
signal threat_warning_ended(threat_team: Teams.Id)

const THREAT_SCAN_INTERVAL: float = 0.25

## Whether this unit uses its active skill.
@export var uses_skill: bool = true

@export_group("Goal")
## The zone this unit wants to get to, for the enemies of an objective. Going there comes
## first, but when somebody hits it on the way it stops for a while to fight back. Once inside,
## it holds the zone: it attacks whoever comes in or within its reach, and goes back when a
## fight takes it out. Leave empty for a unit that just fights. Levels about holding a zone do not
## need it: their enemies go for the zone by themselves (see ZoneTactics).
@export var goal_zone: BattleZone
## On: the unit leaves the battle as soon as it gets to the zone. If it is the level's Target
## Enemy, the player loses.
@export var escapes_at_goal: bool = false
## On its way, the unit only fights back against units this close, in meters between the edges of
## both bodies, or that its main weapon reaches. It never chases anybody further away, so it
## cannot be lured back. Its other guns and artillery fire at them while it walks.
@export var fight_back_range: float = 4.0
## How long the unit fights back before it walks on, in seconds.
@export var fight_back_time: float = 4.0
## After fighting back, the unit walks at least this many seconds before it stops for another
## hit. A unit that is rooted or boxed in always fights back, because it cannot walk.
@export var fight_back_pause: float = 5.0

@export_group("Threat detection")
## Whether this unit takes part in threat detection. It only has an effect while
## Diplomacy.threat_detection_enabled is on and the unit's team is listed in
## Diplomacy.threat_detecting_teams (Neutral and Enemy by default).
@export var detects_threats: bool = true
## Foreign units closer than this (in meters) count as a threat.
## Keep it smaller than aggro_radius, so a provoked unit can reach the intruder.
@export var threat_radius: float = 8.0
## How long, in seconds, a team must stay inside the radius before this unit's
## team turns hostile to it. If the team leaves before that, the countdown resets.
@export var warning_time: float = 2.0
## Show an icon above the unit while it is warning a team (yellow, turning red).
@export var show_warning_icon: bool = true
## Optional picture for the icon. Leave empty to use a "!". The picture is
## tinted with the warning colors, so a white picture works best.
@export var warning_icon_texture: Texture2D
## Height of the icon above the unit's origin, in meters. Lower = closer to the unit.
@export var warning_icon_height: float = 1.8
## Size of the icon (1.0 = default size, 0.5 = half, 2.0 = double).
@export var warning_icon_scale: float = 1.0
## Color of the icon when the warning starts.
@export var warning_color_start: Color = Color(1.0, 0.8, 0.1)
## Color of the icon right before the threat triggers. The icon changes
## gradually from the start color to this one while the warning runs.
@export var warning_color_end: Color = Color(1.0, 0.1, 0.1)
## How high the icon hops, in meters, when the threat triggers.
@export var trigger_jump_height: float = 0.4
## How long the whole hop (up and down) takes, in seconds.
@export var trigger_jump_duration: float = 0.25
## How long, in seconds, the red icon stays after the hop has finished.
@export var trigger_icon_linger: float = 0.7
## Also play the alert (red icon + hop) when this unit's team is provoked by an
## attack, not only by a threat.
@export var alert_on_attack: bool = false

@export_group("Threat zone")
## Draw the threat radius on the ground (when the player switches the zones on).
@export var show_threat_zone: bool = true
## Ring color for Neutral units.
@export var neutral_zone_ring_color: Color = Color(0.3, 0.85, 1.0)
## Ring color for every other team (Enemy by default).
@export var enemy_zone_ring_color: Color = Color(1.0, 0.25, 0.2)
## Opacity of the fill (0 = invisible, 1 = solid). The fill uses the same color
## as the warning icon (Warning Color Start).
@export_range(0.0, 1.0, 0.01) var zone_fill_alpha: float = 0.15
## Thickness of the ring, in meters.
@export var zone_ring_width: float = 0.15

## Whether it stands still until the alarm of its section goes off (see UnitSection, which sets it).
var is_waiting: bool = false

var _threat_scan_timer: float = 0.0
# Teams.Id -> seconds that team has been inside the threat radius
var _warning_progress: Dictionary = {}
var _warning_icon: ThreatWarningIcon

# On the way to the goal zone: how long this unit keeps fighting, and how long until it may
# stop to fight back again.
var _fight_left: float = 0.0
var _fight_back_wait: float = 0.0
# True from the moment it is sent to the zone until it gets there or fights.
var _is_heading_to_goal: bool = false

func _ready() -> void:
	super()
	# Spread the scans out so that all units do not search on the same frame.
	_threat_scan_timer = randf() * THREAT_SCAN_INTERVAL
	if show_warning_icon:
		_create_warning_icon()
	if show_threat_zone:
		_create_threat_zone()
	Diplomacy.team_provoked.connect(_on_team_provoked)

func _create_threat_zone() -> void:
	var ring_color := neutral_zone_ring_color if team == Teams.Id.NEUTRAL else enemy_zone_ring_color
	var fill_color := warning_color_start
	fill_color.a = zone_fill_alpha
	var zone := ThreatZone.new()
	zone.setup(self, should_show_threat_zone, func() -> float: return threat_radius,
			ring_color, fill_color, zone_ring_width)
	add_child(zone)

## Whether this unit's threat zone should be drawn right now: only while the unit
## is alive, takes part in threat detection, and at least one foreign team could
## still provoke its team (a team that is already hostile no longer matters).
func should_show_threat_zone() -> bool:
	if current_state == UnitState.DEAD or not _is_threat_detection_active():
		return false
	for other_team: Teams.Id in Teams.Id.values():
		if Diplomacy.get_stance(team, other_team) == Teams.Stance.NEUTRAL:
			return true
	return false

func _create_warning_icon() -> void:
	_warning_icon = ThreatWarningIcon.new()
	_warning_icon.configure(warning_icon_texture, warning_icon_height, warning_icon_scale,
			trigger_jump_height, trigger_jump_duration, trigger_icon_linger,
			warning_color_start, warning_color_end)
	add_child(_warning_icon)
	threat_warning_started.connect(_warning_icon.on_warning_started)
	threat_warning_ended.connect(_warning_icon.on_warning_ended)
	threat_triggered.connect(_warning_icon.on_threat_triggered)

func _physics_process(delta: float) -> void:
	super(delta)
	if current_state == UnitState.DEAD:
		return
	_update_threat_detection(delta)

func _acts_by_itself() -> bool:
	return not is_waiting

func _casts_by_itself() -> bool:
	return uses_skill and not is_waiting

# While it waits, nobody is worth attacking, not even for its guns.
func get_hostile_units() -> Array[BaseUnit]:
	if is_waiting:
		return []
	return super()

## The alarm of its section went off. Enemies show it with the red icon of a warning that ran out.
func wake_up() -> void:
	is_waiting = false
	if current_state != UnitState.DEAD and Diplomacy.is_hostile(team, Teams.Id.PLAYER):
		threat_triggered.emit(Teams.Id.PLAYER)

# --- Goal zone ---------------------------------------------------------------

# Getting to its zone comes first. Only a taunt takes the unit off its way.
func _follows_marks() -> bool:
	return goal_zone == null

func get_distance_to_goal(from: Vector3 = global_position) -> float:
	if goal_zone == null:
		return INF
	var offset := goal_zone.global_position - from
	return maxf(Vector2(offset.x, offset.z).length() - goal_zone.radius, 0.0)

func _update_target_scan(delta: float) -> void:
	if is_waiting:
		return
	if goal_zone == null:
		super(delta)
	elif not paused and current_state != UnitState.DEAD:
		_update_goal(delta)

# Decides between walking to the goal zone, holding it and fighting.
func _update_goal(delta: float) -> void:
	var is_inside := goal_zone.has_unit(self)
	if is_inside:
		_is_heading_to_goal = false
		if escapes_at_goal:
			leave_battle()
			return
	if current_state == UnitState.ATTACKING:
		# Inside the zone the fight can go on. Outside, it is only a stop on the way.
		_fight_left = fight_back_time if is_inside else _fight_left - delta
		var is_over := _fight_left <= 0.0 \
				or (not is_inside and is_alive(attack_target) and not _is_close_to_fight(attack_target))
		if is_over and not is_attack_landing():
			_fight_back_wait = fight_back_pause
			_walk_to_goal()
		else:
			_update_fight(delta)
		return
	_fight_back_wait -= delta
	if current_state == UnitState.USING_SKILL:
		return
	_scan_timer -= delta
	if _scan_timer > 0.0:
		return
	_scan_timer = scan_interval
	if is_inside:
		var target := _find_target()
		if target:
			_start_fight(target)
	elif current_state == UnitState.IDLE:
		# Still outside after walking there: something is in the way, so fight first.
		if _is_heading_to_goal:
			_start_fight(find_closest_target())
		if current_state == UnitState.IDLE:
			_walk_to_goal()

func _walk_to_goal() -> void:
	walk_to(get_ground_below(goal_zone.global_position + Vector3.UP))
	_is_heading_to_goal = true

func _start_fight(target: BaseUnit) -> void:
	_is_heading_to_goal = false
	_fight_left = fight_back_time
	set_attack_target(target)

# Whether fighting `unit` on the way does not take this unit off its way.
func _is_close_to_fight(unit: BaseUnit) -> bool:
	return edge_distance_to(unit) <= fight_back_range or (main_weapon and main_weapon.can_reach(unit))

# A unit with a goal zone does not go far for a target. In the zone it fights who is there too or who
# its main weapon reaches, and on the way only who is close.
func _find_target() -> BaseUnit:
	if goal_zone == null:
		return super()
	var is_inside := goal_zone.has_unit(self)
	var too_far: Array[BaseUnit] = []
	for unit in get_hostile_units():
		var in_reach := goal_zone.has_unit(unit) or (main_weapon and main_weapon.can_reach(unit)) \
				if is_inside else _is_close_to_fight(unit)
		if not in_reach:
			too_far.append(unit)
	return find_best_target(too_far)

# Called when the unit's target dies. A unit with a goal zone does not go after the next one
# across the map.
func attack_best_target() -> void:
	if goal_zone == null:
		super()
	elif goal_zone.has_unit(self):
		set_attack_target(_find_target())
	else:
		clear_attack_target()

func take_damage(amount: float, physical_part: float, credit: UnitBattleStats.Source,
		attacker: BaseUnit = null, is_direct: bool = true, is_crit: bool = false) -> float:
	var damage := super(amount, physical_part, credit, attacker, is_direct, is_crit)
	if goal_zone and is_alive(attacker) and Diplomacy.is_hostile(team, attacker.team):
		_react_to_attack(attacker)
	return damage

# Fights back against `attacker`, or against somebody closer when it is too far away.
func _react_to_attack(attacker: BaseUnit) -> void:
	var cannot_walk := is_rooted() or stuck_seconds >= DetourPlanner.JAMMED_TIME
	if not current_state in [UnitState.IDLE, UnitState.MOVING] or is_disarmed() \
			or (_fight_back_wait > 0.0 and not cannot_walk):
		return
	var target := attacker if _is_close_to_fight(attacker) else find_closest_target()
	if target and _is_close_to_fight(target):
		_start_fight(target)

## Leaves the battle alive. From here on everybody treats the unit like a dead one, and it stays
## hidden for a moment because shots and effects can still be about it.
func leave_battle() -> void:
	battle_stats.add_escape()
	change_state(UnitState.DEAD)
	_on_death_started()
	hide()
	GlobalSignals.unit_escaped.emit(self)
	await wait_battle_time(corpse_linger_time)
	queue_free()

# --- Threat detection --------------------------------------------------------

func _is_threat_detection_active() -> bool:
	return Diplomacy.threat_detection_enabled \
			and detects_threats \
			and Diplomacy.threat_detecting_teams.has(team)

# A dead unit warns nobody: this also hides the icon on the corpse.
func _on_death_started() -> void:
	super()
	_clear_warnings()

func _update_threat_detection(delta: float) -> void:
	# Time stands still while the battle is paused.
	if paused:
		return
	if not _is_threat_detection_active():
		_clear_warnings()
		return
	_threat_scan_timer -= delta
	if _threat_scan_timer > 0.0:
		return
	_threat_scan_timer = THREAT_SCAN_INTERVAL
	
	var present := _teams_inside_threat_radius()
	
	# Teams that walked away: their countdown is cancelled.
	for threat_team: Teams.Id in _warning_progress.keys():
		if not present.has(threat_team):
			_warning_progress.erase(threat_team)
			threat_warning_ended.emit(threat_team)
	
	for threat_team in present:
		if not _warning_progress.has(threat_team):
			_warning_progress[threat_team] = 0.0
			threat_warning_started.emit(threat_team)
		_warning_progress[threat_team] += THREAT_SCAN_INTERVAL
		if _warning_progress[threat_team] >= warning_time:
			_warning_progress.erase(threat_team)
			# This provokes the whole team. Every unit of it (this one included)
			# gets threat_triggered through _on_team_provoked().
			Diplomacy.report_threat(threat_team, team)
			threat_warning_ended.emit(threat_team)
	
	_update_warning_icon_progress()

# Every unit of a provoked team reacts, not only the one that triggered it.
func _on_team_provoked(provoked_team: Teams.Id, aggressor_team: Teams.Id,
		reason: Teams.Provocation) -> void:
	if provoked_team != team or current_state == UnitState.DEAD:
		return
	if reason == Teams.Provocation.ATTACK and not alert_on_attack:
		return
	threat_triggered.emit(aggressor_team)

# Tells the icon how close the most advanced warning is to triggering.
func _update_warning_icon_progress() -> void:
	if _warning_icon == null or _warning_progress.is_empty():
		return
	var longest: float = 0.0
	for threat_team in _warning_progress:
		longest = maxf(longest, _warning_progress[threat_team])
	var total: float = maxf(warning_time, 0.001)
	_warning_icon.update_progress(longest / total,
			minf((longest + THREAT_SCAN_INTERVAL) / total, 1.0), THREAT_SCAN_INTERVAL)

# Teams that this unit's team is merely neutral toward (not allied, not already
# hostile) and that have at least one living unit inside the threat radius.
func _teams_inside_threat_radius() -> Array[Teams.Id]:
	var result: Array[Teams.Id] = []
	for other_team: Teams.Id in Teams.Id.values():
		if Diplomacy.get_stance(team, other_team) != Teams.Stance.NEUTRAL:
			continue
		for unit in get_living_units(other_team):
			if ground_distance_to(unit) <= threat_radius:
				result.append(other_team)
				break
	return result

func _clear_warnings() -> void:
	for threat_team: Teams.Id in _warning_progress.keys():
		threat_warning_ended.emit(threat_team)
	_warning_progress.clear()
