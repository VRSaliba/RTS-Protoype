class_name BattleEndScreen
extends CanvasLayer
## The Victory or Defeat screen, shown by the level when the battle ends. It only reports
## which button was pressed, except for Statistics, which opens on top of it.

signal retry_pressed
signal squad_setup_pressed
signal choose_level_pressed
signal title_screen_pressed

const VICTORY_COLOR: Color = Color(1.0, 0.82, 0.3)
const DEFEAT_COLOR: Color = Color(1.0, 0.35, 0.3)

@onready var title_label: Label = %TitleLabel
@onready var reason_label: Label = %ReasonLabel
@onready var time_label: Label = %TimeLabel
@onready var optional_label: Label = %OptionalLabel
@onready var experience_grid: GridContainer = %ExperienceGrid
@onready var statistics_button: Button = %StatisticsButton
@onready var statistics: BattleStatistics = %BattleStatistics
@onready var retry_button: Button = %RetryButton
@onready var squad_setup_button: Button = %SquadSetupButton
@onready var choose_level_button: Button = %ChooseLevelButton
@onready var title_screen_button: Button = %TitleScreenButton


# No button takes the focus: the player may press Space to pause just as the battle ends, and
# that would press the button.
func _ready() -> void:
	statistics_button.pressed.connect(statistics.open)
	retry_button.pressed.connect(retry_pressed.emit)
	squad_setup_button.pressed.connect(squad_setup_pressed.emit)
	choose_level_button.pressed.connect(choose_level_pressed.emit)
	title_screen_button.pressed.connect(title_screen_pressed.emit)


func show_result(is_victory: bool, reason: String, time: String) -> void:
	title_label.text = "Victory" if is_victory else "Defeat"
	title_label.add_theme_color_override("font_color", VICTORY_COLOR if is_victory else DEFEAT_COLOR)
	reason_label.text = reason
	time_label.text = "Time: %s" % time


func show_optional_objective(is_completed: bool) -> void:
	optional_label.show()
	optional_label.text = "Optional objective completed" if is_completed else "Optional objective failed"
	if is_completed:
		optional_label.add_theme_color_override("font_color", VICTORY_COLOR)


## Lists what each unit got: its name, its experience and its level.
func show_experience(gains: Array[Squad.ExperienceGain]) -> void:
	experience_grid.visible = not gains.is_empty()
	for gain in gains:
		_add_experience_label(gain.unit_name)
		if gain.old_level >= LevelingRules.MAX_LEVEL:
			_add_experience_label("-")
			_add_experience_label("Max level")
			continue
		_add_experience_label("+%d exp" % gain.amount)
		if gain.new_level > gain.old_level:
			_add_experience_label("Level %d → %d" % [gain.old_level, gain.new_level]) \
					.add_theme_color_override("font_color", VICTORY_COLOR)
		else:
			_add_experience_label("Level %d" % gain.new_level)


func _add_experience_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 24)
	experience_grid.add_child(label)
	return label


## Leaves only Retry, for a level played on its own: the other screens do not exist there.
func hide_screen_buttons() -> void:
	squad_setup_button.hide()
	choose_level_button.hide()
	title_screen_button.hide()
