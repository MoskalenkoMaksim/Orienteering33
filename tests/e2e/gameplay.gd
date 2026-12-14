extends SceneTree
## Адаптер Staging. Принимает ввод и читает интерфейс запущенного экспортированного проекта.

const KEYS := {
	"Enter": KEY_ENTER,
	"Esc": KEY_ESCAPE,
	"M": KEY_M,
	"G": KEY_G,
	"W": KEY_W,
	"D": KEY_D,
	"Shift": KEY_SHIFT
}

var _directory: String
var _zone: Area3D


func _initialize() -> void:
	_serve.call_deferred()


func _serve() -> void:
	_directory = OS.get_cmdline_user_args()[0]
	var scene: String = ProjectSettings.get_setting("application/run/main_scene")
	if change_scene_to_file(scene) != OK:
		push_error("Cannot load the Staging game")
		quit(1)
		return
	await scene_changed
	await process_frame
	_write("ready", {"pid": OS.get_process_id()})
	var inbox := _directory.path_join("request.json")
	while true:
		await process_frame
		var input := FileAccess.open(inbox, FileAccess.READ)
		if input == null:
			continue
		var request: Dictionary = JSON.parse_string(input.get_as_text())
		input.close()
		if DirAccess.remove_absolute(inbox) != OK:
			continue
		var response := await _handle(request)
		_write("reply-%d" % int(request.id), response)


func _handle(request: Dictionary) -> Dictionary:
	match request.op:
		"state":
			pass
		"input":
			for key: String in request.keys:
				_key_event(KEYS[key], true)
			await _ticks(int(request.ticks))
			for key: String in request.keys:
				_key_event(KEYS[key], false)
			await _ticks(int(request.settle))
		"position_before_zone":
			var forest := current_scene.get_node("WorldManager/Forest")
			var number := int(request.number)
			var path := "Checkpoints/Checkpoint%d" % number if number else "Finish/FinishTrigger"
			_zone = forest.get_node(path)
			var target := _zone.global_position
			var player := forest.get_node("Player") as CharacterBody3D
			player.global_position = forest.ground_position(Vector2(target.x, target.z + 2.6))
			player.velocity = Vector3.ZERO
			await _ticks(4)
		_:
			return {"error": "Unsupported Staging operation"}
	return _snapshot()


func _snapshot() -> Dictionary:
	var hud := current_scene.get_node("HUD") as CanvasLayer
	var result := current_scene.get_node("FinishScreen") as Control
	var menu := current_scene.get_node("MainMenu") as Control
	var world := current_scene.get_node("WorldManager")
	var forest := world.get_node_or_null("Forest")
	var state := {
		"pid": OS.get_process_id(),
		"menu": menu.visible,
		"hud": hud.visible,
		"paused": hud.get_node("%PauseOverlay").is_visible_in_tree(),
		"map_open": hud.get_node("%MapPanel").is_visible_in_tree(),
		"progress": hud.get_node("%CheckpointProgress").text,
		"next_checkpoint": hud.get_node("%NextCheckpoint").text,
		"elapsed": hud.get_node("%ElapsedTime").text,
		"finished": result.visible,
		"disqualified": result.get_node("%Disqualification").visible,
		"count": result.get_node("%CheckpointCount").text,
		"statuses": result.get_node("%CheckpointStatuses").text,
		"result_time": result.get_node("%ElapsedTime").text,
	}
	if forest != null:
		var player := forest.get_node("Player") as CharacterBody3D
		var finish := forest.get_node("Finish") as Node3D
		state["position"] = [player.position.x, player.position.z]
		state["finish"] = [finish.position.x, finish.position.z]
		state["hand_map"] = player.get_node("CameraController/Camera3D/HandInstruments/Map").visible
		state["checkpoints"] = forest.get_node("Checkpoints").get_child_count()
		state["map"] = str(world.map_config.map_id)
		state["inside_zone"] = is_instance_valid(_zone) and _zone.overlaps_body(player)
	return state


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _key_event(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


func _write(name: String, data: Dictionary) -> void:
	var temporary := _directory.path_join(name + ".tmp")
	var output := FileAccess.open(temporary, FileAccess.WRITE)
	output.store_string(JSON.stringify(data))
	output.close()
	var error := DirAccess.rename_absolute(temporary, _directory.path_join(name + ".json"))
	if error != OK:
		push_error("Cannot send Staging response %s: %s" % [name, error])
		quit(1)
