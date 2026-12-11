extends Node
## Autoload. Register it in Project Settings > Globals > Autoload with the name
## "Diplomacy" (do NOT give this script a class_name, it would clash with the
## autoload name).
##
## Answers one question: "how does team A treat team B right now?"
##
## Two layers:
##  1. BASE: a fixed matrix. It is never modified during play.
##  2. Grudges: temporary "hostile" overrides, created when a neutral team is
##     provoked. They expire on their own, so the base matrix stays intact.
##
## Relations are directed (BASE[from][to]), so asymmetric relations are possible,
## although the default matrix below happens to be symmetric.

## Emitted whenever any stance changes (a grudge starts or expires, or reset()).
## Units listen to this to pick new targets, drop old ones and refresh detection.
signal relations_changed

## Emitted once for every team that has just turned hostile because it was
## provoked (not when an existing grudge is merely refreshed). Every unit of
## `provoked_team` can react to it, not only the one that was hit or threatened.
signal team_provoked(provoked_team: Teams.Id, aggressor_team: Teams.Id, reason: Teams.Provocation)

const H := Teams.Stance.HOSTILE
const N := Teams.Stance.NEUTRAL
const A := Teams.Stance.ALLIED

## BASE[from][to]. Rows and columns follow the order of Teams.Id:
## PLAYER, ALLY, NEUTRAL, ENEMY.
const BASE: Array = [
	#  to: PLAYER ALLY NEUTRAL ENEMY
	[A, A, N, H],  # from PLAYER
	[A, A, N, H],  # from ALLY
	[N, N, A, N],  # from NEUTRAL
	[H, H, N, A],  # from ENEMY
]

## How many hits a team must land on a team that is neutral toward it before
## that team turns hostile. 1 = the first hit provokes. Raise it to tolerate
## accidents (area damage, stray shots).
var provoke_hit_threshold: int = 1
## Seconds of battle time a grudge lasts. Every new hostile act between the two
## sides restarts the countdown.
var calm_down_time: float = 15.0
## Hits older than this are forgotten and no longer count toward the threshold.
var hit_memory_time: float = 10.0

## Master switch for the "threat radius" feature: neutral units that notice a
## foreign unit standing too close for too long provoke their team, even if
## nobody attacks. Off by default. Flip it from anywhere, at any time:
## Diplomacy.threat_detection_enabled = true
## (Individual units can also opt out, see AIUnit.detects_threats.)
var threat_detection_enabled: bool = false
## Which teams' units take part in threat detection (when the switch above is
## on). Enemy units are provoked by neutral units that come too close, and
## neutral units by anyone who is not their ally. Add or remove teams at any time,
## for example: Diplomacy.threat_detecting_teams.erase(Teams.Id.ENEMY)
var threat_detecting_teams: Array[Teams.Id] = [Teams.Id.NEUTRAL, Teams.Id.ENEMY]

## Set this from the battle level in pause_game()/unpause_game(), so that grudge
## timers do not run while the battle is paused.
var paused: bool = false

var _game_time: float = 0.0
var _expiry_check_timer: float = 0.0
# pair key -> battle time at which the grudge ends
var _grudges: Dictionary = {}
# pair key -> [hit count, battle time of the last hit]
var _hit_log: Dictionary = {}

func _process(delta: float) -> void:
	if paused:
		return
	_game_time += delta
	_expiry_check_timer += delta
	if _expiry_check_timer >= 0.25:
		_expiry_check_timer = 0.0
		_expire_grudges()

# --- Queries -----------------------------------------------------------------

## How `from` treats `to` right now.
func get_stance(from: Teams.Id, to: Teams.Id) -> Teams.Stance:
	if _grudges.has(_key(from, to)):
		return Teams.Stance.HOSTILE
	return BASE[from][to]

func is_hostile(from: Teams.Id, to: Teams.Id) -> bool:
	return get_stance(from, to) == Teams.Stance.HOSTILE

func is_allied(from: Teams.Id, to: Teams.Id) -> bool:
	return get_stance(from, to) == Teams.Stance.ALLIED

