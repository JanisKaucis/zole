class_name Card2D
extends Node2D
## A 2D card sprite with a drop shadow, flip animation and hover lift.
## Node scale sets the on-screen size (1.0 = 300x424 px texture).

const TEX_SIZE := Vector2(300, 424)

var card := -1
var face_up := false
var home_pos := Vector2.ZERO
var home_rot := 0.0
var home_scale := 0.5
var home_z := 0
var lifted := false
var dimmed := false
var highlighted := false
var _body: Node2D
var _shadow: Sprite2D
var _front: Sprite2D
var _back: Sprite2D
var _tween: Tween
var _flip_tween: Tween
var _glow: Sprite2D
var _t := 0.0
var _seed := randf() * 100.0

static var _glow_tex: Texture2D
static var _glow_shader: Shader
static var _fire_shader: Shader


func setup(p_card: int) -> void:
	card = p_card
	_shadow = Sprite2D.new()
	_shadow.modulate = Color(0, 0, 0, 0.38)
	_shadow.position = Vector2(10, 14)
	add_child(_shadow)
	_glow = Sprite2D.new()
	_glow.texture = _glow_texture()
	_glow.scale = Vector2(2, 2)
	_glow.visible = false
	if _glow_shader == null:
		_glow_shader = load("res://shaders/card_glow.gdshader")
		_fire_shader = load("res://shaders/card_back_fire.gdshader")
	var gm := ShaderMaterial.new()
	gm.shader = _glow_shader
	gm.set_shader_parameter("seed", _seed)
	_glow.material = gm
	add_child(_glow)
	set_process(false)
	_body = Node2D.new()
	add_child(_body)
	_back = Sprite2D.new()
	_body.add_child(_back)
	_front = Sprite2D.new()
	_body.add_child(_front)
	refresh_textures()
	_update_faces()


## Re-read textures from CardArt (e.g. after a skin change).
func refresh_textures() -> void:
	_shadow.texture = CardArt.back_tex
	_back.texture = CardArt.back_tex
	_front.texture = CardArt.faces.get(card)
	# animated fire veins on backs that have them
	var back := CardArt.back_skin
	if back != null and back.back_fire:
		var m := ShaderMaterial.new()
		m.shader = _fire_shader
		m.set_shader_parameter("seed", _seed)
		m.set_shader_parameter("vein_color", back.back_fire_color)
		m.set_shader_parameter("from_art", back.back_image != "")
		m.set_shader_parameter("ring_radius", 51.0 if back.back_image != "" else 66.0)  # the medallion
		_back.material = m
	else:
		_back.material = null
	if _glow.material:
		_glow.material.set_shader_parameter("glow_color", CardArt.skin.glow if CardArt.skin else Color(0.3, 0.85, 1.0))


func set_face_up(v: bool) -> void:
	face_up = v
	_update_faces()


func _update_faces() -> void:
	_front.visible = face_up
	_back.visible = not face_up


## Turns the card over with a quick "squash" flip.
func flip_to(v: bool, dur: float = 0.22) -> void:
	if v == face_up:
		return
	if _flip_tween:
		_flip_tween.kill()
	_flip_tween = create_tween()
	_flip_tween.tween_property(_body, "scale:x", 0.0, dur / 2).set_trans(Tween.TRANS_SINE)
	_flip_tween.tween_callback(func() -> void: set_face_up(v))
	_flip_tween.tween_property(_body, "scale:x", 1.0, dur / 2).set_trans(Tween.TRANS_SINE)


func move_to(pos: Vector2, rot: float, scl: float, dur: float) -> Tween:
	home_pos = pos
	home_rot = rot
	home_scale = scl
	lifted = false
	return _apply(dur)


func set_lifted(on: bool) -> void:
	if lifted == on:
		return
	lifted = on
	z_index = 60 if on else home_z
	_update_glow()
	_apply(0.1)


func set_dimmed(on: bool) -> void:
	dimmed = on
	_body.modulate = Color(0.55, 0.55, 0.58) if on else Color(1, 1, 1)


## A short sideways shake (turn-timer warning). Moves only the card body,
## so it does not fight the position tweens.
func wiggle() -> void:
	var tw := create_tween()
	for i in 6:
		var dx := 9.0 * (1.0 - i / 6.0) * (1.0 if i % 2 == 0 else -1.0)
		tw.tween_property(_body, "position", Vector2(dx, 0), 0.04)
	tw.tween_property(_body, "position", Vector2.ZERO, 0.04)


## Marks a legal card with a soft pulsing glow around its edge (the skin's
## glow colour). A lifted card lights up much brighter, with rising flames.
func set_highlight(on: bool) -> void:
	if highlighted == on:
		return
	highlighted = on
	_update_glow()


func _update_glow() -> void:
	var on := highlighted or lifted
	_glow.visible = on
	_glow.scale = Vector2(2.14, 2.14) if lifted else Vector2(2, 2)
	set_process(on)
	if on:
		_process(0.0)


func _process(delta: float) -> void:
	_t += delta
	var k := 1.6 + 0.3 * sin(_t * 7.0) if lifted else 0.6 + 0.2 * sin(_t * 5.0)
	_glow.material.set_shader_parameter("intensity", k)


## A soft rounded-rectangle halo, generated once at half resolution.
static func _glow_texture() -> Texture2D:
	if _glow_tex != null:
		return _glow_tex
	var pad := 40.0  # glow reach outside the card edge, in card pixels
	var half := TEX_SIZE / 2.0
	var size := Vector2i(int((TEX_SIZE.x + pad * 2) / 2), int((TEX_SIZE.y + pad * 2) / 2))
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var radius := 26.0
	for y in size.y:
		for x in size.x:
			# signed distance from the card's rounded rectangle, in card pixels
			var p := (Vector2(x + 0.5, y + 0.5) * 2.0 - Vector2(size)).abs()
			var q := p - (half - Vector2(radius, radius))
			var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - radius
			var a := 0.0
			if d > -6.0 and d < pad:
				a = clampf(1.0 - d / pad, 0.0, 1.0)
				a = a * a
				if d < 0.0:
					a = 1.0
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_glow_tex = ImageTexture.create_from_image(img)
	return _glow_tex


func set_home_z(z: int) -> void:
	home_z = z
	if not lifted:
		z_index = z


func _apply(dur: float) -> Tween:
	var p := home_pos
	var s := home_scale
	if lifted:
		p += Vector2(0, -46).rotated(home_rot)
		s *= 1.1
	if _tween:
		_tween.kill()
	if dur <= 0.0:
		position = p
		rotation = home_rot
		scale = Vector2(s, s)
		return null
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "position", p, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "rotation", home_rot, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "scale", Vector2(s, s), dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return _tween


## Is a global point over this card (uses the resting position, not the lift)?
func contains_point(global_point: Vector2) -> bool:
	var xf := Transform2D(home_rot, Vector2(home_scale, home_scale), 0.0, home_pos)
	var parent_xf := (get_parent() as Node2D).global_transform if get_parent() is Node2D else Transform2D.IDENTITY
	var local := (parent_xf * xf).affine_inverse() * global_point
	return Rect2(-TEX_SIZE / 2, TEX_SIZE).has_point(local)
