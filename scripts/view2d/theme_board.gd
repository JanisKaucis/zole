class_name ThemeBoard
extends Node2D
## Base for the animated table themes (WinterBoard, MidsummerBoard): a ground
## shader with an oval playing field in the middle, ambient particles (snow,
## fireflies...), props around the edges that react to the mouse (click them),
## and HDR glow (whoever removes the board turns HDR off again). A theme overrides ground_shader(),
## default_props() and _build_ambient(). Everything is generated in code
## (programmer art showing the look, not final art).
## Dev arg: --poke-all pokes every prop once, for screenshots.

var extent := Rect2(0, 0, 1600, 900):  # area to cover with the ground
	set = set_extent
var field_center := Vector2(800, 470)
var field_radii := Vector2(580, 340)
var etching := true  # a faint ring and star on the playing field
var props := []
var ground: ColorRect     # the ground shader, or:
var ground_art: Sprite2D  # a painted background picture (background_art())
## Ambient particles: {p: GPUParticles2D, kind: "top" | "area", wind: float}.
var ambient := []
var _prop_list: Array


func _init(p_props: Array = []) -> void:
	_prop_list = p_props


# ------------------------------------------------------------------ for themes

func ground_shader() -> String:
	return ""


func default_props() -> Array:
	return []


## A painted background to use instead of the ground shader (null: none).
func background_art() -> Texture2D:
	return null


## Adds ambient particles; `front` is called after the props are added.
func _build_ambient(_front: bool) -> void:
	pass


func etching_color() -> Color:
	return Color(0.92, 0.97, 1.0, 0.22)


func add_ambient(p: GPUParticles2D, kind: String, wind: float) -> void:
	ambient.append({"p": p, "kind": kind, "wind": wind})


static func scaled(p: Node2D, s: float) -> Node2D:
	p.scale = Vector2(s, s)
	return p


# ------------------------------------------------------------------ common

func _ready() -> void:
	get_viewport().use_hdr_2d = true  # colours above 1.0, so bright parts glow
	_glow()
	var bg := background_art()
	if bg != null:
		ground_art = Sprite2D.new()
		ground_art.texture = bg
		add_child(ground_art)
	else:
		ground = ColorRect.new()
		ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = load(ground_shader())
		ground.material = mat
		add_child(ground)
	if etching:
		add_child(Etching.new(field_center, etching_color()))
	_build_ambient(false)
	if _prop_list.is_empty():
		_prop_list = default_props()
	for p in _prop_list:
		add_child(p)
		props.append(p)
	_build_ambient(true)
	set_extent(extent)
	if OS.get_cmdline_user_args().has("--poke-all"):
		await get_tree().create_timer(1.0).timeout
		for p in props:
			p.poke(p.position + Vector2(10, 0))


func set_extent(r: Rect2) -> void:
	extent = r
	if ground_art != null:
		# cover the whole area, centred
		var ts := ground_art.texture.get_size()
		var s := maxf(r.size.x / ts.x, r.size.y / ts.y)
		ground_art.position = r.get_center()
		ground_art.scale = Vector2(s, s)
	elif ground != null:
		ground.position = r.position
		ground.size = r.size
		var mat: ShaderMaterial = ground.material
		mat.set_shader_parameter("rect_size", r.size)
		mat.set_shader_parameter("origin", r.position)
		mat.set_shader_parameter("center", field_center)
		mat.set_shader_parameter("radii", field_radii)
	else:
		return
	for a in ambient:
		var p: GPUParticles2D = a["p"]
		var m: ParticleProcessMaterial = p.process_material
		if a["kind"] == "top":
			p.position = Vector2(r.get_center().x, r.position.y - 20)
			m.emission_box_extents = Vector3(r.size.x * 0.75, 10, 0)
		else:
			p.position = r.get_center()
			m.emission_box_extents = Vector3(r.size.x / 2, r.size.y / 2, 0)


func _process(_delta: float) -> void:
	var mouse := get_local_mouse_position()
	# the wind follows the mouse
	var wind := ((mouse.x - extent.position.x) / maxf(1.0, extent.size.x) - 0.5) * 120.0
	for a in ambient:
		var m: ParticleProcessMaterial = a["p"].process_material
		m.gravity = Vector3(wind * a["wind"], m.gravity.y, 0)
	# props light up under the mouse
	for p in props:
		p.modulate = Color(1.15, 1.15, 1.2) if p.contains(mouse) else Color.WHITE


