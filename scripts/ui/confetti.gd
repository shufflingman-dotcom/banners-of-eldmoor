class_name Confetti
extends Control
## A burst of confetti over the whole screen when the player wins. Two cannons fire up
## from the bottom corners and a third pops out of the middle towards you (pieces grow
## as they fly). Three CPUParticles2D nodes, one draw each, so it is cheap on iPhone.
## Frees itself when the last piece has fallen.

const COLOURS := [
	Color(0.95, 0.20, 0.22), Color(1.00, 0.78, 0.15), Color(0.20, 0.72, 0.30),
	Color(0.20, 0.50, 0.95), Color(0.80, 0.35, 0.90), Color(1.00, 0.55, 0.15),
	Color(1, 1, 1),
]
const LIFETIME := 3.4

static var _piece: Texture2D


## Adds a burst on top of `parent` (any full-screen Control or the root).
static func burst(parent: Node, pieces := 1.0) -> Confetti:
	var c := Confetti.new()
	c.amount_scale = pieces
	parent.add_child(c)
	return c


var amount_scale := 1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 50
	var s := get_viewport_rect().size
	var big := clampf(s.y / 430.0, 0.8, 2.5)  # piece size follows the screen
	_cannon(Vector2(0, s.y + 10), Vector2(0.45, -1), 26.0, big)
	_cannon(Vector2(s.x, s.y + 10), Vector2(-0.45, -1), 26.0, big)
	_pop(Vector2(s.x * 0.5, s.y * 0.42), big)
	get_tree().create_timer(LIFETIME + 0.6).timeout.connect(queue_free)


func _base(amount: int, big: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = _texture()
	p.amount = maxi(8, int(amount * amount_scale))
	p.lifetime = LIFETIME
	p.one_shot = true
	p.explosiveness = 0.92
	p.randomness = 0.6
	p.local_coords = false
	p.gravity = Vector2(0, 520.0 * big)
	p.damping_min = 40.0 * big
	p.damping_max = 120.0 * big
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	p.scale_amount_min = 0.7 * big
	p.scale_amount_max = 1.5 * big
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offs := PackedFloat32Array()
	for i in COLOURS.size():
		offs.append(float(i) / COLOURS.size())
	g.offsets = offs
	g.colors = PackedColorArray(COLOURS)
	p.color_initial_ramp = g
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.color_ramp = fade
	add_child(p)
	return p


func _cannon(at: Vector2, dir: Vector2, spread: float, big: float) -> void:
	var p := _base(70, big)
	p.position = at
	p.direction = dir.normalized()
	p.spread = spread
	p.initial_velocity_min = 650.0 * big
	p.initial_velocity_max = 1050.0 * big
	p.emitting = true


func _pop(at: Vector2, big: float) -> void:
	var p := _base(60, big)
	p.position = at
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 20.0 * big
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.initial_velocity_min = 300.0 * big
	p.initial_velocity_max = 620.0 * big
	# Small at first, then big: the pieces seem to jump out of the screen at you.
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(0.35, 1.6))
	grow.add_point(Vector2(1, 1.9))
	p.scale_amount_curve = grow
	p.emitting = true


static func _texture() -> Texture2D:
	if _piece == null:
		var img := Image.create(10, 6, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 1, 1))
		_piece = ImageTexture.create_from_image(img)
	return _piece
