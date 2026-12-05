class_name HandInstruments
extends Node3D

const LOWERED := Vector3(-0.06, -0.44, -0.34)
const RAISED := Vector3(-0.045, -0.025, -0.34)
const TRAVEL_TIME := 0.32

var _raised := false
var _lift := 0.0
@onready var _sheet: MeshInstance3D = $Map
@onready var _viewport: SubViewport = $MapViewport
@onready var cartography: MinimapWidget = $MapViewport/Cartography


func _ready() -> void:
	var print_material := StandardMaterial3D.new()
	print_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	print_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	print_material.albedo_texture = _viewport.get_texture()
	$Map/Surface.material_override = print_material
	$Compass/Needle/North.material_override = _needle_material(Color("#ec523a"))
	$Compass/Needle/South.material_override = _needle_material(Color("#ece6cf"))
	_sheet.position = LOWERED
	GameManager.state_changed.connect(_on_session_changed)
	_on_session_changed(GameManager.state, GameManager.state)


func _needle_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


func _on_session_changed(_previous: GameManager.GameState, state: GameManager.GameState) -> void:
	var playing := state == GameManager.GameState.PLAYING
	visible = playing or state == GameManager.GameState.PAUSED
	set_process_unhandled_key_input(playing)
	if not visible:
		_raised = false
		_lift = 0.0
		_sheet.hide()
		_sheet.position = LOWERED
	set_process(playing and _lift != (1.0 if _raised else 0.0))


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_hand_map"):
		_raised = not _raised
		_sheet.show()
		if _raised:
			refresh_map()
		set_process(true)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var target := 1.0 if _raised else 0.0
	_lift = move_toward(_lift, target, delta / TRAVEL_TIME)
	_sheet.position = LOWERED.lerp(RAISED, smoothstep(0.0, 1.0, _lift))
	if _lift == target:
		_sheet.visible = _raised
		set_process(false)


func update_heading(_position: Vector2, heading: Vector2) -> void:
	var north := CompassWidget.north_in_view(heading)
	$Compass/Needle.rotation.z = north.angle_to(Vector2.UP)
	if cartography.set_north(north) and _sheet.visible:
		refresh_map()


func refresh_map() -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func show_progress(_captured: int, _total: int, expected: int) -> void:
	cartography.set_next_checkpoint(expected)
	refresh_map()