## A click on a prop pokes it. The click is not consumed, so the game
## underneath still sees it.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var at := get_local_mouse_position()
		for p in props:
			if p.contains(at):
				p.poke(at)
				return


func _glow() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_strength = 1.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for lvl in 7:
		env.set_glow_level(lvl, lvl >= 1 and lvl <= 5)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


## A faint trick ring and Auseklis star on the playing field.
class Etching:
	extends Node2D
	var center: Vector2
	var col: Color

	func _init(c: Vector2, p_col: Color) -> void:
		center = c
		col = p_col

	func _draw() -> void:
		draw_circle(center, 190, Color(col, col.a * 0.27))
		draw_arc(center, 190, 0, TAU, 96, col, 3, true)
		draw_arc(center, 181, 0, TAU, 96, Color(col, col.a * 0.45), 2, true)
		Ornament.draw_auseklis(self, center, 110, Color(col, col.a * 0.6), 5)


# ================================================================== effects toolkit

class Fx:
	## A soft round dot (or, `smooth`, a wide falloff for lights).
	static func dot(px: int, smooth: bool = false) -> GradientTexture2D:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		if not smooth:
			g.add_point(0.35, Color(1, 1, 1, 0.8))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = px
		t.height = px
		return t

	static func ramp(cols: Array) -> GradientTexture1D:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array()
		g.colors = PackedColorArray()
		for i in cols.size():
			g.add_point(float(i) / (cols.size() - 1), cols[i])
		var t := GradientTexture1D.new()
		t.gradient = g
		return t

	static func curve(points: Array) -> CurveTexture:
		var c := Curve.new()
		for p in points:
			c.add_point(p)
		var t := CurveTexture.new()
		t.curve = c
		return t

	static func additive() -> CanvasItemMaterial:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		return m

	static func material() -> ParticleProcessMaterial:
		var m := ParticleProcessMaterial.new()
		m.particle_flag_disable_z = true
		return m

	static func particles(parent: Node, amount: int, lifetime: float, mat: ParticleProcessMaterial, tex: Texture2D) -> GPUParticles2D:
		var p := GPUParticles2D.new()
		p.amount = amount
		p.lifetime = lifetime
		p.process_material = mat
		p.texture = tex
		p.visibility_rect = Rect2(-2000, -2000, 4000, 4000)
		parent.add_child(p)
		return p

	## Falling snow: flake `size` in pixels, `fall` speed range, `alpha` for depth.
	static func snow(parent: Node, amount: int, size: Vector2, fall: Vector2, alpha: float) -> GPUParticles2D:
		var m := material()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		m.emission_box_extents = Vector3(1200, 10, 0)
		m.direction = Vector3(0, 1, 0)
		m.spread = 15.0
		m.initial_velocity_min = fall.x
		m.initial_velocity_max = fall.y
		m.gravity = Vector3(0, 8, 0)
		m.scale_min = size.x / 32.0
		m.scale_max = size.y / 32.0
		m.color = Color(1, 1, 1, alpha)
		m.turbulence_enabled = true
		m.turbulence_noise_strength = 3.0
		m.turbulence_noise_scale = 4.0
		m.turbulence_influence_min = 0.05
		m.turbulence_influence_max = 0.12
		var p := particles(parent, amount, 900.0 / fall.x * 1.1, m, dot(32))
		p.position = Vector2(800, -20)
		p.preprocess = 20.0
		return p

	## A one-shot burst of snow / ice / water bits, started by restart().
	static func burst(parent: Node, amount: int, speed: Vector2, gravity: float, col: Color, size: float) -> GPUParticles2D:
		var m := material()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = 12.0
		m.direction = Vector3(0, -1, 0)
		m.spread = 70.0
		m.initial_velocity_min = speed.x
		m.initial_velocity_max = speed.y
		m.gravity = Vector3(0, gravity, 0)
		m.scale_min = size * 0.5
		m.scale_max = size
		m.color_ramp = ramp([col, Color(col.r, col.g, col.b, col.a * 0.8), Color(col.r, col.g, col.b, 0.0)])
		var p := particles(parent, amount, 1.2, m, dot(32))
		p.one_shot = true
		p.explosiveness = 0.9
		p.emitting = false
		return p

	## A flame made of soft tongues rising from a sphere. `cols` is the colour
	## over a tongue's life; `add` makes it add light (for a hot core).
	static func flame(parent: Node, amount: int, emit: float, speed: Vector2, life: float, size: float, cols: Array, add: bool) -> GPUParticles2D:
		var m := material()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = emit
		m.direction = Vector3(0, -1, 0)
		m.spread = 12.0
		m.initial_velocity_min = speed.x
		m.initial_velocity_max = speed.y
		m.gravity = Vector3(0, -40, 0)
		m.scale_min = size * 0.6
		m.scale_max = size
		m.scale_curve = curve([Vector2(0, 0.6), Vector2(0.3, 1.0), Vector2(1, 0.0)])
		m.color_ramp = ramp(cols)
		m.turbulence_enabled = true
		m.turbulence_noise_strength = 9.0
		m.turbulence_noise_scale = 1.8
		m.turbulence_influence_min = 0.05
		m.turbulence_influence_max = 0.15
		var p := particles(parent, amount, life, m, flame_tex())
		if add:
			p.material = additive()
		p.set_meta("base", [size, speed, emit])
		return p

	## Grows a flame made by flame(): k = 1 is normal, 3 is three times as big.
	static func scale_flame(p: GPUParticles2D, k: float) -> void:
		var base: Array = p.get_meta("base")
		var m: ParticleProcessMaterial = p.process_material
		m.scale_min = base[0] * 0.6 * k
		m.scale_max = base[0] * k
		m.initial_velocity_min = base[1].x * sqrt(k)
		m.initial_velocity_max = base[1].y * sqrt(k)
		m.emission_sphere_radius = base[2] * (1.0 + 0.5 * (k - 1.0))
		p.speed_scale = 1.0 + 0.4 * (k - 1.0)

	## A flame tongue: a soft teardrop, round at the bottom and pointed on top.
	static func flame_tex() -> ImageTexture:
		var w := 48
		var h := 96
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		for y in h:
			for x in w:
				var v := float(y) / h
				var half := 0.5 * pow(v, 0.7) * (1.0 - smoothstep(0.75, 1.0, v) * 0.6)
				var u := absf(x - w / 2.0 + 0.5) / (w / 2.0) * 0.5
				var a := 0.0
				if half > 0.0:
					a = clampf(1.0 - u / half, 0.0, 1.0)
				a = a * a * smoothstep(0.0, 0.3, v) * (1.0 - smoothstep(0.85, 1.0, v))
				img.set_pixel(x, y, Color(1, 1, 1, a))
		return ImageTexture.create_from_image(img)

	static func light(parent: Node, col: Color, tex_scale: float) -> PointLight2D:
		var l := PointLight2D.new()
		l.texture = dot(256, true)
		l.texture_scale = tex_scale
		l.color = col
		l.energy = 0.0
		parent.add_child(l)
		return l

	static func ellipse(c: Vector2, r: Vector2) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 24:
			var a := TAU * i / 24.0
			pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
		return pts


## Something on the board that reacts to the mouse.
class Prop:
	extends Node2D
	var radius := 60.0
	var _t := 0.0
	## A painted picture to draw instead of the code-drawn shape (see draw_art()).
	var art: Texture2D
	var art_size := Vector2.ZERO
	var art_offset := Vector2.ZERO

	## Gives the prop a picture, `size` in its own (unscaled) units.
	func dress(tex: Texture2D, size: Vector2, offset: Vector2 = Vector2.ZERO) -> Node2D:
		art = tex
		art_size = size
		art_offset = offset
		return self

	## Draws the picture; `shift` moves it, `stretch` squashes it from its bottom.
	func draw_art(shift: Vector2 = Vector2.ZERO, stretch: Vector2 = Vector2.ONE) -> void:
		var sz := art_size * stretch
		var bottom := art_offset + shift + Vector2(0, art_size.y / 2)
		draw_texture_rect(art, Rect2(bottom - Vector2(sz.x / 2, sz.y), sz), false)

	func contains(p: Vector2) -> bool:
		return p.distance_to(position) < radius * scale.x

	func poke(_at: Vector2) -> void:
		pass

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()
