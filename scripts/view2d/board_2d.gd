class_name Board2D
extends Node2D
## The game table seen from above: a floor, a chunky stone-and-wood frame
## with metal bevels and gems, and a playing field with a central emblem.
## Original art drawn in code; colours come from a BoardSkin. A skin with a
## scene (Winter, Midsummer) shows an animated ThemeBoard instead of the drawn table.

const BOARD := Rect2(100, 20, 1400, 860)
const CENTER := Vector2(800, 470)

var skin := BoardSkin.new()
var extent := Rect2(-600, -400, 2800, 1700):  # area to cover with the floor
	set = set_extent
var scene: Node2D  # the animated board, when the skin has one
var _wood: ImageTexture
var _stone: ImageTexture
var _leather: ImageTexture
var _vignette: GradientTexture2D


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_wood = _grain_texture()
	_stone = Ornament.noise_texture(Vector2i(256, 256), 0.035, 7, 5)
	_leather = Ornament.noise_texture(Vector2i(256, 256), 0.02, 21, 3)
	_vignette = GradientTexture2D.new()
	_vignette.fill = GradientTexture2D.FILL_RADIAL
	_vignette.fill_from = Vector2(0.5, 0.5)
	_vignette.fill_to = Vector2(1.0, 0.5)
	_vignette.width = 256
	_vignette.height = 256
	_apply_vignette()


func set_skin(s: BoardSkin) -> void:
	skin = s
	if scene != null and scene.get_meta("kind", "") != s.scene:
		remove_child(scene)  # at once, so its glow does not linger next to the new one
		scene.queue_free()
		scene = null
	if scene == null and s.scene != "":
		scene = MidsummerBoard.new() if s.scene == "midsummer" else WinterBoard.new()
		scene.set_meta("kind", s.scene)
		scene.extent = extent
		add_child(scene)
	if is_inside_tree():
		get_viewport().use_hdr_2d = scene != null  # HDR glow only for animated boards
	if _vignette:
		_apply_vignette()
	queue_redraw()


func set_extent(r: Rect2) -> void:
	extent = r
	if scene != null:
		scene.extent = r
	queue_redraw()


func _apply_vignette() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.0))
	g.set_color(1, skin.field_edge)
	g.add_point(0.55, Color(0, 0, 0, 0.0))
	_vignette.gradient = g


## Stretched noise reads as wood grain.
func _grain_texture() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 3
	n.frequency = 0.05
	n.fractal_octaves = 4
	var img := n.get_seamless_image(512, 64)
	img.resize(512, 512)
	img.convert(Image.FORMAT_RGBA8)
	return ImageTexture.create_from_image(img)


func _draw() -> void:
	if scene != null:
		return
	_draw_floor()
	var b := BOARD
	var sh := StyleBoxFlat.new()
	sh.bg_color = Color(0, 0, 0, 0)
	sh.set_corner_radius_all(60)
	sh.shadow_color = Color(0, 0, 0, 0.6)
	sh.shadow_size = 40
	sh.shadow_offset = Vector2(0, 14)
	draw_style_box(sh, b)

	# stone outer frame
	_layered(b, 56, _stone, skin.stone, 0.45)
	Ornament.draw_bevel(self, b, 56, skin.metal, 6)
	# carved wood ring
	var wood_r := b.grow(-30)
	Ornament.draw_textured_rounded(self, wood_r, 34, _wood, skin.wood, 512.0)
	Ornament.draw_bevel(self, wood_r, 34, skin.metal, 5)
	# playing field: flat colour with a soft texture on top
	var field := b.grow(-52)
	_layered(field, 22, _leather, skin.field, 0.22)
	draw_texture_rect(_vignette, field, false)
	Ornament.draw_bevel(self, field, 22, skin.metal.darkened(0.25), 3)
	_stitches(field.grow(-14), 14)

	# central emblem and trick ring
	draw_circle(CENTER, 190, skin.ring_fill)
	draw_arc(CENTER, 190, 0, TAU, 96, skin.ring, 4, true)
	draw_arc(CENTER, 180, 0, TAU, 96, Color(skin.ring, skin.ring.a * 0.45), 2, true)
	match skin.emblem_style:
		"sun":
			_sun(CENTER, 120, skin.emblem)
		"oak":
			_oak_wreath(CENTER, 150, skin.emblem)
			Ornament.draw_auseklis(self, CENTER, 80, skin.emblem, 5)
		_:
			Ornament.draw_auseklis(self, CENTER, 120, skin.emblem, 6)

	# rivets along the frame and gems at the corners
	var rv := b.grow(-15)
	var x := rv.position.x + 90
	while x < rv.end.x - 80:
		_rivet(Vector2(x, rv.position.y))
		_rivet(Vector2(x, rv.end.y))
		x += 120
	var y := rv.position.y + 110
	while y < rv.end.y - 100:
		_rivet(Vector2(rv.position.x, y))
		_rivet(Vector2(rv.end.x, y))
		y += 120
	for p in [b.position + Vector2(34, 34), Vector2(b.end.x - 34, b.position.y + 34),
			Vector2(b.position.x + 34, b.end.y - 34), b.end - Vector2(34, 34)]:
		Ornament.draw_gem(self, p, 22, skin.corner_gem)
	Ornament.draw_gem(self, Vector2(b.position.x + 15, b.get_center().y), 16, skin.side_gem)
	Ornament.draw_gem(self, Vector2(b.end.x - 15, b.get_center().y), 16, skin.side_gem)


