extends State

@export_group("Attack Pacing")
@export var BURST_COOLDOWN: float = 2.0
@export var INITIAL_DELAY_MIN: float = 0.45
@export var INITIAL_DELAY_MAX: float = 1.9
@export var COOLDOWN_JITTER: float = 0.25
@export var GLOBAL_FIRE_GAP: float = 0.34

@export_group("Movement")
@export var IDEAL_DISTANCE: float = 200.0
@export var DISTANCE_TOLERANCE: float = 30.0
@export var STRAFE_SPEED: float = 100.0
@export var STRAFE_CHANGE_TIME: float = 1.5
## Speed multiplier applied when pathfinding to regain line of sight.
@export var REPOSITION_SPEED_MULT: float = 1.3
@export var REPATH_INTERVAL: float = 0.45

var cooldown_timer: float = 0.0
var _target_cooldown: float = 1.2
var _retry_delay: float = 0.0
var strafe_direction: float = 1.0
var strafe_change_timer: float = 0.0
var _nav_path: PackedVector2Array = PackedVector2Array()
var _nav_index: int = 0
var _repath_timer: float = 0.0


func enter() -> void:
	sm.animatedSprite.play("default")
	cooldown_timer = 0.0
	_retry_delay = 0.0
	_target_cooldown = randf_range(INITIAL_DELAY_MIN, maxf(INITIAL_DELAY_MIN + 0.1, INITIAL_DELAY_MAX))
	strafe_direction = -1.0 if randf() < 0.5 else 1.0
	strafe_change_timer = randf_range(0.0, STRAFE_CHANGE_TIME)
	_nav_path = PackedVector2Array()
	_nav_index = 0
	_repath_timer = randf_range(0.0, 0.18)


func physics_update(delta: float) -> void:
	var player: Player = Main.player
	if player == null or not is_instance_valid(player) or player.is_dead:
		p.velocity = Vector2.ZERO
		p.physics_update(delta)
		return

	var can_see_player: bool = _check_line_of_sight(player)

	# Staggered attack pacing so enemies never all shoot together.
	if _retry_delay > 0.0:
		_retry_delay = maxf(0.0, _retry_delay - delta)
	else:
		cooldown_timer += delta
		if cooldown_timer >= _target_cooldown and can_see_player and sm.parent.weapon_node != null:
			if Main.request_enemy_fire_slot(sm.parent, GLOBAL_FIRE_GAP):
				sm.parent.weapon_node.handle_use(delta, false, false, true)
				cooldown_timer = 0.0
				_target_cooldown = BURST_COOLDOWN * randf_range(1.0 - COOLDOWN_JITTER, 1.0 + COOLDOWN_JITTER)
			else:
				_retry_delay = randf_range(0.24, 0.54)

	# Update strafe timer and direction
	strafe_change_timer += delta
	if strafe_change_timer >= STRAFE_CHANGE_TIME:
		strafe_change_timer = 0.0
		strafe_direction = -strafe_direction if randf() > 0.3 else strafe_direction

	if can_see_player:
		_nav_path = PackedVector2Array()
		_nav_index = 0
		_repath_timer = 0.0

		var to_player: Vector2 = player.global_position - sm.parent.global_position
		var distance: float = to_player.length()
		var direction: Vector2 = to_player.normalized() if distance > 0.001 else Vector2.RIGHT

		var movement: Vector2 = Vector2.ZERO
		var strafe: Vector2 = Vector2(-direction.y, direction.x) * strafe_direction
		movement += strafe * STRAFE_SPEED

		if distance > IDEAL_DISTANCE + DISTANCE_TOLERANCE:
			movement += direction * STRAFE_SPEED
		elif distance < IDEAL_DISTANCE - DISTANCE_TOLERANCE:
			movement -= direction * STRAFE_SPEED

		p.velocity = p.velocity.move_toward(movement, 40000.0 * delta)
	else:
		var move_dir: Vector2 = _step_vantage_path(delta, player)
		var nav_speed: float = STRAFE_SPEED * REPOSITION_SPEED_MULT
		p.velocity = p.velocity.move_toward(move_dir * nav_speed, 40000.0 * delta)

	p.physics_update(delta)


func _step_vantage_path(delta: float, player: Player) -> Vector2:
	_repath_timer -= delta
	var needs_path: bool = _repath_timer <= 0.0 or _nav_index >= _nav_path.size()
	if needs_path:
		_repath_timer = REPATH_INTERVAL * randf_range(0.85, 1.15)
		var room: RoomBase = Main.player_room_at
		if room != null and is_instance_valid(room) and room.navigation != null:
			_nav_path = room.navigation.find_vantage_path(sm.parent, player, IDEAL_DISTANCE)
			_nav_index = 0
		else:
			_nav_path = PackedVector2Array()
			_nav_index = 0

	while _nav_index < _nav_path.size():
		var waypoint: Vector2 = _nav_path[_nav_index]
		var to_wp: Vector2 = waypoint - sm.parent.global_position
		if to_wp.length_squared() <= 64.0:
			_nav_index += 1
			continue
		return to_wp.normalized()

	return Vector2.ZERO


func _check_line_of_sight(player: Player) -> bool:
	var space_state: PhysicsDirectSpaceState2D = sm.parent.get_world_2d().direct_space_state
	var exclude_rids: Array[RID] = [sm.parent.get_rid()]
	return RoomNavigation.has_clear_los_to_player(
		space_state,
		sm.parent.global_position,
		player,
		exclude_rids
	)
