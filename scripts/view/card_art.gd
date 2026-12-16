class_name CardArt
extends Node
## Renders card face and back textures for a CardSkin by drawing each card
## with 2D primitives in a SubViewport. Re-run generate() to switch skins;
## faces and the back may come from different skins.
##
## Face layout: a left "index column" (big rank, suit, and a gold star on
## trumps) that stays visible in a fanned hand, and a decorated panel on the
## right with the classic pip layout or a crowned court letter.

const TEX := Vector2i(300, 424)

static var faces := {}  # card id -> Texture2D
static var back_tex: Texture2D
static var skin: CardSkin       # faces
static var back_skin: CardSkin  # the back
# Fonts must outlive the render: their glyph atlases are used when the viewport draws.
static var rank_font: SystemFont
static var suit_font: SystemFont
static var back_art: Texture2D  # a painted back, kept alive like the fonts


static func is_ready() -> bool:
	return faces.size() == 26 and back_tex != null


func generate(p_skin: CardSkin = null, p_back: CardSkin = null) -> void:
	if p_skin == null:
		p_skin = CardSkin.new()
	if p_back == null:
		p_back = p_skin
	if is_ready() and skin != null and skin.id == p_skin.id and back_skin != null and back_skin.id == p_back.id:
		return
	skin = p_skin
	back_skin = p_back
	if rank_font == null:
		rank_font = SystemFont.new()
		rank_font.font_names = PackedStringArray(["Cambria", "DejaVu Serif", "Noto Serif", "Segoe UI", "Arial"])
		rank_font.font_weight = 800
		suit_font = SystemFont.new()
		suit_font.font_names = PackedStringArray(["Segoe UI Symbol", "DejaVu Sans", "Noto Sans Symbols2", "Arial"])
	back_art = null
	if back_skin.back_image != "" and ResourceLoader.exists(back_skin.back_image):
		back_art = load(back_skin.back_image)
	var jobs := []
	var ids := Cards.full_deck()
	ids.append(-1)  # card back
	for c in ids:
		var vp := SubViewport.new()
		vp.size = TEX
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var face := FaceDraw.new()
		face.card = c
		face.skin = back_skin if c < 0 else skin
		face.size = Vector2(TEX)
		vp.add_child(face)
		add_child(vp)
		jobs.append([c, vp])
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for job in jobs:
		var vp: SubViewport = job[1]
		var img := vp.get_texture().get_image()
		img.generate_mipmaps()
		var tex := ImageTexture.create_from_image(img)
		if job[0] < 0:
			back_tex = tex
		else:
			faces[job[0]] = tex
		vp.queue_free()


