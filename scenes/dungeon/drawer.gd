class_name DungeonCorridorDrawer

class CorridorCells extends RefCounted:
	var floor_cells: Array[Vector2i] = []
	var wall_cells: Array[Vector2i] = []

const CORNERS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)
]

var corridor_tilemap: TileMapLayer
var corridor_wall_tilemap: TileMapLayer
var corridor_decals: TileMapLayer
var tile_size: int = 16

func _init(_corridor_tilemap: TileMapLayer, _corridor_wall_tilemap: TileMapLayer, decals: TileMapLayer) -> void:
	corridor_decals = decals
	corridor_tilemap = _corridor_tilemap
	corridor_wall_tilemap = _corridor_wall_tilemap
	tile_size = _corridor_tilemap.tile_set.tile_size.x

func compute_corridor_cells(room_a: Dungen.Room, scene_a: RoomBase, room_b: Dungen.Room, scene_b: RoomBase) -> CorridorCells:
	var result: CorridorCells = CorridorCells.new()
	var d: int = room_a.get_neighbour_direction(room_b.id)
	if d == -1:
		return result
	var vertical: bool = d == Dungen.Direction.TOP or d == Dungen.Direction.BOTTOM
	var door_a_offset: Vector2 = Dungen.get_door_value(scene_a, d)
	var door_b_offset: Vector2 = Dungen.get_door_value(scene_b, Dungen.opposite_direction[d])

	var door_a_world: Vector2 = scene_a.position + door_a_offset * float(tile_size)
	var door_b_world: Vector2 = scene_b.position + door_b_offset * float(tile_size)

	var door_a_tile: Vector2i = Vector2i(door_a_world / float(tile_size))
	var door_b_tile: Vector2i = Vector2i(door_b_world / float(tile_size))

	_collect_corridor_between_points(result, door_a_tile, door_b_tile, vertical)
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

func apply_corridor_cells(cells: CorridorCells) -> void:
	_apply_corridor_cells(cells)

func _apply_corridor_cells(cells: CorridorCells) -> void:
	for floor_cell: Vector2i in cells.floor_cells:
		_draw_floor(floor_cell)
	# Each 2x2 floor block has one tray junction at its center. Join the
	# corners of each tile to keep the run centered through both bends.
	for cell: Vector2i in cells.floor_cells:
		var mask: int = 0
		for i: int in CORNERS.size():
			var corner: Vector2i = CORNERS[i]
			if (_has_floor(cell + corner)
					and _has_floor(cell + Vector2i(corner.x, 0))
					and _has_floor(cell + Vector2i(0, corner.y))):
				mask |= 1 << i
		corridor_decals.set_cell(cell, 2, Vector2i(mask, 6))
	for wall_cell: Vector2i in cells.wall_cells:
		_draw_wall(wall_cell)

func _clear_corridors() -> void:
	corridor_tilemap.clear()
	corridor_decals.clear()
	corridor_wall_tilemap.clear()

func _has_floor(cell: Vector2i) -> bool:
	return corridor_tilemap.get_cell_source_id(cell) == 0

func _collect_corridor_between_points(out: CorridorCells, a: Vector2i, b: Vector2i, vertical: bool) -> void:
	# Work in longitudinal and transverse coordinates. Each door is the
	# first of two adjacent cells across the passage.
	var along: Vector2i = Vector2i.DOWN if vertical else Vector2i.RIGHT
	var across: Vector2i = Vector2i.RIGHT if vertical else Vector2i.DOWN
	var length: int = absi(b.y - a.y) if vertical else absi(b.x - a.x)
	var offset: int = b.x - a.x if vertical else b.y - a.y
	if (b.y < a.y if vertical else b.x < a.x):
		along = -along
	var bend: int = length / 2
	for step: int in range(length + 1):
		var start: int = 0 if step < bend else offset
		var end: int = start + 1
		if step == bend or step == bend + 1:
			start = mini(0, offset)
			end = maxi(0, offset) + 1
		for lane: int in range(start, end + 1):
			out.floor_cells.append(a + along * step + across * lane)

		# Leave the jambs to the room. Immediately before and after
		# the bend, wrap the wall around its full transverse span.
		if step == 0 or step == length:
			continue
		var left: int = start - 1
		var right: int = end + 1
		if step == bend - 1 or step == bend + 2:
			left = mini(0, offset) - 1
			right = maxi(0, offset) + 2
		for lane: int in range(left, start):
			out.wall_cells.append(a + along * step + across * lane)
		for lane: int in range(end + 1, right + 1):
			out.wall_cells.append(a + along * step + across * lane)

func _draw_floor(coords: Vector2i) -> void:
	corridor_tilemap.set_cell(coords, 0, Vector2i(3, 1))

func _draw_wall(coords: Vector2i) -> void:
	corridor_wall_tilemap.set_cell(coords, 1, Vector2i(2 if (coords.x + coords.y) % 6 == 0 else 0, 0))
