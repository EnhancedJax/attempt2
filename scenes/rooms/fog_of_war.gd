class_name FogOfWar
extends Sprite2D

const FOW_SHADER: Shader = preload("res://scenes/rooms/fow.gdshader")
const SUB_DIV: int = 4
const DIAG_WEIGHT: float = 1.41421356
const FOW_Z_INDEX: int = 100

@export_group("Appearance")
## World-pixel distance over which the fog feathers outward from the room walls and across entry doors.
@export var feather_distance_px: float = 32.0
## Duration in seconds for the radial reveal sweep and room light fade-in.
@export var reveal_duration: float = 0.85
## Softness of the expanding radial reveal wavefront (normalized to max room reveal radius).
@export_range(0.01, 0.5) var reveal_softness: float = 0.22
## Translucent overlay tint used when Main.IS_DEBUG_MODE is active.
@export var debug_color: Color = Color(1.0, 0.0, 0.0, 0.55)

class RoomLightEntry:
	var light: PointLight2D
	var original_energy: float

	func _init(p_light: PointLight2D, p_original_energy: float) -> void:
		light = p_light
		original_energy = p_original_energy

var _is_enabled: bool = false
var _is_revealed: bool = false
var _is_debug: bool = false
var _mask_size_px: Vector2 = Vector2.ZERO
var _shader_material: ShaderMaterial = null
var _reveal_tween: Tween = null
var _room_lights: Array[RoomLightEntry] = []

func setup(
	room: Node2D,
	wall_cells: Array[Vector2i],
	floor_cells: Array[Vector2i],
	tile_px: int,
	enabled_fow: bool
) -> void:
	_is_enabled = enabled_fow
	_is_revealed = not enabled_fow
	if room != null:
		_collect_room_lights(room)
	else:
		_room_lights.clear()

	centered = false
	z_as_relative = false
	z_index = FOW_Z_INDEX
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

	if not enabled_fow:
		visible = false
		_restore_room_lights_immediate()
		return

	if wall_cells.is_empty() and floor_cells.is_empty():
		visible = false
		return

	_build_distance_mask(wall_cells, floor_cells, tile_px)
	_ensure_material()
	_shader_material.set_shader_parameter("mask_size_px", _mask_size_px)
	_shader_material.set_shader_parameter("progress", 0.0)
	_shader_material.set_shader_parameter("reveal_softness", reveal_softness)
	_shader_material.set_shader_parameter("edge_feather", 1.0)
	_apply_fog_color()

	_suppress_room_lights()
	visible = room.visible if room != null else false

func get_max_distance_to_point(local_origin_px: Vector2) -> float:
	var origin_px: Vector2 = local_origin_px - position
	return _compute_max_corner_distance(origin_px, _mask_size_px)

func reveal(
	entrance_local_center_px: Vector2,
	override_max_radius: float = -1.0,
	override_duration: float = -1.0
) -> void:
	if not _is_enabled or _is_revealed:
		return

	_is_revealed = true

	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()

	var origin_px: Vector2 = entrance_local_center_px - position
	var max_radius: float = override_max_radius if override_max_radius > 0.0 else _compute_max_corner_distance(origin_px, _mask_size_px)
	var duration: float = override_duration if override_duration > 0.0 else reveal_duration

	if _shader_material != null:
		_shader_material.set_shader_parameter("origin_px", origin_px)
		_shader_material.set_shader_parameter("max_reveal_radius_px", max_radius)
		_shader_material.set_shader_parameter("progress", 0.0)

	_reveal_tween = create_tween()
	_reveal_tween.set_parallel(true)
	_reveal_tween.set_trans(Tween.TRANS_CUBIC)
	_reveal_tween.set_ease(Tween.EASE_OUT)

	if _shader_material != null:
		_reveal_tween.tween_property(_shader_material, "shader_parameter/progress", 1.0, duration)

	for entry in _room_lights:
		if is_instance_valid(entry.light):
			entry.light.enabled = true
			entry.light.energy = 0.0
			_reveal_tween.tween_property(entry.light, "energy", entry.original_energy, duration)

	_reveal_tween.chain().tween_callback(_on_reveal_finished)

func set_active(active: bool) -> void:
	if not active:
		visible = false
		return

	visible = _is_enabled and not _is_revealed
	if _is_enabled and not _is_revealed:
		_suppress_room_lights()

func set_debug_mode(is_debug: bool) -> void:
	_is_debug = is_debug
	_apply_fog_color()

func is_revealed() -> bool:
	return _is_revealed

func reveal_immediate() -> void:
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()
	_is_revealed = true
	visible = false
	_restore_room_lights_immediate()

# /* ------------ Internals ----------- */

