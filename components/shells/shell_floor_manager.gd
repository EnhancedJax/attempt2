class_name ShellFloorManager extends Node2D

const MAX_SHELLS: int = 320
const GRAVITY_Z: float = 360.0
const SHELL_TEXTURE: Texture2D = preload("res://components/shells/shell_casing.png")
const CLINK_STREAM: AudioStream = preload("res://components/shells/clink.wav")
const MIN_CLINK_INTERVAL_MS: int = 75

class ActiveShell:
	var slot_index: int = 0
	var pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var height: float = 4.0
	var vel_z: float = 55.0
	var rot: float = 0.0
	var ang_vel: float = 12.0
	var bounces_left: int = 2
	var scale_vec: Vector2 = Vector2.ONE
	var color: Color = Color.WHITE


var _multi_mesh_instance: MultiMeshInstance2D = null
var _multi_mesh: MultiMesh = null
var _active_shells: Array[ActiveShell] = []
var _next_slot: int = 0
var _clink_player: AudioStreamPlayer2D = null
var _last_clink_ms: int = 0


func _ready() -> void:
	z_index = 0
	_setup_multimesh()
	_setup_clink_audio()
	set_physics_process(false)


func _setup_multimesh() -> void:
	_multi_mesh = MultiMesh.new()
	_multi_mesh.transform_format = MultiMesh.TRANSFORM_2D
	_multi_mesh.use_colors = true
	_multi_mesh.instance_count = MAX_SHELLS

	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(5.0, 2.5)
	_multi_mesh.mesh = quad

	var hidden_xform: Transform2D = Transform2D(0.0, Vector2.ZERO, 0.0, Vector2(-99999.0, -99999.0))
	for idx: int in range(MAX_SHELLS):
		_multi_mesh.set_instance_transform_2d(idx, hidden_xform)
		_multi_mesh.set_instance_color(idx, Color(1.0, 1.0, 1.0, 0.0))

	_multi_mesh_instance = MultiMeshInstance2D.new()
	_multi_mesh_instance.name = "ShellsMultiMesh"
	_multi_mesh_instance.texture = SHELL_TEXTURE
	_multi_mesh_instance.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_multi_mesh_instance.multimesh = _multi_mesh
	add_child(_multi_mesh_instance)


func _setup_clink_audio() -> void:
	_clink_player = AudioStreamPlayer2D.new()
	_clink_player.stream = CLINK_STREAM
	_clink_player.bus = "Sound"
	_clink_player.volume_db = -14.0
	_clink_player.max_polyphony = 3
	add_child(_clink_player)


func spawn_shell(world_pos: Vector2, eject_dir: Vector2, shell_type: int, inherit_vel: Vector2 = Vector2.ZERO) -> void:
	if _multi_mesh == null:
		return

	var slot: int = _next_slot
	_next_slot = (_next_slot + 1) % MAX_SHELLS

	# Remove any still-flying shell using the recycled slot.
	for i: int in range(_active_shells.size() - 1, -1, -1):
		if _active_shells[i].slot_index == slot:
			_active_shells.remove_at(i)
			break

	var shell: ActiveShell = ActiveShell.new()
	shell.slot_index = slot
	shell.pos = world_pos
	var base_dir: Vector2 = eject_dir.normalized() if eject_dir.length_squared() > 0.001 else Vector2.UP
	var spread_dir: Vector2 = base_dir.rotated(randf_range(-0.34, 0.34))
	var launch_speed: float = randf_range(38.0, 74.0)
	shell.vel = spread_dir * launch_speed + inherit_vel * 0.25
	shell.height = randf_range(4.0, 7.0)
	shell.vel_z = randf_range(52.0, 88.0)
	shell.rot = randf_range(0.0, TAU)
	shell.ang_vel = randf_range(12.0, 24.0) * (-1.0 if randf() < 0.5 else 1.0)
	shell.bounces_left = randi_range(1, 2)

	match shell_type:
		WeaponBase.ShellType.BRASS_SMALL:
			shell.scale_vec = Vector2(0.75, 0.75)
			shell.color = Color(0.96, 0.80, 0.30, 1.0)
		WeaponBase.ShellType.SHOTGUN_RED:
			shell.scale_vec = Vector2(1.18, 1.15)
			shell.color = Color(0.88, 0.24, 0.18, 1.0)
		WeaponBase.ShellType.HEAVY_BRASS:
			shell.scale_vec = Vector2(1.32, 1.12)
			shell.color = Color(0.88, 0.62, 0.20, 1.0)
		_:
			shell.scale_vec = Vector2(1.0, 0.92)
			shell.color = Color(0.94, 0.74, 0.24, 1.0)

	_active_shells.append(shell)
	_update_slot_visual(shell)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if _active_shells.is_empty():
		set_physics_process(false)
		return

	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	for i: int in range(_active_shells.size() - 1, -1, -1):
		var shell: ActiveShell = _active_shells[i]
		var step: Vector2 = shell.vel * delta

		# Lightweight single raycast against walls (layer 1) so shells bounce off walls instead of clipping inside.
		if step.length_squared() > 0.01:
			var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(shell.pos, shell.pos + step, 1)
			var hit: Variant = space_state.intersect_ray(query)
			if not hit.is_empty():
				var normal: Vector2 = hit["normal"] as Vector2
				shell.pos = (hit["position"] as Vector2) + normal * 1.5
				shell.vel = shell.vel.bounce(normal) * 0.45
			else:
				shell.pos += step

		shell.vel = shell.vel.move_toward(Vector2.ZERO, 72.0 * delta)
		shell.vel_z -= GRAVITY_Z * delta
		shell.height += shell.vel_z * delta
		shell.rot += shell.ang_vel * delta

		if shell.height <= 0.0:
			shell.height = 0.0
			if shell.bounces_left > 0 and absf(shell.vel_z) > 22.0:
				shell.bounces_left -= 1
				shell.vel_z = absf(shell.vel_z) * 0.42
				shell.vel *= 0.62
				shell.ang_vel *= 0.65
				_play_clink(shell.pos)
			else:
				shell.vel = Vector2.ZERO
				shell.vel_z = 0.0
				shell.ang_vel = 0.0
				# Slightly settle/darken color on the floor so shells sit naturally in dungeon lighting
				shell.color = shell.color.darkened(0.14)
				_update_slot_visual(shell)
				_active_shells.remove_at(i)
				continue

		_update_slot_visual(shell)

	if _active_shells.is_empty():
		set_physics_process(false)


func _update_slot_visual(shell: ActiveShell) -> void:
	var visual_pos: Vector2 = shell.pos + Vector2(0.0, -shell.height)
	var xform: Transform2D = Transform2D(shell.rot, shell.scale_vec, 0.0, visual_pos)
	_multi_mesh.set_instance_transform_2d(shell.slot_index, xform)
	_multi_mesh.set_instance_color(shell.slot_index, shell.color)


func _play_clink(pos: Vector2) -> void:
	if _clink_player == null:
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_clink_ms < MIN_CLINK_INTERVAL_MS:
		return
	_last_clink_ms = now_ms
	_clink_player.global_position = pos
	_clink_player.pitch_scale = randf_range(0.86, 1.18)
	_clink_player.play()
