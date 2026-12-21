class_name RoomNavigation extends RefCounted

const REFRESH_INTERVAL_MS: int = 350
const MAX_LOS_CANDIDATES: int = 72
const ENEMY_LOS_MASK: int = 1 | 2 | 8
const OBSTACLE_MASK: int = 1 | 8
const DIAG_COST_MULT: float = 1.41421356


class VantageCandidate extends RefCounted:
	var cell: Vector2i = Vector2i.ZERO
	var world_pos: Vector2 = Vector2.ZERO
	var score: float = INF


var _room: RoomBase = null
var _astar: AStarGrid2D = null
var _region: Rect2i = Rect2i()
var _static_walkable: PackedByteArray = PackedByteArray()
var _tile_px: int = 16
var _last_refresh_ms: int = -1
var _probe_shape: RectangleShape2D = null


func setup(room: RoomBase) -> void:
	_room = room
	_tile_px = room.tilemap_px
	_last_refresh_ms = -1
	_probe_shape = RectangleShape2D.new()
	_probe_shape.size = Vector2(float(_tile_px) * 0.62, float(_tile_px) * 0.62)

	var floor_cells: Array[Vector2i] = room.floor_tilemap.get_used_cells()
	if floor_cells.is_empty():
		_astar = null
		return

	var min_x: int = floor_cells[0].x
	var max_x: int = floor_cells[0].x
	var min_y: int = floor_cells[0].y
	var max_y: int = floor_cells[0].y
	for cell: Vector2i in floor_cells:
		min_x = mini(min_x, cell.x)
		max_x = maxi(max_x, cell.x)
		min_y = mini(min_y, cell.y)
		max_y = maxi(max_y, cell.y)

	_region = Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
	_static_walkable = PackedByteArray()
	_static_walkable.resize(_region.size.x * _region.size.y)
	_static_walkable.fill(0)

	_astar = AStarGrid2D.new()
	_astar.region = _region
	_astar.cell_size = Vector2(float(_tile_px), float(_tile_px))
	_astar.offset = Vector2(float(_tile_px) * 0.5, float(_tile_px) * 0.5)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()

	for gy: int in range(_region.size.y):
		for gx: int in range(_region.size.x):
			var cell: Vector2i = Vector2i(_region.position.x + gx, _region.position.y + gy)
			var is_floor: bool = room.floor_tilemap.get_cell_source_id(cell) != -1
			var is_wall: bool = room.wall_tilemap.get_cell_source_id(cell) != -1
			var walkable: bool = is_floor and not is_wall
			_static_walkable[gy * _region.size.x + gx] = 1 if walkable else 0
			_astar.set_point_solid(cell, not walkable)


func refresh_dynamic_obstacles(force: bool = false) -> void:
	if _astar == null or _room == null or not is_instance_valid(_room) or not _room.is_inside_tree():
		return
	var now_ms: int = Time.get_ticks_msec()
	if not force and _last_refresh_ms >= 0 and (now_ms - _last_refresh_ms) < REFRESH_INTERVAL_MS:
		return
	_last_refresh_ms = now_ms

	var space_state: PhysicsDirectSpaceState2D = _room.get_world_2d().direct_space_state
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = _probe_shape
	query.collision_mask = OBSTACLE_MASK
	query.collide_with_bodies = true
	query.collide_with_areas = false

	var width: int = _region.size.x
	var height: int = _region.size.y
	for gy: int in range(height):
		for gx: int in range(width):
			var idx: int = gy * width + gx
			var cell: Vector2i = Vector2i(_region.position.x + gx, _region.position.y + gy)
			if _static_walkable[idx] == 0:
				_astar.set_point_solid(cell, true)
				continue
			var world_center: Vector2 = _cell_to_world(cell)
			query.transform = Transform2D(0.0, world_center)
			var hits: Variant = space_state.intersect_shape(query, 1)
			_astar.set_point_solid(cell, not hits.is_empty())


static func has_clear_los_to_player(
	space_state: PhysicsDirectSpaceState2D,
	from_pos: Vector2,
	player: Player,
	exclude_rids: Array[RID] = []
) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
		from_pos,
		player.global_position,
		ENEMY_LOS_MASK
	)
	if not exclude_rids.is_empty():
		query.exclude = exclude_rids
	var result: Variant = space_state.intersect_ray(query)
	return not result.is_empty() and result.collider == player


