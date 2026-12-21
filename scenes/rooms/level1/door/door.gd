class_name Door
extends StaticBody2D

@export_group("Sliding panels")
@export var door1: AnimatedSprite2D
@export var door2: AnimatedSprite2D
@export var is_horizontal: bool

var is_opened: bool = false
var is_locked: bool = false

func _ready() -> void:
	door1.animation = &"top" if is_horizontal else &"front"
	door2.animation = &"bottom" if is_horizontal else &"front"
	set_collision(not is_opened)

func call_open_door() -> void:
	if is_opened or is_locked:
		return
	SoundManager.play("game", "door_open")
	is_opened = true
	door1.play()
	door2.play()
	set_collision(false)

func call_close_door() -> void:
	set_collision(true)
	if not is_opened:
		return
	SoundManager.play("game", "door_close")
	is_opened = false
	door1.play_backwards()
	door2.play_backwards()

func call_lock_door() -> void:
	is_locked = true
	if not is_opened:
		set_collision(true)

func call_unlock_door() -> void:
	is_locked = false

func set_collision(enabled: bool) -> void:
	set_collision_layer_value(1, enabled)
	set_collision_layer_value(5, enabled)

func _on_player_entered_top(_body: Node2D) -> void:
	call_open_door()

func _on_player_entered_bottom(_body: Node2D) -> void:
	call_open_door()
