extends Node
## Единая точка вызова звуковых эффектов.

const CHECKPOINT_SOUND := preload("res://assets/audio/checkpoint.wav")
const WRONG_ORDER_SOUND := preload("res://assets/audio/wrong_order.wav")
const FINISH_SOUND := preload("res://assets/audio/finish.ogg")

var available: bool:
	get:
		return _available

var _available := false
var _checkpoint_player: AudioStreamPlayer
var _wrong_order_player: AudioStreamPlayer
var _finish_player: AudioStreamPlayer


func _ready() -> void:
	_available = _has_audio_output()
	if not available:
		return
	_checkpoint_player = _create_player(&"CheckpointSound", CHECKPOINT_SOUND)
	_wrong_order_player = _create_player(&"WrongOrderSound", WRONG_ORDER_SOUND)
	_finish_player = _create_player(&"FinishSound", FINISH_SOUND)
	GameManager.state_changed.connect(_on_game_state_changed)


func play_checkpoint() -> void:
	if available:
		_checkpoint_player.play()


func play_wrong_order() -> void:
	if available:
		_wrong_order_player.play()


func play_finish() -> void:
	if available:
		_finish_player.play()


func _on_game_state_changed(_previous: GameManager.GameState, state: GameManager.GameState) -> void:
	if state == GameManager.GameState.FINISHED:
		play_finish()
	elif state == GameManager.GameState.LOADING or state == GameManager.GameState.MENU:
		_checkpoint_player.stop()
		_wrong_order_player.stop()
		_finish_player.stop()


func _create_player(player_name: StringName, stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.stream = stream
	player.volume_db = -6.0
	add_child(player)
	return player


func _has_audio_output() -> bool:
	var driver := AudioServer.get_driver_name()
	if driver == "Dummy":
		return false
	var devices := AudioServer.get_output_device_list()
	# WASAPI добавляет служебный Default даже при отсутствии активных устройств.
	if driver == "WASAPI":
		return devices.size() > 1
	return not devices.is_empty()
