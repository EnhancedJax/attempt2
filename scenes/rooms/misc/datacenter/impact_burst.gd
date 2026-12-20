extends Node2D
## Lazily allocate the layers of one burst, then restart them on subsequent impacts.
enum MaterialType { SERVER, PILLAR, DESK, LAB, STASIS, CASE, CASTER }

var _layers: Array[CPUParticles2D] = []
var _index: int = 0
var _direction: Vector2 = Vector2.UP
var _duration: float = 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 1


func hit(kind: MaterialType, normal: Vector2, cardboard: bool = false) -> void:
	_index = 0
	_direction = normal
	match kind:
		MaterialType.SERVER:
			_sparks(7, 0.25, 45, 95, 55, 140, "ffe0a8", "d47a3a")
			_debris(5, 0.42, 25, 55, 70, 110, 1, 2, ["404650", "555c68", "2f3339"])
			_cloud(3, 0.5, 8, 20, -25, 2, 4, "3a3f47", 0.45, 40)
		MaterialType.PILLAR:
			_debris(7, 0.46, 20, 50, 65, 140, 1, 3, ["505661", "3b4048"])
			_cloud(4, 0.48, 15, 40, -10, 3, 6, "686e78", 0.4, 65)
		MaterialType.DESK:
			_debris(5, 0.38, 25, 65, 70, 120, 1, 2, ["454950", "788b94"])
			_sparks(3, 0.24, 25, 65, 70, 120, "e6d3a3", "b88642", 1.8)
		MaterialType.LAB:
			_debris(5, 0.37, 30, 65, 65, 135, 1, 2, ["565e68"])
			_debris(3, 0.32, 30, 65, 65, 135, 1, 2, ["8a9ca6"])
		MaterialType.STASIS:
			_debris(6, 0.46, 30, 70, 80, 140, 1, 2, ["74949e"])
			_debris(5, 0.4, 30, 70, 80, 140, 1, 2, ["4c646b"])
		MaterialType.CASE:
			_case(6, cardboard)
		MaterialType.CASTER:
			_debris(3, 0.28, 15, 40, 65, 60, 1, 1, ["2b2e34", "6e747e"])


func leak(kind: MaterialType) -> void:
	_index = 0
	_direction = Vector2.UP
	match kind:
		MaterialType.SERVER, MaterialType.LAB:
			_sparks(3, 0.2, 15, 40, 90, 110, "fff0c8", "d47a3a")
			_cloud(1, 0.9, 6, 12, -18, 3, 6, "3a3f47", 0.3, 38)
		MaterialType.STASIS:
			_direction = Vector2.RIGHT
			_cloud(2, 0.8, 8, 18, 10, 3, 7, "7c9aa4", 0.25, 22)
		MaterialType.PILLAR:
			_direction = Vector2.DOWN
			_debris(2, 0.55, 2, 6, 25, 95, 1, 1, ["5a606b"])


func shatter(kind: MaterialType, cardboard: bool) -> void:
	match kind:
		MaterialType.SERVER:
			_sparks(22, 0.44, 60, 145, 150, 160, "fff0c8", "c96832", 2.5)
			_debris(14, 0.72, 35, 85, 180, 130, 2, 4, ["363b43", "4a505a", "25282e", "8a5e42"])
			_cloud(10, 0.94, 10, 30, -22, 4, 9, "2b2e34", 0.55)
			_paper(4, 15, 35, 28, "6e747e")
			_flash()
		MaterialType.PILLAR:
			_debris(22, 0.87, 30, 95, 180, 150, 2, 5, ["4e545f", "363b43", "6e4b3e"])
			_cloud(18, 1.28, 15, 45, -14, 5, 12, "686e78", 0.5)
		MaterialType.DESK:
			_debris(10, 0.66, 30, 85, 180, 130, 1, 3, ["6f8891"])
			_debris(10, 0.64, 30, 85, 180, 130, 1, 3, ["34383f"])
			_paper(6, 12, 30, 22, "8b9098")
		MaterialType.LAB:
			_sparks(12, 0.38, 40, 100, 155, 140, "d8e8ee", "5e9aaa")
			_debris(10, 0.49, 40, 100, 180, 140, 1, 3, ["464d56"])
			_cloud(6, 0.48, 20, 40, -25, 2, 4, "9aa8b0", 0.3)
		MaterialType.STASIS:
			_debris(18, 0.68, 45, 110, 180, 150, 2, 4, ["8cb0ba"])
			_cloud(14, 1.17, 20, 55, 8, 5, 11, "6e8d96", 0.45)
			_debris(10, 0.59, 45, 90, 180, 150, 2, 3, ["4c646b"])
		MaterialType.CASE:
			_case(16, cardboard)
	get_tree().create_timer(_duration + 0.1).timeout.connect(queue_free)


