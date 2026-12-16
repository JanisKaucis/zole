class_name WinterBoard
extends ThemeBoard
## The animated "Winter" table: snowy ground with an oval sheet of ice in the
## middle for the cards, falling snow, and props around the edges (click them):
##   - a small crystal ball with a blue flame: it flares up 3x (light burst);
##   - a cottage: its windows light up, the chimney smokes harder;
##   - pine trees: they shake and drop their snow;
##   - a frozen pond: the ice cracks from where you hit it, with a splash;
##   - a snowman: he hops and his hat flips.


const ART := "res://assets/themes/winter/cut/"


func ground_shader() -> String:
	return "res://shaders/frozen_table.gdshader"


## Painted art (assets/themes/winter/cut, made by tools/prep_winter.sh); a
## missing picture falls back to the code-drawn version.
static func art(name: String) -> Texture2D:
	var p := ART + name + ".png"
	return load(p) if ResourceLoader.exists(p) else null


func background_art() -> Texture2D:
	return art("background")


## The painted snowman: a bald body and a separate top hat that can flip;
## falls back to the one-piece picture, then to the drawn snowman.
static func _snowman(pos: Vector2) -> ThemeBoard.Prop:
	var s := Snowman.new(pos)
	var body := art("snowman_bald")
	var hat := art("snowman_hat")
	if body != null and hat != null:
		s.dress(body, Vector2(150, 127), Vector2(0, -6))
		s.hat = hat
		s.hat_size = Vector2(62, 56)
		s.hat_at = Vector2(0, -116)  # top of the head, measured from the bottom
		return s
	return _dressed(s, "snowman_body", Vector2(120, 176), Vector2(0, -20))


static func _dressed(p: ThemeBoard.Prop, name: String, size: Vector2, offset: Vector2 = Vector2.ZERO) -> ThemeBoard.Prop:
	var t := art(name)
	if t != null:
		p.dress(t, size, offset)
	return p


## Props for the game table: small, on the snow at the edges, clear of the
## portraits, card piles and HUD (design space 1600 x 900).
func default_props() -> Array:
	return [
		scaled(_dressed(Pond.new(Vector2(100, 275)), "pond", Vector2(300, 220)), 0.55),
		scaled(_dressed(Cottage.new(Vector2(118, 445)), "cottage", Vector2(250, 254), Vector2(0, -24)), 0.72),
		scaled(_snowman(Vector2(90, 606)), 0.7),
		_dressed(Pine.new(Vector2(1492, 262), 0.75), "pine", Vector2(140, 169) * 0.75, Vector2(0, -8)),
		_dressed(Pine.new(Vector2(1562, 330), 0.6), "pine", Vector2(140, 169) * 0.6, Vector2(0, -6)),
		# the code-drawn ball (it glows with its live flame) on a painted stand
		scaled(_dressed(CrystalBall.new(Vector2(1500, 430)), "crystal_stand", Vector2(140, 210), Vector2(0, 124)), 0.72),
	]


func _build_ambient(front: bool) -> void:
	if front:
		add_ambient(ThemeBoard.Fx.snow(self, 60, Vector2(7.0, 12.0), Vector2(90, 150), 0.9), "top", 1.6)
	else:
		add_ambient(ThemeBoard.Fx.snow(self, 380, Vector2(2.0, 4.5), Vector2(25, 55), 0.7), "top", 1.0)


# ================================================================== props

