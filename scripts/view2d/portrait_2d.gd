class_name Portrait2D
extends Node2D
## A player's portrait: an animal face in a round metal socket, with a name
## plate, a score coin, personal pools, a dealer chip, a turn glow, a speech
## bubble, a role banner (who is the Big One and who are the Underdogs) and, online,
## the player's rank on the name plate.

const R := 60.0
const BG := {
	"bear": Color(0.36, 0.56, 0.74),
	"fox": Color(0.38, 0.58, 0.34),
	"hare": Color(0.66, 0.54, 0.8),
	"hedgehog": Color(0.86, 0.7, 0.4),
}
const ROLE_TEXT := {"lielais": "BIG ONE", "zole": "LONE WOLF", "small_zole": "GHOST", "mazais": "UNDERDOG"}
const DECLARER_COLOR := Color(0.62, 0.08, 0.1)
const DEFENDER_COLOR := Color(0.12, 0.24, 0.5)

static var _badge_font: SystemFont

var kind := "bear"
var metal := Color(0.84, 0.64, 0.28)
var active := false:
	set(v):
		active = v
		queue_redraw()
var is_dealer := false:
	set(v):
		is_dealer = v
		queue_redraw()
var pules := 0:
	set(v):
		pules = v
		queue_redraw()
## Role in the current deal: "", "lielais", "zole", "small_zole" (the declarer)
## or "mazais" (one of the two defenders).
var role := "":
	set(v):
		role = v
		queue_redraw()
## The player timed out (or lost the connection): a bot plays for them.
var away := false:
	set(v):
		away = v
		queue_redraw()
## Turn countdown: share of the warning time left (0..1), or < 0 when hidden.
var clock_frac := -1.0
var clock_secs := 0
## The player's rank in this mode (RankSystem.view); empty in the tutorial.
var rank := {}
## Score coin on the portrait (off online: the scoreboard shows the scores).
var show_score := true:
	set(v):
		show_score = v
		if _score_label:
			_score_label.visible = v
		queue_redraw()
var _t := 0.0
var _shake_tween: Tween
var _base_pos := Vector2.ZERO
var _name_label: Label
var _rank_label: Label
var _score_label: Label
var _bubble: PanelContainer
var _bubble_label: Label
var _bubble_timer := 0.0
var _thinking := false
var _face_root: Node2D
var _avatar: Avatar3D  # 3D head when the kind is an avatar ("head:<head>:<aura>")


func setup(p_kind: String, p_name: String, bubble_offset: Vector2) -> void:
	set_kind(p_kind)
	_name_label = Label.new()
	_name_label.text = p_name
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.position = Vector2(-100, R + 10)
	_name_label.size = Vector2(200, 34)
	_name_label.label_settings = _settings(20, Color(1, 0.95, 0.85))
	add_child(_name_label)

	_score_label = Label.new()
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_score_label.position = Vector2(R * 0.78 - 30, R * 0.62 - 20)
	_score_label.size = Vector2(60, 40)
	_score_label.label_settings = _settings(22, Color(0.2, 0.1, 0.02), 0)
	var num_font := SystemFont.new()
	num_font.font_names = PackedStringArray(["Segoe UI", "Arial", "DejaVu Sans"])
	num_font.font_weight = 800
	_score_label.label_settings.font = num_font
	_score_label.visible = show_score
	add_child(_score_label)
	set_score(0)

	_bubble = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.99, 0.95, 0.86)
	sb.border_color = Color(0.35, 0.2, 0.08)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	_bubble.add_theme_stylebox_override("panel", sb)
	_bubble.position = bubble_offset
	_bubble.visible = false
	_bubble_label = Label.new()
	_bubble_label.label_settings = _settings(24, Color(0.25, 0.12, 0.04), 0)
	_bubble.add_child(_bubble_label)
	add_child(_bubble)


func _settings(fsize: int, col: Color, outline: int = 6) -> LabelSettings:
	var ls := LabelSettings.new()
	ls.font_size = fsize
	ls.font_color = col
	ls.outline_size = outline
	ls.outline_color = Color(0.1, 0.05, 0.02, 0.9)
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Georgia", "Segoe UI", "DejaVu Serif", "Noto Serif"])
	f.font_weight = 700
	ls.font = f
	return ls


