class_name VfxWarmup
extends SubViewport
## Draws every visual effect once where the player cannot see it, while the title screen is up.
## The graphics card prepares a shader the first time it is drawn, which can make the game stutter,
## so this way it does not happen in the middle of a battle. GameManager adds one at startup and
## keeps it, so the effects also stay loaded.

## Folder of the SkillVisual scenes. Everything in them is included, so new effects need no change here.
const VISUALS_FOLDER: String = "res://Scenes/Skill Visuals/"
## Folders of shaders that are not in those scenes (guns, crowd control, water and mud). Each is drawn on a simple square.
const SHADER_FOLDERS: Array[String] = [
	"res://Resources/shaders/weapons/",
	"res://Resources/shaders/status/",
	"res://Resources/shaders/terrain/",
]
## The glow of buffs and debuffs (see BuffGlow) and the shapes on the ground (see GroundShape), drawn the
## same way.
const OTHER_SHADERS: Array[Shader] = [
	preload("uid://b0tbg62k7bvxn"),
	preload("uid://cdpy2j24jpbkd"),
	preload("uid://dbxu0qa6dgfpw"),
]

# Kept here so they are not unloaded again.
var _loaded: Array[Resource] = []


func _ready() -> void:
	size = Vector2i(64, 64)
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var camera := Camera3D.new()
	add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 6.0, 8.0), Vector3.ZERO)
	# With shadows, because some particles cast them.
	var light := DirectionalLight3D.new()
	light.shadow_enabled = true
	light.rotation_degrees.x = -60.0
	add_child(light)
	_draw_everything()


# One effect per frame, so the title screen stays smooth.
func _draw_everything() -> void:
	for shader in OTHER_SHADERS:
		_draw_shader(shader)
		await get_tree().process_frame
	for folder in SHADER_FOLDERS:
		for file in ResourceLoader.list_directory(folder):
			if file.ends_with(".gdshader"):
				_draw_shader(load(folder + file))
				await get_tree().process_frame
	for file in ResourceLoader.list_directory(VISUALS_FOLDER):
		if file.ends_with(".tscn"):
			var scene: PackedScene = load(VISUALS_FOLDER + file)
			_loaded.append(scene)
			SkillVisual.spawn(scene, self, Vector3.ZERO, 1.0)
			await get_tree().process_frame
	# The visuals remove themselves. Until then their particles are still being drawn.
	while get_children().any(func(node: Node) -> bool: return node is SkillVisual):
		await get_tree().process_frame
	render_target_update_mode = SubViewport.UPDATE_DISABLED


func _draw_shader(shader: Shader) -> void:
	_loaded.append(shader)
	var material := ShaderMaterial.new()
	material.shader = shader
	var square := MeshInstance3D.new()
	square.mesh = QuadMesh.new()
	square.material_override = material
	add_child(square)
