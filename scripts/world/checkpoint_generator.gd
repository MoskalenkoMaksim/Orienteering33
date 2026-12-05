extends RefCounted

# Радиус зоны взятия КП — 1,8 м. Оставляем запас до препятствий.
const CHECKPOINT_CLEARANCE := 2.0


static func generate(world: ForestMap, config: MapConfig, rng: RandomNumberGenerator,
		player_clearance: float, player_floor_angle: float) -> Array[MapConfig.CheckpointSite]:
	var settings := config.checkpoint_generation
	if config.checkpoint_sites.size() < settings.count:
		return []
	var slope := minf(deg_to_rad(settings.max_slope_degrees), player_floor_angle)
	var reachable := world.reachable_checkpoint_sites(config.start, config.checkpoint_sites,
		tan(slope), player_clearance, CHECKPOINT_CLEARANCE)
	var candidates: Array[MapConfig.CheckpointSite] = []
	var marker_distance_squared := settings.start_finish_clearance ** 2
	for site in reachable:
		if site.position.distance_squared_to(config.start) >= marker_distance_squared \
				and site.position.distance_squared_to(config.finish) >= marker_distance_squared:
			candidates.append(site)

	for index in range(candidates.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var site := candidates[index]
		candidates[index] = candidates[other]
		candidates[other] = site

	var route: Array[MapConfig.CheckpointSite] = []
	_select_route(candidates, settings.count, settings.min_distance ** 2, route)
	return route


static func _select_route(candidates: Array[MapConfig.CheckpointSite], remaining: int,
		min_distance_squared: float, route: Array[MapConfig.CheckpointSite]) -> bool:
	if remaining == 1 and not candidates.is_empty():
		route.append(candidates[0])
		return true
	# Обходим сочетания в порядке тасовки. Тесные варианты не мешают найти полную дистанцию.
	for index in range(candidates.size() - remaining + 1):
		var site := candidates[index]
		var compatible: Array[MapConfig.CheckpointSite] = []
		for next in range(index + 1, candidates.size()):
			if site.position.distance_squared_to(candidates[next].position) >= min_distance_squared:
				compatible.append(candidates[next])
		route.append(site)
		if _select_route(compatible, remaining - 1, min_distance_squared, route):
			return true
		route.pop_back()
	return false
