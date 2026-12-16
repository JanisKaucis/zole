class_name MidsummerBoard
extends ThemeBoard
## The animated "Midsummer" table (Jāņi night): a meadow in the dusk with a
## linen tablecloth in the middle for the cards, fireflies and drifting fluff,
## and props around the edges (click them):
##   - a bonfire: it flares up 3x with a shower of sparks;
##   - a fern: the legendary fern flower blooms and glows for a while;
##   - birches: they sway and shed leaves;
##   - a pond: ripples spread, and the frog jumps to the next lily pad;
##   - a sauna: its window lights up and it lets off steam;
##   - a flower wreath on a fence post: it spins and sheds petals.


func ground_shader() -> String:
	return "res://shaders/midsummer_meadow.gdshader"


func etching_color() -> Color:
	return Color(0.68, 0.1, 0.08, 0.2)


## Props for the game table: small, on the grass at the edges, clear of the
## portraits, card piles and HUD (design space 1600 x 900).
func default_props() -> Array:
	return [
		scaled(Fern.new(Vector2(78, 150)), 0.6),
		scaled(Pond.new(Vector2(100, 290)), 0.55),
		scaled(Sauna.new(Vector2(118, 455)), 0.72),
		scaled(WreathPost.new(Vector2(92, 600)), 0.75),
		Birch.new(Vector2(1495, 262), 0.75),
		Birch.new(Vector2(1565, 345), 0.6),
		scaled(Bonfire.new(Vector2(1505, 490)), 0.72),
	]


func _build_ambient(front: bool) -> void:
	if not front:
		add_ambient(_fluff(), "area", 0.8)
	else:
		add_ambient(_fireflies(), "area", 0.3)


func _fireflies() -> GPUParticles2D:
	var m := ThemeBoard.Fx.material()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.direction = Vector3(0, -1, 0)
	m.spread = 180.0
	m.initial_velocity_min = 4.0
	m.initial_velocity_max = 14.0
	m.gravity = Vector3.ZERO
	m.scale_min = 0.12
	m.scale_max = 0.2
	var glow := Color(1.5, 1.9, 0.55)
	m.color_ramp = ThemeBoard.Fx.ramp([Color(glow, 0.0), Color(glow, 1.0), Color(glow, 0.25), Color(glow, 1.0), Color(glow, 0.0)])
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 2.0
	m.turbulence_noise_scale = 3.0
	m.turbulence_influence_min = 0.1
	m.turbulence_influence_max = 0.2
	var p := ThemeBoard.Fx.particles(self, 45, 5.0, m, ThemeBoard.Fx.dot(32))
	p.material = ThemeBoard.Fx.additive()
	p.preprocess = 5.0
	return p


func _fluff() -> GPUParticles2D:
	var m := ThemeBoard.Fx.material()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.direction = Vector3(0.3, -1, 0)
	m.spread = 40.0
	m.initial_velocity_min = 6.0
	m.initial_velocity_max = 16.0
	m.gravity = Vector3(0, -2, 0)
	m.scale_min = 0.08
	m.scale_max = 0.16
	m.color_ramp = ThemeBoard.Fx.ramp([Color(1, 1, 0.95, 0.0), Color(1, 1, 0.95, 0.55), Color(1, 1, 0.95, 0.0)])
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 1.5
	m.turbulence_influence_min = 0.05
	m.turbulence_influence_max = 0.1
	var p := ThemeBoard.Fx.particles(self, 25, 10.0, m, ThemeBoard.Fx.dot(32))
	p.preprocess = 10.0
	return p


## Draws on top of a prop's children (e.g. lily pads over the water shader).
class Overlay:
	extends Node2D
	var painter: Callable

	func _init(p: Callable) -> void:
		painter = p

	func _draw() -> void:
		painter.call(self)


# ================================================================== props

