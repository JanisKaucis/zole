class_name CardNode
extends Node3D
## A 3D playing card: front and back quads and a pick area.
## Lies flat with its face toward local +Y; the card's top edge points to local -Z.
## Face textures come from CardArt; faces are unshaded so they stay readable
## under any lighting.

signal clicked(node: CardNode)
signal hover_changed(node: CardNode, hovered: bool)

const W := 0.12
const H := 0.17
const BACK_W := 240
const BACK_H := 340

static var _back_mat: StandardMaterial3D

var card := -1
var home := Transform3D.IDENTITY
var lifted := false
var dimmed := false
var _front_mat: StandardMaterial3D
var _area: Area3D
var _tween: Tween


static func _ensure_shared() -> void:
	if _back_mat != null:
		return
	_back_mat = StandardMaterial3D.new()
	_back_mat.albedo_texture = ImageTexture.create_from_image(_back_image())
	_back_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_back_mat.alpha_scissor_threshold = 0.5
	_back_mat.roughness = 0.55


## Signed distance (in pixels) from the edge of a rounded rectangle; < 0 is outside.
static func _edge_dist(x: int, y: int, r: float) -> float:
	var cx := clampf(x, r, BACK_W - 1 - r)
	var cy := clampf(y, r, BACK_H - 1 - r)
	if (x < r or x > BACK_W - 1 - r) and (y < r or y > BACK_H - 1 - r):
		return r - Vector2(x - cx, y - cy).length()
	return minf(minf(x, BACK_W - 1 - x), minf(y, BACK_H - 1 - y))


static func _back_image() -> Image:
	var img := Image.create(BACK_W, BACK_H, false, Image.FORMAT_RGBA8)
	var base := Color(0.55, 0.09, 0.12)
	var line := Color(0.75, 0.2, 0.2)
	var white := Color(0.97, 0.95, 0.9)
	for y in BACK_H:
		for x in BACK_W:
			var e := _edge_dist(x, y, 22.0)
			if e < 0.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif e < 14.0:
				img.set_pixel(x, y, white)
			elif e < 18.0:
				img.set_pixel(x, y, base)
			else:
				# diamond lattice, a nod to Latvian ornament patterns
				var u := (x + y) % 28
				var v := (x - y + 1000) % 28
				var on := u < 3 or v < 3
				var d := absi(x - BACK_W / 2) + absi(y - BACK_H / 2)
				if d < 46 and d > 38:
					on = true
				img.set_pixel(x, y, line if on else base)
	img.generate_mipmaps()
	return img


func setup(p_card: int) -> void:
	_ensure_shared()
	card = p_card
	var quad := QuadMesh.new()
	quad.size = Vector2(W, H)

	_front_mat = StandardMaterial3D.new()
	_front_mat.albedo_texture = CardArt.faces.get(card)
	_front_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_front_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_front_mat.alpha_scissor_threshold = 0.5
	_front_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var front := MeshInstance3D.new()
	front.mesh = quad
	front.material_override = _front_mat
	front.rotation_degrees.x = -90.0
	front.position.y = 0.0004
	add_child(front)

	var back := MeshInstance3D.new()
	back.mesh = quad
	back.material_override = _back_mat
	back.rotation_degrees.x = 90.0
	back.position.y = -0.0004
	add_child(back)

	_area = Area3D.new()
	_area.input_ray_pickable = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(W, 0.004, H)
	shape.shape = box
	_area.add_child(shape)
	add_child(_area)
	_area.input_event.connect(_on_input_event)
	_area.mouse_entered.connect(func() -> void: hover_changed.emit(self, true))
	_area.mouse_exited.connect(func() -> void: hover_changed.emit(self, false))


func set_interactive(on: bool) -> void:
	_area.input_ray_pickable = on


func set_dimmed(on: bool) -> void:
	if dimmed == on:
		return
	dimmed = on
	var k := 0.5 if on else 1.0
	_front_mat.albedo_color = Color(k, k, k)


func set_lifted(on: bool) -> void:
	if lifted == on:
		return
	lifted = on
	_apply_home(0.12)


func set_home(t: Transform3D, dur: float) -> Tween:
	home = t
	return _apply_home(dur)


func move_to(t: Transform3D, dur: float) -> Tween:
	home = t
	lifted = false
	return _apply_home(dur)


func _apply_home(dur: float) -> Tween:
	var target := home
	if lifted:
		target.origin += home.basis * Vector3(0.0, 0.01, -0.04)
	if _tween:
		_tween.kill()
	if dur <= 0.0:
		global_transform = target
		return null
	_tween = create_tween()
	_tween.tween_property(self, "global_transform", target, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	return _tween


func _on_input_event(_cam: Node, event: InputEvent, _pos: Vector3, _n: Vector3, _idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(self)