func _on_reveal_finished() -> void:
	visible = false

func _ensure_material() -> void:
	if _shader_material == null:
		_shader_material = ShaderMaterial.new()
		_shader_material.shader = FOW_SHADER
		material = _shader_material

func _apply_fog_color() -> void:
	if _shader_material == null:
		return
	var target_color: Color = debug_color if _is_debug else RenderingServer.get_default_clear_color()
	_shader_material.set_shader_parameter("fog_color", target_color)

func _collect_room_lights(root_node: Node) -> void:
	_room_lights.clear()
	_collect_lights_recursive(root_node)

func _collect_lights_recursive(node: Node) -> void:
	for child in node.get_children():
		if child == self:
			continue
		if child is PointLight2D:
			var point_light: PointLight2D = child as PointLight2D
			_room_lights.append(RoomLightEntry.new(point_light, point_light.energy))
		_collect_lights_recursive(child)

func _suppress_room_lights() -> void:
	for entry in _room_lights:
		if is_instance_valid(entry.light):
			entry.light.energy = 0.0
			entry.light.enabled = false

func _restore_room_lights_immediate() -> void:
	for entry in _room_lights:
		if is_instance_valid(entry.light):
			entry.light.energy = entry.original_energy
			entry.light.enabled = true

func _compute_max_corner_distance(origin_px: Vector2, size_px: Vector2) -> float:
	var d0: float = origin_px.distance_to(Vector2(0.0, 0.0))
	var d1: float = origin_px.distance_to(Vector2(size_px.x, 0.0))
	var d2: float = origin_px.distance_to(Vector2(0.0, size_px.y))
	var d3: float = origin_px.distance_to(size_px)
	return maxf(maxf(d0, d1), maxf(d2, d3))