## Shows the rank on the name plate: the emblem on the left, the name of the
## rank under the player's name.
## Changes the face: an animal kind or an avatar kind (see Avatar3D).
func set_kind(k: String) -> void:
	kind = k
	if Avatar3D.is_valid(k):
		if _avatar == null:
			_avatar = Avatar3D.new()
			_avatar.radius = R
			_avatar.set_kind(k)
			add_child(_avatar)
			add_child(_avatar.front)
			move_child(_avatar, 0)
			move_child(_avatar.front, 1)
		else:
			_avatar.set_kind(k)
	elif _avatar != null:
		_avatar.queue_free()
		_avatar = null
	queue_redraw()


func set_rank(v: Dictionary) -> void:
	rank = v
	if _rank_label == null:
		_rank_label = Label.new()
		_rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_rank_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_rank_label.position = Vector2(-60, R + 37)
		_rank_label.size = Vector2(168, 20)
		add_child(_rank_label)
	var t := int(v.get("tier", RankSystem.UNRANKED))
	var col := RankSystem.color_of(t).lightened(0.3) if t >= 0 and not v.get("inactive", false) else Color(0.78, 0.75, 0.7)
	_rank_label.label_settings = _settings(15, col, 4)
	_rank_label.text = RankSystem.text(v)
	_name_label.position = Vector2(-60, R + 11)
	_name_label.size = Vector2(168, 28)
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	queue_redraw()


func set_score(v: int) -> void:
	_score_label.text = ("%+d" % v) if v != 0 else "0"


func set_clock(frac: float, secs: int) -> void:
	clock_frac = frac
	clock_secs = secs
	queue_redraw()


func clear_clock() -> void:
	if clock_frac >= 0.0:
		clock_frac = -1.0
		queue_redraw()


## A short "vibration" used as the turn-timer warning signal.
func shake() -> void:
	if _shake_tween and _shake_tween.is_running():
		_shake_tween.kill()
		position = _base_pos
	_base_pos = position
	_shake_tween = create_tween()
	for i in 7:
		var dx := 7.0 * (1.0 - i / 7.0) * (1.0 if i % 2 == 0 else -1.0)
		_shake_tween.tween_property(self, "position", _base_pos + Vector2(dx, 0), 0.04)
	_shake_tween.tween_property(self, "position", _base_pos, 0.04)


func say(text: String, dur: float = 1.8) -> void:
	_thinking = false
	_bubble_label.text = text
	_show_bubble()
	_bubble_timer = dur


func set_thinking(on: bool) -> void:
	_thinking = on
	if on:
		_bubble_label.text = "•"
		_show_bubble()
		_bubble_timer = 999.0
	elif _bubble_label.text.begins_with("•"):
		_bubble.visible = false


