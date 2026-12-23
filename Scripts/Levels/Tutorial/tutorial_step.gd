class_name TutorialStep
extends RefCounted
## One page of the tutorial: a text, and the tasks the player can try on it. TutorialLevel makes them.

## Who is in the training ground besides the player's units.
enum Stage { EMPTY, DUMMIES, NEUTRALS, ENEMIES }

var title: String
## Can use BBCode. Bold is for keys and names.
var text: String
var stage: Stage
## The control of the battle UI this page is about, or null. It gets a frame around it.
var highlight: Control
## What the player is asked to do, in order.
var tasks: PackedStringArray = []
## How many of the tasks are done. It stays when the player comes back to the page.
var tasks_done: int = 0

# Whether each task is done right now.
var _checks: Array[Callable] = []


func _init(step_title: String, step_text: String, step_stage: Stage = Stage.EMPTY,
		step_highlight: Control = null) -> void:
	title = step_title
	text = step_text
	stage = step_stage
	highlight = step_highlight


## Adds a task. `check` returns whether the player is doing it right now. Returns the step, so
## several can be added in a row.
func with_task(task: String, check: Callable) -> TutorialStep:
	tasks.append(task)
	_checks.append(check)
	return self


func is_completed() -> bool:
	return tasks_done >= tasks.size()


## Checks the task the player is on. Call it every frame while the page is shown.
func update() -> void:
	if not is_completed() and _checks[tasks_done].call():
		tasks_done += 1
