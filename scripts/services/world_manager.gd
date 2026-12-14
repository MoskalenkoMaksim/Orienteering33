class_name WorldManager
extends Node3D
## Загружает карту по идентификатору и размещает игрока и КП.

signal boundary_contact_changed(touching: bool)
signal checkpoint_entered(checkpoint_id: int)
signal finish_entered
signal instruments_ready(instruments: HandInstruments)
signal minimap_loaded(bounds: Rect2, texture: Texture2D)
signal course_generated(
	start: Vector2, checkpoints: Array[MapConfig.CheckpointSite], finish: Vector2
)
signal navigation_updated(map_position: Vector2, view_heading: Vector2)

const MAP_DIRECTORY := "res://data/maps/"
# PNG с тем же идентификатором покрывает bounds целиком: X вправо, Z вниз.
const MINIMAP_DIRECTORY := "res://assets/maps/"
const PLAYER_SCENE := preload("res://scenes/player/Player.tscn")
const FOREST_SCENE := preload("res://scenes/world/forest.tscn")
const CHECKPOINT_SCENE := preload("res://scenes/world/Checkpoint.tscn")
const CheckpointGenerator := preload("res://scripts/world/checkpoint_generator.gd")

var map_config: MapConfig
var last_error := ""
var _world: ForestMap


func load_map(map_id: StringName) -> Error:
	last_error = ""
	var valid_id := RegEx.create_from_string("^[a-z0-9_]+\\z")
	if valid_id.search(String(map_id)) == null:
		return _fail(ERR_INVALID_PARAMETER, "недопустимый идентификатор карты.")

	var path := MAP_DIRECTORY.path_join(String(map_id) + ".json")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _fail(FileAccess.get_open_error(), "%s недоступен." % path)

	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return _fail(
			ERR_PARSE_ERROR,
			"%s, строка %d — %s" % [path, json.get_error_line(), json.get_error_message()]
		)
	if not json.data is Dictionary:
		return _fail(ERR_INVALID_DATA, "%s должен содержать объект JSON." % path)

	var config := _read_config(json.data, map_id)
	if config == null:
		last_error = "%s — %s" % [path, last_error]
		return ERR_INVALID_DATA

	var minimap_path := MINIMAP_DIRECTORY.path_join(String(map_id) + ".png")
	if not ResourceLoader.exists(minimap_path, "Texture2D"):
		return _fail(ERR_FILE_NOT_FOUND, "%s недоступна." % minimap_path)
	var minimap := load(minimap_path) as Texture2D
	if minimap == null:
		return _fail(ERR_INVALID_DATA, "%s — ошибка загрузки текстуры." % minimap_path)

	var world := FOREST_SCENE.instantiate() as ForestMap
	world.build(config)
	var player := PLAYER_SCENE.instantiate() as OrienteeringPlayer
	var capsule: CapsuleShape3D = player.get_node("CollisionShape3D").shape
	var rng := RandomNumberGenerator.new()
	if config.checkpoint_generation.seed.is_empty():
		rng.randomize()
	else:
		rng.seed = config.checkpoint_generation.seed.to_int()
	config.checkpoint_seed = rng.seed
	config.checkpoints = CheckpointGenerator.generate(
		world, config, rng, capsule.radius + player.safe_margin, player.floor_max_angle
	)
	if config.checkpoints.is_empty():
		player.free()
		world.free()
		return _fail(
			ERR_CANT_CREATE,
			(
				"Не удалось разместить %d КП с заданными ограничениями. Seed %d."
				% [config.checkpoint_generation.count, config.checkpoint_seed]
			)
		)

	_add_checkpoints(world, config.checkpoints)
	_add_finish_trigger(world.get_node("Finish"))
	player.position = world.get_node("Start").position + Vector3.UP * 0.05
	player.water_depth_at = world.water_depth_at
	player.boundary_contact_changed.connect(boundary_contact_changed.emit)
	player.navigation_updated.connect(_on_player_navigation_updated)
	world.add_child(player)

	reset()
	_world = world
	map_config = config
	add_child(_world)
	print("Seed дистанции: %d" % config.checkpoint_seed)
	instruments_ready.emit(player.get_node("CameraController/Camera3D/HandInstruments"))
	minimap_loaded.emit(config.bounds, minimap)
	course_generated.emit(config.start, config.checkpoints, config.finish)
	# Ранние выходы сохраняют конкретную причину сбоя загрузки.
	# gdlint: ignore=max-returns
	return OK


func _on_player_navigation_updated(world_position: Vector3, view_forward: Vector3) -> void:
	var map_position := _world.to_local(world_position)
	var map_forward := _world.global_basis.inverse() * view_forward
	navigation_updated.emit(
		Vector2(map_position.x, map_position.z), Vector2(map_forward.x, map_forward.z).normalized()
	)


func reset() -> void:
	if _world != null:
		remove_child(_world)
		_world.queue_free()
		_world = null
	map_config = null