func _show_bubble() -> void:
	_bubble.visible = true
	_bubble.reset_size()
	_bubble.pivot_offset = _bubble.size / 2
	_bubble.scale = Vector2(0.4, 0.4)
	create_tween().tween_property(_bubble, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func react(happy: bool) -> void:
	if happy and _avatar != null:
		_avatar.laugh()
	var tw := create_tween()
	if happy:
		tw.tween_property(self, "scale", Vector2(1.18, 1.18), 0.15).set_trans(Tween.TRANS_BACK)
		tw.tween_property(self, "scale", Vector2.ONE, 0.25)
		tw.tween_property(self, "scale", Vector2(1.1, 1.1), 0.12)
		tw.tween_property(self, "scale", Vector2.ONE, 0.2)
	else:
		tw.tween_property(self, "modulate", Color(0.6, 0.65, 0.85), 0.2)
		for i in 3:
			tw.tween_property(self, "rotation", 0.08, 0.06)
			tw.tween_property(self, "rotation", -0.08, 0.06)
		tw.tween_property(self, "rotation", 0.0, 0.06)
		tw.tween_interval(0.8)
		tw.tween_property(self, "modulate", Color(1, 1, 1), 0.4)


func _process(delta: float) -> void:
	_t += delta
	if active or clock_frac >= 0.0:
		queue_redraw()
	if _thinking:
		_bubble_label.text = "•".repeat(1 + int(_t * 3.0) % 3)
	if _bubble_timer > 0.0 and not _thinking:
		_bubble_timer -= delta
		if _bubble_timer <= 0.0:
			_bubble.visible = false


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if active:
		var a := 0.55 + 0.25 * sin(_t * 4.0)
		for i in 5:
			draw_circle(Vector2.ZERO, R + 14 + i * 5, Color(1.0, 0.85, 0.3, a * 0.16))
	draw_circle(Vector2.ZERO, R + 13, Color(0.07, 0.04, 0.02))
	draw_circle(Vector2.ZERO, R + 10, metal)
	draw_arc(Vector2.ZERO, R + 8, PI * 1.1, PI * 1.6, 24, metal.lightened(0.5), 2, true)
	draw_circle(Vector2.ZERO, R + 3, metal.darkened(0.55))
	if _avatar != null:
		draw_circle(Vector2.ZERO, R, Color(0.1, 0.08, 0.12))
		Avatar3D.draw_face(self, R, _avatar.texture())
	else:
		draw_circle(Vector2.ZERO, R, BG.get(kind, Color(0.5, 0.5, 0.5)))
		draw_circle(Vector2(0, R * 0.35), R * 0.75, Color(1, 1, 1, 0.06))
	match kind:
		"bear":
			_bear()
		"fox":
			_fox()
		"hare":
			_hare()
		"hedgehog":
			_hedgehog()
	if away:
		draw_circle(Vector2.ZERO, R, Color(0.05, 0.05, 0.08, 0.62))  # dim the face only
	# name plate (taller, with the rank emblem, when a rank is shown)
	var plate := Rect2(-100, R + 10, 200, 34) if rank.is_empty() else Rect2(-114, R + 10, 228, 52)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.22, 0.12, 0.06)
	if role != "":
		sb.bg_color = (DEFENDER_COLOR if role == "mazais" else DECLARER_COLOR).darkened(0.25)
	sb.border_color = metal
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 4
	draw_style_box(sb, plate)
	if not rank.is_empty():
		RankBadge.draw(self, Vector2(-84, R + 36), 22, int(rank.get("tier", RankSystem.UNRANKED)), rank.get("inactive", false))
	# score coin
	if show_score:
		var coin := Vector2(R * 0.78, R * 0.62)
		draw_circle(coin, 25, Color(0.07, 0.04, 0.02))
		draw_circle(coin, 22, metal)
		draw_circle(coin, 17, metal.lightened(0.25))
	# personal pools (pules)
	for i in pules:
		var p := Vector2(-((pules - 1) * 18) / 2.0 + i * 18, R + (58 if rank.is_empty() else 76))
		Ornament.draw_gem(self, p, 7, Color(0.75, 0.1, 0.12))
	# dealer chip
	if is_dealer:
		var d := Vector2(-R * 0.8, R * 0.6)
		draw_circle(d, 20, Color(0.07, 0.04, 0.02))
		draw_circle(d, 17, Color(0.96, 0.92, 0.8))
		draw_arc(d, 13, 0, TAU, 24, Color(0.6, 0.1, 0.1), 2, true)
		draw_string(ThemeDB.fallback_font, d + Vector2(-8, 7), "D", HORIZONTAL_ALIGNMENT_CENTER, 16, 20, Color(0.6, 0.1, 0.1))
	if away:
		_draw_away()
	if clock_frac >= 0.0:
		_draw_clock()
	if role != "":
		_draw_role_banner()


## Countdown ring around the socket plus a seconds chip; gold turning red,
## pulsing in the last 5 seconds.
func _draw_clock() -> void:
	_ensure_badge_font()
	var col := Color(0.9, 0.15, 0.1).lerp(Color(1.0, 0.8, 0.25), clampf(clock_frac * 1.6, 0.0, 1.0))
	if clock_secs <= 5:
		col = col.lightened(0.35 * (0.5 + 0.5 * sin(_t * 12.0)))
	var rr := R + 19.0
	draw_arc(Vector2.ZERO, rr, 0, TAU, 72, Color(0.05, 0.03, 0.02, 0.85), 9, true)
	if clock_frac > 0.0:
		draw_arc(Vector2.ZERO, rr, -PI / 2, -PI / 2 + TAU * clock_frac, 72, col, 6, true)
	var chip := Vector2(R * 0.85, -R * 0.62)
	draw_circle(chip, 26, Color(0.07, 0.04, 0.02))
	draw_circle(chip, 23, col)
	draw_circle(chip, 18, Color(0.12, 0.06, 0.03))
	draw_string(_badge_font, chip + Vector2(-22, 8), str(clock_secs), HORIZONTAL_ALIGNMENT_CENTER, 44, 22, Color(1, 0.95, 0.85))


