extends BaseUnit
class_name AIUnit
## AI-controlled unit. It serves every team the human does not control:
## set `team` to Ally, Neutral or Enemy in the editor.

## Emitted when a foreign team starts standing inside this unit's threat radius.
## Hook an animation, a sound or a "!" icon to it.
signal threat_warning_started(threat_team: Teams.Id)
## Emitted on EVERY unit of a team the moment that team turns hostile because of
## a threat (the unit that triggered it and all its teammates). It comes right
## before threat_warning_ended on the unit that triggered it.
signal threat_triggered(threat_team: Teams.Id)
## Emitted when that warning ends, either because the intruders left or because
## the warning ran out and the unit's team turned hostile.
signal threat_warning_ended(threat_team: Teams.Id)

const THREAT_SCAN_INTERVAL: float = 0.25

## How often an idle unit looks for something to attack, in seconds.
@export var scan_interval: float = 0.5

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
## How far above the unit's origin the disc floats, in meters. It can be negative:
## if the unit's origin is 0.8 m above the ground, -0.75 puts the disc just above it.
## Raise it a little if the ground hides parts of the disc.
@export var zone_height_offset: float = -0.75

var _scan_timer: float = 0.0
var _threat_scan_timer: float = 0.0
# Teams.Id -> seconds that team has been inside the threat radius
var _warning_progress: Dictionary = {}
var _warning_icon: ThreatWarningIcon

func _ready() -> void:
	super()
	# Legacy group, still used by other scripts until they are cleaned up.
	if team == Teams.Id.ENEMY:
		add_to_group("enemy_units")
	# Spread the scans out so that all units do not search on the same frame.
	_scan_timer = randf() * scan_interval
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
			ring_color, fill_color, zone_ring_width, func() -> float: return zone_height_offset)
	add_child(zone)

## Whether this unit's threat zone should be drawn right now: only while the unit
## is alive, takes part in threat detection, and at least one foreign team could
## still provoke its team (a team that is already hostile no longer matters).
func should_show_threat_zone() -> bool:
	if current_state == UnitState.DEAD or not _is_threat_detection_active():
		return false
	for other_team: Teams.Id in Teams.Id.values():
		if other_team != team and Diplomacy.get_stance(team, other_team) == Teams.Stance.NEUTRAL:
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
	if current_state != UnitState.IDLE:
		return
	# Idle AI units keep looking for hostile units. This also covers a neutral
	# unit whose team has just been provoked, and units that were ready before
	# the other team had spawned.
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = scan_interval
		find_new_random_attack_target()

# AI units stop attacking as soon as the target is no longer hostile, for
# example when a provoked neutral team has calmed down.
func _may_keep_attacking(target: BaseUnit) -> bool:
	return Diplomacy.is_hostile(team, target.team)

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
		if other_team == team:
			continue
		if Diplomacy.get_stance(team, other_team) != Teams.Stance.NEUTRAL:
			continue
		for node in get_tree().get_nodes_in_group(Teams.group_name(other_team)):
			var other := node as BaseUnit
			if other == null or other.current_state == UnitState.DEAD:
				continue
			var offset := other.global_position - global_position
			offset.y = 0.0
			if offset.length() <= threat_radius:
				result.append(other_team)
				break
	return result

func _clear_warnings() -> void:
	if _warning_progress.is_empty():
		return
	for threat_team: Teams.Id in _warning_progress.keys():
		threat_warning_ended.emit(threat_team)
	_warning_progress.clear()
