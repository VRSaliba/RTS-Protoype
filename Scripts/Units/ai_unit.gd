extends BaseUnit
class_name AIUnit
## AI-controlled unit. It serves every team the human does not control:
## set `team` to Ally, Neutral or Enemy in the editor.

## Emitted when a foreign team starts standing inside this unit's threat radius.
## Hook an animation, a sound or a "!" icon to it.
signal threat_warning_started(threat_team: Teams.Id)
## Emitted when that warning ends, either because the intruders left or because
## the warning ran out and the unit's team turned hostile.
signal threat_warning_ended(threat_team: Teams.Id)

const THREAT_SCAN_INTERVAL: float = 0.25

## How often an idle unit looks for something to attack, in seconds.
@export var scan_interval: float = 0.5

@export_group("Threat detection")
## Whether this unit takes part in threat detection. It only has an effect while
## Diplomacy.threat_detection_enabled is on, and only for Neutral units.
@export var detects_threats: bool = true
## Foreign units closer than this (in meters) count as a threat.
## Keep it smaller than aggro_radius, so a provoked unit can reach the intruder.
@export var threat_radius: float = 8.0
## How long, in seconds, a team must stay inside the radius before this unit's
## team turns hostile to it. If the team leaves before that, the countdown resets.
@export var warning_time: float = 2.0

var _scan_timer: float = 0.0
var _threat_scan_timer: float = 0.0
# Teams.Id -> seconds that team has been inside the threat radius
var _warning_progress: Dictionary = {}

func _ready() -> void:
	super()
	# Legacy group, still used by other scripts until they are cleaned up.
	if team == Teams.Id.ENEMY:
		add_to_group("enemy_units")
	# Spread the scans out so that all units do not search on the same frame.
	_scan_timer = randf() * scan_interval
	_threat_scan_timer = randf() * THREAT_SCAN_INTERVAL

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
	# Only Neutral units get provoked by proximity. To allow other teams, change
	# this condition (but note that an Enemy unit would then be provoked by
	# neutral units walking past it).
	return Diplomacy.threat_detection_enabled and detects_threats and team == Teams.Id.NEUTRAL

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
			threat_warning_ended.emit(threat_team)
			Diplomacy.report_threat(threat_team, team)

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
