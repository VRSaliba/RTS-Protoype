class_name CombatNumber
extends Label3D
## A number that pops up just above a unit's health bar when it is damaged or healed. It rises,
## fades and removes itself. The battle level freezes it during the pause.
##
## Damage and healing that keep coming (effects over time, weapons with several hits, regeneration)
## use a running total instead: one number per source, which rises like the others but stays and grows
## until nothing was added for a while. The one of a weapon starts again with every attack.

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
@export var side_offset: float = 82.0
## Every number appears up to this many pixels to a random side, above the older ones of the same kind.
@export var random_offset: float = 10.0
## How quickly a number comes down when the older ones below it are gone. Higher is quicker. It moves faster the
## further it has to go.
@export var settle_speed: float = 12.0
## How much bigger the number of a critical hit is. It also gets an exclamation mark.
@export var crit_size: float = 1.5
## A critical hit starts this much bigger still, and shrinks to its size at once.
@export var crit_pop: float = 1.7
## Seconds a critical hit takes to shrink to its size.
@export var crit_pop_time: float = 0.15

@export_group("Running totals")
## Seconds of battle time without a change before a total disappears.
@export var total_time: float = 1.5
## Seconds a total then takes to fade out.
@export var total_fade_time: float = 0.3

# Seconds of battle time since it appeared, and since something was last added to it.
var _age: float = 0.0
var _time: float = 0.0
var _paused: bool = false
var _is_crit: bool = false
var _kind: Kind
# Where it is, and where it belongs right above the older numbers, in pixels above the middle of the health bar.
var _height: float = 0.0
var _resting_height: float = 0.0
var _base_pixel_size: float
# Only for running totals: what it adds up, and the instance id of what that comes from (0 = not a total).
var _total: float = 0.0
var _source_id: int = 0
# Only for weapons: which of its attacks the total is about.
var _attack: int = 0

func _ready() -> void:
	add_to_group(SkillVisual.GROUP)
	_base_pixel_size = pixel_size

func show_amount(amount: float, kind: Kind, is_crit: bool = false) -> void:
	_set_kind(kind)
	_set_amount(amount)
	_is_crit = is_crit
	if is_crit:
		text += "!"
		# In front of the normal numbers.
		render_priority += 2
		outline_render_priority += 2
	_update_height(0.0)
	_update()

## Makes this the running total of `source`, before the first add_to_total().
func start_total(source: Object, kind: Kind) -> void:
	_source_id = source.get_instance_id()
	_set_kind(kind)
	_update_height(0.0)

## Whether this is the running total of `source`. One that is already fading out does not count.
func is_total_of(source: Object, kind: Kind) -> bool:
	return _kind == kind and _source_id == source.get_instance_id() and _time < total_time

## Adds to the total, or starts it again if `source` is a weapon and this is a new attack. A critical hit
## makes it pop for a moment.
func add_to_total(amount: float, is_crit: bool, source: Object) -> void:
	if source is UnitWeapon and source.attack_count != _attack:
		_attack = source.attack_count
		_total = 0.0
	_total += amount
	_time = 0.0
	_is_crit = is_crit
	_set_amount(_total)
	_update()

func set_paused(is_paused: bool) -> void:
	_paused = is_paused

func _process(delta: float) -> void:
	if _paused:
		return
	_age += delta
	_time += delta
	if _time >= (total_time + total_fade_time if _is_total() else lifetime):
		queue_free()
		return
	_update_height(delta)
	_update()

func _is_total() -> bool:
	return _source_id != 0

# Its color, and the side it appears on.
func _set_kind(kind: Kind) -> void:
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
	offset.x += randf_range(-random_offset, random_offset)

func _set_amount(amount: float) -> void:
	# A hit that did something never shows 0.
	text = ("+" if _kind == Kind.HEALING else "") + str(maxi(roundi(amount), 1))

# It rises fast and slows down, always above the older numbers of the same kind on this unit. Those come
# before it in the scene tree, so they have already moved. All of them head for their own place in the stack at
# once: if each one waited for the one below, many quick hits would send the numbers off the screen.
func _update_height(delta: float) -> void:
	_resting_height = start_height + rise * ease(minf(_age / lifetime, 1.0), 0.4)
	var lowest := _resting_height
	for sibling in get_parent().get_children():
		if sibling == self:
			break
		if sibling is CombatNumber and sibling._kind == _kind:
			var distance: float = (sibling._get_line_height() + _get_line_height()) / 2.0
			_resting_height = maxf(_resting_height, sibling._resting_height + distance)
			lowest = maxf(lowest, sibling._height + distance)
	_height = maxf(lowest, lerpf(_height, _resting_height, 1.0 - exp(-settle_speed * delta)))

func _get_line_height() -> float:
	return font_size * (crit_size if _is_crit and not _is_total() else 1.0)

func _update() -> void:
	var size := 1.0
	if _is_crit:
		size = _get_line_height() / font_size * lerpf(crit_pop, 1.0, minf(_time / crit_pop_time, 1.0))
	pixel_size = _base_pixel_size * size
	# The offset is in the label's own pixels, which grow with it.
	offset.y = _height / size
	if _is_total():
		modulate.a = clampf(1.0 - (_time - total_time) / total_fade_time, 0.0, 1.0)
	else:
		modulate.a = minf(2.0 - 2.0 * _time / lifetime, 1.0)
	outline_modulate.a = modulate.a