## Puts a "no connection" sign and a DISCONNECTED ribbon on it.
func _draw_away() -> void:
	_ensure_badge_font()
	# signal arcs with a red slash
	var c := Vector2(0, -12)
	var white := Color(0.92, 0.92, 0.95)
	for i in 3:
		draw_arc(c, 12.0 + i * 11.0, -PI * 0.78, -PI * 0.22, 24, white, 5, true)
	draw_circle(c + Vector2(0, 2), 5, white)
	var red := Color(0.9, 0.12, 0.1)
	draw_line(c + Vector2(-28, -40), c + Vector2(26, 10), Color(0.05, 0.03, 0.02), 9, true)
	draw_line(c + Vector2(-28, -40), c + Vector2(26, 10), red, 5, true)
	# ribbon across the lower face
	var txt := "DISCONNECTED"
	var fsize := 15
	var w := _badge_font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x + 24.0
	var r := Rect2(-w / 2, R * 0.12, w, 26)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.7, 0.08, 0.08)
	sb.border_color = Color(0.1, 0.03, 0.02)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	draw_style_box(sb, r)
	draw_string(_badge_font, Vector2(r.position.x, r.position.y + 19), txt, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, Color(1, 0.96, 0.9))


func _ensure_badge_font() -> void:
	if _badge_font == null:
		_badge_font = SystemFont.new()
		_badge_font.font_names = PackedStringArray(["Georgia", "Segoe UI", "DejaVu Serif", "Noto Serif"])
		_badge_font.font_weight = 800


## A ribbon banner over the portrait: crimson with a crown for the declarer,
## navy with a shield for the defenders.
func _draw_role_banner() -> void:
	_ensure_badge_font()
	var declarer := role != "mazais"
	var col := DECLARER_COLOR if declarer else DEFENDER_COLOR
	var txt: String = ROLE_TEXT.get(role, role.to_upper())
	var fsize := 20
	var tw := _badge_font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var w := tw + 44.0
	var h := 32.0
	var c := Vector2(0, -R - 30)
	var r := Rect2(c - Vector2(w, h) / 2, Vector2(w, h))
	# ribbon tails
	for sgn in [-1.0, 1.0]:
		var x0: float = c.x + sgn * (w / 2 - 6)
		var x1: float = c.x + sgn * (w / 2 + 16)
		var y0 := r.position.y + 7
		var y1 := r.end.y + 6
		var tail := PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1 - sgn * 9, (y0 + y1) / 2), Vector2(x1, y1), Vector2(x0, y1)])
		draw_colored_polygon(tail, col.darkened(0.45))
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_color = metal
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 5
	draw_style_box(sb, r)
	draw_line(r.position + Vector2(6, 6), Vector2(r.end.x - 6, r.position.y + 6), Color(1, 1, 1, 0.18), 2)
	draw_string(_badge_font, Vector2(r.position.x, c.y + 7), txt, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, Color(1, 0.95, 0.82))
	# emblem on top of the ribbon
	var e := Vector2(c.x, r.position.y - 6)
	if declarer:
		var gold := metal.lightened(0.15)
		var crown := PackedVector2Array([
			e + Vector2(-17, 8), e + Vector2(-19, -9), e + Vector2(-8, -1), e + Vector2(0, -14),
			e + Vector2(8, -1), e + Vector2(19, -9), e + Vector2(17, 8)])
		draw_colored_polygon(crown, gold)
		draw_polyline(crown + PackedVector2Array([crown[0]]), Color(0.1, 0.05, 0.02), 2, true)
		for p in [crown[1], crown[3], crown[5]]:
			draw_circle(p, 3.5, Color(0.85, 0.1, 0.15))
	else:
		var shield := PackedVector2Array([
			e + Vector2(-11, -11), e + Vector2(11, -11), e + Vector2(11, 0),
			e + Vector2(0, 10), e + Vector2(-11, 0)])
		draw_colored_polygon(shield, Color(0.86, 0.9, 1.0))
		draw_polyline(shield + PackedVector2Array([shield[0]]), Color(0.05, 0.08, 0.2), 2, true)
		draw_line(e + Vector2(0, -8), e + Vector2(0, 6), col, 3)


