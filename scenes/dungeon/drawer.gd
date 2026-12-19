class_name DungeonCorridorDrawer

class CorridorCells extends RefCounted:
	var floor_cells: Array[Vector2i] = []
	var wall_cells: Array[Vector2i] = []

var corridor_tilemap: TileMapLayer
var corridor_wall_tilemap: TileMapLayer
var tile_size: int = 16

func _init(_corridor_tilemap: TileMapLayer, _corridor_wall_tilemap: TileMapLayer) -> void:
	corridor_tilemap = _corridor_tilemap
	corridor_wall_tilemap = _corridor_wall_tilemap
	tile_size = _corridor_tilemap.tile_set.tile_size.x

func compute_corridor_cells(room_a: Dungen.Room, scene_a: RoomBase, room_b: Dungen.Room, scene_b: RoomBase) -> CorridorCells:
	var result: CorridorCells = CorridorCells.new()
	var d: int = room_a.get_neighbour_direction(room_b.id)
	if d == -1:
		return result
	var is_vertical_hint: int = 1 if (d == Dungen.Direction.TOP or d == Dungen.Direction.BOTTOM) else 0
	var door_a_offset: Vector2 = Dungen.get_door_value(scene_a, d)
	var door_b_offset: Vector2 = Dungen.get_door_value(scene_b, Dungen.opposite_direction[d])

	var door_a_world: Vector2 = scene_a.position + door_a_offset * float(tile_size)
	var door_b_world: Vector2 = scene_b.position + door_b_offset * float(tile_size)

	var door_a_tile: Vector2i = Vector2i(door_a_world / float(tile_size))
	var door_b_tile: Vector2i = Vector2i(door_b_world / float(tile_size))

	_collect_corridor_between_points(result, door_a_tile, door_b_tile, is_vertical_hint)
	return result

func draw_all_corridors(rooms: Array[Dungen.Room], room_scenes: Array[RoomBase]) -> void:
	for idx: int in range(rooms.size()):
		var room: Dungen.Room = rooms[idx]
		var scene_a: RoomBase = room_scenes[idx]
		for neighbour_idx: int in room.get_tlbr_neighbours():
			if idx < neighbour_idx:
				var scene_b: RoomBase = room_scenes[neighbour_idx]
				var cells: CorridorCells = compute_corridor_cells(room, scene_a, rooms[neighbour_idx], scene_b)
				_apply_corridor_cells(cells)

func draw_room_corridors(room: Dungen.Room, room_scenes: Array[RoomBase]) -> void:
	var scene: RoomBase = room_scenes[room.id]
	for neighbour_idx: int in room.get_tlbr_neighbours():
		if room.id < neighbour_idx:
			var scene_b: RoomBase = room_scenes[neighbour_idx]
			var cells: CorridorCells = compute_corridor_cells(room, scene, scene_b.room_data, scene_b)
			_apply_corridor_cells(cells)

func _apply_corridor_cells(cells: CorridorCells) -> void:
	for floor_cell: Vector2i in cells.floor_cells:
		_draw_floor(floor_cell)
	for wall_cell: Vector2i in cells.wall_cells:
		_draw_wall(wall_cell)

func _clear_corridors() -> void:
	corridor_tilemap.clear()
	corridor_wall_tilemap.clear()