## The Midsummer bonfire. A click makes it flare up 3x with a shower of sparks.
class Bonfire:
	extends ThemeBoard.Prop
	var flames: Array = []
	var sparks: GPUParticles2D
	var shower: GPUParticles2D
	var light: PointLight2D
	var flare := 0.0

	func _init(pos: Vector2) -> void:
		position = pos
		radius = 75.0

	func _ready() -> void:
		flames.append(ThemeBoard.Fx.flame(self, 60, 18.0, Vector2(40, 90), 1.0, 0.6, [Color(1.0, 0.35, 0.05, 0.0),
			Color(1.0, 0.45, 0.08, 0.85), Color(0.8, 0.18, 0.03, 0.5), Color(0.3, 0.05, 0.02, 0.0)], false))
		flames.append(ThemeBoard.Fx.flame(self, 34, 9.0, Vector2(45, 95), 0.7, 0.36, [Color(1.8, 1.3, 0.4, 0.0),
			Color(1.8, 1.3, 0.45, 0.55), Color(1.4, 0.6, 0.15, 0.25), Color(0.6, 0.15, 0.03, 0.0)], true))
		for f in flames:
			f.position = Vector2(0, -6)
		sparks = _sparks(24, Vector2(60, 140), 25.0)
		sparks.position = Vector2(0, -30)
		shower = _sparks(70, Vector2(160, 360), 45.0)
		shower.position = Vector2(0, -30)
		shower.one_shot = true
		shower.explosiveness = 0.85
		shower.emitting = false
		light = ThemeBoard.Fx.light(self, Color(1.0, 0.6, 0.25), 2.6)
		light.position = Vector2(0, -20)

	func _sparks(amount: int, speed: Vector2, spread: float) -> GPUParticles2D:
		var m := ThemeBoard.Fx.material()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = 14.0
		m.direction = Vector3(0, -1, 0)
		m.spread = spread
		m.initial_velocity_min = speed.x
		m.initial_velocity_max = speed.y
		m.gravity = Vector3(0, 30, 0)
		m.scale_min = 0.07
		m.scale_max = 0.14
		m.color_ramp = ThemeBoard.Fx.ramp([Color(2.2, 1.4, 0.5, 1.0), Color(1.8, 0.7, 0.2, 0.9), Color(0.8, 0.2, 0.05, 0.0)])
		m.turbulence_enabled = true
		m.turbulence_noise_strength = 4.0
		m.turbulence_influence_min = 0.05
		m.turbulence_influence_max = 0.2
		var p := ThemeBoard.Fx.particles(self, amount, 1.6, m, ThemeBoard.Fx.dot(32))
		p.material = ThemeBoard.Fx.additive()
		return p

	func poke(_at: Vector2) -> void:
		flare = 1.0
		shower.restart()
		shower.emitting = true

	func _process(delta: float) -> void:
		super(delta)
		flare = maxf(0.0, flare - delta * 0.45)
		var k := 1.0 + 2.0 * ease(flare, 0.6)  # up to 3x
		for p in flames:
			ThemeBoard.Fx.scale_flame(p, k)
		sparks.speed_scale = 1.0 + 0.5 * (k - 1.0)
		var flicker := 1.0 + 0.25 * sin(_t * 9.0) * sin(_t * 3.1)
		light.energy = 0.45 * flicker * (1.0 + 0.5 * (k - 1.0))
		light.texture_scale = 2.4 + 0.6 * (k - 1.0)

	func _draw() -> void:
		draw_colored_polygon(ThemeBoard.Fx.ellipse(Vector2(0, 30), Vector2(78, 22)), Color(0.05, 0.08, 0.03, 0.45))
		# glowing embers
		draw_colored_polygon(ThemeBoard.Fx.ellipse(Vector2(0, 18), Vector2(46, 14)), Color(0.35, 0.08, 0.02))
		draw_colored_polygon(ThemeBoard.Fx.ellipse(Vector2(0, 16), Vector2(32, 9)), Color(1.4, 0.45, 0.1, 0.7 + 0.2 * sin(_t * 5.0)))
		# logs leaning together
		var log_col := Color(0.32, 0.2, 0.1)
		for i in 5:
			var a := -1.2 + i * 0.6
			var foot := Vector2(sin(a) * 52.0, 24.0 + absf(cos(a)) * 4.0)
			var tip := Vector2(sin(a) * 8.0, -26.0)
			var n := (tip - foot).orthogonal().normalized() * 6.0
			draw_colored_polygon(PackedVector2Array([foot - n, tip - n * 0.6, tip + n * 0.6, foot + n]), log_col.lightened(0.08 * (i % 2)))
			draw_circle(foot, 6.0, Color(0.55, 0.38, 0.22))
		# stones around the fire
		for i in 9:
			var a := PI * 0.05 + i * PI * 0.9 / 8.0
			var p := Vector2(cos(a) * 62.0, 26.0 + sin(a) * 14.0)
			draw_circle(p, 9.0, Color(0.42, 0.42, 0.4))
			draw_circle(p + Vector2(-2, -3), 5.0, Color(0.58, 0.58, 0.55))