func _layer(count: int, life: float, low: float, high: float, spread: float,
		gravity: float, small: float, large: float) -> CPUParticles2D:
	if _index == _layers.size():
		var layer: CPUParticles2D = CPUParticles2D.new()
		layer.process_mode = Node.PROCESS_MODE_ALWAYS
		layer.emitting = false
		layer.one_shot = true
		layer.explosiveness = 1.0
		layer.lifetime_randomness = 0.34
		layer.amount = count
		layer.lifetime = life
		layer.spread = spread
		layer.initial_velocity_min = low
		layer.initial_velocity_max = high
		layer.gravity = Vector2(0, gravity)
		layer.scale_amount_min = small
		layer.scale_amount_max = large
		layer.angular_velocity_min = -300
		layer.angular_velocity_max = 300
		add_child(layer)
		_layers.append(layer)
		_duration = maxf(_duration, life)
	var particles: CPUParticles2D = _layers[_index]
	_index += 1
	particles.direction = _direction
	particles.restart()
	return particles


func _debris(count: int, life: float, low: float, high: float, spread: float,
		gravity: float, small: float, large: float, palette: Array[String]) -> CPUParticles2D:
	var particles: CPUParticles2D = _layer(count, life, low, high, spread, gravity, small, large)
	if particles.color_initial_ramp == null:
		var colors: Gradient = Gradient.new()
		colors.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		colors.set_color(0, Color(palette[0]))
		for i: int in range(1, palette.size()):
			colors.add_point(float(i) / palette.size(), Color(palette[i]))
		particles.color_initial_ramp = colors
	return particles


func _sparks(count: int, life: float, low: float, high: float, spread: float,
		gravity: float, start: String, end: String, energy: float = 2.2) -> void:
	var particles: CPUParticles2D = _layer(count, life, low, high, spread, gravity, 1, 2)
	particles.self_modulate = Color(energy, energy * 0.86, energy * 0.64)
	if particles.color_ramp == null:
		particles.color_ramp = Gradient.new()
		particles.color_ramp.colors = PackedColorArray([Color(start), Color(end)])


func _cloud(count: int, life: float, low: float, high: float, gravity: float,
		small: float, large: float, tint: String, alpha: float, spread: float = 180) -> void:
	var particles: CPUParticles2D = _layer(count, life, low, high, spread, gravity, large, large)
	if particles.color_ramp == null:
		particles.color_ramp = Gradient.new()
		particles.color_ramp.colors = PackedColorArray([Color(tint, alpha), Color(tint, 0)])
		particles.scale_amount_curve = Curve.new()
		particles.scale_amount_curve.add_point(Vector2(0, small / large))
		particles.scale_amount_curve.add_point(Vector2(1, 1))


func _paper(count: int, low: float, high: float, gravity: float, tint: String) -> void:
	var paper: CPUParticles2D = _debris(count, 1, low, high, 100, gravity, 1, 1, [tint])
	paper.damping_min = 3.5
	paper.damping_max = 3.5
	var strip: Image = Image.create(1, 2, false, Image.FORMAT_RGBA8)
	strip.fill(Color.WHITE)
	paper.texture = ImageTexture.create_from_image(strip)


func _case(count: int, cardboard: bool) -> void:
	var tint: String = "4c4a45" if cardboard else "383c42"
	_debris(count, 0.52, 20, 65, 120, 120, 1, 3, [tint, "505661"])


func _flash() -> void:
	var flash: PointLight2D = PointLight2D.new()
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = Gradient.new()
	texture.gradient.colors = PackedColorArray([Color.WHITE, Color.TRANSPARENT])
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	flash.texture = texture
	flash.color = Color("e8c48e")
	flash.energy = 0.9
	add_child(flash)
	create_tween().tween_property(flash, "energy", 0.0, 0.08)
