class_name CombatNumber
extends Label3D
## A number that pops up just above a unit's health bar when it is damaged or healed. It rises,
## fades and removes itself. The battle level freezes it during the pause.

enum Kind { PHYSICAL, MAGIC, HEALING }

@export var physical_color: Color = Color(1.0, 0.6, 0.2)
@export var magic_color: Color = Color(0.75, 0.5, 1.0)
@export var healing_color: Color = Color(0.35, 1.0, 0.45)
## Seconds of battle time before it is gone. It fades during the second half.
@export var lifetime: float = 0.9
## Where it starts, in pixels above the middle of the health bar.
@export var start_height: float = 62.0
## How far it rises, in pixels.
@export var rise: float = 40.0
## Physical damage appears this many pixels to the left and magic damage to the right, so both
## can be read when one hit deals both. Healing appears in the middle.
@export var side_offset: float = 56.0
## Every number appears up to this many pixels to a random side. Older numbers of the same kind
## move up to make room for it.
@export var random_offset: float = 10.0
## How much bigger the number of a critical hit is. It also gets an exclamation mark.
@export var crit_size: float = 1.5
## A critical hit starts this much bigger still, and shrinks to its size at once.
@export var crit_pop: float = 1.7
## Seconds a critical hit takes to shrink to its size.
@export var crit_pop_time: float = 0.15

var _time: float = 0.0
var _paused: bool = false
var _is_crit: bool = false
var _kind: Kind
# How far newer numbers pushed this one up, in pixels.
var _lift: float = 0.0
var _base_pixel_size: float

func _ready() -> void:
	add_to_group(SkillVisual.GROUP)

func show_amount(amount: float, kind: Kind, is_crit: bool = false) -> void:
	# A hit that did something never shows 0.
	text = str(maxi(roundi(amount), 1))
	_kind = kind
	match kind:
		Kind.PHYSICAL:
			modulate = physical_color
			offset.x = -side_offset
		Kind.MAGIC:
			modulate = magic_color
			offset.x = side_offset
		Kind.HEALING:
			modulate = healing_color
			text = "+" + text
	offset.x += randf_range(-random_offset, random_offset)
	_is_crit = is_crit
	_base_pixel_size = pixel_size
	if is_crit:
		text += "!"
		# In front of the normal numbers.
		render_priority += 2
		outline_render_priority += 2
	_push_older_numbers()
	_update()

func set_paused(is_paused: bool) -> void:
	_paused = is_paused

func _process(delta: float) -> void:
	if _paused:
		return
	_time += delta
	if _time >= lifetime:
		queue_free()
		return
	_update()

# Moves the numbers of the same kind on this unit up, if the lowest one is in the way.
func _push_older_numbers() -> void:
	var older: Array[CombatNumber] = []
	var lowest := INF
	for sibling in get_parent().get_children():
		if sibling is CombatNumber and sibling != self and sibling._kind == _kind:
			older.append(sibling)
			lowest = minf(lowest, sibling._get_height())
	var line_height := font_size * (crit_size if _is_crit else 1.0)
	var missing := line_height - (lowest - start_height)
	for number in older:
		number._lift += maxf(missing, 0.0)

# In pixels above the middle of the health bar. It rises fast and slows down.
func _get_height() -> float:
	return start_height + rise * ease(_time / lifetime, 0.4) + _lift

func _update() -> void:
	var progress := _time / lifetime
	var size := 1.0
	if _is_crit:
		size = crit_size * lerpf(crit_pop, 1.0, minf(_time / crit_pop_time, 1.0))
	pixel_size = _base_pixel_size * size
	# The offset is in the label's own pixels, which grow with it.
	offset.y = _get_height() / size
	modulate.a = minf(2.0 - 2.0 * progress, 1.0)
	outline_modulate.a = modulate.a
