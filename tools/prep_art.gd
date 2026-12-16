extends SceneTree
## Prepares generated art for the game: cuts the background away, trims and
## scales the picture, and saves a PNG with transparency.
##
## godot --headless --path . -s res://tools/prep_art.gd -- <in> <out.png> <mode> [options]
## Modes:
##   flood  <tol> <max_px> [bg_tol]        remove a background that touches the
##          borders (region growing from the edges; good for flat backdrops).
##          bg_tol also requires every removed pixel to be that close to the
##          corner colour (stops leaks into light objects on a white backdrop)
##   ellipse <cx> <cy> <rx> <ry> <feather> <max_px>   keep a soft ellipse (UV
##          units 0..1; good for objects standing on snow like the board's)
##   card   <w> <h> <radius>                resize to a card and round the corners
##   cover  <w> <h>                        resize to cover w x h and crop (backgrounds)

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var img := Image.load_from_file(a[0])
	img.convert(Image.FORMAT_RGBA8)
	match a[2]:
		"flood":
			_flood(img, float(a[3]), float(a[5]) if a.size() > 5 else 99.0)
			img = _trim(img)
			_fit(img, int(a[4]))
		"ellipse":
			_ellipse(img, Vector2(float(a[3]), float(a[4])), Vector2(float(a[5]), float(a[6])), float(a[7]))
			img = _trim(img)
			_fit(img, int(a[8]))
		"card":
			img.resize(int(a[3]), int(a[4]), Image.INTERPOLATE_LANCZOS)
			_round_corners(img, float(a[5]))
		"cover":
			var w := int(a[3])
			var h := int(a[4])
			var s := maxf(float(w) / img.get_width(), float(h) / img.get_height())
			img.resize(int(ceil(img.get_width() * s)), int(ceil(img.get_height() * s)), Image.INTERPOLATE_LANCZOS)
			img = img.get_region(Rect2i((img.get_width() - w) / 2, (img.get_height() - h) / 2, w, h))
	img.save_png(a[1])
	print("saved ", a[1], " ", img.get_size())
	quit()


## Grows a region from every border pixel into neighbours of a similar colour,
## keeps only the largest object left (drops stray bits), then clears the rest
## with a soft 2-pixel edge.
func _flood(img: Image, tol: float, bg_tol: float) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var key := (img.get_pixel(0, 0) + img.get_pixel(w - 1, 0) + img.get_pixel(0, h - 1) + img.get_pixel(w - 1, h - 1)) / 4.0
	var bg := PackedByteArray()
	bg.resize(w * h)
	var stack := PackedInt32Array()
	for x in w:
		stack.append(x)
		stack.append((h - 1) * w + x)
	for y in h:
		stack.append(y * w)
		stack.append(y * w + w - 1)
	for i in stack:
		bg[i] = 1
	while stack.size() > 0:
		var i := stack[stack.size() - 1]
		stack.remove_at(stack.size() - 1)
		var c := img.get_pixel(i % w, i / w)
		for d in [-1, 1, -w, w]:
			var j: int = i + d
			if j < 0 or j >= w * h or bg[j] == 1:
				continue
			if (d == -1 or d == 1) and j / w != i / w:
				continue
			var cj := img.get_pixel(j % w, j / w)
			if absf(cj.r - c.r) + absf(cj.g - c.g) + absf(cj.b - c.b) < tol 					and absf(cj.r - key.r) + absf(cj.g - key.g) + absf(cj.b - key.b) < bg_tol:
				bg[j] = 1
				stack.append(j)
	_keep_largest(bg, w, h)
	for y in h:
		for x in w:
			var i := y * w + x
			if bg[i] == 1:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				var near := 0
				for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, -2), Vector2i(0, 2)]:
					var q: Vector2i = Vector2i(x, y) + d
					if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and bg[q.y * w + q.x] == 1:
						near += 1
				if near > 0:
					var c := img.get_pixel(x, y)
					c.a = 1.0 - near / 8.0 * 0.9
					img.set_pixel(x, y, c)


## Marks every foreground blob except the biggest one as background.
func _keep_largest(bg: PackedByteArray, w: int, h: int) -> void:
	var label := PackedInt32Array()
	label.resize(w * h)
	var sizes := [0]
	for start in w * h:
		if bg[start] == 1 or label[start] != 0:
			continue
		var id := sizes.size()
		var count := 0
		var stack := PackedInt32Array([start])
		label[start] = id
		while stack.size() > 0:
			var i := stack[stack.size() - 1]
			stack.remove_at(stack.size() - 1)
			count += 1
			for d in [-1, 1, -w, w]:
				var j: int = i + d
				if j < 0 or j >= w * h or bg[j] == 1 or label[j] != 0:
					continue
				if (d == -1 or d == 1) and j / w != i / w:
					continue
				label[j] = id
				stack.append(j)
		sizes.append(count)
	var best := 1
	for k in range(1, sizes.size()):
		if sizes[k] > sizes[best]:
			best = k
	for i in w * h:
		if bg[i] == 0 and label[i] != best:
			bg[i] = 1


func _ellipse(img: Image, c: Vector2, r: Vector2, feather: float) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			var d := ((Vector2(x + 0.5, y + 0.5) / Vector2(w, h)) - c) / r
			var k := 1.0 - smoothstep(1.0 - feather, 1.0, d.length())
			var col := img.get_pixel(x, y)
			col.a *= k
			img.set_pixel(x, y, col)


func _round_corners(img: Image, radius: float) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var half := Vector2(w, h) / 2.0
	for y in h:
		for x in w:
			var p := (Vector2(x + 0.5, y + 0.5) - half).abs()
			var q := p - (half - Vector2(radius, radius))
			var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - radius
			var col := img.get_pixel(x, y)
			col.a *= clampf(0.5 - d, 0.0, 1.0)
			img.set_pixel(x, y, col)


func _trim(img: Image) -> Image:
	var used := img.get_used_rect()
	return img.get_region(used) if used.size.x > 0 else img


func _fit(img: Image, max_px: int) -> void:
	var s := float(max_px) / maxf(img.get_width(), img.get_height())
	if s < 1.0:
		img.resize(int(img.get_width() * s), int(img.get_height() * s), Image.INTERPOLATE_LANCZOS)