## The small crystal ball with a blue flame. A click makes it flare up: the
## flame grows to three times its size and the light bursts, then it calms.
class CrystalBall:
	extends ThemeBoard.Prop
	const BALL_SIZE := 150.0
	var ball: ColorRect
	var flames: Array = []
	var light: PointLight2D
	var flare := 0.0

	func _init(pos: Vector2) -> void:
		position = pos
		radius = 70.0

	func _ready() -> void:
		_build_ball(art == null)  # a painted stand (art) replaces the drawn one
		# outer tongues blend normally (visible on white snow), the hot core adds light
		flames.append(ThemeBoard.Fx.flame(self, 50, 18.0, Vector2(30, 70), 1.2, 0.5, [Color(0.1, 0.35, 1.0, 0.0),
			Color(0.08, 0.35, 1.0, 0.75), Color(0.05, 0.18, 0.85, 0.45), Color(0.02, 0.06, 0.5, 0.0)], false))
		flames.append(ThemeBoard.Fx.flame(self, 28, 8.0, Vector2(40, 80), 0.8, 0.3, [Color(0.4, 0.8, 1.4, 0.0),
			Color(0.35, 0.75, 1.4, 0.4), Color(0.1, 0.4, 1.1, 0.2), Color(0.03, 0.1, 0.5, 0.0)], true))
		# the flame rises from the ball's top
		var at := Vector2(0, -BALL_SIZE * 0.22)
		for f in flames:
			f.position = at
		light = ThemeBoard.Fx.light(self, Color(0.3, 0.55, 1.0), 2.2)
		light.position = at

	func _build_ball(drawn_stand: bool) -> void:
		if drawn_stand:
			add_child(Stand.new())
		ball = ColorRect.new()
		ball.size = Vector2.ONE * BALL_SIZE
		ball.position = -ball.size / 2
		ball.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/crystal_ball.gdshader")
		ball.material = mat
		add_child(ball)

	func poke(_at: Vector2) -> void:
		flare = 1.0

	func _process(delta: float) -> void:
		super(delta)
		flare = maxf(0.0, flare - delta * 0.45)
		var k := 1.0 + 2.0 * ease(flare, 0.6)  # up to 3x
		for p in flames:
			ThemeBoard.Fx.scale_flame(p, k)
		var flicker := 1.0 + 0.2 * sin(_t * 7.0) * sin(_t * 2.3)
		light.energy = 0.35 * flicker * (1.0 + 0.5 * (k - 1.0))
		light.texture_scale = 2.0 + 0.5 * (k - 1.0)
		if ball != null:
			ball.material.set_shader_parameter("intensity", 1.0 + 0.15 * (k - 1.0))

	func _draw() -> void:
		if art != null:
			draw_art()

	class Stand:
		extends Node2D

		func _draw() -> void:
			var top := 46.0
			draw_colored_polygon(PackedVector2Array([Vector2(-34, top), Vector2(34, top), Vector2(52, top + 34),
				Vector2(-52, top + 34)]), Color(0.36, 0.46, 0.62))
			draw_colored_polygon(PackedVector2Array([Vector2(-34, top), Vector2(0, top), Vector2(0, top + 34),
				Vector2(-52, top + 34)]), Color(0.6, 0.72, 0.88, 0.5))
			draw_rect(Rect2(-60, top + 32, 120, 10), Color(0.62, 0.74, 0.9))
			for i in 7:
				var x := -54.0 + i * 18.0
				draw_colored_polygon(PackedVector2Array([Vector2(x - 4, top + 42), Vector2(x + 4, top + 42),
					Vector2(x, top + 52 + 6 * absf(sin(i * 2.3)))]), Color(0.82, 0.93, 1.0, 0.9))
			draw_arc(Vector2(0, top - 2), 36, 0.15, PI - 0.15, 24, Color(0.7, 0.82, 1.0), 4, true)


