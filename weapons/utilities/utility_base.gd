class_name UtilityBase extends Node2D

enum AimMode {
	DIRECTION,
	RANGE_VECTOR
}

signal signal_charges_changed(current: int, maximum: int, refill_progress: float)
signal signal_secondary_mode_changed(is_secondary: bool, action_label: String)
signal signal_cooldown_changed(remaining: float, duration: float)

@export_group("Utility Settings")
@export var utility_name: String = "Utility"
@export var max_charges: int = 1
@export var refill_time: float = 10.0
@export var use_cooldown: float = 0.0
@export var aim_mode: AimMode = AimMode.DIRECTION
@export var max_throw_distance: float = 140.0
@export var min_aim_deadzone: float = 0.08

var owner_player: Player = null
var charges: int = 1
var refill_timer: float = 0.0
var cooldown_timer: float = 0.0
var is_secondary_active: bool = false
var secondary_action_label: String = ""
var is_aiming: bool = false


func _ready() -> void:
	visible = false
	charges = max_charges
	_emit_ui_state()


func setup(player: Player) -> void:
	owner_player = player
	charges = max_charges
	refill_timer = 0.0
	cooldown_timer = 0.0
	is_secondary_active = false
	secondary_action_label = ""
	_emit_ui_state()


func _process(delta: float) -> void:
	if charges < max_charges and refill_time > 0.0:
		refill_timer += delta
		if refill_timer >= refill_time:
			refill_timer -= refill_time
			charges = mini(charges + 1, max_charges)
			if charges >= max_charges:
				refill_timer = 0.0
		_emit_charges()

	if cooldown_timer > 0.0:
		cooldown_timer = maxf(0.0, cooldown_timer - delta)
		signal_cooldown_changed.emit(cooldown_timer, use_cooldown)


func can_use() -> bool:
	if owner_player == null or owner_player.is_dead:
		return false
	if is_secondary_active:
		return false
	if charges <= 0:
		return false
	if cooldown_timer > 0.0:
		return false
	return true


func consume_charge() -> void:
	if max_charges > 0:
		charges = maxi(0, charges - 1)
	if use_cooldown > 0.0:
		cooldown_timer = use_cooldown
		signal_cooldown_changed.emit(cooldown_timer, use_cooldown)
	_emit_charges()


func set_secondary_mode(active: bool, action_label: String = "") -> void:
	if is_secondary_active == active and secondary_action_label == action_label:
		return
	is_secondary_active = active
	secondary_action_label = action_label
	signal_secondary_mode_changed.emit(is_secondary_active, secondary_action_label)


func get_refill_progress() -> float:
	if charges >= max_charges or refill_time <= 0.0:
		return 1.0
	return clampf(refill_timer / refill_time, 0.0, 1.0)


func on_aim_started() -> void:
	is_aiming = true


func on_aim_updated(_aim_vector: Vector2) -> void:
	pass


func on_aim_released(_aim_vector: Vector2) -> void:
	is_aiming = false


func on_secondary_pressed() -> void:
	pass


func cancel_active() -> void:
	is_aiming = false
	set_secondary_mode(false, "")


func on_unequip() -> void:
	cancel_active()


func _emit_charges() -> void:
	signal_charges_changed.emit(charges, max_charges, get_refill_progress())


func _emit_ui_state() -> void:
	_emit_charges()
	signal_secondary_mode_changed.emit(is_secondary_active, secondary_action_label)
	signal_cooldown_changed.emit(cooldown_timer, use_cooldown)
