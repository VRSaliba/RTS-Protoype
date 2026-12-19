class_name UnitModel
extends Node3D
## Attach this to the ROOT node of every model scene (the inherited scene made
## from your .glb). It describes this particular model so BaseUnit can resize
## its collision, health bar and selection rings to fit.
##
## Convention: the model's origin sits at its FEET (the Blender default).
## Add a ModelAnimator node to the model scene as well.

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

@export_group("Animation")
## Leave empty to auto-find a ModelAnimator inside this model scene.
@export var animator: ModelAnimator

@export_group("Team Colors")
## The materials this model wears for the Ally, Neutral and Enemy teams. Leave empty to make
## every team look the same.
@export var team_materials: TeamMaterials

# The team whose colors the model wears, so items equipped later get them too.
var _team: Teams.Id = Teams.Id.PLAYER


func _ready() -> void:
	rotation_degrees.y += yaw_offset_degrees
	if animator == null:
		animator = find_children("*", "ModelAnimator", true, false).pop_front()
	if animator == null:
		push_warning("UnitModel '%s' has no ModelAnimator." % name)

## Puts every item of `data` in its slot, and empties the slots it has none for.
func equip_items(data: UnitData) -> void:
	for slot: ItemData.Slot in ItemData.Slot.values():
		equip_item(slot, data.get_item(slot))

## Puts `item` in `slot`, in place of what was there. Null empties the slot. The item goes in
## every BoneAttachment3D of that slot: on a .L/.R pair it goes on both sides, mirrored on the
## right one. Each slot attachment only holds its item, nothing else.
func equip_item(slot: ItemData.Slot, item: ItemData) -> void:
	var muzzles: Array[Node3D] = []
	var bone := ItemData.get_bone_name(slot)
	for attachment: BoneAttachment3D in find_children("*", "BoneAttachment3D", true, false):
		var side := attachment.bone_name.trim_prefix(bone)
		if not attachment.bone_name.begins_with(bone) or side not in ["", ".L", ".R"]:
			continue
		for child in attachment.get_children():
			# Removed at once, so that the materials below are only put on the new one.
			attachment.remove_child(child)
			child.queue_free()
		if item == null or item.scene == null:
			continue
		var item_model: Node3D = item.scene.instantiate()
		if side == ".R":
			item_model.scale.x = -1.0
		attachment.add_child(item_model)
		muzzles.append_array(item_model.find_children("Muzzle", "Marker3D", true, false))
	var gun_effects: GunEffects = find_children("*", "GunEffects", true, false).pop_front()
	if gun_effects:
		gun_effects.muzzles[slot] = muzzles
	apply_team(_team)

## Dresses the model in the colors of `team` (see Team Materials). The player's team, and any
## material without a replacement, keeps the model's own material.
func apply_team(team: Teams.Id) -> void:
	_team = team
	if team_materials == null:
		return
	var replacements := team_materials.get_replacements(team)
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var original := mesh.mesh.surface_get_material(surface)
			var replacement: Material = null
			if original:
				replacement = replacements.get(original.resource_name)
			# Null puts the model's own material back.
			mesh.set_surface_override_material(surface, replacement)
