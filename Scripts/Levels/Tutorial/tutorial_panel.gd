class_name TutorialPanel
extends Control
## The guide of the tutorial, on the left of the screen: the text of a step, its tasks and the
## buttons to change step. It also draws a frame around the control the step is about.

signal back_pressed
signal next_pressed

## Color of the keys and names in the texts (everything in bold), and of the task to do now.
@export var key_color: Color = Color(1.0, 0.86, 0.35)
## Color of a task the player did.
@export var done_color: Color = Color(0.45, 0.9, 0.45)
## Space between the frame and the control inside it, in pixels.
@export var highlight_margin: float = 6.0
## Seconds the frame takes to fade out and in again.
@export var highlight_pulse_time: float = 1.2

@onready var count_label: Label = %CountLabel
@onready var title_label: Label = %TitleLabel
@onready var text_label: RichTextLabel = %TextLabel
@onready var task_list: VBoxContainer = %TaskList
@onready var back_button: Button = %BackButton
@onready var next_button: Button = %NextButton
@onready var highlight: Panel = %Highlight

var _step: TutorialStep
var _is_last: bool = false


func _ready() -> void:
	back_button.pressed.connect(back_pressed.emit)
	next_button.pressed.connect(next_pressed.emit)


## Shows step number `index` of `count`.
func show_step(step: TutorialStep, index: int, count: int) -> void:
	_step = step
	_is_last = index == count - 1
	count_label.text = "Tutorial  %d / %d" % [index + 1, count]
	title_label.text = step.title
	text_label.text = step.text.replace("[b]", "[b][color=#%s]" % key_color.to_html(false)) \
			.replace("[/b]", "[/color][/b]")
	text_label.scroll_to_line(0)
	back_button.disabled = index == 0
	for child in task_list.get_children():
		task_list.remove_child(child)
		child.queue_free()
	for task in step.tasks:
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 20)
		task_list.add_child(label)
	_refresh()


func _process(_delta: float) -> void:
	if _step:
		_refresh()


func _refresh() -> void:
	for i in task_list.get_child_count():
		var label: Label = task_list.get_child(i)
		var is_done := i < _step.tasks_done
		label.text = ("✓  " if is_done else "•  ") + _step.tasks[i]
		# The task the player is on stands out from the ones after it.
		label.modulate = done_color if is_done else (key_color if i == _step.tasks_done else Color.WHITE)
	if _is_last:
		next_button.text = "Choose a Level"
	else:
		next_button.text = "Next" if _step.is_completed() else "Skip"
	highlight.visible = _step.highlight != null and _step.highlight.is_visible_in_tree()
	if highlight.visible:
		# The control can move or change size, so the frame follows it.
		var rect := _step.highlight.get_global_rect().grow(highlight_margin)
		highlight.global_position = rect.position
		highlight.size = rect.size
		var seconds := Time.get_ticks_msec() / 1000.0
		highlight.modulate.a = 0.65 + 0.35 * cos(TAU * seconds / highlight_pulse_time)
