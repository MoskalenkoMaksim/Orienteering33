class_name Checkpoint
extends Area3D

signal player_entered(checkpoint_id: int)

@export var checkpoint_id: int = 1
var site: MapConfig.CheckpointSite

@onready var _number: Label3D = $Number
@onready var _front_code: Label3D = $Equipment/FrontPlate/FrontCode
@onready var _back_code: Label3D = $Equipment/BackPlate/BackCode


func _ready() -> void:
	if site != null:
		_front_code.text = str(site.code)
		_back_code.text = _front_code.text
	_number.text = "КП %d" % checkpoint_id


func show_captured() -> void:
	_number.text = "КП %d ✓" % checkpoint_id
	_number.modulate = Color(0.70, 1.0, 0.59)
	_number.show()
	_number.scale = Vector3.ONE * 1.5
	create_tween().tween_property(_number, "scale", Vector3.ONE, 0.35)


func _on_body_entered(body: Node3D) -> void:
	if body is OrienteeringPlayer:
		player_entered.emit(checkpoint_id)
