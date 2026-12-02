extends RefCounted

# Радиус зоны взятия КП — 1,8 м. Оставляем запас до препятствий.
const CHECKPOINT_CLEARANCE := 2.0
const ROUTE_ATTEMPTS := 6
const CANDIDATE_LIMIT := 4096


static func generate(world: ForestMap, config: MapConfig, rng: RandomNumberGenerator,
		player_clearance: float, player_floor_angle: float) -> Array[Vector2]:
	var settings := config.checkpoint_generation
	var slope := minf(deg_to_rad(settings.max_slope_degrees), player_floor_angle)
	var reachable := world.reachable_checkpoint_sites(config.start, tan(slope),
		player_clearance, CHECKPOINT_CLEARANCE)
	var candidates: Array[Vector2] = []
	var landmarks: Array[Vector2] = []
	var marker_distance_squared := settings.start_finish_clearance ** 2
	for point in reachable:
		if point.distance_squared_to(config.start) < marker_distance_squared \
				or point.distance_squared_to(config.finish) < marker_distance_squared:
			continue
		candidates.append(point)
		if settings.landmark_share > 0.0 and _near_landmark(point, config.landforms, settings.landmark_range):
			landmarks.append(point)
	if candidates.size() < settings.count:
		return []

	var landmark_count := roundi(settings.count * settings.landmark_share)
	var min_distance_squared := settings.min_distance ** 2
	for attempt in ROUTE_ATTEMPTS:
		var route: Array[Vector2] = []
		if attempt < ROUTE_ATTEMPTS - 1:
			_append_from_pool(route, landmarks, landmark_count, min_distance_squared, rng)
		_append_from_pool(route, candidates, settings.count, min_distance_squared, rng)
		if route.size() == settings.count:
			# КП у ориентиров распределяются по всей последовательности.
			for index in range(route.size() - 1, 0, -1):
				var other := rng.randi_range(0, index)
				var point := route[index]
				route[index] = route[other]
				route[other] = point
			return route
	return []


static func _near_landmark(point: Vector2, landforms: Array[MapConfig.Landform], margin: float) -> bool:
	for landform in landforms:
		if landform.bounds.grow(margin).has_point(point) \
				and point.distance_squared_to(landform.closest_point(point)) <= (landform.radius + margin) ** 2:
			return true
	return false


static func _append_from_pool(route: Array[Vector2], pool: Array[Vector2], target: int,
		min_distance_squared: float, rng: RandomNumberGenerator) -> void:
	# Частичная тасовка без повторных проб одной точки за попытку.
	for index in mini(pool.size(), CANDIDATE_LIMIT):
		if route.size() >= target:
			return
		var selected := rng.randi_range(index, pool.size() - 1)
		var point := pool[selected]
		pool[selected] = pool[index]
		pool[index] = point
		var separated := true
		for placed in route:
			if point.distance_squared_to(placed) < min_distance_squared:
				separated = false
				break
		if separated:
			route.append(point)
