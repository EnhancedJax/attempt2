class_name FullMapData
extends RefCounted

class RoomMapEntry extends RefCounted:
	var room_id: int = -1
	var room_scene: RoomBase = null
	var room_type: Dungen.RoomType = Dungen.RoomType.ENEMY
	var floor_cells: Array[Vector2i] = []
	var wall_cells: Array[Vector2i] = []
	var bounds_tiles: Rect2i = Rect2i()
	var center_tile: Vector2 = Vector2.ZERO
	var is_visited: bool = false
	var is_discovered: bool = false

class CorridorMapEntry extends RefCounted:
	var room_a_id: int = -1
	var room_b_id: int = -1
	var door_a_tile: Vector2 = Vector2.ZERO
	var door_b_tile: Vector2 = Vector2.ZERO
	var floor_cells: Array[Vector2i] = []
	var wall_cells: Array[Vector2i] = []

const GRID_PADDING_TILES: int = 2

var tile_size: int = 16
var entries: Array[RoomMapEntry] = []
var corridors: Array[CorridorMapEntry] = []
var grid_origin: Vector2i = Vector2i.ZERO
var grid_size: Vector2i = Vector2i.ZERO

var _cell_to_room_id: PackedInt32Array = PackedInt32Array()

func clear() -> void:
	entries.clear()
	corridors.clear()
	grid_origin = Vector2i.ZERO
	grid_size = Vector2i.ZERO
	_cell_to_room_id = PackedInt32Array()

func is_empty() -> bool:
	return entries.is_empty() or grid_size.x <= 0 or grid_size.y <= 0

func build(rooms: Array[Dungen.Room], room_scenes: Array[RoomBase], drawer: DungeonCorridorDrawer) -> void:
	clear()
	if rooms.is_empty() or room_scenes.is_empty():
		return

	if drawer != null and drawer.tile_size > 0:
		tile_size = drawer.tile_size

	var min_x: int = 2147483647
	var min_y: int = 2147483647
	var max_x: int = -2147483648
	var max_y: int = -2147483648

	for i: int in range(rooms.size()):
		var room_data: Dungen.Room = rooms[i]
		var scene: RoomBase = room_scenes[i]
		var entry: RoomMapEntry = RoomMapEntry.new()
		entry.room_id = room_data.id
		entry.room_scene = scene
		entry.room_type = room_data.room_type

		var origin_tile: Vector2i = Vector2i(
			roundi(scene.position.x / float(tile_size)),
			roundi(scene.position.y / float(tile_size))
		)

		var r_min_x: int = 2147483647
		var r_min_y: int = 2147483647
		var r_max_x: int = -2147483648
		var r_max_y: int = -2147483648
		var floor_sum: Vector2 = Vector2.ZERO

		var local_floors: Array[Vector2i] = scene.floor_tilemap.get_used_cells()
		for local_cell: Vector2i in local_floors:
			var global_cell: Vector2i = origin_tile + local_cell
			entry.floor_cells.append(global_cell)
			floor_sum += Vector2(global_cell) + Vector2(0.5, 0.5)
			r_min_x = mini(r_min_x, global_cell.x)
			r_min_y = mini(r_min_y, global_cell.y)
			r_max_x = maxi(r_max_x, global_cell.x)
			r_max_y = maxi(r_max_y, global_cell.y)

		var local_walls: Array[Vector2i] = scene.wall_tilemap.get_used_cells()
		for local_cell: Vector2i in local_walls:
			var global_cell: Vector2i = origin_tile + local_cell
			entry.wall_cells.append(global_cell)
			r_min_x = mini(r_min_x, global_cell.x)
			r_min_y = mini(r_min_y, global_cell.y)
			r_max_x = maxi(r_max_x, global_cell.x)
			r_max_y = maxi(r_max_y, global_cell.y)

		if r_min_x <= r_max_x and r_min_y <= r_max_y:
			entry.bounds_tiles = Rect2i(r_min_x, r_min_y, r_max_x - r_min_x + 1, r_max_y - r_min_y + 1)
			min_x = mini(min_x, r_min_x)
			min_y = mini(min_y, r_min_y)
			max_x = maxi(max_x, r_max_x)
			max_y = maxi(max_y, r_max_y)
		if not entry.floor_cells.is_empty():
			entry.center_tile = floor_sum / float(entry.floor_cells.size())
		else:
			entry.center_tile = Vector2(origin_tile) + Vector2(scene.dimension) * 0.5

		entries.append(entry)

	if drawer != null:
		for i: int in range(rooms.size()):
			var room_a: Dungen.Room = rooms[i]
			var scene_a: RoomBase = room_scenes[i]
			for neighbour_idx: int in room_a.get_tlbr_neighbours():
				if room_a.id < neighbour_idx and neighbour_idx < rooms.size():
					var room_b: Dungen.Room = rooms[neighbour_idx]
					var scene_b: RoomBase = room_scenes[neighbour_idx]
					var cells: DungeonCorridorDrawer.CorridorCells = drawer.compute_corridor_cells(room_a, scene_a, room_b, scene_b)
					var corridor: CorridorMapEntry = CorridorMapEntry.new()
					corridor.room_a_id = room_a.id
					corridor.room_b_id = room_b.id
					var dir_ab: int = room_a.get_neighbour_direction(room_b.id)
					if dir_ab != -1:
						var door_a_world: Vector2 = scene_a.position + Dungen.get_door_value(scene_a, dir_ab) * float(tile_size)
						var door_b_world: Vector2 = scene_b.position + Dungen.get_door_value(scene_b, Dungen.opposite_direction[dir_ab]) * float(tile_size)
						corridor.door_a_tile = door_a_world / float(tile_size)
						corridor.door_b_tile = door_b_world / float(tile_size)
					corridor.floor_cells = cells.floor_cells
					corridor.wall_cells = cells.wall_cells
					for cell: Vector2i in corridor.floor_cells:
						min_x = mini(min_x, cell.x)
						min_y = mini(min_y, cell.y)
						max_x = maxi(max_x, cell.x)
						max_y = maxi(max_y, cell.y)
					for cell: Vector2i in corridor.wall_cells:
						min_x = mini(min_x, cell.x)
						min_y = mini(min_y, cell.y)
						max_x = maxi(max_x, cell.x)
						max_y = maxi(max_y, cell.y)
					corridors.append(corridor)

	if min_x > max_x or min_y > max_y:
		return

	grid_origin = Vector2i(min_x - GRID_PADDING_TILES, min_y - GRID_PADDING_TILES)
	grid_size = Vector2i(
		(max_x - min_x + 1) + GRID_PADDING_TILES * 2,
		(max_y - min_y + 1) + GRID_PADDING_TILES * 2
	)

	_cell_to_room_id = PackedInt32Array()
	_cell_to_room_id.resize(grid_size.x * grid_size.y)
	_cell_to_room_id.fill(-1)

	for entry: RoomMapEntry in entries:
		for cell: Vector2i in entry.wall_cells:
			_set_cell_room_id(cell, entry.room_id)
		for cell: Vector2i in entry.floor_cells:
			_set_cell_room_id(cell, entry.room_id)