## The fern. A click makes the legendary fern flower bloom: it glows for a
## few seconds with sparkles, then closes again.
class Fern:
	extends ThemeBoard.Prop
	var bloom := 0.0
	var _open := 0.0
	var sparkle: GPUParticles2D
	var light: PointLight2D

	func _init(pos: Vector2) -> void:
		position = pos
		radius = 70.0

	func _ready() -> void:
		sparkle = ThemeBoard.Fx.burst(self, 50, Vector2(40, 150), -30.0, Color(2.2, 1.5, 0.6, 1.0), 0.16)
		sparkle.material = ThemeBoard.Fx.additive()
		sparkle.position = Vector2(0, -34)
		light = ThemeBoard.Fx.light(self, Color(1.0, 0.55, 0.3), 1.8)
		light.position = Vector2(0, -34)

	func poke(_at: Vector2) -> void:
		bloom = 1.0
		sparkle.restart()
		sparkle.emitting = true

	func _process(delta: float) -> void:
		super(delta)
		bloom = maxf(0.0, bloom - delta * 0.15)
		_open = move_toward(_open, 1.0 if bloom > 0.05 else 0.0, delta * 2.5)
		light.energy = _open * (0.5 + 0.1 * sin(_t * 6.0))

	func _draw() -> void:
		draw_colored_polygon(ThemeBoard.Fx.ellipse(Vector2(4, 44), Vector2(60, 12)), Color(0.03, 0.08, 0.02, 0.4))
		# fronds: arching stems with leaflets on both sides
		for i in 7:
			var a := -PI / 2 + (i - 3) * 0.42 + sin(_t * 1.3 + i) * 0.04
			var length := 70.0 - absf(i - 3) * 6.0
			var prev := Vector2(0, 40)
			var steps := 10
			for k in steps:
				var t := float(k + 1) / steps
				var bend := a + (a + PI / 2) * t * 0.9
				var p := Vector2(0, 40) + Vector2(cos(bend), sin(bend)) * length * t + Vector2(0, length * 0.35 * t * t)
				var col := Color(0.3, 0.62, 0.2).lerp(Color(0.62, 0.86, 0.32), t)
				draw_line(prev, p, col, 2.5, true)
				var side := (p - prev).orthogonal().normalized() * (12.0 * (1.0 - t * 0.8))
				draw_line(p, p + side + (p - prev) * 0.4, col, 3.0, true)
				draw_line(p, p - side + (p - prev) * 0.4, col, 3.0, true)
				prev = p
		# the flower: fiery petals around a white-hot core
		if _open > 0.0:
			var c := Vector2(0, -34)
			var s := _open * (1.0 + 0.06 * sin(_t * 5.0))
			for i in 6:
				var a := TAU * i / 6.0 + _t * 0.4
				var d := Vector2(cos(a), sin(a))
				var tip := c + d * 22.0 * s
				var n := d.orthogonal() * 8.0 * s
				draw_colored_polygon(PackedVector2Array([c + n * 0.3, c + d * 10.0 * s + n, tip, c + d * 10.0 * s - n, c - n * 0.3]),
					Color(2.0, 0.55 + 0.3 * (i % 2), 0.2, _open))
			draw_circle(c, 7.0 * s, Color(2.5, 2.2, 1.4, _open))


