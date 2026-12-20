extends PointLight2D

const AMBER: Color = Color("b06a38")
var _phase: float = 0.0

func _process(delta: float) -> void:
	# Fog owns energy and enabled during the room reveal.
	_phase = fmod(_phase + delta * 2.4, TAU)
	color = AMBER * (0.34 + 0.66 * pow(0.5 + 0.5 * cos(_phase), 3.0))
	color.a = 1.0