## A log cottage with a snowy roof. A click lights the windows (warm glow
## spilling onto the snow) and sends a puff of chimney smoke.
class Cottage:
	extends ThemeBoard.Prop
	var lit := 0.0
	var _lit_on := false
	var smoke: GPUParticles2D
	var light: PointLight2D

	func _init(pos: Vector2) -> void:
		position = pos
		radius = 105.0

	func _ready() -> void:
		var m := ThemeBoard.Fx.material()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = 5.0
		m.direction = Vector3(0.3, -1, 0)
		m.spread = 10.0
		m.initial_velocity_min = 20.0
		m.initial_velocity_max = 35.0
		m.gravity = Vector3(8, -6, 0)
		m.scale_min = 0.6
		m.scale_max = 1.0
		m.scale_curve = ThemeBoard.Fx.curve([Vector2(0, 0.3), Vector2(1, 1.0)])
		m.color_ramp = ThemeBoard.Fx.ramp([Color(0.75, 0.78, 0.85, 0.0), Color(0.72, 0.75, 0.82, 0.45), Color(0.8, 0.83, 0.9, 0.0)])
		m.turbulence_enabled = true
		m.turbulence_noise_strength = 2.0
		m.turbulence_influence_min = 0.05
		m.turbulence_influence_max = 0.1
		smoke = ThemeBoard.Fx.particles(self, 24, 4.0, m, ThemeBoard.Fx.dot(64, true))
		smoke.position = Vector2(48, -98)
		smoke.preprocess = 4.0
		light = PointLight2D.new()
		light.texture = ThemeBoard.Fx.dot(256, true)
		light.texture_scale = 1.6
		light.color = Color(1.0, 0.7, 0.35)
		light.energy = 0.0
		light.position = Vector2(0, 20)
		add_child(light)

	func poke(_at: Vector2) -> void:
		_lit_on = not _lit_on
		smoke.amount_ratio = 1.0
		smoke.speed_scale = 2.0

	func _process(delta: float) -> void:
		super(delta)
		lit = move_toward(lit, 1.0 if _lit_on else 0.0, delta * 2.0)
		light.energy = lit * 0.4 * (0.9 + 0.1 * sin(_t * 9.0))
		smoke.speed_scale = move_toward(smoke.speed_scale, 1.0, delta * 0.5)

	func _draw() -> void:
		if art != null:
			draw_art()
			return
		var wall := Color(0.45, 0.28, 0.16)
		# shadow on the snow
		draw_colored_polygon(_ellipse(Vector2(10, 58), Vector2(120, 22)), Color(0.35, 0.45, 0.65, 0.35))
		# log walls
		draw_rect(Rect2(-80, -20, 160, 78), wall)
		for i in 6:
			var y := -16.0 + i * 13.0
			draw_line(Vector2(-80, y), Vector2(80, y), wall.darkened(0.3), 2.0)
			draw_circle(Vector2(-80, y + 6), 6, wall.lightened(0.15))
			draw_circle(Vector2(80, y + 6), 6, wall.lightened(0.15))
		# chimney
		draw_rect(Rect2(36, -100, 24, 50), Color(0.5, 0.3, 0.25))
		draw_rect(Rect2(32, -106, 32, 10), Color(0.93, 0.96, 1.0))
		# snowy roof
		var roof := PackedVector2Array([Vector2(-105, -14), Vector2(0, -88), Vector2(105, -14)])
		draw_colored_polygon(roof, Color(0.33, 0.2, 0.12))
		var snow_roof := PackedVector2Array([Vector2(-110, -10), Vector2(-102, -22), Vector2(0, -94),
			Vector2(102, -22), Vector2(110, -10), Vector2(86, -6), Vector2(70, -14), Vector2(48, -4),
			Vector2(20, -12), Vector2(-10, -4), Vector2(-40, -13), Vector2(-66, -5), Vector2(-88, -12)])
		draw_colored_polygon(snow_roof, Color(0.94, 0.97, 1.0))
		draw_polyline(PackedVector2Array([Vector2(-102, -22), Vector2(0, -94), Vector2(102, -22)]), Color(0.78, 0.86, 0.97), 3.0, true)
		# icicles
		for i in 10:
			var x := -84.0 + i * 18.0
			draw_colored_polygon(PackedVector2Array([Vector2(x - 3, -8), Vector2(x + 3, -8),
				Vector2(x, 4 + 8 * absf(sin(i * 1.7)))]), Color(0.85, 0.95, 1.0, 0.9))
		# windows (warm when lit) and door
		var glow := Color(0.15, 0.13, 0.12).lerp(Color(1.8, 1.25, 0.55), lit)
		for wx in [-58, 22]:
			draw_rect(Rect2(wx, 4, 34, 28), glow)
			draw_rect(Rect2(wx, 4, 34, 28), Color(0.25, 0.15, 0.08), false, 3.0)
			draw_line(Vector2(wx + 17, 4), Vector2(wx + 17, 32), Color(0.25, 0.15, 0.08), 2.0)
			draw_line(Vector2(wx, 18), Vector2(wx + 34, 18), Color(0.25, 0.15, 0.08), 2.0)
			draw_rect(Rect2(wx - 2, 30, 38, 6), Color(0.94, 0.97, 1.0))
		draw_rect(Rect2(-14, 20, 26, 38), Color(0.3, 0.18, 0.1))
		draw_circle(Vector2(7, 40), 2.5, Color(0.9, 0.75, 0.3))

	static func _ellipse(c: Vector2, r: Vector2) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 24:
			var a := TAU * i / 24.0
			pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
		return pts