## A birch with a white trunk. A click shakes it and it sheds leaves.
class Birch:
	extends ThemeBoard.Prop
	var size := 1.0
	var shake := 0.0
	var leaves: GPUParticles2D
	const CROWN := [[-26, -78, 30], [8, -96, 32], [30, -64, 28], [-8, -120, 26], [-38, -48, 22], [22, -30, 20], [2, -58, 30]]

	func _init(pos: Vector2, p_size: float) -> void:
		position = pos
		size = p_size
		radius = 70.0 * p_size

	func _ready() -> void:
		leaves = ThemeBoard.Fx.burst(self, 30, Vector2(30, 90), 70.0, Color(0.45, 0.75, 0.2, 1.0), 0.3)
		leaves.position = Vector2(0, -80 * size)

	func poke(_at: Vector2) -> void:
		shake = 1.0
		leaves.restart()
		leaves.emitting = true

	func _process(delta: float) -> void:
		super(delta)
		shake = maxf(0.0, shake - delta * 1.2)
		rotation = sin(_t * 30.0) * 0.06 * shake + sin(_t * 0.9 + position.x) * 0.015

	func _draw() -> void:
		var s := size
		draw_colored_polygon(ThemeBoard.Fx.ellipse(Vector2(10, 64 * s), Vector2(56 * s, 13 * s)), Color(0.03, 0.08, 0.02, 0.4))
		# white trunk with black marks
		draw_colored_polygon(PackedVector2Array([Vector2(-8 * s, 64 * s), Vector2(8 * s, 64 * s), Vector2(4 * s, -90 * s),
			Vector2(-3 * s, -90 * s)]), Color(0.93, 0.92, 0.87))
		for i in 8:
			var y := (52.0 - i * 18.0) * s
			var w := (7.0 - i * 0.4) * s
			draw_line(Vector2(-w, y), Vector2(-w + 6 * s * (0.5 + 0.5 * sin(i * 2.1)), y + 2 * s), Color(0.1, 0.1, 0.1), 2.5 * s)
		# leafy crown: dark under, light on top
		for b in CROWN:
			draw_circle(Vector2(b[0], b[1] + 4) * s, b[2] * s, Color(0.12, 0.32, 0.1))
		for b in CROWN:
			draw_circle(Vector2(b[0] - 3, b[1] - 3) * s, b[2] * 0.8 * s, Color(0.28, 0.55, 0.16))
		for b in CROWN:
			draw_circle(Vector2(b[0] - 7, b[1] - 8) * s, b[2] * 0.35 * s, Color(0.5, 0.75, 0.25, 0.8))


## A pond with lily pads and a frog. A click sends ripples from where you hit
## it, and the frog jumps to the next lily pad.
class Pond:
	extends ThemeBoard.Prop
	const SIZE := Vector2(330, 130)
	const PADS := [Vector2(-82, -8), Vector2(18, 18), Vector2(92, -18)]
	var rect: ColorRect
	var overlay: Overlay
	var ripple := 100.0
	var frog := 0          # the pad the frog sits on
	var jump := 1.0        # 0..1 while jumping to the next pad

	func _init(pos: Vector2) -> void:
		position = pos

	func contains(p: Vector2) -> bool:
		var d := (p - position) / (SIZE / 2 * scale)
		return d.length() < 0.8

	func _ready() -> void:
		rect = ColorRect.new()
		rect.size = SIZE
		rect.position = -SIZE / 2
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/summer_pond.gdshader")
		rect.material = mat
		add_child(rect)
		overlay = Overlay.new(_draw_top)
		add_child(overlay)

	func poke(at: Vector2) -> void:
		var local := (at - position) / scale
		rect.material.set_shader_parameter("hit", (local + SIZE / 2) / SIZE)
		ripple = 0.0
		if jump >= 1.0:
			jump = 0.0

	func _process(delta: float) -> void:
		super(delta)
		ripple += delta
		rect.material.set_shader_parameter("ripple", ripple)
		if jump < 1.0:
			jump = minf(1.0, jump + delta * 1.6)
			if jump >= 1.0:
				frog = (frog + 1) % PADS.size()
		overlay.queue_redraw()

	func _draw_top(ci: CanvasItem) -> void:
		for i in PADS.size():
			var c: Vector2 = PADS[i]
			var r := 17.0 - i * 2.0
			var pts := PackedVector2Array([c])
			for k in 21:
				var a := 0.35 + (TAU - 0.7) * k / 20.0 + i
				pts.append(c + Vector2(cos(a) * r, sin(a) * r * 0.55))
			ci.draw_colored_polygon(pts, Color(0.2, 0.48, 0.16))
		# a water lily on the middle pad
		var fl: Vector2 = PADS[1] + Vector2(-4, -3)
		for k in 6:
			var a := TAU * k / 6.0
			ci.draw_circle(fl + Vector2(cos(a) * 5.0, sin(a) * 3.0), 3.6, Color(1.0, 0.82, 0.9))
		ci.draw_circle(fl, 2.5, Color(1.0, 0.85, 0.3))
		# the frog, mid-jump along an arc
		var from: Vector2 = PADS[frog]
		var to: Vector2 = PADS[(frog + 1) % PADS.size()]
		var p := from.lerp(to, jump) + Vector2(0, -sin(jump * PI) * 40.0) + Vector2(0, -5)
		ci.draw_colored_polygon(ThemeBoard.Fx.ellipse(p, Vector2(9, 6)), Color(0.3, 0.62, 0.18))
		ci.draw_circle(p + Vector2(-5, -5), 3.4, Color(0.3, 0.62, 0.18))
		ci.draw_circle(p + Vector2(5, -5), 3.4, Color(0.3, 0.62, 0.18))
		ci.draw_circle(p + Vector2(-5, -6), 1.6, Color(0.05, 0.05, 0.05))
		ci.draw_circle(p + Vector2(5, -6), 1.6, Color(0.05, 0.05, 0.05))