func show_checkpoint_captured(checkpoint_id: int) -> void:
	var checkpoint := _world.get_node("Checkpoints/Checkpoint%d" % checkpoint_id) as Checkpoint
	checkpoint.show_captured()


func _add_checkpoints(world: ForestMap, route: Array[MapConfig.CheckpointSite]) -> void:
	var checkpoints := Node3D.new()
	checkpoints.name = "Checkpoints"
	world.add_child(checkpoints)
	for index in route.size():
		var checkpoint := CHECKPOINT_SCENE.instantiate() as Checkpoint
		checkpoint.checkpoint_id = index + 1
		checkpoint.site = route[index]
		checkpoint.name = "Checkpoint%d" % checkpoint.checkpoint_id
		checkpoint.position = world.ground_position(checkpoint.site.position)
		checkpoint.player_entered.connect(checkpoint_entered.emit)
		checkpoints.add_child(checkpoint)


func _add_finish_trigger(marker: Node3D) -> void:
	var trigger := Area3D.new()
	trigger.name = "FinishTrigger"
	trigger.collision_layer = 0
	trigger.monitorable = false

	var zone := CylinderShape3D.new()
	zone.radius = 1.8
	zone.height = 3.0
	var collision := CollisionShape3D.new()
	collision.shape = zone
	collision.position.y = 0.9
	trigger.add_child(collision)
	trigger.body_entered.connect(_on_finish_body_entered)
	marker.add_child(trigger)


func _on_finish_body_entered(body: Node3D) -> void:
	if body is OrienteeringPlayer:
		finish_entered.emit()


func _read_config(data: Dictionary, map_id: StringName) -> MapConfig:
	var config := MapConfig.new()
	config.map_id = map_id
	if not data.get("map_id") is String or data["map_id"] != String(map_id):
		return _invalid_field("map_id")
	var bounds: Variant = data.get("bounds")
	if not _is_tuple(bounds, 4):
		return _invalid_field("bounds")
	config.bounds = Rect2(bounds[0], bounds[1], bounds[2], bounds[3])
	if not config.bounds.position.is_finite() or not config.bounds.end.is_finite():
		return _invalid_field("bounds")
	if absf(config.bounds.position.x) > 10000 or absf(config.bounds.position.y) > 10000:
		return _invalid_field("bounds")
	if (
		not _in_range(config.bounds.size.x, 20, 1200)
		or not _in_range(config.bounds.size.y, 20, 1200)
	):
		return _invalid_field("bounds")

	for field in ["start", "finish"]:
		var point: Variant = data.get(field)
		if (
			not _is_tuple(point, 2)
			or not config.bounds.grow(-2.0).has_point(Vector2(point[0], point[1]))
		):
			return _invalid_field(field)
		config.set(field, Vector2(point[0], point[1]))

	if not _read_checkpoint_generation(
		data.get("checkpoint_generation", {}), config.checkpoint_generation
	):
		return null
	var sites: Variant = data.get("checkpoint_sites")
	if not sites is Array:
		return _invalid_field("checkpoint_sites")
	var positions: Dictionary[Vector2, bool] = {}
	var codes: Dictionary[int, bool] = {}
	for index in sites.size():
		var site := _read_checkpoint_site(sites[index], config.bounds)
		if site == null or positions.has(site.position) or codes.has(site.code):
			return _invalid_field("checkpoint_sites[%d]" % index)
		config.checkpoint_sites.append(site)
		positions[site.position] = true
		codes[site.code] = true

	for field in ["hills", "trails", "trees", "rocks"]:
		if not data.get(field) is Array:
			return _invalid_field(field)
		for index in data[field].size():
			if not _read_layout_item(config, field, data[field][index]):
				return _invalid_field("%s[%d]" % [field, index])

	var landforms: Variant = data.get("landforms", [])
	if not landforms is Array:
		return _invalid_field("landforms")
	for index in landforms.size():
		var landform := _read_landform(landforms[index], config.bounds)
		if landform == null:
			return _invalid_field("landforms[%d]" % index)
		config.landforms.append(landform)
	# Ранние выходы указывают на первое некорректное поле JSON.
	# gdlint: ignore=max-returns
	return config


func _read_checkpoint_generation(value: Variant, settings: MapConfig.CheckpointGeneration) -> bool:
	if not value is Dictionary:
		_invalid_field("checkpoint_generation")
		return false
	var ranges := {
		"count": Vector2(1, 32),
		"min_distance": Vector2(4, 1700),
		"start_finish_clearance": Vector2(4, 1700),
		"max_slope_degrees": Vector2(1, 45),
	}
	for field in ranges:
		var number: Variant = value.get(field, settings.get(field))
		var limits: Vector2 = ranges[field]
		if not (number is int or number is float) or not _in_range(number, limits.x, limits.y):
			_invalid_field("checkpoint_generation." + field)
			return false
		if field == "count":
			if number != int(number):
				_invalid_field("checkpoint_generation.count")
				return false
			settings.count = int(number)
		else:
			settings.set(field, float(number))
	var fixed_seed: Variant = value.get("seed")
	if fixed_seed != null:
		if (
			not fixed_seed is String
			or not fixed_seed.is_valid_int()
			or str(fixed_seed.to_int()) != fixed_seed
		):
			_invalid_field("checkpoint_generation.seed")
			return false
		settings.seed = fixed_seed
	return true