func find_vantage_path(enemy: EntityBase, player: Player, ideal_distance: float) -> PackedVector2Array:
	if _astar == null or _room == null or not is_instance_valid(_room) or not _room.is_inside_tree():
		return PackedVector2Array()
	if enemy == null or not is_instance_valid(enemy) or player == null or not is_instance_valid(player):
		return PackedVector2Array()

	refresh_dynamic_obstacles()

	var raw_start: Vector2i = _world_to_cell(enemy.global_position)
	var start_cell: Vector2i = _find_nearest_walkable_cell(raw_start)
	if not _is_walkable(start_cell):
		return PackedVector2Array()

	var width: int = _region.size.x
	var height: int = _region.size.y
	var total: int = width * height
	var dist_grid: PackedFloat32Array = PackedFloat32Array()
	dist_grid.resize(total)
	dist_grid.fill(-1.0)

	var queue: Array[Vector2i] = [start_cell]
	dist_grid[_cell_index(start_cell)] = 0.0
	var head: int = 0
	var step_px: float = float(_tile_px)
	var card_dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)
	]

	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var cur_dist: float = dist_grid[_cell_index(cur)]
		for d: Vector2i in card_dirs:
			var nxt: Vector2i = cur + d
			if not _is_walkable(nxt):
				continue
			var n_idx: int = _cell_index(nxt)
			if dist_grid[n_idx] >= 0.0:
				continue
			dist_grid[n_idx] = cur_dist + step_px
			queue.append(nxt)

	var player_pos: Vector2 = player.global_position
	var candidates: Array[VantageCandidate] = []
	for cell: Vector2i in queue:
		if cell == start_cell:
			continue
		var walk_dist: float = dist_grid[_cell_index(cell)]
		var world_pos: Vector2 = _cell_to_world(cell)
		var dist_to_player: float = world_pos.distance_to(player_pos)
		var range_penalty: float = absf(dist_to_player - ideal_distance) * 0.35
		var cand: VantageCandidate = VantageCandidate.new()
		cand.cell = cell
		cand.world_pos = world_pos
		cand.score = walk_dist + range_penalty
		candidates.append(cand)

	candidates.sort_custom(_compare_candidates)

	var space_state: PhysicsDirectSpaceState2D = _room.get_world_2d().direct_space_state
	var exclude_rids: Array[RID] = [enemy.get_rid()]
	var checked: int = 0
	for cand: VantageCandidate in candidates:
		if checked >= MAX_LOS_CANDIDATES:
			break
		checked += 1
		if has_clear_los_to_player(space_state, cand.world_pos, player, exclude_rids):
			return _build_world_path(start_cell, cand.cell)

	# Fallback: pathfind toward the player if no reachable tile currently has clear LOS.
	var player_cell: Vector2i = _find_nearest_walkable_cell(_world_to_cell(player_pos))
	if _is_walkable(player_cell) and dist_grid[_cell_index(player_cell)] >= 0.0:
		return _build_world_path(start_cell, player_cell)

	return PackedVector2Array()


func _compare_candidates(a: VantageCandidate, b: VantageCandidate) -> bool:
	return a.score < b.score


func _build_world_path(from_cell: Vector2i, to_cell: Vector2i) -> PackedVector2Array:
	var id_path: Array[Vector2i] = _astar.get_id_path(from_cell, to_cell)
	var world_path: PackedVector2Array = PackedVector2Array()
	var start_idx: int = 1 if id_path.size() > 1 else 0
	for i: int in range(start_idx, id_path.size()):
		world_path.append(_cell_to_world(id_path[i]))
	return world_path


func _find_nearest_walkable_cell(origin: Vector2i) -> Vector2i:
	if _is_walkable(origin):
		return origin
	var best_cell: Vector2i = origin
	var best_dist_sq: int = 2147483647
	for radius: int in range(1, 5):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if absi(dx) != radius and absi(dy) != radius:
					continue
				var candidate: Vector2i = origin + Vector2i(dx, dy)
				if not _is_walkable(candidate):
					continue
				var d_sq: int = dx * dx + dy * dy
				if d_sq < best_dist_sq:
					best_dist_sq = d_sq
					best_cell = candidate
		if best_dist_sq < 2147483647:
			return best_cell
	return origin


func _is_walkable(cell: Vector2i) -> bool:
	if not _region.has_point(cell):
		return false
	return not _astar.is_point_solid(cell)


func _cell_index(cell: Vector2i) -> int:
	return (cell.y - _region.position.y) * _region.size.x + (cell.x - _region.position.x)


func _world_to_cell(world_pos: Vector2) -> Vector2i:
	return _room.floor_tilemap.local_to_map(_room.floor_tilemap.to_local(world_pos))


func _cell_to_world(cell: Vector2i) -> Vector2:
	return _room.floor_tilemap.to_global(_room.floor_tilemap.map_to_local(cell))
