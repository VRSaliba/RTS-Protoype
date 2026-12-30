class_name UnitModel
extends Node3D
## Attach this to the ROOT node of every model scene (the inherited scene made
## from your .glb). It describes this particular model so BaseUnit can resize
## its collision, health bar and selection rings to fit.
##
## Convention: the model's origin sits at its FEET (the Blender default).
## Add a ModelAnimator node to the model scene as well.

## The side of a slot bone, by the ending of its name.
const SIDES: Dictionary[String, ItemData.MountSide] = {
	"": ItemData.MountSide.BOTH,
	".L": ItemData.MountSide.LEFT,
	".R": ItemData.MountSide.RIGHT,
}

@export_group("Body")
## Collision capsule radius for this model.
@export var radius: float = 0.4
## Collision capsule height for this model (should cover the whole model).
@export var height: float = 1.5

@export_group("Layout")
## Space between the top of the capsule and the health bar.
@export var health_bar_gap: float = 0.374
## How far the selection rings float above the ground.
@export var ring_ground_offset: float = 0.08
## Rotate the model if it faces the wrong way in-game.
@export var yaw_offset_degrees: float = 0.0

@export_group("Items")
## How far up the melee mount points, in degrees (0 = straight ahead). Every melee item is
## modeled pointing straight ahead, and this lines it up with the body part it is mounted on.
## Below -90 it points down and back, like H-achi's stinger.
@export_range(-180.0, 180.0, 1.0, "degrees") var melee_mount_tilt: float = 0.0

@export_group("Animation")
## Leave empty to auto-find a ModelAnimator inside this model scene.
@export var animator: ModelAnimator

@export_group("Team Colors")
## The materials this model wears for the Ally, Neutral and Enemy teams. Leave empty to make
## every team look the same.
@export var team_materials: TeamMaterials

# The item models the unit carries, by slot and side (see _key()).
var _item_models: Dictionary[Vector2i, Node3D] = {}
# The team whose colors the model wears, so items equipped later get them too.
var _team: Teams.Id = Teams.Id.PLAYER


func _ready() -> void:
	rotation_degrees.y += yaw_offset_degrees
	if animator == null:
		animator = find_children("*", "ModelAnimator", true, false).pop_front()
	if animator == null:
		push_warning("UnitModel '%s' has no ModelAnimator." % name)

## Puts every item of `data` in its slot, and empties the slots it has none for. Guns that are
## not the main weapon point to their sides.
func equip_items(data: UnitData) -> void:
	for slot: ItemData.Slot in ItemData.Slot.values():
		var item := data.get_item(slot)
		equip_item(slot, item)
		if item:
			for side in data.get_weapon_sides(slot):
				aim_item(slot, side, item.get_rest_angle(side))

## Puts `item` in `slot`, in place of what was there. Null empties the slot. The item goes in
## every BoneAttachment3D of that slot: on a .L/.R pair it goes on both sides, mirrored on the
## right one. Each slot attachment only holds its item, nothing else.
func equip_item(slot: ItemData.Slot, item: ItemData) -> void:
	var gun_effects: GunEffects = find_children("*", "GunEffects", true, false).pop_front()
	var bone := ItemData.get_bone_name(slot)
	for attachment: BoneAttachment3D in find_children("*", "BoneAttachment3D", true, false):
		var ending := attachment.bone_name.trim_prefix(bone)
		if not attachment.bone_name.begins_with(bone) or not SIDES.has(ending):
			continue
		var key := _key(slot, SIDES[ending])
		_item_models.erase(key)
		if gun_effects:
			gun_effects.muzzles.erase(key)
		for child in attachment.get_children():
			# Removed at once, so that the materials below are only put on the new one.
			attachment.remove_child(child)
			child.queue_free()
		if item == null or item.scene == null:
			continue
		var item_model: Node3D = item.scene.instantiate()
		attachment.add_child(item_model)
		_item_models[key] = item_model
		aim_item(slot, SIDES[ending], 0.0)
		if gun_effects:
			gun_effects.muzzles[key] = item_model.find_children("Muzzle", "Marker3D", true, false)
	apply_team(_team)

## Turns the item in `slot` on its mount, to `angle` radians from the front of the body (left is
## positive). Only the one on `side`, or all of them for BOTH.
func aim_item(slot: ItemData.Slot, side: ItemData.MountSide, angle: float) -> void:
	var tilt := deg_to_rad(melee_mount_tilt) if slot == ItemData.Slot.MELEE else 0.0
	for key in _item_models:
		if key.x == slot and (side == ItemData.MountSide.BOTH or key.y == side):
			# Items are modeled for the left side, so the right one is mirrored.
			var mirror := Vector3(-1.0 if key.y == ItemData.MountSide.RIGHT else 1.0, 1.0, 1.0)
			_item_models[key].basis = Basis(Vector3.RIGHT, -tilt) * Basis(Vector3.UP, angle) * Basis.from_scale(mirror)

## The model of the item in `slot` on `side`, or null without one.
func get_item_model(slot: ItemData.Slot, side: ItemData.MountSide) -> Node3D:
	return _item_models.get(_key(slot, side))

static func _key(slot: ItemData.Slot, side: ItemData.MountSide) -> Vector2i:
	return Vector2i(slot, side)

## Dresses the model in the colors of `team` (see Team Materials). The player's team, and any
## material without a replacement, keeps the model's own material. Every material also marks where
## the unit is drawn, so that shapes on the ground are not painted on it (see GroundShape).
func apply_team(team: Teams.Id) -> void:
	_team = team
	var replacements: Dictionary[String, Material] = {}
	if team_materials:
		replacements = team_materials.get_replacements(team)
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var original := mesh.mesh.surface_get_material(surface)
			var replacement: Material = null
			if original:
				replacement = replacements.get(original.resource_name)
			# Null puts the model's own material back.
			mesh.set_surface_override_material(surface, replacement)
			var worn := (replacement if replacement else original) as BaseMaterial3D
			if worn:
				worn.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
				worn.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
				worn.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_ALWAYS
				worn.stencil_reference = 1
