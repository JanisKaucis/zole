class_name RankBadge
extends Control
## A rank emblem: a shield in the rank's colour. Wood … Amber carry one to
## three chevrons (I-III); Master carries the Auseklis star, Grandmaster the
## star in a ring, Legend the star under a crown. Unranked: a grey "?".

var tier := RankSystem.UNRANKED
var inactive := false


func _init(p_size: float = 48.0) -> void:
	custom_minimum_size = Vector2(p_size, p_size)
	mouse_filter = Control.MOUSE_FILTER_PASS


func set_rank(v: Dictionary) -> void:
	tier = int(v.get("tier", RankSystem.UNRANKED))
	inactive = v.get("inactive", false)
	tooltip_text = RankSystem.text(v)
	queue_redraw()


func set_tier(t: int) -> void:
	tier = t
	inactive = false
	tooltip_text = RankSystem.name_of(t)
	queue_redraw()


func _draw() -> void:
	var r := minf(size.x, size.y) / 2.0
	draw(self, size / 2.0, r * 0.94, tier, inactive)


static func _shield(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var w := 0.8 * r
	pts.append(c + Vector2(-w, -0.78 * r))
	pts.append(c + Vector2(0, -0.92 * r))
	pts.append(c + Vector2(w, -0.78 * r))
	var a := c + Vector2(w, 0.05 * r)
	var ctrl := c + Vector2(w * 0.92, 0.7 * r)
	var tip := c + Vector2(0, r)
	for i in 9:
		var t := i / 8.0
		pts.append(a.lerp(ctrl, t).lerp(ctrl.lerp(tip, t), t))
	var mirror := PackedVector2Array()
	for i in range(pts.size() - 2, 2, -1):
		var p := pts[i] - c
		mirror.append(c + Vector2(-p.x, p.y))
	pts.append_array(mirror)
	return pts


static func _scaled(pts: PackedVector2Array, c: Vector2, k: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(c + (p - c) * k)
	return out


## Draws an emblem on any canvas item.
static func draw(ci: CanvasItem, c: Vector2, r: float, tier: int, dim: bool = false) -> void:
	var col := RankSystem.color_of(tier)
	if dim:
		col = col.lerp(Color(0.45, 0.43, 0.4), 0.7)
	var g := RankSystem.group(tier)
	if g == 7:  # leave room for the crown inside the badge's box
		c += Vector2(0, r * 0.2)
		r *= 0.8
	var outer := _shield(c, r)
	ci.draw_colored_polygon(_scaled(outer, c + Vector2(0, r * 0.06), 1.0), Color(0, 0, 0, 0.45))  # shadow
	ci.draw_colored_polygon(outer, col.darkened(0.55))
	var inner := _scaled(outer, c + Vector2(0, -r * 0.03), 0.8)
	ci.draw_colored_polygon(inner, col.darkened(0.25))
	# light from the top: the upper half of the inner shield a little brighter
	var mid := c.y - r * 0.08
	ci.draw_colored_polygon(PackedVector2Array([inner[0], inner[1], inner[2], Vector2(inner[2].x, mid),
		Vector2(inner[0].x, mid)]), Color(1, 1, 1, 0.08))
	var rim := outer.duplicate()
	rim.append(outer[0])
	ci.draw_polyline(rim, col.lightened(0.25), maxf(1.5, r * 0.08), true)
	var mark := col.lightened(0.55) if g < 5 else Color(1, 0.97, 0.88)
	if dim:
		mark = mark.lerp(Color(0.6, 0.6, 0.6), 0.6)
	if tier < 0:
		var font := ThemeDB.fallback_font
		var fs := int(r * 1.0)
		var w := font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_string(font, c + Vector2(-w / 2.0, fs * 0.36), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, mark)
		return
	if g < 5:
		var d := RankSystem.division(tier)
		var step := r * 0.27
		var y0 := c.y - (d - 1) * step / 2.0 - r * 0.1
		for i in d:
			var y := y0 + i * step
			ci.draw_polyline(PackedVector2Array([Vector2(c.x - r * 0.42, y), Vector2(c.x, y + r * 0.24),
				Vector2(c.x + r * 0.42, y)]), mark, maxf(2.0, r * 0.13), true)
		return
	var sc := c + Vector2(0, r * 0.02)
	Ornament.draw_auseklis(ci, sc, r * 0.44, mark, maxf(1.5, r * 0.07))
	if g >= 6:
		ci.draw_arc(sc, r * 0.56, 0, TAU, 40, mark, maxf(1.2, r * 0.05), true)
	if g == 7:  # crown over the shield
		var cy := c.y - r * 0.92
		var crown := PackedVector2Array([
			Vector2(c.x - r * 0.5, cy + r * 0.08), Vector2(c.x - r * 0.56, cy - r * 0.3),
			Vector2(c.x - r * 0.26, cy - r * 0.1), Vector2(c.x, cy - r * 0.42),
			Vector2(c.x + r * 0.26, cy - r * 0.1), Vector2(c.x + r * 0.56, cy - r * 0.3),
			Vector2(c.x + r * 0.5, cy + r * 0.08)])
		ci.draw_colored_polygon(crown, Color(1.0, 0.82, 0.3) if not dim else Color(0.6, 0.58, 0.5))
		var line := crown.duplicate()
		line.append(crown[0])
		ci.draw_polyline(line, Color(0.45, 0.25, 0.05), maxf(1.0, r * 0.04), true)
