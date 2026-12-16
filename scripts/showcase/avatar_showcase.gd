extends Node2D
## Avatar showcase: every 3D head (Avatar3D) inside a round portrait frame,
## each with a different aura.
##   left click a portrait: next aura (and a laugh) · right click: next head
## Run: godot --path . res://scenes/avatar_showcase.tscn [-- --shot=<file.png> --shot-delay=<s>]

const R := 92.0
const START := [["skull", "blue"], ["demon", "blood"], ["wraith", "shadow"], ["pumpkin", "gold"],
	["raider", "frost"], ["robot", "rainbow"], ["ice_skull", "violet"], ["knight", "green"]]

var portraits := []


func _ready() -> void:
	get_viewport().use_hdr_2d = true
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	add_child(Backdrop.new())
	for i in START.size():
		var p := Showcased.new()
		p.position = Vector2(230 + (i % 4) * 380, 260 + (i / 4) * 380)
		p.start = Avatar3D.kind_of(START[i][0], START[i][1])
		add_child(p)
		portraits.append(p)
	var hint := Label.new()
	hint.text = "Left click: next aura  ·  Right click: next head"
	hint.position = Vector2(28, 856)
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(0.85, 0.78, 0.65))
	add_child(hint)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			var delay := 3.0
			for b in OS.get_cmdline_user_args():
				if b.begins_with("--shot-delay="):
					delay = float(b.get_slice("=", 1))
			await get_tree().create_timer(delay).timeout
			get_viewport().get_texture().get_image().save_png(a.get_slice("=", 1))
			get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	for p in portraits:
		if p.position.distance_to(get_local_mouse_position()) >= R + 10:
			continue
		var av: Avatar3D = p.avatar
		if event.button_index == MOUSE_BUTTON_LEFT:
			var ids := Avatar3D.AURAS.keys()
			av.set_aura(ids[(ids.find(av.aura_id) + 1) % ids.size()])
			av.laugh()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			var heads := Avatar3D.HEADS.map(func(h: Dictionary) -> String: return h["id"])
			av.set_head(heads[(heads.find(av.head_id) + 1) % heads.size()])
		p.update_label()


class Backdrop:
	extends Node2D

	func _draw() -> void:
		var top := Color(0.13, 0.08, 0.05)
		var bottom := Color(0.05, 0.03, 0.02)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(1600, 0), Vector2(1600, 900), Vector2(0, 900)]),
			PackedColorArray([top, top, bottom, bottom]))
		for i in 100:
			draw_line(Vector2(0, i * 9), Vector2(1600, i * 9 + 5), Color(0, 0, 0, 0.08), 1.0)


## One portrait: metal socket, the avatar's face, a rim and a name plate.
class Showcased:
	extends Node2D
	var start := ""
	var avatar: Avatar3D
	var label: Label

	func _ready() -> void:
		avatar = Avatar3D.new()
		avatar.radius = R
		avatar.set_kind(start)
		avatar.follow_mouse = not "--shot=" in " ".join(OS.get_cmdline_user_args())
		add_child(avatar)
		add_child(avatar.front)
		label = Label.new()
		label.position = Vector2(-150, R + 22)
		label.size = Vector2(300, 30)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 20)
		label.add_theme_color_override("font_color", Color(1, 0.93, 0.8))
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		label.add_theme_constant_override("outline_size", 6)
		add_child(label)
		update_label()

	func update_label() -> void:
		var head := ""
		for h in Avatar3D.HEADS:
			if h["id"] == avatar.head_id:
				head = h["display_name"]
		label.text = "%s · %s" % [head, Avatar3D.AURAS[avatar.aura_id]["display_name"]]

	func _draw() -> void:
		draw_circle(Vector2.ZERO, R + 14, Color(0.07, 0.04, 0.02))
		draw_circle(Vector2.ZERO, R + 10, Color(0.84, 0.64, 0.28))
		draw_circle(Vector2.ZERO, R + 3, Color(0.3, 0.2, 0.1))
		draw_circle(Vector2.ZERO, R, Color(0.1, 0.08, 0.12))
		Avatar3D.draw_face(self, R, avatar.texture())
		draw_arc(Vector2.ZERO, R + 6, 0, TAU, 96, Color(0.84, 0.64, 0.28), 7, true)
		draw_arc(Vector2.ZERO, R + 8, PI * 1.1, PI * 1.6, 32, Color(1.0, 0.9, 0.6), 2, true)
