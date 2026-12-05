extends CenterContainer

@onready var _bindings: Label = %Bindings
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	set_process_unhandled_key_input(visible)
	visibility_changed.connect(_on_visibility_changed)


func _on_visibility_changed() -> void:
	set_process_unhandled_key_input(visible)
	if visible:
		_bindings.text = "\n".join(PackedStringArray([
			"Вперёд — %s" % _keys_for(&"move_forward"),
			"Назад — %s" % _keys_for(&"move_backward"),
			"Влево — %s" % _keys_for(&"move_left"),
			"Вправо — %s" % _keys_for(&"move_right"),
			"Бег — удерживайте %s" % _keys_for(&"sprint"),
			"Обзор — движение мыши",
			"Поднять / опустить карту — %s" % _keys_for(&"toggle_hand_map"),
			"Открыть / закрыть карту — %s" % _keys_for(&"toggle_map"),
			"Масштаб карты — колесо мыши",
			"Сдвиг увеличенной карты — стрелки",
			"Показать / захватить курсор — %s" % _keys_for(&"toggle_cursor"),
			"Пауза / продолжение — %s" % _keys_for(&"ui_cancel"),
			"Закрыть этот экран — %s" % _keys_for(&"ui_cancel")
		]))
		_back_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and GameManager.close_controls():
		get_viewport().set_input_as_handled()


func _keys_for(action: StringName) -> String:
	var names := PackedStringArray()
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
			var key_name := OS.get_keycode_string(key)
			if not key_name.is_empty() and not names.has(key_name):
				names.append(key_name)
	return " / ".join(names) if not names.is_empty() else "не назначено"


func _on_back_pressed() -> void:
	GameManager.close_controls()
