class_name BattleStatistics
extends Control
## The statistics of a battle, opened from the Victory or Defeat screen. The first view is a table of
## one team at a time. Pressing a unit shows the second one, with everything it did and which weapons
## and skills it did it with (see UnitStatistics). The MVP of each team glows.

const TEAM_NAMES: Dictionary[Teams.Id, String] = {
	Teams.Id.PLAYER: "Player",
	Teams.Id.ALLY: "Ally",
	Teams.Id.NEUTRAL: "Neutral",
	Teams.Id.ENEMY: "Enemy",
}
const TITLES: PackedStringArray = ["Unit", "Physical dealt", "Magic dealt", "Physical taken",
		"Magic taken", "Healing", "Kills", "Assists", "Control", "Survived"]

## Chooses the MVP of each team.
@export var mvp_rules: MvpRules

@onready var team_view: Control = %TeamView
@onready var team_buttons: HBoxContainer = %TeamButtons
@onready var team_table: StatisticsTable = %TeamTable
@onready var unit_view: UnitStatistics = %UnitView
@onready var back_button: Button = %BackButton

# The units of each team that was in the battle, in the order they joined.
var _teams: Dictionary[Teams.Id, Array] = {}
# What the player calls each unit: its name, with a number when its team has several like it.
var _names: Dictionary[UnitBattleStats, String] = {}
# The score of every unit in a team with an MVP, and those MVPs.
var _scores: Dictionary[UnitBattleStats, float] = {}
var _mvps: Array[UnitBattleStats] = []
var _shown_team: Teams.Id
var _shown_unit: int = 0


func _ready() -> void:
	hide()
	back_button.pressed.connect(_go_back)
	team_table.row_pressed.connect(_show_unit)
	unit_view.previous_pressed.connect(_change_unit.bind(-1))
	unit_view.next_pressed.connect(_change_unit.bind(1))


# Esc goes back like the button, instead of opening the pause menu.
func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		_go_back()
		get_viewport().set_input_as_handled()


## Call once, before opening it. Only the teams with units in `units` get a button.
## `battle_time` is how long the battle was, in seconds.
func setup(units: Array[UnitBattleStats], battle_time: float) -> void:
	var group := ButtonGroup.new()
	for team: Teams.Id in Teams.Id.values():
		var members := units.filter(func(stats: UnitBattleStats) -> bool: return stats.team == team)
		if members.is_empty():
			continue
		_teams[team] = members
		_name_units(members)
		var scores := mvp_rules.get_scores(members, battle_time)
		_scores.merge(scores)
		if not scores.is_empty():
			_mvps.append(mvp_rules.get_mvp(scores))
		var button := Button.new()
		button.text = TEAM_NAMES[team]
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2(200, 56)
		button.pressed.connect(_show_team.bind(team))
		team_buttons.add_child(button)


## Opens the table of the first team, which is the player's.
func open() -> void:
	show()
	var first: Button = team_buttons.get_child(0)
	first.button_pressed = true
	_show_team(_teams.keys()[0])


## A time in the battle, like 1:05.
static func format_time(seconds: float) -> String:
	@warning_ignore("integer_division")
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


static func format_fate(stats: UnitBattleStats) -> String:
	match stats.fate:
		UnitBattleStats.Fate.DIED: return "Died at " + format_time(stats.left_at)
		UnitBattleStats.Fate.ESCAPED: return "Escaped at " + format_time(stats.left_at)
	return "Yes"


func _name_units(members: Array) -> void:
	var counts: Dictionary[String, int] = {}
	for stats: UnitBattleStats in members:
		counts[stats.unit_name] = counts.get(stats.unit_name, 0) + 1
		var number := counts[stats.unit_name]
		_names[stats] = stats.unit_name if number == 1 else "%s %d" % [stats.unit_name, number]


func _show_team(team: Teams.Id) -> void:
	_shown_team = team
	unit_view.hide()
	team_view.show()
	var icons: Array[Texture2D] = []
	var rows: Array[PackedStringArray] = []
	# The numbers of every unit, in the order of the columns after the name.
	var numbers: Array[PackedFloat32Array] = []
	var mvp_row := -1
	for stats: UnitBattleStats in _teams[team]:
		var values := PackedFloat32Array([stats.get_total("physical_damage"), stats.get_total("magic_damage"),
				stats.physical_taken, stats.magic_taken, stats.get_total("healing"), stats.get_total("kills"),
				stats.assists, stats.get_control_time()])
		numbers.append(values)
		icons.append(stats.icon)
		var unit_text := "%s (Lv %d)" % [_names[stats], stats.level]
		if stats in _mvps:
			unit_text += "  MVP"
			mvp_row = rows.size()
		var row := PackedStringArray([unit_text])
		for i in values.size() - 1:
			row.append(str(roundi(values[i])))
		row.append("%.1f s" % values[-1])
		row.append(format_fate(stats))
		rows.append(row)
	var highlighted := _find_best(numbers)
	if mvp_row >= 0:
		highlighted.append(Vector2i(0, mvp_row))
	team_table.show_rows(TITLES, icons, rows, highlighted, mvp_row)


# The cells with the highest number of their column. Nothing stands out in a team of one.
func _find_best(numbers: Array[PackedFloat32Array]) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	if numbers.size() < 2:
		return best
	for column in numbers[0].size():
		var highest := 0.0
		for values in numbers:
			highest = maxf(highest, values[column])
		for row in numbers.size():
			if highest > 0.0 and is_equal_approx(numbers[row][column], highest):
				best.append(Vector2i(column + 1, row))
	return best


func _show_unit(index: int) -> void:
	_shown_unit = index
	team_view.hide()
	unit_view.show()
	var stats: UnitBattleStats = _teams[_shown_team][index]
	unit_view.show_unit(stats, _names[stats], _teams[_shown_team].size() > 1)
	unit_view.show_score(_scores.get(stats, -1.0), stats in _mvps)


func _change_unit(step: int) -> void:
	_show_unit(posmod(_shown_unit + step, _teams[_shown_team].size()))


# From a unit to its team, and from there to the Victory or Defeat screen.
func _go_back() -> void:
	if unit_view.visible:
		_show_team(_shown_team)
	else:
		hide()