## Every team that `team` would attack on sight right now.
func teams_hostile_to(team: Teams.Id) -> Array[Teams.Id]:
	var result: Array[Teams.Id] = []
	for other: Teams.Id in Teams.Id.values():
		if is_hostile(team, other):
			result.append(other)
	return result

## A team plus every team it is allied with in the BASE matrix.
## PLAYER and ALLY form one bloc, so provoking one provokes both.
func bloc_of(team: Teams.Id) -> Array[Teams.Id]:
	var result: Array[Teams.Id] = []
	for other: Teams.Id in Teams.Id.values():
		if BASE[team][other] == Teams.Stance.ALLIED:
			result.append(other)
	return result

# --- Events ------------------------------------------------------------------

## Call this every time a unit of `attacker_team` damages a unit of `victim_team`.
## If the victim's team is only neutral toward the attacker's team, enough hits
## will make the victim's team (and the attacker's whole bloc) hostile to each
## other for calm_down_time seconds.
func report_attack(attacker_team: Teams.Id, victim_team: Teams.Id) -> void:
	var base_stance: Teams.Stance = BASE[victim_team][attacker_team]
	# Friendly fire is not handled here, and hostile teams need no provocation.
	if base_stance != Teams.Stance.NEUTRAL:
		return
	
	var key := _key(victim_team, attacker_team)
	# Already at war: every new hit keeps the grudge fresh.
	if _grudges.has(key):
		_provoke(victim_team, attacker_team, Teams.Provocation.ATTACK)
		return
	
	var entry: Array = _hit_log.get(key, [0, _game_time])
	if _game_time - float(entry[1]) > hit_memory_time:
		entry[0] = 0
	entry[0] = int(entry[0]) + 1
	entry[1] = _game_time
	_hit_log[key] = entry
	
	if int(entry[0]) >= provoke_hit_threshold:
		_provoke(victim_team, attacker_team, Teams.Provocation.ATTACK)

## Call this when `threat_team` does something threatening to `victim_team`
## without hitting it (for example walking into a neutral's warning radius).
## It provokes immediately.
func report_threat(threat_team: Teams.Id, victim_team: Teams.Id) -> void:
	if BASE[victim_team][threat_team] != Teams.Stance.NEUTRAL:
		return
	_provoke(victim_team, threat_team, Teams.Provocation.THREAT)

## Wipes every grudge and hit. Call it at the start of each battle, because
## autoloads survive scene changes.
func reset() -> void:
	_grudges.clear()
	_hit_log.clear()
	_game_time = 0.0
	_expiry_check_timer = 0.0
	paused = false
	relations_changed.emit()

# --- Internals ---------------------------------------------------------------

func _provoke(victim_team: Teams.Id, aggressor_team: Teams.Id, reason: Teams.Provocation) -> void:
	var changed := false
	var provoked_teams: Array[Teams.Id] = []
	var ends_at := _game_time + calm_down_time
	for victim: Teams.Id in bloc_of(victim_team):
		var victim_changed := false
		for aggressor: Teams.Id in bloc_of(aggressor_team):
			# Teams that are already allied (or the same team) never fight.
			if BASE[victim][aggressor] == Teams.Stance.ALLIED:
				continue
			# Both directions: the victims hit back, and the aggressors may
			# now defend themselves against the victims.
			for pair: Array in [[victim, aggressor], [aggressor, victim]]:
				if BASE[pair[0]][pair[1]] == Teams.Stance.HOSTILE:
					continue
				var key := _key(pair[0], pair[1])
				if not _grudges.has(key):
					changed = true
					victim_changed = true
				_grudges[key] = ends_at
		if victim_changed:
			provoked_teams.append(victim)
	_hit_log.erase(_key(victim_team, aggressor_team))
	if changed:
		relations_changed.emit()
		for provoked_team in provoked_teams:
			team_provoked.emit(provoked_team, aggressor_team, reason)

func _expire_grudges() -> void:
	var expired: Array = []
	for key: int in _grudges:
		if _game_time >= float(_grudges[key]):
			expired.append(key)
	if expired.is_empty():
		return
	for key: int in expired:
		_grudges.erase(key)
	relations_changed.emit()

func _key(from: Teams.Id, to: Teams.Id) -> int:
	return int(from) * 10 + int(to)
