class_name Elevator extends Node2D

signal signal_boarded(lift: Elevator)

@export var doors: Node2D
@export var gate: CollisionShape2D
@export var sensor: Area2D

const PASSENGER_COVER_Z: int = 5
const INK: Color = Color("100f20")
const DARK: Color = Color("29263d")
const STEEL: Color = Color("544e68")
const EDGE: Color = Color("92899b")
const GOLD: Color = Color("ef9744")
const LIGHT: Color = Color("ffe695")

var animation: StringName = &"idle_closed"
var cabin_center: Vector2:
	get:
		return to_global(Vector2(24, 33))

var _bright: bool = false
var _gap: int = 0
var _depth: int = 0
var _pulse: float = 0.0

func _ready() -> void:
	doors.draw.connect(_draw_doors)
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
	_depth = 36
	doors.queue_redraw()

func arrive() -> void:
	animation = &"arrive"
	await _slide(36, 0, 0.45)

func open() -> void:
	animation = &"open"
	SoundManager.play("game", "door_open")
	await _slide(0, 16, 0.32)
	doors.z_index = 0
	gate.disabled = true
	animation = &"idle_open"

func close() -> void:
	animation = &"close"
	gate.disabled = false
	SoundManager.play("game", "door_close")
	await _slide(16, 0, 0.32)
	animation = &"idle_closed"

func drop() -> void:
	animation = &"drop"
	await _slide(0, 36, 0.5)

func _slide(start: int, end: int, duration: float) -> void:
	var tween: Tween = create_tween().set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_IN if animation == &"drop" else Tween.EASE_OUT)
	tween.tween_method(_set_frame, float(start), float(end), duration)
	await tween.finished

func _set_frame(value: float) -> void:
	if animation in [&"arrive", &"drop"]:
		_depth = roundi(value)
	else:
		_gap = roundi(value)
	doors.queue_redraw()

func _process(delta: float) -> void:
	_pulse += delta
	if _pulse >= 0.45:
		_pulse = fmod(_pulse, 0.45)
		_bright = not _bright
		doors.queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0, 0, 48, 48), INK)
	for x: int in [10, 15, 31, 36]:
		draw_rect(Rect2(x, 8, 2, 36), DARK)
		for y: int in range(11, 43, 7):
			draw_rect(Rect2(x, y, 2, 2), STEEL)
	draw_rect(Rect2(8, 36, 32, 8), DARK)
	for x: int in range(9, 40, 4):
		draw_rect(Rect2(x, 37, 2, 6), INK)

# The front plane occludes the passenger while the two leaves meet.
func _draw_doors() -> void:
	var lamp: Color = LIGHT if _bright else GOLD
	var y: int = 9 + _depth
	var w: int = 16 - _gap
	if y < 44 and w > 0:
		for x: int in [8, 40 - w]:
			doors.draw_rect(Rect2(x, y, w, 44 - y), DARK)
			doors.draw_rect(Rect2(x, y, w, 1), EDGE)
			if w > 2 and y < 41:
				doors.draw_rect(Rect2(x + 1, y + 2, w - 2, 42 - y), STEEL)
				doors.draw_rect(Rect2(x + 1, y + 2, 1, 42 - y), EDGE)
			if w >= 10 and y < 32:
				for i: int in 3:
					doors.draw_rect(Rect2(x + 3, y + 5 + i * 3, w - 6, 2), DARK)
			if w >= 6 and y < 24:
				doors.draw_rect(Rect2(x + 2, y + 17, w - 4, 2), GOLD)
	for x: int in [0, 40]:
		doors.draw_rect(Rect2(x, 2, 8, 44), INK)
		doors.draw_rect(Rect2(x + 1, 4, 6, 39), STEEL)
		doors.draw_rect(Rect2(x + 2, 6, 2, 35), EDGE)
		for h: int in [7, 23, 39]:
			doors.draw_rect(Rect2(x, h, 8, 5), DARK)
			doors.draw_rect(Rect2(x + 1, h, 6, 1), EDGE)
			doors.draw_rect(Rect2(x + 3, h + 2, 2, 2), lamp)
	doors.draw_rect(Rect2(3, 1, 42, 8), DARK)
	doors.draw_rect(Rect2(4, 1, 40, 2), EDGE)
	doors.draw_rect(Rect2(15, 1, 18, 7), INK)
	for i: int in 3:
		doors.draw_rect(Rect2(19 + i * 4, 3, 3, 3), lamp if i == 1 else GOLD)
	doors.draw_rect(Rect2(5, 44, 38, 3), STEEL)
	for x: int in range(8, 40, 4):
		doors.draw_rect(Rect2(x, 44, 2, 2), GOLD)