func mark_room_visited(room_id: int) -> void:
	if room_id < 0 or room_id >= entries.size():
		return
	var entry: RoomMapEntry = entries[room_id]
	entry.is_visited = true
	entry.is_discovered = true
	if entry.room_scene != null and entry.room_scene.room_data != null:
		for neighbour_id: int in entry.room_scene.room_data.get_tlbr_neighbours():
			if neighbour_id >= 0 and neighbour_id < entries.size():
				entries[neighbour_id].is_discovered = true

func get_room_at_tile(tile: Vector2i) -> int:
	var lx: int = tile.x - grid_origin.x
	var ly: int = tile.y - grid_origin.y
	if lx < 0 or ly < 0 or lx >= grid_size.x or ly >= grid_size.y:
		return -1
	return _cell_to_room_id[ly * grid_size.x + lx]

func should_draw_corridor(corridor: CorridorMapEntry) -> bool:
	if corridor.room_a_id < 0 or corridor.room_a_id >= entries.size():
		return false
	if corridor.room_b_id < 0 or corridor.room_b_id >= entries.size():
		return false
	return entries[corridor.room_a_id].is_visited or entries[corridor.room_b_id].is_visited

func is_room_cleared(room_id: int) -> bool:
	if room_id < 0 or room_id >= entries.size():
		return false
	var scene: RoomBase = entries[room_id].room_scene
	return is_instance_valid(scene) and scene.room_state == 2

func get_discovered_bounds() -> Rect2:
	var min_x: float = INF
	var min_y: float = INF
	var max_x: float = -INF
	var max_y: float = -INF
	for entry: RoomMapEntry in entries:
		if not entry.is_visited:
			continue
		if entry.bounds_tiles.size.x <= 0 or entry.bounds_tiles.size.y <= 0:
			continue
		min_x = minf(min_x, float(entry.bounds_tiles.position.x))
		min_y = minf(min_y, float(entry.bounds_tiles.position.y))
		max_x = maxf(max_x, float(entry.bounds_tiles.position.x + entry.bounds_tiles.size.x))
		max_y = maxf(max_y, float(entry.bounds_tiles.position.y + entry.bounds_tiles.size.y))
	for corridor: CorridorMapEntry in corridors:
		if not should_draw_corridor(corridor):
			continue
		for cell: Vector2i in corridor.floor_cells:
			min_x = minf(min_x, float(cell.x))
			min_y = minf(min_y, float(cell.y))
			max_x = maxf(max_x, float(cell.x + 1))
			max_y = maxf(max_y, float(cell.y + 1))
	if min_x == INF:
		return Rect2(Vector2(grid_origin), Vector2(grid_size))
	return Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))

func _set_cell_room_id(tile: Vector2i, room_id: int) -> void:
	var lx: int = tile.x - grid_origin.x
	var ly: int = tile.y - grid_origin.y
	if lx < 0 or ly < 0 or lx >= grid_size.x or ly >= grid_size.y:
		return
	_cell_to_room_id[ly * grid_size.x + lx] = room_id
