extends Node
class_name GameManager

const LEVEL_1 = preload("uid://b63f3b4bu2vdi")

func _ready() -> void:
	add_child(LEVEL_1.instantiate())
