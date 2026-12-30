class_name StatisticsTable
extends VBoxContainer
## A table for the statistics screen: a row of titles, and one row per unit, weapon or skill.
## Every row has the same columns, so they line up. The first one is wider, with a picture.

signal row_pressed(index: int)

const ICON_SLOT: PackedScene = preload("uid://ctl1wopoqjkek")
const BEST_COLOR: Color = Color(1.0, 0.82, 0.3)
const TITLE_COLOR: Color = Color(0.68, 0.72, 0.8)

## How many times wider the first column is than the others.
@export var first_column_ratio: float = 2.6
## Rows can be clicked, which emits row_pressed.
@export var clickable: bool = false
@export var row_height: float = 60.0
@export var icon_size: float = 48.0
@export var font_size: int = 22
## How far the golden glow of the highlighted row reaches, in pixels.
@export var glow_size: int = 10


## Shows the table again from the start. Every row is a list of texts, one per title. `best` holds the
## cells to highlight: x = column, y = row. The row `glowing_row` gets a golden glow (-1 = none).
func show_rows(titles: PackedStringArray, icons: Array[Texture2D], rows: Array[PackedStringArray],
		best: Array[Vector2i] = [], glowing_row: int = -1) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var title_row := _make_cells(titles, null, func(_column: int) -> Color: return TITLE_COLOR, true)
	title_row.custom_minimum_size.y = row_height
	add_child(title_row)
	for i in rows.size():
		var cells := _make_cells(rows[i], icons[i], func(column: int) -> Color:
			return BEST_COLOR if best.has(Vector2i(column, i)) else Color.WHITE)
		var row := _make_row(cells, i)
		add_child(row)
		if i == glowing_row:
			_add_glow(row)


func _make_row(cells: HBoxContainer, index: int) -> Control:
	var row: Control
	if clickable:
		var button := Button.new()
		button.pressed.connect(row_pressed.emit.bind(index))
		row = button
	else:
		row = PanelContainer.new()
	row.custom_minimum_size.y = row_height
	row.add_child(cells)
	cells.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	return row


# Only for clickable rows: the glow is on the styles of a button. The row must be in the table already, to have them.
func _add_glow(row: Control) -> void:
	for style_name: StringName in [&"normal", &"hover", &"pressed"]:
		var style: StyleBoxFlat = row.get_theme_stylebox(style_name).duplicate()
		style.border_color = BEST_COLOR
		style.shadow_color = Color(BEST_COLOR, 0.35)
		style.shadow_size = glow_size
		row.add_theme_stylebox_override(style_name, style)


func _make_cells(texts: PackedStringArray, icon: Texture2D, get_color: Callable,
		is_title: bool = false) -> HBoxContainer:
	var cells := HBoxContainer.new()
	# Clicks go to the row's button.
	cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cells.add_theme_constant_override("separation", 8)
	for column in texts.size():
		var label := Label.new()
		label.text = texts[column]
		label.add_theme_font_size_override("font_size", font_size)
		label.add_theme_color_override("font_color", get_color.call(column))
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.size_flags_vertical = Control.SIZE_FILL
		if column > 0:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cells.add_child(label)
			continue
		# The picture and the name share the first column.
		var first := HBoxContainer.new()
		first.mouse_filter = Control.MOUSE_FILTER_IGNORE
		first.add_theme_constant_override("separation", 12)
		first.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		first.size_flags_stretch_ratio = first_column_ratio
		first.add_child(_make_spacer() if is_title else _make_icon(icon, texts[0]))
		first.add_child(label)
		cells.add_child(first)
	return cells


# The picture of a row, or the first letters of its name without one.
func _make_icon(texture: Texture2D, title: String) -> IconSlot:
	var slot: IconSlot = ICON_SLOT.instantiate()
	slot.custom_minimum_size = Vector2.ONE * icon_size
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Its parts only exist once it is in the scene.
	slot.ready.connect(slot.show_icon.bind(texture, title))
	return slot


# Keeps the first title above the names instead of the pictures.
func _make_spacer() -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.x = icon_size
	return spacer
