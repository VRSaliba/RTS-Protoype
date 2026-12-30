class_name BuffGlow
extends Node
## Makes the unit's model and items glow while a buff or a debuff is on it, in the Glow Color of
## its effect. With several buffs, the one put on last decides, and the same goes for debuffs.
## With a buff and a debuff at once, the halo shows the buff and the edges of the model the debuff.

## Light on the edges of the model (buff_glow.gdshader). Its Next Pass is the halo around it
## (buff_halo.gdshader). Every unit makes its own copy of both.
@export var glow_material: ShaderMaterial
## Seconds the glow takes to appear and to go away.
@export var fade_time: float = 0.25
## Pulses per second.
@export var pulse_speed: float = 0.8
## How much weaker the glow gets in every pulse (0.35 = 35%).
@export_range(0.0, 1.0, 0.01) var pulse_depth: float = 0.35
## How fast the wisps and flames in the glow rise, in meters per second.
@export var rise_speed: float = 1.2

var _buff_color: Color
var _debuff_color: Color
# 0 = no glow, 1 = all of it.
var _buff_strength: float = 0.0
var _debuff_strength: float = 0.0
var _pulse: float = 0.0
var _rise: float = 0.0
# The model that wears the glow right now.
var _model: UnitModel

@onready var _unit: BaseUnit = get_parent()

func _ready() -> void:
	glow_material = glow_material.duplicate()
	glow_material.next_pass = glow_material.next_pass.duplicate()

func _physics_process(delta: float) -> void:
	if _unit.paused:
		return
	# While a glow fades out, it keeps the color it had.
	var buff := _get_color(false)
	if buff.a > 0.0:
		_buff_color = buff
	var debuff := _get_color(true)
	if debuff.a > 0.0:
		_debuff_color = debuff
	_buff_strength = move_toward(_buff_strength, 1.0 if buff.a > 0.0 else 0.0, delta / fade_time)
	_debuff_strength = move_toward(_debuff_strength, 1.0 if debuff.a > 0.0 else 0.0, delta / fade_time)
	_pulse = fposmod(_pulse + pulse_speed * delta, 1.0)
	_rise += rise_speed * delta
	var is_glowing := _buff_strength > 0.0 or _debuff_strength > 0.0
	_put_on(_unit.current_model if is_glowing else null)
	if not is_glowing:
		return
	var pulse := 1.0 - pulse_depth * (0.5 - 0.5 * cos(TAU * _pulse))
	buff = Color(_buff_color, _buff_color.a * _buff_strength * pulse)
	debuff = Color(_debuff_color, _debuff_color.a * _debuff_strength * pulse)
	var halo: ShaderMaterial = glow_material.next_pass
	glow_material.set_shader_parameter("rise", _rise)
	halo.set_shader_parameter("rise", _rise)
	# Each layer shows its own kind, or the other one while there is none.
	glow_material.set_shader_parameter("glow_color", buff.lerp(debuff, _debuff_strength))
	halo.set_shader_parameter("glow_color", debuff.lerp(buff, _buff_strength))

# The color of the last buff or debuff on the unit that glows. Transparent without one.
func _get_color(harmful: bool) -> Color:
	var color := Color.TRANSPARENT
	if BaseUnit.is_alive(_unit):
		for status in _unit.statuses.statuses:
			if status.effect.glow_color.a > 0.0 and status.effect.is_harmful() == harmful:
				color = status.effect.glow_color
	return color

# Moves the glow to `model`, or takes it off with null.
func _put_on(model: UnitModel) -> void:
	if model == _model:
		return
	if is_instance_valid(_model):
		_set_overlay(_model, null)
	_model = model
	if model:
		_set_overlay(model, glow_material)

func _set_overlay(model: UnitModel, overlay: Material) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		# Not the bullets and flashes.
		if not mesh.get_parent() is GunEffects:
			mesh.material_overlay = overlay