func _build_distance_mask(
	wall_cells: Array[Vector2i],
	floor_cells: Array[Vector2i],
	tile_px: int
) -> void:
	var min_x: int = 2147483647
	var min_y: int = 2147483647
	var max_x: int = -2147483648
	var max_y: int = -2147483648

	for cell in wall_cells:
		min_x = mini(min_x, cell.x)
		min_y = mini(min_y, cell.y)
		max_x = maxi(max_x, cell.x)
		max_y = maxi(max_y, cell.y)
	for cell in floor_cells:
		min_x = mini(min_x, cell.x)
		min_y = mini(min_y, cell.y)
		max_x = maxi(max_x, cell.x)
		max_y = maxi(max_y, cell.y)

	var tiles_w: int = max_x - min_x + 1
	var tiles_h: int = max_y - min_y + 1

	# Build padded tile classification grid (0 = unvisited, 1 = wall, 2 = outside, 3 = inside)
	var grid_w: int = tiles_w + 2
	var grid_h: int = tiles_h + 2
	var tile_grid: PackedByteArray = PackedByteArray()
	tile_grid.resize(grid_w * grid_h)
	tile_grid.fill(0)

	for cell in wall_cells:
		var gx: int = cell.x - min_x + 1
		var gy: int = cell.y - min_y + 1
		tile_grid[gy * grid_w + gx] = 1

	_flood_fill_outside(tile_grid, grid_w, grid_h)

	for gy in range(grid_h):
		for gx in range(grid_w):
			var idx: int = gy * grid_w + gx
			if tile_grid[idx] == 0:
				tile_grid[idx] = 3

	# Ensure all floor cells are always marked inside (guards against open walls)
	for cell in floor_cells:
		var gx: int = cell.x - min_x + 1
		var gy: int = cell.y - min_y + 1
		var idx: int = gy * grid_w + gx
		if tile_grid[idx] != 1:
			tile_grid[idx] = 3

	var texel_px: float = float(tile_px) / float(SUB_DIV)
	var wall_overhang_texels: int = int(round(0.5 * float(SUB_DIV)))
	var feather_texels: float = maxf(feather_distance_px / texel_px, 1.0)
	var pad_x: int = int(ceil(feather_texels)) + 2
	var pad_y: int = int(ceil(feather_texels)) + wall_overhang_texels + 2

	var tex_w: int = tiles_w * SUB_DIV + pad_x * 2
	var tex_h: int = tiles_h * SUB_DIV + pad_y * 2

	var init_dist: float = feather_texels + 2.0
	var dist_field: PackedFloat32Array = PackedFloat32Array()
	dist_field.resize(tex_w * tex_h)
	dist_field.fill(init_dist)

	# Stamp solid room core (dist = 0.0) into distance field
	for ly in range(tiles_h):
		for lx in range(tiles_w):
			var cell_state: int = tile_grid[(ly + 1) * grid_w + (lx + 1)]
			if cell_state != 1 and cell_state != 3:
				continue

			var x0: int = pad_x + lx * SUB_DIV
			var x1: int = x0 + SUB_DIV
			var y0: int = pad_y + ly * SUB_DIV
			var y1: int = y0 + SUB_DIV

			# Wall tiles (16x32) overhang 0.5 tiles above and 0.5 tiles below their 16x16 cell
			if cell_state == 1:
				y0 -= wall_overhang_texels
				y1 += wall_overhang_texels

			for ty in range(y0, y1):
				var row_offset: int = ty * tex_w
				for tx in range(x0, x1):
					dist_field[row_offset + tx] = 0.0

	# Two-pass Chamfer Euclidean Distance Transform
	# Forward pass (top-left to bottom-right)
	for ty in range(tex_h):
		var row_offset: int = ty * tex_w
		var prev_row: int = (ty - 1) * tex_w
		for tx in range(tex_w):
			var d: float = dist_field[row_offset + tx]
			if d <= 0.0:
				continue
			if tx > 0:
				d = minf(d, dist_field[row_offset + tx - 1] + 1.0)
			if ty > 0:
				d = minf(d, dist_field[prev_row + tx] + 1.0)
				if tx > 0:
					d = minf(d, dist_field[prev_row + tx - 1] + DIAG_WEIGHT)
				if tx + 1 < tex_w:
					d = minf(d, dist_field[prev_row + tx + 1] + DIAG_WEIGHT)
			dist_field[row_offset + tx] = d

	# Backward pass (bottom-right to top-left)
	for ty in range(tex_h - 1, -1, -1):
		var row_offset: int = ty * tex_w
		var next_row: int = (ty + 1) * tex_w
		for tx in range(tex_w - 1, -1, -1):
			var d: float = dist_field[row_offset + tx]
			if d <= 0.0:
				continue
			if tx + 1 < tex_w:
				d = minf(d, dist_field[row_offset + tx + 1] + 1.0)
			if ty + 1 < tex_h:
				d = minf(d, dist_field[next_row + tx] + 1.0)
				if tx + 1 < tex_w:
					d = minf(d, dist_field[next_row + tx + 1] + DIAG_WEIGHT)
				if tx > 0:
					d = minf(d, dist_field[next_row + tx - 1] + DIAG_WEIGHT)
			dist_field[row_offset + tx] = d

	# Encode normalized outward distance [0..1] into R8 image
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(tex_w * tex_h)
	var inv_feather: float = 1.0 / feather_texels
	for i in range(tex_w * tex_h):
		var norm: float = clampf(dist_field[i] * inv_feather, 0.0, 1.0)
		bytes[i] = int(round(norm * 255.0))

	var img: Image = Image.create_from_data(tex_w, tex_h, false, Image.FORMAT_R8, bytes)
	texture = ImageTexture.create_from_image(img)

	position = Vector2(
		float(min_x * tile_px) - float(pad_x) * texel_px,
		float(min_y * tile_px) - float(pad_y) * texel_px
	)
	scale = Vector2(texel_px, texel_px)
	_mask_size_px = Vector2(float(tex_w) * texel_px, float(tex_h) * texel_px)

func _flood_fill_outside(tile_grid: PackedByteArray, width: int, height: int) -> void:
	var queue: Array[int] = []
	for x in range(width):
		var top_idx: int = x
		if tile_grid[top_idx] == 0:
			tile_grid[top_idx] = 2
			queue.append(top_idx)
		var bot_idx: int = (height - 1) * width + x
		if tile_grid[bot_idx] == 0:
			tile_grid[bot_idx] = 2
			queue.append(bot_idx)

	for y in range(1, height - 1):
		var left_idx: int = y * width
		if tile_grid[left_idx] == 0:
			tile_grid[left_idx] = 2
			queue.append(left_idx)
		var right_idx: int = y * width + (width - 1)
		if tile_grid[right_idx] == 0:
			tile_grid[right_idx] = 2
			queue.append(right_idx)

	var head: int = 0
	while head < queue.size():
		var idx: int = queue[head]
		head += 1
		var x: int = idx % width
		var y: int = idx / width

		if x + 1 < width and tile_grid[idx + 1] == 0:
			tile_grid[idx + 1] = 2
			queue.append(idx + 1)
		if x > 0 and tile_grid[idx - 1] == 0:
			tile_grid[idx - 1] = 2
			queue.append(idx - 1)
		if y + 1 < height and tile_grid[idx + width] == 0:
			tile_grid[idx + width] = 2
			queue.append(idx + width)
		if y > 0 and tile_grid[idx - width] == 0:
			tile_grid[idx - width] = 2
			queue.append(idx - width)