func _read_checkpoint_site(entry: Variant, bounds: Rect2) -> MapConfig.CheckpointSite:
	if not entry is Dictionary:
		return null
	var coordinates: Variant = entry.get("position")
	var code: Variant = entry.get("code")
	var description: Variant = entry.get("description")
	if (
		not _is_tuple(coordinates, 2)
		or not (code is int or code is float)
		or not _in_range(code, 1, 999)
		or code != int(code)
		or not description is String
	):
		return null
	var point := Vector2(coordinates[0], coordinates[1])
	var caption: String = description.strip_edges()
	if (
		not bounds.has_point(point)
		or caption.is_empty()
		or caption.contains("\n")
		or caption.contains("\r")
	):
		return null
	return MapConfig.CheckpointSite.new(point, int(code), caption)


func _read_landform(entry: Variant, bounds: Rect2) -> MapConfig.Landform:
	if not entry is Dictionary or not entry.get("kind") is String:
		return null
	var kind := MapConfig.Landform.Kind.get(entry["kind"].to_upper(), -1) as MapConfig.Landform.Kind
	if kind == -1:
		return null
	var dimensions: Variant = entry.get("dimensions")
	if not _is_tuple(dimensions, 3):
		return null
	# Радиус берегового склона, глубина выемки и максимальная глубина воды.
	var radius: float = dimensions[0]
	var depth: float = dimensions[1]
	var water: float = dimensions[2]
	if not _in_range(radius, 8.0, 150.0) or not _in_range(depth, 0.5, 6.0):
		return null
	var wet := kind == MapConfig.Landform.Kind.LAKE or kind == MapConfig.Landform.Kind.STREAM
	if (wet and not _in_range(water, 0.25, minf(1.1, depth - 0.25))) or (not wet and water != 0.0):
		return null
	var points: Variant = entry.get("path")
	var linear := kind == MapConfig.Landform.Kind.STREAM or kind == MapConfig.Landform.Kind.DITCH
	if not points is Array or (linear and points.size() < 2) or (not linear and points.size() != 1):
		return null
	var path := PackedVector2Array()
	var inner_bounds := bounds.grow(-radius)
	for value in points:
		if not _is_tuple(value, 2):
			return null
		var point := Vector2(value[0], value[1])
		if not inner_bounds.has_point(point) or (not path.is_empty() and path[-1] == point):
			return null
		path.append(point)
	# Ранние выходы отбрасывают некорректный рельеф до его создания.
	# gdlint: ignore=max-returns
	return MapConfig.Landform.new(kind, path, radius, depth, water)


func _read_layout_item(config: MapConfig, field: String, entry: Variant) -> bool:
	if field == "trails":
		if not entry is Array or entry.size() < 2:
			return false
		var trail := PackedVector2Array()
		for value in entry:
			if not _is_tuple(value, 2):
				return false
			var point := Vector2(value[0], value[1])
			if not config.bounds.has_point(point) or (not trail.is_empty() and trail[-1] == point):
				return false
			trail.append(point)
		config.trails.append(trail)
		return true

	if not _is_tuple(entry, 4 if field == "hills" else 3):
		return false
	if not config.bounds.has_point(Vector2(entry[0], entry[1])):
		return false
	match field:
		"hills":
			if not _in_range(entry[2], 12, 600) or not _in_range(entry[3], 0, 65):
				return false
			config.hills.append(Vector4(entry[0], entry[1], entry[2], entry[3]))
		"trees":
			if not _in_range(entry[2], 0.5, 2):
				return false
			config.trees.append(Vector3(entry[0], entry[1], entry[2]))
		"rocks":
			if not _in_range(entry[2], 0.3, 4):
				return false
			config.rocks.append(Vector3(entry[0], entry[1], entry[2]))
	# Ранние выходы проверяют ограничения каждого типа объекта.
	# gdlint: ignore=max-returns
	return true


func _is_tuple(value: Variant, length: int) -> bool:
	if not value is Array or value.size() != length:
		return false
	for component in value:
		if not (component is int or component is float) or not is_finite(component):
			return false
	return true


func _in_range(value: float, minimum: float, maximum: float) -> bool:
	return value >= minimum and value <= maximum


func _invalid_field(field: String) -> MapConfig:
	last_error = "отсутствующее или некорректное поле «%s»." % field
	return null


func _fail(error: Error, message: String) -> Error:
	last_error = message
	return error