## A snowy pine. A click shakes it and it drops a cloud of snow.
class Pine:
	extends ThemeBoard.Prop
	var size := 1.0
	var shake := 0.0
	var puff: GPUParticles2D

	func _init(pos: Vector2, p_size: float) -> void:
		position = pos
		size = p_size
		radius = 60.0 * p_size

	func _ready() -> void:
		puff = ThemeBoard.Fx.burst(self, 40, Vector2(30, 110), 160.0, Color(1, 1, 1, 0.95), 0.35)
		puff.position = Vector2(0, -40 * size)

	func poke(_at: Vector2) -> void:
		shake = 1.0
		puff.restart()
		puff.emitting = true

	func _process(delta: float) -> void:
		super(delta)
		shake = maxf(0.0, shake - delta * 1.2)
		rotation = sin(_t * 30.0) * 0.06 * shake

	func _draw() -> void:
		if art != null:
			draw_art()
			return
		var s := size
		draw_colored_polygon(Cottage._ellipse(Vector2(8, 62 * s), Vector2(50 * s, 12 * s)), Color(0.35, 0.45, 0.65, 0.35))
		draw_rect(Rect2(-7 * s, 35 * s, 14 * s, 28 * s), Color(0.35, 0.22, 0.12))
		var snow_left := 1.0 - shake * 0.6
		for i in 3:
			var w := (60.0 - i * 14.0) * s
			var y := (40.0 - i * 34.0) * s
			var h := 52.0 * s
			draw_colored_polygon(PackedVector2Array([Vector2(-w, y), Vector2(0, y - h), Vector2(w, y)]), Color(0.08, 0.3, 0.2))
			draw_colored_polygon(PackedVector2Array([Vector2(-w * 0.15, y), Vector2(0, y - h), Vector2(w, y)]), Color(0.06, 0.24, 0.16))
			# snow on each layer
			draw_colored_polygon(PackedVector2Array([Vector2(-w * 0.55, y - h * 0.4), Vector2(0, y - h - 2),
				Vector2(w * 0.55, y - h * 0.4), Vector2(w * 0.2, y - h * 0.48), Vector2(-w * 0.2, y - h * 0.38)]),
				Color(0.94, 0.97, 1.0, snow_left))
			draw_colored_polygon(PackedVector2Array([Vector2(-w - 2, y + 2), Vector2(-w * 0.4, y - 8 * s),
				Vector2(0, y + 1), Vector2(w * 0.5, y - 7 * s), Vector2(w + 2, y + 2)]), Color(0.92, 0.96, 1.0, snow_left))


## A frozen pond. A click cracks the ice from where you hit it, with a splash.
class Pond:
	extends ThemeBoard.Prop
	const SIZE := Vector2(330, 130)
	var rect: ColorRect
	var crack := 0.0
	var splash: GPUParticles2D

	func _init(pos: Vector2) -> void:
		position = pos

	func contains(p: Vector2) -> bool:
		var half := (art_size if art != null else SIZE) / 2
		var d := (p - position) / (half * scale)
		return d.length() < 0.8

	func _ready() -> void:
		splash = ThemeBoard.Fx.burst(self, 50, Vector2(80, 220), 500.0, Color(0.8, 0.92, 1.0, 0.95), 0.25)
		if art != null:
			return
		rect = ColorRect.new()
		rect.size = SIZE
		rect.position = -SIZE / 2
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/frozen_pond.gdshader")
		rect.material = mat
		add_child(rect)
		move_child(splash, -1)

	func poke(at: Vector2) -> void:
		var local := (at - position) / scale
		if rect != null:
			rect.material.set_shader_parameter("hit", (local + SIZE / 2) / SIZE)
		crack = 0.01
		splash.position = local
		splash.restart()
		splash.emitting = true

	func _process(delta: float) -> void:
		super(delta)
		if crack > 0.0:
			crack = minf(1.0, crack + delta * 1.8)
			if rect != null:
				rect.material.set_shader_parameter("crack", crack)

	func _draw() -> void:
		if art != null:
			# the ice shudders when hit
			var wob := sin(crack * 40.0) * 3.0 * (1.0 - crack) if crack > 0.0 else 0.0
			draw_art(Vector2(wob, 0))


