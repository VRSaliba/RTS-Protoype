class_name ChoiceButton
extends Button
## Shows the picked choice and opens the list of all of them, like an OptionButton. The difference is
## that choices can be highlighted: their names have another color, which an OptionButton cannot do.

## The player picked the choice at `index`.
signal item_selected(index: int)

## The color of the names of highlighted choices.
const HIGHLIGHT_COLOR: Color = Color(0.45, 0.8, 1.0)
const FONT_COLORS: Array[StringName] = [&"font_color", &"font_hover_color", &"font_pressed_color",
		&"font_hover_pressed_color", &"font_focus_color"]

var _popup := PopupPanel.new()
var _list := ItemList.new()


func _init() -> void:
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	_list.auto_width = true
	_list.item_clicked.connect(func(index: int, _at: Vector2, mouse_button: int) -> void:
		if mouse_button == MOUSE_BUTTON_LEFT:
			_pick(index))
	_list.item_activated.connect(_pick)
	_popup.add_child(_list)
	add_child(_popup, false, Node.INTERNAL_MODE_BACK)


func _ready() -> void:
	icon = get_theme_icon(&"arrow", &"OptionButton")
	# The list looks like the ones of normal OptionButtons.
	_popup.add_theme_stylebox_override(&"panel", _popup.get_theme_stylebox(&"panel", &"PopupMenu"))
	_list.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	_list.add_theme_color_override(&"font_color", _list.get_theme_color(&"font_color", &"PopupMenu"))
	_list.add_theme_color_override(&"guide_color", Color.TRANSPARENT)
	_list.add_theme_constant_override(&"v_separation", _list.get_theme_constant(&"v_separation", &"PopupMenu"))


func clear() -> void:
	_list.clear()
	text = ""


## `metadata` is whatever the choice stands for (see get_item_metadata()).
func add_item(item_text: String, metadata: Variant, highlighted: bool = false, is_disabled: bool = false) -> void:
	var index := _list.add_item(item_text)
	_list.set_item_metadata(index, metadata)
	_list.set_item_disabled(index, is_disabled)
	if highlighted:
		_list.set_item_custom_fg_color(index, HIGHLIGHT_COLOR)


func get_item_metadata(index: int) -> Variant:
	return _list.get_item_metadata(index)


## Shows the choice at `index` as the picked one, without emitting `item_selected`.
func select(index: int) -> void:
	_list.select(index)
	text = _list.get_item_text(index)
	var highlighted := _list.get_item_custom_fg_color(index) == HIGHLIGHT_COLOR
	for color_name in FONT_COLORS:
		if highlighted:
			add_theme_color_override(color_name, HIGHLIGHT_COLOR)
		else:
			remove_theme_color_override(color_name)
	if highlighted:
		add_theme_color_override(&"font_disabled_color", Color(HIGHLIGHT_COLOR, 0.5))
	else:
		remove_theme_color_override(&"font_disabled_color")


# Opens the list below the button, or above it where there is more room. Longer lists scroll.
func _pressed() -> void:
	if _list.item_count == 0:
		return
	_list.force_update_list_size()
	var height := _list.get_item_rect(_list.item_count - 1).end.y \
			+ _popup.get_theme_stylebox(&"panel").get_minimum_size().y
	var top := get_screen_position().y
	var room_below := get_viewport_rect().size.y - top - size.y
	var opens_below := height <= room_below or room_below >= top
	height = minf(height, room_below if opens_below else top)
	var list_top := top + size.y if opens_below else top - height
	_popup.popup(Rect2i(Rect2(get_screen_position().x, list_top, size.x, height)))
	_list.grab_focus()
	_list.ensure_current_is_visible()


func _pick(index: int) -> void:
	if _list.is_item_disabled(index):
		return
	_popup.hide()
	select(index)
	item_selected.emit(index)
