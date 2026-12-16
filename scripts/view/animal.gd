class_name Animal
extends Node3D
## A seated animal character built from primitive shapes (placeholder art,
## to be replaced by real models later). Faces local -Z.

const KINDS := {
	"bear": {"fur": Color(0.42, 0.27, 0.16), "light": Color(0.78, 0.62, 0.45), "scarf": Color(0.62, 0.1, 0.13)},
	"fox": {"fur": Color(0.88, 0.43, 0.12), "light": Color(0.97, 0.94, 0.88), "scarf": Color(0.16, 0.36, 0.62)},
	"hare": {"fur": Color(0.7, 0.64, 0.57), "light": Color(0.96, 0.94, 0.91), "scarf": Color(0.86, 0.7, 0.2)},
	"hedgehog": {"fur": Color(0.3, 0.22, 0.16), "light": Color(0.86, 0.74, 0.58), "scarf": Color(0.2, 0.5, 0.32)},
}
const BODY_Y := 0.47
const ARM_REST := 62.0

var kind := "bear"
var look_target := Vector3(0, 0.8, 0)
var thinking := false
var body: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var ears: Array[Node3D] = []
var bubble: Label3D
var _t := 0.0
var _phase := 0.0
var _mood_pitch := 0.0
var _bubble_timer := 0.0
var _fur: StandardMaterial3D
var _light: StandardMaterial3D
var _dark: StandardMaterial3D
var _pink: StandardMaterial3D
var _white: StandardMaterial3D


func build(p_kind: String) -> void:
	kind = p_kind
	_phase = randf() * TAU
	var cfg: Dictionary = KINDS[kind]
	_fur = _mat(cfg["fur"], 0.95, true)
	_light = _mat(cfg["light"], 0.95, true)
	_dark = _mat(Color(0.05, 0.04, 0.04), 0.35)
	_pink = _mat(Color(0.93, 0.6, 0.62), 0.8)
	_white = _mat(Color(1, 1, 1), 0.3)
	_build_chair()

	body = Node3D.new()
	body.position.y = BODY_Y
	add_child(body)
	_capsule(body, 0.2, 0.62, _fur, Vector3(0, 0.3, 0))
	_sphere(body, 0.16, _light, Vector3(0, 0.26, -0.1), Vector3(1.0, 1.25, 0.6))
	_capsule(body, 0.08, 0.32, _fur, Vector3(0.1, 0.03, -0.14), Vector3(90, 0, 0))
	_capsule(body, 0.08, 0.32, _fur, Vector3(-0.1, 0.03, -0.14), Vector3(90, 0, 0))
	var scarf := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.1
	torus.outer_radius = 0.175
	scarf.mesh = torus
	scarf.material_override = _mat(cfg["scarf"], 0.9, true)
	scarf.position = Vector3(0, 0.6, 0)
	scarf.scale = Vector3(1, 1.5, 1)
	body.add_child(scarf)

	head = Node3D.new()
	head.position = Vector3(0, 0.77, 0)
	body.add_child(head)
	_sphere(head, 0.18, _fur if kind != "hedgehog" else _light, Vector3.ZERO)
	_build_eyes()

	arm_l = _make_arm(Vector3(-0.2, 0.52, -0.02), -10.0)
	arm_r = _make_arm(Vector3(0.2, 0.52, -0.02), 10.0)

	match kind:
		"bear":
			_build_bear()
		"fox":
			_build_fox()
		"hare":
			_build_hare()
		"hedgehog":
			_build_hedgehog()

	bubble = Label3D.new()
	bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble.no_depth_test = true
	bubble.font_size = 64
	bubble.pixel_size = 0.0018
	bubble.outline_size = 22
	bubble.modulate = Color(0.15, 0.08, 0.04)
	bubble.outline_modulate = Color(1.0, 0.97, 0.9)
	bubble.position = Vector3(0, 1.62, 0)
	bubble.visible = false
	add_child(bubble)


# ------------------------------------------------------------------ shapes

