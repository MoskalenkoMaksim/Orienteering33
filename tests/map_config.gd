extends Node

var _failures := 0


func _ready() -> void:
	_test_checkpoint_settings()
	if _failures == 0:
		print("UNIT-MAP: map fields, checkpoint catalog and seed validation passed")
	get_tree().quit(0 if _failures == 0 else 1)


func _test_checkpoint_settings() -> void:
	var manager := WorldManager.new()
	var settings := MapConfig.CheckpointGeneration.new()
	var seed_text := "-9223372036854775808"
	_expect(
		(
			manager._read_checkpoint_generation({"count": 3.0, "seed": seed_text}, settings)
			and settings.count == 3
			and settings.seed == seed_text
		),
		"JSON поддерживает произвольное число КП в диапазоне и полный целочисленный seed"
	)
	_expect(
		(
			not manager._read_checkpoint_generation({"count": 2.5}, settings)
			and not manager._read_checkpoint_generation({"seed": "9223372036854775808"}, settings)
		),
		"Дробное число КП и переполнение seed отклоняются"
	)
	var data := {
		"map_id": "map_01",
		"bounds": [0, 0, 100, 100],
		"start": [10, 10],
		"finish": [90, 90],
		"checkpoint_sites":
		[
			{"position": [20, 20], "code": 31, "description": "first"},
			{"position": [50, 50], "code": 32, "description": "second"},
		],
		"hills": [],
		"trails": [],
		"trees": [],
		"rocks": [],
	}
	_expect(manager._read_config(data, &"map_01") != null, "Valid map data is accepted")
	var last: Dictionary = data.checkpoint_sites[-1]
	var original := last.duplicate()
	last.code = data.checkpoint_sites[0].code
	_expect(manager._read_config(data, &"map_01") == null, "JSON отклоняет повтор кода")
	last.code = original.code
	last.position = data.checkpoint_sites[0].position
	_expect(manager._read_config(data, &"map_01") == null, "JSON отклоняет повтор координат")
	last.position = original.position
	last.description = " "
	_expect(manager._read_config(data, &"map_01") == null, "JSON требует описание ориентира")
	manager.free()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