## A snowman. A click makes him hop and flip his hat.
class Snowman:
	extends ThemeBoard.Prop
	var hop := 0.0
	var puff: GPUParticles2D
	var hat: Texture2D      # a separate painted hat: it hops and flips on a click
	var hat_size := Vector2.ZERO
	var hat_at := Vector2.ZERO

	func _init(pos: Vector2) -> void:
		position = pos
		radius = 70.0

	func _ready() -> void:
		puff = ThemeBoard.Fx.burst(self, 30, Vector2(40, 120), 260.0, Color(1, 1, 1, 0.95), 0.3)
		puff.position = Vector2(0, 50)

	func poke(_at: Vector2) -> void:
		hop = 1.0
		if art != null:
			puff.restart()
			puff.emitting = true

	func _process(delta: float) -> void:
		super(delta)
		hop = maxf(0.0, hop - delta * (0.9 if art != null else 1.4))

	func _draw() -> void:
		var up := -sin(hop * PI) * 40.0
		var squash := 1.0 + 0.12 * sin(hop * PI * 2.0)
		if art != null:
			# a painted snowman rocks on its base and wobbles, rather than jumping
			var bottom := art_offset + Vector2(0, art_size.y / 2)
			var rock := sin(hop * PI * 5.0) * 0.16 * hop
			var wob := 1.0 + 0.06 * sin(hop * PI * 6.0) * hop
			var body := Transform2D(rock, Vector2(1.0 / wob, wob), 0.0, bottom)
			draw_set_transform_matrix(body)
			draw_texture_rect(art, Rect2(Vector2(-art_size.x / 2, -art_size.y), art_size), false)
			if hat != null:
				# the hat leaps off the head, turns a full somersault and lands again
				var t := 1.0 - hop if hop > 0.0 else 0.0  # 0 -> 1 through the jump
				var lift := sin(t * PI) * 52.0
				var spin := t * TAU
				draw_set_transform_matrix(Transform2D(rock + spin, body * hat_at + Vector2(0, -lift)))
				draw_texture_rect(hat, Rect2(Vector2(-hat_size.x / 2, -hat_size.y * 0.85), hat_size), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			return
		draw_colored_polygon(Cottage._ellipse(Vector2(6, 60), Vector2(48 - up * 0.3, 11)), Color(0.35, 0.45, 0.65, 0.35))
		var body := Color(0.95, 0.97, 1.0)
		var shade := Color(0.78, 0.85, 0.95)
		var y := up
		draw_circle(Vector2(0, 28 + y), 36, shade)
		draw_circle(Vector2(-4, 24 + y), 33, body)
		draw_circle(Vector2(0, -22 * squash + y), 26, shade)
		draw_circle(Vector2(-3, -25 * squash + y), 24, body)
		var hy := -62.0 * squash + y
		draw_circle(Vector2(0, hy), 19, shade)
		draw_circle(Vector2(-2, hy - 2), 18, body)
		# scarf
		draw_rect(Rect2(-20, hy + 14, 40, 9), Color(0.8, 0.15, 0.15))
		draw_rect(Rect2(8, hy + 18, 9, 24), Color(0.75, 0.12, 0.12))
		# face
		draw_circle(Vector2(-7, hy - 5), 2.6, Color(0.1, 0.1, 0.12))
		draw_circle(Vector2(6, hy - 5), 2.6, Color(0.1, 0.1, 0.12))
		draw_colored_polygon(PackedVector2Array([Vector2(-1, hy), Vector2(-1, hy + 5), Vector2(18, hy + 3)]), Color(1.0, 0.5, 0.1))
		for i in 3:
			draw_circle(Vector2(0, -20 * squash + y + i * 11 - 8), 2.6, Color(0.1, 0.1, 0.12))
		# arms
		draw_line(Vector2(-24, -24 + y), Vector2(-52, -44 + y), Color(0.35, 0.22, 0.12), 3.0, true)
		draw_line(Vector2(24, -24 + y), Vector2(54, -40 + y + sin(_t * 3.0) * 6.0), Color(0.35, 0.22, 0.12), 3.0, true)
		# hat (flips during a hop)
		var hat_y := hy - 16 - sin(hop * PI) * 22.0
		draw_set_transform(Vector2(0, hat_y), hop * TAU, Vector2.ONE)
		draw_rect(Rect2(-18, -4, 36, 6), Color(0.12, 0.12, 0.15))
		draw_rect(Rect2(-12, -26, 24, 24), Color(0.12, 0.12, 0.15))
		draw_rect(Rect2(-12, -10, 24, 4), Color(0.7, 0.15, 0.15))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