## Flat base colour, then the texture multiplied on top at low strength.
func _layered(r: Rect2, radius: float, tex: Texture2D, col: Color, strength: float) -> void:
	draw_colored_polygon(Ornament.rounded_rect_points(r, radius), col)
	Ornament.draw_textured_rounded(self, r, radius, tex, Color(col.darkened(0.35), strength))


func _draw_floor() -> void:
	var e := extent
	draw_texture_rect(_wood, e, true, skin.floor_tint)
	var y := e.position.y
	var i := 0
	while y < e.end.y:
		var shade := 0.06 * sin(i * 2.7)
		draw_rect(Rect2(e.position.x, y, e.size.x, 96), Color(shade, shade * 0.6, 0, 0.12) if shade > 0 else Color(0, 0, 0, -shade * 1.5))
		draw_line(Vector2(e.position.x, y), Vector2(e.end.x, y), Color(0.03, 0.02, 0.01, 0.8), 3)
		y += 96
		i += 1


func _rivet(p: Vector2) -> void:
	draw_circle(p, 6, Color(0.1, 0.06, 0.03))
	draw_circle(p, 4.5, skin.metal.darkened(0.08))
	draw_circle(p + Vector2(-1.2, -1.2), 1.8, skin.metal.lightened(0.6))


func _stitches(r: Rect2, radius: float) -> void:
	var pts := Ornament.rounded_rect_points(r, radius, 6)
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var seg := b - a
		var n := int(seg.length() / 18.0)
		for k in n:
			var p0 := a + seg * (float(k) / maxf(1, n))
			draw_line(p0, p0 + seg.normalized() * 9.0, skin.stitch, 2.0, true)


func _sun(c: Vector2, r: float, col: Color) -> void:
	draw_arc(c, r * 0.45, 0, TAU, 64, col, 6, true)
	for i in 16:
		var a := TAU * i / 16
		var d := Vector2(cos(a), sin(a))
		draw_line(c + d * r * 0.58, c + d * (r if i % 2 == 0 else r * 0.8), col, 5, true)


## A ring of simple oak leaves, as worn at Jāņi (Midsummer).
func _oak_wreath(c: Vector2, r: float, col: Color) -> void:
	for i in 18:
		var a := TAU * i / 18
		var p := c + Vector2(cos(a), sin(a)) * r
		var tangent := Vector2(-sin(a), cos(a))
		var normal := Vector2(cos(a), sin(a))
		var leaf := PackedVector2Array()
		for k in 9:
			var t := float(k) / 8.0
			var w := sin(t * PI) * (12.0 + 4.0 * sin(t * PI * 4.0))
			leaf.append(p + tangent * (t - 0.5) * 44.0 + normal * w)
		for k in range(7, 0, -1):
			var t := float(k) / 8.0
			var w := sin(t * PI) * (12.0 + 4.0 * sin(t * PI * 4.0))
			leaf.append(p + tangent * (t - 0.5) * 44.0 - normal * w)
		draw_colored_polygon(leaf, col)