func _mat(c: Color, rough: float = 0.9, fuzzy: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if fuzzy:
		m.rim_enabled = true
		m.rim = 0.35
		m.rim_tint = 0.6
	return m


func _sphere(parent: Node3D, r: float, mat: Material, pos: Vector3, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	mi.mesh = s
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _capsule(parent: Node3D, r: float, h: float, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _cone(parent: Node3D, r: float, h: float, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 12
	c.rings = 1
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_chair() -> void:
	var wood := _mat(Color(0.3, 0.17, 0.09), 0.7)
	_box(self, Vector3(0.5, 0.05, 0.46), wood, Vector3(0, 0.45, 0.02))
	for x in [-0.22, 0.22]:
		for z in [-0.19, 0.23]:
			_box(self, Vector3(0.04, 0.45, 0.04), wood, Vector3(x, 0.225, z))
	_box(self, Vector3(0.5, 0.06, 0.04), wood, Vector3(0, 1.02, 0.25))
	_box(self, Vector3(0.04, 0.58, 0.04), wood, Vector3(-0.22, 0.75, 0.25))
	_box(self, Vector3(0.04, 0.58, 0.04), wood, Vector3(0.22, 0.75, 0.25))


func _build_eyes() -> void:
	for sx in [-1.0, 1.0]:
		_sphere(head, 0.034, _white, Vector3(0.068 * sx, 0.04, -0.148))
		_sphere(head, 0.023, _dark, Vector3(0.068 * sx, 0.04, -0.174))
		_sphere(head, 0.007, _white, Vector3(0.068 * sx - 0.008, 0.054, -0.195))


func _make_arm(shoulder: Vector3, roll: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = shoulder
	pivot.rotation_degrees = Vector3(ARM_REST, 0, roll)
	body.add_child(pivot)
	_capsule(pivot, 0.055, 0.36, _fur, Vector3(0, -0.16, 0))
	_sphere(pivot, 0.062, _light if kind == "hedgehog" else _fur, Vector3(0, -0.34, 0))
	return pivot


func _build_bear() -> void:
	for sx in [-1.0, 1.0]:
		var ear := Node3D.new()
		ear.position = Vector3(0.13 * sx, 0.13, 0.02)
		head.add_child(ear)
		_sphere(ear, 0.065, _fur, Vector3.ZERO)
		_sphere(ear, 0.038, _light, Vector3(0, 0, -0.035))
		ears.append(ear)
	_sphere(head, 0.085, _light, Vector3(0, -0.055, -0.145), Vector3(1.1, 0.8, 0.9))
	_sphere(head, 0.03, _dark, Vector3(0, -0.025, -0.225), Vector3(1.3, 0.9, 1.0))


func _build_fox() -> void:
	for sx in [-1.0, 1.0]:
		var ear := Node3D.new()
		ear.position = Vector3(0.1 * sx, 0.14, 0.0)
		ear.rotation_degrees = Vector3(0, 0, -22.0 * sx)
		head.add_child(ear)
		_cone(ear, 0.068, 0.18, _fur, Vector3(0, 0.07, 0))
		_cone(ear, 0.03, 0.08, _dark, Vector3(0, 0.13, 0))
		ears.append(ear)
	_sphere(head, 0.075, _light, Vector3(0, -0.055, -0.15), Vector3(0.85, 0.7, 1.5))
	_sphere(head, 0.026, _dark, Vector3(0, -0.04, -0.262))
	_sphere(head, 0.07, _light, Vector3(0.1, -0.07, -0.09))
	_sphere(head, 0.07, _light, Vector3(-0.1, -0.07, -0.09))
	# bushy tail, curling up behind the chair
	var tail := Node3D.new()
	tail.position = Vector3(0.05, 0.05, 0.2)
	tail.rotation_degrees = Vector3(-40, 0, -30)
	body.add_child(tail)
	_capsule(tail, 0.1, 0.5, _fur, Vector3(0, 0.25, 0))
	_sphere(tail, 0.092, _light, Vector3(0, 0.47, 0), Vector3(1, 1.2, 1))


func _build_hare() -> void:
	for sx in [-1.0, 1.0]:
		var ear := Node3D.new()
		ear.position = Vector3(0.065 * sx, 0.14, 0.02)
		ear.rotation_degrees = Vector3(-8, 0, -10.0 * sx)
		head.add_child(ear)
		_capsule(ear, 0.045, 0.34, _fur, Vector3(0, 0.15, 0), Vector3.ZERO, Vector3(1, 1, 0.55))
		_capsule(ear, 0.026, 0.26, _pink, Vector3(0, 0.15, -0.018), Vector3.ZERO, Vector3(1, 1, 0.4))
		ears.append(ear)
	_sphere(head, 0.068, _light, Vector3(0, -0.06, -0.14), Vector3(1.2, 0.85, 1.0))
	_sphere(head, 0.02, _pink, Vector3(0, -0.035, -0.205))
	_box(head, Vector3(0.036, 0.03, 0.01), _white, Vector3(0, -0.105, -0.188))
	_sphere(head, 0.03, _pink, Vector3(0.11, -0.04, -0.12), Vector3(1, 0.6, 0.4))
	_sphere(head, 0.03, _pink, Vector3(-0.11, -0.04, -0.12), Vector3(1, 0.6, 0.4))


func _build_hedgehog() -> void:
	_cone(head, 0.075, 0.15, _light, Vector3(0, -0.045, -0.17), Vector3(-90, 0, 0))
	_sphere(head, 0.026, _dark, Vector3(0, -0.045, -0.25))
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	# spikes on the back of the body and the top/back of the head
	for i in 90:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 1), rng.randf_range(0.15, 1)).normalized()
		var cone := _cone(body, 0.03, 0.13, _fur, Vector3(0, 0.32, 0) + dir * Vector3(0.19, 0.3, 0.19))
		cone.basis = Basis(Quaternion(Vector3.UP, dir))
	for i in 45:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.2, 1), rng.randf_range(-0.2, 1)).normalized()
		var cone := _cone(head, 0.026, 0.11, _fur, dir * 0.165)
		cone.basis = Basis(Quaternion(Vector3.UP, dir))


# ------------------------------------------------------------------ behaviour

func _process(delta: float) -> void:
	if body == null:
		return
	_t += delta
	body.scale = Vector3(1.0, 1.0 + 0.012 * sin(_t * 2.0 + _phase), 1.0)
	var to := global_transform.basis.inverse() * (look_target - head.global_position)
	var yaw := clampf(atan2(-to.x, -to.z), -1.0, 1.0)
	var pitch := clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.6, 0.4)
	var tilt := 0.0
	if thinking:
		tilt = sin(_t * 2.6) * 0.16
		pitch += 0.18
	pitch += _mood_pitch
	head.rotation = head.rotation.lerp(Vector3(pitch, yaw, tilt), clampf(delta * 5.0, 0.0, 1.0))
	if _bubble_timer > 0.0:
		_bubble_timer -= delta
		if _bubble_timer <= 0.0:
			bubble.visible = false