func _collect_corridor_between_points(out: CorridorCells, point_a: Vector2i, point_b: Vector2i, is_vertical: int = -1) -> void:
	if point_a.x == point_b.x or point_a.y == point_b.y:
		var use_vertical: bool = point_a.x == point_b.x
		if is_vertical != -1:
			use_vertical = is_vertical == 1
		var length: int = point_b.y - point_a.y if use_vertical else point_b.x - point_a.x
		_collect_straight_corridor(out, point_a, length, [0, 0, 0, 0], use_vertical)
	else:
		var mid_x: int = int((point_a.x + point_b.x) / 2)
		var mid_y: int = int((point_a.y + point_b.y) / 2)

		var x_direction: int = 1 if point_b.x > point_a.x else -1
		var direction: int = 1 if point_b.y > point_a.y else -1
		var quadrant: int
		if x_direction > 0:
			quadrant = 1 if direction < 0 else 4
		else:
			quadrant = 2 if direction < 0 else 3
		if absi(point_a.x - point_b.x) > absi(point_a.y - point_b.y) or is_vertical == 0:
			var h1_length: int = absi(mid_x - point_a.x) + 2
			var v_length: int = absi(point_b.y - point_a.y) + 1
			var h2_length: int = absi(point_b.x - mid_x) + 1

			var skip_1: Array[int] = [0, 0, 0, 0]
			var skip_2: Array[int] = [0, 0, 0, 0]
			var skip_3: Array[int] = [0, 0, 0, 0]
			match quadrant:
				1:
					skip_1[1] = 3
					skip_2 = [0, 3, 0, 3]
					skip_3[3] = 3
				2:
					skip_1[0] = 3
					skip_2 = [3, 0, 3, 0]
					skip_3[2] = 3
				3:
					skip_1[3] = 3
					skip_2 = [0, 3, 0, 3]
					skip_3[1] = 3
				4:
					skip_1[2] = 3
					skip_2 = [3, 0, 3, 0]
					skip_3[0] = 3

			_collect_straight_corridor(out, point_a, h1_length * x_direction, skip_1, false)
			var mid_point_offset: int = 0 if direction > 0 else 1
			var mid_point: Vector2i = Vector2i(mid_x if x_direction > 0 else mid_x - 1, point_a.y + mid_point_offset)
			_collect_straight_corridor(out, mid_point, v_length * direction, skip_2, true)
			_collect_straight_corridor(out, point_b, h2_length * -x_direction, skip_3, false)
		else:
			var v1_length: int = absi(mid_y - point_a.y) + 2
			var h_length: int = absi(point_b.x - point_a.x) + 1
			var v2_length: int = absi(point_b.y - mid_y) + 1

			var skip_1: Array[int] = [0, 0, 0, 0]
			var skip_2: Array[int] = [0, 0, 0, 0]
			var skip_3: Array[int] = [0, 0, 0, 0]
			match quadrant:
				1:
					skip_1[1] = 3
					skip_2 = [0, 3, 0, 3]
					skip_3[3] = 3
				2:
					skip_1[0] = 3
					skip_2 = [3, 0, 3, 0]
					skip_3[2] = 3
				3:
					skip_1[3] = 3
					skip_2 = [0, 3, 0, 3]
					skip_3[1] = 3
				4:
					skip_1[2] = 3
					skip_2 = [3, 0, 3, 0]
					skip_3[0] = 3

			_collect_straight_corridor(out, point_a, v1_length * direction, skip_1, true)
			var mid_point_offset: int = 0 if x_direction > 0 else 1
			var mid_point: Vector2i = Vector2i(point_a.x + mid_point_offset, mid_y if direction > 0 else mid_y - 1)
			_collect_straight_corridor(out, mid_point, h_length * x_direction, skip_2, false)
			_collect_straight_corridor(out, point_b, v2_length * -direction, skip_3, true)

func _collect_straight_corridor(out: CorridorCells, point_a: Vector2i, length: int, skip_wall_tlrbrl: Array[int] = [0, 0, 0, 0], is_vertical: bool = false) -> void:
	var abs_length: int = absi(length)
	var start_point: Vector2i = point_a
	if length < 0:
		if is_vertical:
			start_point.y += length
		else:
			start_point.x += length

	if is_vertical:
		var col: int = start_point.x
		var start_y: int = start_point.y
		var end_y: int = start_y + abs_length

		for x: int in [col, col + 1]:
			for y: int in range(start_y, end_y + 1):
				out.floor_cells.append(Vector2i(x, y))

		for y: int in range(start_y, end_y + 1):
			var left_wall: Vector2i = Vector2i(col - 1, y)
			var right_wall: Vector2i = Vector2i(col + 2, y)
			var i: int = y - start_y
			var end_i: int = end_y - start_y
			if i >= skip_wall_tlrbrl[0] and i <= end_i - skip_wall_tlrbrl[3]:
				out.wall_cells.append(left_wall)
			if i >= skip_wall_tlrbrl[1] and i <= end_i - skip_wall_tlrbrl[2]:
				out.wall_cells.append(right_wall)
	else:
		var row: int = start_point.y
		var start_x: int = start_point.x
		var end_x: int = start_x + abs_length

		for x: int in range(start_x, end_x + 1):
			for y: int in [row, row + 1]:
				out.floor_cells.append(Vector2i(x, y))

		for x: int in range(start_x, end_x + 1):
			var top_wall: Vector2i = Vector2i(x, row - 1)
			var bottom_wall: Vector2i = Vector2i(x, row + 2)
			var i: int = x - start_x
			var end_i: int = end_x - start_x
			if i >= skip_wall_tlrbrl[0] and i <= end_i - skip_wall_tlrbrl[1]:
				out.wall_cells.append(top_wall)
			if i >= skip_wall_tlrbrl[3] and i <= end_i - skip_wall_tlrbrl[2]:
				out.wall_cells.append(bottom_wall)

func _draw_floor(coords: Vector2i) -> void:
	corridor_tilemap.set_cell(coords, 0, Vector2i(0, 0))

func _draw_wall(coords: Vector2i) -> void:
	corridor_wall_tilemap.set_cell(coords, 1, Vector2i(0, 0))