func _ellipse(c: Vector2, rx: float, ry: float, col: Color, rot: float = 0.0) -> void:
	draw_set_transform(c, rot, Vector2(rx / ry, 1.0))
	draw_circle(Vector2.ZERO, ry, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _eyes(y: float, dx: float, r: float) -> void:
	for s in [-1.0, 1.0]:
		draw_circle(Vector2(dx * s, y), r, Color(0.08, 0.05, 0.04))
		draw_circle(Vector2(dx * s - r * 0.3, y - r * 0.35), r * 0.35, Color(1, 1, 1))


func _bear() -> void:
	var fur := Color(0.52, 0.33, 0.18)
	var light := Color(0.86, 0.69, 0.49)
	for s in [-1.0, 1.0]:
		draw_circle(Vector2(36 * s, -34), 16, fur)
		draw_circle(Vector2(36 * s, -34), 9, light)
	_ellipse(Vector2(0, 6), 44, 40, fur)
	_ellipse(Vector2(0, 20), 22, 16, light)
	_ellipse(Vector2(0, 12), 9, 6, Color(0.1, 0.06, 0.04))
	draw_arc(Vector2(-5, 21), 5, 0.2, PI - 0.2, 10, Color(0.15, 0.08, 0.04), 2, true)
	draw_arc(Vector2(5, 21), 5, 0.2, PI - 0.2, 10, Color(0.15, 0.08, 0.04), 2, true)
	_eyes(-4, 16, 5.5)


func _fox() -> void:
	var fur := Color(0.93, 0.48, 0.14)
	var light := Color(0.99, 0.96, 0.9)
	var dark := Color(0.15, 0.08, 0.05)
	for s in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([Vector2(-40 * s, -6), Vector2(-34 * s, -58), Vector2(-8 * s, -32)]), fur)
		draw_colored_polygon(PackedVector2Array([Vector2(-37 * s, -40), Vector2(-34 * s, -58), Vector2(-25 * s, -47)]), dark)
	_ellipse(Vector2(0, 4), 42, 36, fur)
	_ellipse(Vector2(-20, 20), 20, 14, light)
	_ellipse(Vector2(20, 20), 20, 14, light)
	_ellipse(Vector2(0, 26), 14, 11, light)
	draw_circle(Vector2(0, 16), 6, dark)
	for s in [-1.0, 1.0]:
		_ellipse(Vector2(15 * s, -4), 4.5, 6.5, dark)
		draw_circle(Vector2(15 * s - 1.5, -7), 1.8, Color(1, 1, 1))


func _hare() -> void:
	var fur := Color(0.84, 0.8, 0.74)
	var light := Color(0.99, 0.98, 0.96)
	var pink := Color(0.95, 0.62, 0.66)
	for s in [-1.0, 1.0]:
		_ellipse(Vector2(17 * s, -48), 11, 32, fur, 0.15 * s)
		_ellipse(Vector2(17 * s, -46), 5.5, 24, pink, 0.15 * s)
	_ellipse(Vector2(0, 8), 40, 36, fur)
	draw_circle(Vector2(-8, 22), 10, light)
	draw_circle(Vector2(8, 22), 10, light)
	_ellipse(Vector2(0, 15), 6, 4, pink)
	draw_rect(Rect2(-5, 28, 10, 8), Color(1, 1, 1))
	draw_line(Vector2(0, 28), Vector2(0, 36), Color(0.7, 0.7, 0.7), 1)
	draw_circle(Vector2(-25, 14), 7, Color(pink, 0.6))
	draw_circle(Vector2(25, 14), 7, Color(pink, 0.6))
	_eyes(0, 15, 5)


func _hedgehog() -> void:
	var spikes := Color(0.3, 0.2, 0.13)
	var face := Color(0.9, 0.77, 0.6)
	draw_colored_polygon(Ornament.star_points(Vector2(0, -2), 58, 42, 14), spikes)
	draw_colored_polygon(Ornament.star_points(Vector2(0, -2), 46, 34, 14, 0.2), spikes.lightened(0.15))
	_ellipse(Vector2(0, 12), 36, 32, face)
	_ellipse(Vector2(0, 27), 14, 10, face.darkened(0.08))
	draw_circle(Vector2(0, 30), 6, Color(0.1, 0.06, 0.04))
	draw_circle(Vector2(-22, 20), 6, Color(0.95, 0.6, 0.6, 0.5))
	draw_circle(Vector2(22, 20), 6, Color(0.95, 0.6, 0.6, 0.5))
	_eyes(6, 13, 5)