func say(text: String, dur: float = 1.8) -> void:
	bubble.text = text
	bubble.visible = true
	_bubble_timer = dur
	bubble.scale = Vector3.ONE * 0.3
	create_tween().tween_property(bubble, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func gesture_play() -> void:
	var tw := create_tween()
	tw.tween_property(arm_r, "rotation_degrees:x", ARM_REST + 28.0, 0.15)
	tw.tween_property(arm_r, "rotation_degrees:x", ARM_REST, 0.25)


func react(happy: bool) -> void:
	var tw := create_tween()
	if happy:
		for i in 2:
			tw.tween_property(body, "position:y", BODY_Y + 0.09, 0.14).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(arm_l, "rotation_degrees:x", 150.0, 0.14)
			tw.parallel().tween_property(arm_r, "rotation_degrees:x", 150.0, 0.14)
			tw.tween_property(body, "position:y", BODY_Y, 0.16).set_ease(Tween.EASE_IN)
		tw.tween_property(arm_l, "rotation_degrees:x", ARM_REST, 0.3)
		tw.parallel().tween_property(arm_r, "rotation_degrees:x", ARM_REST, 0.3)
	else:
		_mood_pitch = -0.5
		for ear in ears:
			create_tween().tween_property(ear, "rotation_degrees:x", ear.rotation_degrees.x + 35.0, 0.3)
		tw.tween_interval(2.2)
		tw.tween_callback(func() -> void:
			_mood_pitch = 0.0
			for ear in ears:
				create_tween().tween_property(ear, "rotation_degrees:x", ear.rotation_degrees.x - 35.0, 0.4))