class FaceDraw:
	extends Control

	var card := 0
	var skin: CardSkin

	# -------------------------------------------------------------- shared

	func _rounded_gradient(r: Rect2, radius: float, top: Color, bottom: Color) -> void:
		var pts := Ornament.rounded_rect_points(r, radius)
		var cols := PackedColorArray()
		for p in pts:
			cols.append(top.lerp(bottom, (p.y - r.position.y) / r.size.y))
		draw_polygon(pts, cols)

	func _frame(r: Rect2, radius: int, col: Color, width: int) -> void:
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_corner_radius_all(radius)
		sb.set_border_width_all(width)
		sb.border_color = col
		sb.anti_aliasing = true
		draw_style_box(sb, r)

	## A metal band: light at the top, dark at the bottom, a bright outer rim,
	## an engraved middle line and a stud at each corner. The caller fills the
	## inside (r grown by -width) afterwards.
	func _metal(r: Rect2, radius: float, width: float, col: Color, stud: Color) -> void:
		_rounded_gradient(r, radius, col.lightened(0.4), col.darkened(0.45))
		var outer := Ornament.rounded_rect_points(r.grow(-1.5), radius - 1.5)
		outer.append(outer[0])
		draw_polyline(outer, Color(col.lightened(0.65), 0.85), 2.0, true)
		var mid_r := r.grow(-width * 0.5)
		var mid := Ornament.rounded_rect_points(mid_r, radius - width * 0.5)
		mid.append(mid[0])
		draw_polyline(mid, Color(col.darkened(0.55), 0.4), 1.5, true)
		var k := (radius - width * 0.5) * 0.3
		for p in [mid_r.position + Vector2(k, k), Vector2(mid_r.end.x - k, mid_r.position.y + k),
				Vector2(mid_r.position.x + k, mid_r.end.y - k), mid_r.end - Vector2(k, k)]:
			draw_circle(p, width * 0.42, col.darkened(0.6))
			draw_circle(p, width * 0.34, stud)
			draw_circle(p + Vector2(-1.5, -1.5), width * 0.13, Color(1, 1, 1, 0.75))

	## The edge where the frame meets the inside: a dark groove and a thin light lip.
	func _inner_edge(r: Rect2, radius: float, col: Color) -> void:
		var lip := Ornament.rounded_rect_points(r.grow(1.5), radius + 1.5)
		lip.append(lip[0])
		draw_polyline(lip, Color(col.lightened(0.55), 0.7), 1.5, true)
		var groove := Ornament.rounded_rect_points(r, radius)
		groove.append(groove[0])
		draw_polyline(groove, col.darkened(0.7), 3.0, true)

	func _text(font: Font, pos: Vector2, txt: String, width: float, fsize: int, col: Color) -> void:
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, width, fsize, col)

	# -------------------------------------------------------------- face

	func _draw() -> void:
		if card < 0:
			_draw_back()
			return
		var w := size.x
		var h := size.y
		var full := Rect2(Vector2.ZERO, size)
		var trump := Cards.is_trump(card)
		var ink := skin.ink_red if Cards.is_red(card) else skin.ink_black
		var rank := Cards.rank_of(card)
		var rank_txt: String = Cards.RANK_LABELS[rank]
		var suit_txt: String = Cards.SUIT_SYMBOLS[Cards.suit_of(card)]
		var rf := CardArt.rank_font
		var sf := CardArt.suit_font

		# a thick bevelled metal frame (gold with gems on trumps) around the paper
		var fw := 18.0 if trump else 15.0
		var fcol := skin.trump_frame if trump else skin.frame
		_metal(full, 26, fw, fcol, skin.gem if trump else fcol.lightened(0.3))
		var paper := full.grow(-fw)
		_rounded_gradient(paper, 14, skin.paper_top, skin.paper_bottom)
		_inner_edge(paper, 14, fcol)

		# index column
		var rank_size := 118 if rank_txt.length() == 1 else 92
		_text(rf, Vector2(6, 122), rank_txt, 122, rank_size, ink)
		_text(sf, Vector2(6, 226), suit_txt, 122, 100, ink)
		if trump:
			_text(sf, Vector2(6, 318), "★", 122, 64, skin.trump_frame)

		# decorated panel
		var panel := Rect2(128, 34, w - 128 - 30, h - 68)
		var pts := Ornament.rounded_rect_points(panel, 14)
		draw_colored_polygon(pts, skin.panel_tint)
		_frame(panel, 14, Color(ink, 0.35), 2)
		_frame(panel.grow(-6), 10, Color(ink, 0.15), 1)
		for cpos in [panel.position + Vector2(10, 10), Vector2(panel.end.x - 10, panel.position.y + 10),
				Vector2(panel.position.x + 10, panel.end.y - 10), panel.end - Vector2(10, 10)]:
			_diamond(cpos, 5, Color(ink, 0.45))

		var c := panel.get_center()
		if rank == Cards.KING or rank == Cards.QUEEN or rank == Cards.JACK:
			_court(panel, rank, rank_txt, suit_txt, ink)
		elif rank == Cards.ACE:
			draw_circle(c, 58, Color(ink, 0.07))
			draw_arc(c, 58, 0, TAU, 48, Color(ink, 0.35), 2, true)
			_text(sf, c + Vector2(-70, 52), suit_txt, 140, 150, ink)
		else:
			_pips(panel, rank, suit_txt, ink)

	func _diamond(c: Vector2, r: float, col: Color) -> void:
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), col)

	func _pips(panel: Rect2, rank: int, suit_txt: String, ink: Color) -> void:
		var n: int = {Cards.SEVEN: 7, Cards.EIGHT: 8, Cards.NINE: 9, Cards.TEN: 10}[rank]
		var per_col := n / 2
		var top := panel.position.y + 52
		var bottom := panel.end.y - 52
		var cx := panel.get_center().x
		var positions := []
		for col in 2:
			for i in per_col:
				var y := top + (bottom - top) * (float(i) / maxf(1.0, per_col - 1))
				positions.append(Vector2(cx + (-30 if col == 0 else 30), y))
		if n % 2 == 1:
			positions.append(Vector2(cx, (top + bottom) / 2.0))
		for p in positions:
			var flip: bool = p.y > (top + bottom) / 2.0 + 1.0
			if flip:
				draw_set_transform(p, PI, Vector2.ONE)
				_text(CardArt.suit_font, Vector2(-30, 18), suit_txt, 60, 50, ink)
			else:
				draw_set_transform(p, 0.0, Vector2.ONE)
				_text(CardArt.suit_font, Vector2(-30, 18), suit_txt, 60, 50, ink)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _court(panel: Rect2, rank: int, rank_txt: String, suit_txt: String, ink: Color) -> void:
		var c := panel.get_center()
		var gold := Color(0.85, 0.62, 0.12)
		# crown (king, queen) or plume ornament (jack)
		var cy := panel.position.y + 78
		if rank == Cards.JACK:
			Ornament.draw_auseklis(self, Vector2(c.x, cy), 28, gold, 3)
		else:
			var pts := PackedVector2Array([
				Vector2(c.x - 40, cy + 22), Vector2(c.x - 44, cy - 16), Vector2(c.x - 20, cy + 2),
				Vector2(c.x, cy - 26), Vector2(c.x + 20, cy + 2), Vector2(c.x + 44, cy - 16),
				Vector2(c.x + 40, cy + 22)])
			draw_colored_polygon(pts, gold)
			draw_polyline(pts + PackedVector2Array([pts[0]]), gold.darkened(0.4), 2, true)
			for p in [pts[1], pts[3], pts[5]]:
				draw_circle(p, 5 if rank == Cards.KING else 7, Color(0.75, 0.1, 0.15) if rank == Cards.KING else Color(0.95, 0.95, 1))
		_text(CardArt.rank_font, Vector2(panel.position.x, c.y + 62), rank_txt, panel.size.x, 150, ink)
		_text(CardArt.suit_font, Vector2(panel.position.x, panel.end.y - 26), suit_txt, panel.size.x, 52, ink)

	# -------------------------------------------------------------- back

	func _draw_back() -> void:
		var w := size.x
		var h := size.y
		var full := Rect2(Vector2.ZERO, size)
		if CardArt.back_art != null:
			# painted back: the Auseklis goes into its empty medallion
			draw_texture_rect(CardArt.back_art, full, false)
			Ornament.draw_auseklis(self, Vector2(w / 2, h / 2), 30, skin.back_emblem, 4)
			return
		var fw := 16.0
		_metal(full, 26, fw, skin.back_frame, skin.back_emblem)
		var field := full.grow(-fw)
		_rounded_gradient(field, 14, skin.back_top, skin.back_bottom)
		var inner := field.grow(-6)
		match skin.back_style:
			"linen":
				_linen_pattern(inner)
			"sun":
				_sun_pattern(inner)
			"ember":
				_ember_pattern(inner)
			_:
				_lattice_pattern(inner)
		_inner_edge(field, 14, skin.back_frame)
		_frame(inner, 10, Color(skin.back_frame, 0.5), 1)
		var c := Vector2(w / 2, h / 2)
		if skin.back_style == "sun":
			return
		draw_circle(c, 66, skin.back_bottom.darkened(0.15) if skin.back_style != "linen" else skin.back_top)
		draw_arc(c, 66, 0, TAU, 64, skin.back_frame, 4, true)
		draw_arc(c, 58, 0, TAU, 64, Color(skin.back_frame, 0.5), 1.5, true)
		Ornament.draw_auseklis(self, c, 44, skin.back_emblem, 4)

	func _lattice_pattern(r: Rect2) -> void:
		var step := 30.0
		var y := r.position.y + step / 2
		var row := 0
		while y < r.end.y:
			var x := r.position.x + step / 2 + (step / 2 if row % 2 == 1 else 0.0)
			while x < r.end.x - 6:
				var d := 9.0
				draw_polyline(PackedVector2Array([Vector2(x, y - d), Vector2(x + d, y), Vector2(x, y + d), Vector2(x - d, y), Vector2(x, y - d)]), skin.back_pattern, 2, true)
				x += step
			y += step / 2
			row += 1

	## Dark, smoky stone; the fire veins are added live by the card_back_fire shader.
	func _ember_pattern(r: Rect2) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in 40:
			var p := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
			draw_circle(p, rng.randf_range(10, 40), Color(0, 0, 0, 0.12))
		for i in 30:
			var p := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
			draw_circle(p, rng.randf_range(4, 16), Color(skin.back_pattern, 0.08))

	## Rows of red woven-belt motifs on white linen.
	func _linen_pattern(r: Rect2) -> void:
		var band_h := 34.0
		var y := r.position.y + 12
		var k := 0
		while y + band_h < r.end.y - 6:
			if k % 2 == 0:
				draw_rect(Rect2(r.position.x + 6, y, r.size.x - 12, 3), skin.back_pattern)
				draw_rect(Rect2(r.position.x + 6, y + band_h - 3, r.size.x - 12, 3), skin.back_pattern)
				var x := r.position.x + 20
				while x < r.end.x - 14:
					var cy := y + band_h / 2
					draw_colored_polygon(PackedVector2Array([Vector2(x, cy - 10), Vector2(x + 10, cy), Vector2(x, cy + 10), Vector2(x - 10, cy)]), skin.back_pattern)
					draw_colored_polygon(PackedVector2Array([Vector2(x, cy - 4), Vector2(x + 4, cy), Vector2(x, cy + 4), Vector2(x - 4, cy)]), skin.back_top)
					x += 26
			y += band_h + 4
			k += 1

	## Latvian sun sign: a disc with rays, on amber.
	func _sun_pattern(r: Rect2) -> void:
		var c := r.get_center()
		for i in 36:
			var a := TAU * i / 36
			var d := Vector2(cos(a), sin(a))
			draw_line(c + d * 40, c + d * 260, skin.back_pattern, 3 if i % 2 == 0 else 1.5, true)
		draw_circle(c, 62, skin.back_frame)
		draw_circle(c, 56, skin.back_emblem)
		draw_circle(c, 40, skin.back_top)
		for i in 12:
			var a := TAU * i / 12
			var d := Vector2(cos(a), sin(a))
			draw_line(c + d * 18, c + d * 34, skin.back_frame, 4, true)
		draw_circle(c, 14, skin.back_frame)