## A small sauna (pirts) with a grass roof. A click lights its window and it
## lets off a cloud of steam.
class Sauna:
	extends ThemeBoard.Prop
	var lit := 0.0
	var _lit_on := false
	var steam: GPUParticles2D
	var puff: GPUParticles2D
	var light: PointLight2D

	func _init(pos: Vector2) -> void:
		position = pos
		radius = 100.0

	func _ready() -> void:
		var m := ThemeBoard.Fx.material()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = 5.0
		m.direction = Vector3(0.2, -1, 0)
		m.spread = 12.0
		m.initial_velocity_min = 18.0
		m.initial_velocity_max = 30.0
		m.gravity = Vector3(6, -6, 0)
		m.scale_min = 0.5
		m.scale_max = 0.9
		m.scale_curve = ThemeBoard.Fx.curve([Vector2(0, 0.3), Vector2(1, 1.0)])
		m.color_ramp = ThemeBoard.Fx.ramp([Color(0.9, 0.9, 0.92, 0.0), Color(0.9, 0.9, 0.92, 0.4), Color(0.95, 0.95, 0.97, 0.0)])
		m.turbulence_enabled = true
		m.turbulence_noise_strength = 2.0
		m.turbulence_influence_min = 0.05
		m.turbulence_influence_max = 0.1
		steam = ThemeBoard.Fx.particles(self, 18, 4.0, m, ThemeBoard.Fx.dot(64, true))
		steam.position = Vector2(-46, -92)
		steam.preprocess = 4.0
		puff = ThemeBoard.Fx.burst(self, 30, Vector2(30, 90), -40.0, Color(0.95, 0.95, 0.97, 0.6), 1.2)
		puff.texture = ThemeBoard.Fx.dot(64, true)
		puff.position = Vector2(0, 10)
		light = ThemeBoard.Fx.light(self, Color(1.0, 0.65, 0.3), 1.4)
		light.position = Vector2(20, 20)

	func poke(_at: Vector2) -> void:
		_lit_on = not _lit_on
		puff.restart()
		puff.emitting = true

	func _process(delta: float) -> void:
		super(delta)
		lit = move_toward(lit, 1.0 if _lit_on else 0.0, delta * 2.0)
		light.energy = lit * 0.4 * (0.9 + 0.1 * sin(_t * 9.0))

	func _draw() -> void:
		var wall := Color(0.4, 0.25, 0.14)
		draw_colored_polygon(ThemeBoard.Fx.ellipse(Vector2(10, 58), Vector2(112, 20)), Color(0.03, 0.08, 0.02, 0.4))
		draw_rect(Rect2(-74, -16, 148, 74), wall)
		for i in 6:
			var y := -12.0 + i * 12.5
			draw_line(Vector2(-74, y), Vector2(74, y), wall.darkened(0.35), 2.0)
			draw_circle(Vector2(-74, y + 6), 6, wall.lightened(0.18))
			draw_circle(Vector2(74, y + 6), 6, wall.lightened(0.18))
		# stone chimney
		draw_rect(Rect2(-58, -96, 24, 48), Color(0.45, 0.43, 0.4))
		draw_rect(Rect2(-62, -100, 32, 8), Color(0.35, 0.34, 0.32))
		# grass roof with a few flowers
		var roof := PackedVector2Array([Vector2(-98, -10), Vector2(0, -80), Vector2(98, -10)])
		draw_colored_polygon(roof, Color(0.2, 0.42, 0.14))
		draw_polyline(PackedVector2Array([Vector2(-98, -10), Vector2(0, -80), Vector2(98, -10)]), Color(0.32, 0.58, 0.2), 4.0, true)
		for i in 14:
			var x := -88.0 + i * 13.0
			var top := -10.0 - (88.0 - absf(x)) * 0.72
			draw_line(Vector2(x, top + 4), Vector2(x + 3, top - 6), Color(0.35, 0.62, 0.2), 2.0, true)
			if i % 4 == 1:
				draw_circle(Vector2(x + 3, top - 6), 3.0, Color(1.0, 0.95, 0.85) if i % 8 == 1 else Color(0.95, 0.3, 0.3))
		# window (warm when lit) and door with an oak wreath
		var glow := Color(0.12, 0.1, 0.08).lerp(Color(1.8, 1.2, 0.5), lit)
		draw_rect(Rect2(14, 6, 30, 24), glow)
		draw_rect(Rect2(14, 6, 30, 24), Color(0.22, 0.13, 0.07), false, 3.0)
		draw_line(Vector2(29, 6), Vector2(29, 30), Color(0.22, 0.13, 0.07), 2.0)
		draw_rect(Rect2(-40, 14, 28, 44), Color(0.28, 0.17, 0.09))
		for k in 10:
			var a := TAU * k / 10.0
			draw_circle(Vector2(-26, 30) + Vector2(cos(a), sin(a)) * 8.0, 3.2, Color(0.25, 0.5, 0.15))


