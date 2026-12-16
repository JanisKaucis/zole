class_name Ornament
extends RefCounted
## Small drawing helpers shared by the 2D board, card backs and portraits.


## Closed outline of an n-pointed star (the 8-pointed Auseklis is a
## traditional Latvian symbol).
static func star_points(center: Vector2, r_out: float, r_in: float, n: int = 8, rot: float = -PI / 2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n * 2 + 1:
		var r := r_out if i % 2 == 0 else r_in
		var a := rot + PI * i / n
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	return pts


## Auseklis: two overlapping squares forming an eight-pointed star.
static func draw_auseklis(ci: CanvasItem, center: Vector2, r: float, col: Color, width: float) -> void:
	for k in 2:
		var pts := PackedVector2Array()
		for i in 5:
			var a := PI / 4 * k + PI / 2 * i
			pts.append(center + Vector2(cos(a), sin(a)) * r)
		ci.draw_polyline(pts, col, width, true)
	ci.draw_polyline(star_points(center, r * 0.72, r * 0.42), col, width * 0.7, true)


static func rounded_rect_points(r: Rect2, radius: float, seg: int = 10) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var centers := [
		Vector2(r.end.x - radius, r.position.y + radius),
		Vector2(r.end.x - radius, r.end.y - radius),
		Vector2(r.position.x + radius, r.end.y - radius),
		Vector2(r.position.x + radius, r.position.y + radius),
	]
	for c in 4:
		var start := -PI / 2 + PI / 2 * c
		for s in seg + 1:
			var a := start + PI / 2 * s / seg
			pts.append(centers[c] + Vector2(cos(a), sin(a)) * radius)
	return pts


## Draws a rounded rectangle filled with a (tiling) texture, tinted by col.
static func draw_textured_rounded(ci: CanvasItem, r: Rect2, radius: float, tex: Texture2D, col: Color, tile: float = 256.0) -> void:
	var pts := rounded_rect_points(r, radius)
	var uvs := PackedVector2Array()
	for p in pts:
		uvs.append((p - r.position) / tile)
	var cols := PackedColorArray()
	cols.resize(pts.size())
	cols.fill(col)
	ci.draw_polygon(pts, cols, uvs, tex)


static func noise_texture(size: Vector2i, freq: float, seed: int, octaves: int = 4) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = freq
	n.fractal_octaves = octaves
	var img := n.get_seamless_image(size.x, size.y)
	img.convert(Image.FORMAT_RGBA8)
	return ImageTexture.create_from_image(img)


## A simple bevelled border: dark outline, metal band, light highlight.
static func draw_bevel(ci: CanvasItem, r: Rect2, radius: float, metal: Color, width: float) -> void:
	_border(ci, r, radius, Color(0.08, 0.05, 0.03, 0.9), width + 4)
	_border(ci, r.grow(-2), radius - 2, metal, width)
	_border(ci, r.grow(-2), radius - 2, Color(1, 0.95, 0.75, 0.45), 1.5)
	_border(ci, r.grow(-width), radius - width, metal.darkened(0.45), 2)


static func _border(ci: CanvasItem, r: Rect2, radius: float, col: Color, width: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(int(maxf(radius, 0)))
	sb.set_border_width_all(int(width))
	sb.border_color = col
	sb.anti_aliasing = true
	ci.draw_style_box(sb, r)


static func draw_gem(ci: CanvasItem, c: Vector2, r: float, gem: Color) -> void:
	ci.draw_circle(c, r + 3, Color(0.08, 0.05, 0.03))
	ci.draw_circle(c, r, Color(0.85, 0.66, 0.28))
	ci.draw_circle(c, r * 0.78, Color(0.45, 0.3, 0.1))
	ci.draw_circle(c, r * 0.66, gem)
	ci.draw_circle(c + Vector2(-r * 0.2, -r * 0.22), r * 0.32, gem.lightened(0.35))
	ci.draw_circle(c + Vector2(-r * 0.26, -r * 0.3), r * 0.12, Color(1, 1, 1, 0.8))
