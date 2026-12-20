class_name Elevator extends Node2D

signal signal_boarded(lift: Elevator)

@export var doors: AnimatedSprite2D
@export var gate: CollisionShape2D
@export var sensor: Area2D

const PASSENGER_COVER_Z: int = 5

var animation: StringName:
	get:
		return doors.animation
var cabin_center: Vector2:
	get:
		return to_global(Vector2(24, 33))

func _ready() -> void:
	sensor.body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if body == Main.player and animation == &"idle_open":
		doors.z_index = PASSENGER_COVER_Z
		sensor.set_deferred("monitoring", false)
		signal_boarded.emit(self)

func open_for_boarding() -> void:
	await open()
	sensor.monitoring = true

func fit_to_wall(wall: TileMapLayer) -> void:
	# Remove only tiles crossing the cabin. The housing seals the opening.
	var left: Vector2i = wall.local_to_map(wall.to_local(to_global(Vector2(8, 24))))
	var right: Vector2i = wall.local_to_map(wall.to_local(to_global(Vector2(39, 24))))
	for x: int in range(left.x, right.x + 1):
		wall.erase_cell(Vector2i(x, left.y))

func prepare_arrival() -> void:
	doors.z_index = PASSENGER_COVER_Z
	doors.stop()
	doors.animation = &"arrive"

func arrive() -> void:
	doors.play(&"arrive")
	await doors.animation_finished

func open() -> void:
	SoundManager.play("game", "door_open")
	doors.play(&"open")
	await doors.animation_finished
	doors.z_index = 0
	gate.disabled = true
	doors.play(&"idle_open")

func close() -> void:
	gate.disabled = false
	SoundManager.play("game", "door_close")
	doors.play(&"close")
	await doors.animation_finished
	doors.play(&"idle_closed")

func drop() -> void:
	doors.play(&"drop")
	await doors.animation_finished