## A flower wreath (vainags) hung on a fence post. A click spins it and it
## sheds a few petals.
class WreathPost:
	extends ThemeBoard.Prop
	const FLOWERS := [Color(0.95, 0.2, 0.2), Color(1.0, 0.97, 0.9), Color(1.0, 0.82, 0.2), Color(0.35, 0.5, 1.0)]
	var spin := 0.0
	var spin_speed := 0.0
	var petals: Array = []

	func _init(pos: Vector2) -> void:
		position = pos
		radius = 60.0

	func _ready() -> void:
		for col in FLOWERS:
			var p := ThemeBoard.Fx.burst(self, 8, Vector2(40, 110), 120.0, col, 0.2)
			p.position = Vector2(0, -34)
			petals.append(p)

	func poke(_at: Vector2) -> void:
		spin_speed = 14.0
		for p in petals:
			p.restart()
			p.emitting = true

	func _process(delta: float) -> void:
		super(delta)
		spin += spin_speed * delta
		spin_speed = move_toward(spin_speed, 0.0, delta * 6.0)

	func _draw() -> void:
		draw_colored_polygon(ThemeBoard.Fx.ellipse(Vector2(8, 60), Vector2(40, 10)), Color(0.03, 0.08, 0.02, 0.4))
		_ring(false)
		# the post
		draw_rect(Rect2(-10, -48, 20, 108), Color(0.42, 0.28, 0.16))
		draw_rect(Rect2(-10, -48, 7, 108), Color(0.5, 0.35, 0.2))
		draw_colored_polygon(PackedVector2Array([Vector2(-12, -48), Vector2(0, -60), Vector2(12, -48)]), Color(0.36, 0.24, 0.13))
		_ring(true)

	## The wreath seen at an angle: the back half behind the post, the front over it.
	func _ring(front: bool) -> void:
		for i in 18:
			var a := TAU * i / 18.0 + spin
			if (sin(a) > 0.0) != front:
				continue
			var p := Vector2(cos(a) * 32.0, -30.0 + sin(a) * 11.0)
			var shade := 0.75 + 0.25 * sin(a)
			draw_circle(p, 7.0, Color(0.2, 0.45, 0.14) * shade)
			if i % 2 == 0:
				var col: Color = FLOWERS[(i / 2) % FLOWERS.size()]
				draw_circle(p + Vector2(0, -3), 4.5, Color(col.r * shade, col.g * shade, col.b * shade))
