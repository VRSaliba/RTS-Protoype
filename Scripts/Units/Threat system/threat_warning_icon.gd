class_name ThreatWarningIcon
extends Node3D
## A billboard icon ("!" by default) that appears above a unit while it is
## warning a team to back off. AIUnit creates one for itself and drives it with
## its threat signals, so there is nothing to add to the unit scenes. All the
## settings (height, size, colors, jump) are exported on AIUnit, in the
## "Threat detection" group of the inspector.
##
## While a team is being warned the icon keeps a constant size and slowly changes
## from the start color (yellow) to the end color (red). When the warning runs
## out and the team turns hostile (also when it was a teammate that triggered it),
## the icon does a small, quick jump, stays for a moment and then disappears.

var _sprite: Sprite3D
var _label: Label3D
var _warnings: int = 0
var _jumping: bool = false
var _color_tween: Tween
var _jump_tween: Tween

var _rest_y: float = 1.8
var _jump_height: float = 0.4
var _jump_duration: float = 0.25
var _linger_time: float = 0.7
var _color_start: Color = Color(1.0, 0.8, 0.1)
var _color_end: Color = Color(1.0, 0.1, 0.1)

## Builds the visual. With a texture it uses a sprite, otherwise a "!" label.
func configure(texture: Texture2D, height: float, base_scale: float, jump_height: float,
		jump_duration: float, linger_time: float, color_start: Color, color_end: Color) -> void:
	_rest_y = height
	_jump_height = jump_height
	_jump_duration = jump_duration
	_linger_time = linger_time
	_color_start = color_start
	_color_end = color_end
	position = Vector3(0.0, _rest_y, 0.0)
	if texture != null:
		_sprite = Sprite3D.new()
		_sprite.texture = texture
		_sprite.pixel_size = 0.01
		_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		# Stay visible even when something stands between the camera and the unit.
		_sprite.no_depth_test = true
		_sprite.scale = Vector3.ONE * base_scale
		add_child(_sprite)
	else:
		_label = Label3D.new()
		_label.text = "!"
		_label.font_size = 64
		_label.outline_size = 16
		_label.outline_modulate = Color.BLACK
		_label.pixel_size = 0.01
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.no_depth_test = true
		_label.scale = Vector3.ONE * base_scale
		add_child(_label)
	_set_tint(_color_start)
	visible = false

func on_warning_started(_threat_team: Teams.Id) -> void:
	_warnings += 1
	_refresh()

func on_warning_ended(_threat_team: Teams.Id) -> void:
	_warnings = maxi(_warnings - 1, 0)
	_refresh()

## Called after every threat scan. `ratio` is how far the warning has come
## (0 = just started, 1 = about to trigger). The color glides to `next_ratio`
## over `duration` seconds (the time until the next scan), so it changes smoothly
## instead of in steps.
func update_progress(ratio: float, next_ratio: float, duration: float) -> void:
	if _jumping or not visible:
		return
	if _color_tween:
		_color_tween.kill()
	_set_progress_tint(ratio)
	_color_tween = create_tween()
	_color_tween.tween_method(_set_progress_tint, ratio, next_ratio, duration)

## The team turned hostile: turn fully red, hop once, stay for a moment, then
## disappear. Ignored while this animation is already playing.
func on_threat_triggered(_threat_team: Teams.Id) -> void:
	if _jumping:
		return
	_jumping = true
	visible = true
	if _color_tween:
		_color_tween.kill()
	if _jump_tween:
		_jump_tween.kill()
	_set_tint(_color_end)
	position.y = _rest_y
	_jump_tween = create_tween()
	_jump_tween.tween_property(self, "position:y", _rest_y + _jump_height, _jump_duration * 0.5) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_jump_tween.tween_property(self, "position:y", _rest_y, _jump_duration * 0.5) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_jump_tween.tween_interval(_linger_time)
	_jump_tween.tween_callback(_end_jump)

func _end_jump() -> void:
	_jumping = false
	position.y = _rest_y
	# Hide first, so _refresh() shows the icon again only if another team is
	# still being warned.
	visible = false
	_refresh()

func _refresh() -> void:
	if _jumping:
		return
	var should_show := _warnings > 0
	if should_show == visible:
		return
	visible = should_show
	if _color_tween:
		_color_tween.kill()
	# Every new warning starts from the start color.
	_set_tint(_color_start)

func _set_progress_tint(ratio: float) -> void:
	_set_tint(_color_start.lerp(_color_end, clampf(ratio, 0.0, 1.0)))

func _set_tint(color: Color) -> void:
	if _sprite:
		_sprite.modulate = color
	if _label:
		_label.modulate = color
