class_name UnitStatistics
extends VBoxContainer
## Everything one unit did in a battle: its totals on the left, and what each of its weapons and skills
## did on the right. Part of BattleStatistics.

signal previous_pressed
signal next_pressed

const TITLES: PackedStringArray = ["Source", "Physical", "Magic", "Share", "Hits", "Crits", "Kills",
		"Healing", "Control", "Debuffs"]

@onready var icon_slot: IconSlot = %UnitIcon
@onready var name_label: Label = %UnitName
@onready var mvp_label: Label = %MvpLabel
@onready var score_label: Label = %ScoreLabel
@onready var fate_label: Label = %UnitFate
@onready var previous_button: Button = %PreviousButton
@onready var next_button: Button = %NextButton
@onready var totals: VBoxContainer = %Totals
@onready var source_table: StatisticsTable = %SourceTable


func _ready() -> void:
	previous_button.pressed.connect(previous_pressed.emit)
	next_button.pressed.connect(next_pressed.emit)


## `has_others`: whether there are other units to go to with the Previous and Next buttons.
func show_unit(stats: UnitBattleStats, unit_name: String, has_others: bool) -> void:
	icon_slot.show_icon(stats.icon, unit_name)
	name_label.text = "%s (Lv %d)" % [unit_name, stats.level]
	fate_label.text = UnitTypes.get_role_name(stats.role) + ", "
	fate_label.text += "survived" if stats.fate == UnitBattleStats.Fate.SURVIVED \
			else BattleStatistics.format_fate(stats).to_lower()
	previous_button.visible = has_others
	next_button.visible = has_others
	_show_totals(stats)
	_show_sources(stats)


## `score` is what decides the MVP, or below 0 when the unit's team has none.
func show_score(score: float, is_mvp: bool) -> void:
	mvp_label.visible = is_mvp
	score_label.visible = score >= 0.0
	score_label.text = "Score %.1f of %d" % [score, MvpRules.MAX_SCORE]


func _show_totals(stats: UnitBattleStats) -> void:
	for child in totals.get_children():
		totals.remove_child(child)
		child.queue_free()
	var hits := stats.get_total("hits")
	var crits := stats.get_total("crits")
	_add_section("Offense", {
		"Physical damage": _number(stats.get_total("physical_damage")),
		"Magic damage": _number(stats.get_total("magic_damage")),
		"Biggest hit": _number(stats.get_biggest_hit()),
		"Critical hits": "%d of %d (%d%%)" % [crits, hits, roundi(100.0 * crits / maxf(hits, 1.0))],
		"Kills": _number(stats.get_total("kills")),
		"Assists": str(stats.assists),
	})
	_add_section("Defense", {
		"Physical damage taken": _number(stats.physical_taken),
		"Magic damage taken": _number(stats.magic_taken),
		"Blocked by physical defense": _number(stats.physical_blocked),
		"Blocked by magic defense": _number(stats.magic_blocked),
		"Targeted (all enemies added)": "%.1f s" % stats.targeted_time,
	})
	var support := {
		"Healing done": _number(stats.get_total("healing")),
		"Healing received": _number(stats.healing_received),
		"Skill uses": str(stats.skill_uses),
	}
	var control := stats.get_control_by_name()
	if control.is_empty():
		support["Control"] = "0.0 s"
	for control_name in control:
		support["Control: " + control_name.to_lower()] = "%.1f s" % control[control_name]
	support["Debuffs"] = "%.1f s" % stats.get_total("debuff_time")
	_add_section("Support", support)


# A title and one line per entry of `lines`: what it is -> its value.
func _add_section(title: String, lines: Dictionary) -> void:
	var title_label := Label.new()
	title_label.text = title
	title_label.add_theme_font_size_override("font_size", 26)
	title_label.add_theme_color_override("font_color", StatisticsTable.BEST_COLOR)
	totals.add_child(title_label)
	var grid := GridContainer.new()
	grid.columns = 2
	totals.add_child(grid)
	for line_name: String in lines:
		var line_label := Label.new()
		line_label.text = line_name
		line_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line_label.add_theme_color_override("font_color", StatisticsTable.TITLE_COLOR)
		var value_label := Label.new()
		value_label.text = lines[line_name]
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		for label: Label in [line_label, value_label]:
			label.add_theme_font_size_override("font_size", 20)
			grid.add_child(label)


# The weapons and skills, the one with the most damage first. The ones that did nothing that is
# counted, like a passive that changes a stat, are left out.
func _show_sources(stats: UnitBattleStats) -> void:
	var sources := stats.get_sources().filter(
			func(source: UnitBattleStats.Source) -> bool: return source.has_done_something())
	sources.sort_custom(func(a: UnitBattleStats.Source, b: UnitBattleStats.Source) -> bool:
		return a.get_damage() > b.get_damage())
	var damage := stats.get_damage()
	var icons: Array[Texture2D] = []
	var rows: Array[PackedStringArray] = []
	for source: UnitBattleStats.Source in sources:
		icons.append(source.resource.icon)
		rows.append(PackedStringArray([
			"%s (%s)" % [source.resource.name, _get_kind(source.resource)],
			_number(source.physical_damage),
			_number(source.magic_damage),
			"%d%%" % roundi(100.0 * source.get_damage() / maxf(damage, 1.0)),
			str(source.hits),
			str(source.crits),
			str(source.kills),
			_number(source.healing),
			"%.1f s" % source.get_control_time(),
			"%.1f s" % source.debuff_time,
		]))
	source_table.show_rows(TITLES, icons, rows)


func _get_kind(resource: Resource) -> String:
	if resource is ItemData:
		return ItemData.Slot.find_key(resource.slot).to_lower()
	return "skill" if resource is ActiveSkillData else "passive"


func _number(value: float) -> String:
	return str(roundi(value))
