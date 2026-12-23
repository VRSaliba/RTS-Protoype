class_name IconSlot
extends Panel
## A small square with a picture: a portrait, a skill, a buff or a debuff. Without a
## picture it shows the first letters of the name. Hovering over it shows the name and the
## description.

## Longer lines of the name and the description are wrapped at this width, in pixels.
@export var tooltip_width: float = 360.0

@onready var _icon: TextureRect = $Icon
@onready var _letters: Label = $Letters
@onready var _time_shade: TextureProgressBar = $"Time Shade"
@onready var _stacks: Label = $Stacks

# The skill in the slot, if it holds one, and the stats of the unit that has it.
var _skill: SkillData
var _stats: UnitBaseStats

func show_icon(texture: Texture2D, title: String) -> void:
	_icon.texture = texture
	_letters.text = "" if texture else title.left(2)
	tooltip_text = title

## Shows a skill of a unit with these stats. Its description is written when the mouse is over it, so
## its numbers follow the buffs and debuffs the unit has at that moment.
func show_skill(skill: SkillData, stats: UnitBaseStats) -> void:
	show_icon(skill.icon, skill.name)
	_skill = skill
	_stats = stats

func _get_tooltip(_at_position: Vector2) -> String:
	return "%s\n%s" % [_skill.name, _skill.get_full_description(_stats)] if _skill else tooltip_text

## Shows how much of a cooldown is left, from 1 (it just started) to 0 (ready). The shade
## covers the whole icon at first, and clears clockwise.
func show_cooldown(ratio: float) -> void:
	_time_shade.fill_mode = TextureProgressBar.FILL_COUNTER_CLOCKWISE
	_time_shade.value = ratio

## Shows an effect that is on a unit. A shade covers the icon clockwise as its time runs
## out, and the number of stacks is in the top right corner.
func show_status(status: StatusComponent.Status) -> void:
	var effect: SkillEffect = status.effect
	show_icon(effect.status_icon, effect.status_name)
	_time_shade.value = 1.0 - status.time_left / effect.duration if effect.has_duration else 0.0
	_stacks.text = "x%d" % status.stacks if status.stacks > 1 else ""

# The normal tooltip never wraps, so a long description would be one very long line.
# Godot keeps a tooltip on the screen using its minimum size, but a wrapping label only knows
# its height once it is drawn. So the wrapped height is worked out here and set as the
# minimum, or a tooltip near the bottom of the screen would grow past it.
func _make_custom_tooltip(for_text: String) -> Object:
	var label := Label.new()
	label.text = for_text
	var font := label.get_theme_default_font()
	var font_size := label.get_theme_default_font_size()
	var width := minf(ceilf(font.get_multiline_string_size(for_text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, font_size).x) + 1.0, tooltip_width)
	var text_size := font.get_multiline_string_size(for_text, HORIZONTAL_ALIGNMENT_LEFT, width,
			font_size, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
	# Labels add some spacing between lines that the font does not count.
	var lines := roundi(text_size.y / font.get_height(font_size))
	var line_spacing := label.get_theme_constant(&"line_spacing")
	label.custom_minimum_size = Vector2(width, ceilf(text_size.y) + lines * line_spacing)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
