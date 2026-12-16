class_name Avatar3D
extends Node2D
## A player avatar: an animated 3D head (rendered in its own SubViewport) with
## a cosmetic aura of particles around the round portrait. The head follows
## the mouse, breathes, chatters its jaw and laughs on demand.
##
## The node itself draws nothing: the owner draws the face with draw_face()
## (a circle-clipped textured polygon), so its own frame, labels and badges
## stay on top. The node shows behind its owner and holds the outer flames;
## the bright core and the frost live in `front`, which the owner adds as its
## own child right after this node.
##   add_child(avatar); add_child(avatar.front)
##
## A portrait "kind" of the form "head:<head id>:<aura id>" names an avatar;
## anything else is one of the classic drawn animals.
## Heads are built from simple 3D shapes in code: original programmer art that
## an artist can later replace with modelled heads.

const PREFIX := "head:"
const SETTINGS := "user://settings.cfg"
const CLASSIC := "animal"  # head id meaning "no avatar, keep the drawn animal"
const DEFAULT_HEAD := "skull"
const DEFAULT_AURA := "gold"

const HEADS := [
	{"id": "skull", "display_name": "Skull"},
	{"id": "ice_skull", "display_name": "Ice Skull"},
	{"id": "demon", "display_name": "Demon"},
	{"id": "wraith", "display_name": "Wraith"},
	{"id": "pumpkin", "display_name": "Pumpkin"},
	{"id": "raider", "display_name": "Raider"},
	{"id": "robot", "display_name": "Robot"},
	{"id": "knight", "display_name": "Knight"},
]

const AURAS := {
	"none": {"display_name": "No aura"},
	"blue": {"display_name": "Blue flame", "outer": Color(0.1, 0.35, 1.0), "core": Color(0.5, 0.85, 1.5)},
	"green": {"display_name": "Green flame", "outer": Color(0.1, 0.75, 0.2), "core": Color(0.6, 1.5, 0.6)},
	"violet": {"display_name": "Violet flame", "outer": Color(0.5, 0.12, 1.0), "core": Color(1.1, 0.6, 1.6)},
	"gold": {"display_name": "Golden flame", "outer": Color(1.0, 0.55, 0.08), "core": Color(1.6, 1.2, 0.5)},
	"blood": {"display_name": "Blood flame", "outer": Color(0.85, 0.06, 0.04), "core": Color(1.5, 0.5, 0.3)},
	"shadow": {"display_name": "Shadow flame", "outer": Color(0.06, 0.0, 0.1), "core": Color(0.55, 0.15, 1.0), "eyes": Color(0.75, 0.3, 1.0)},
	"rainbow": {"display_name": "Rainbow flame", "outer": Color(1, 1, 1), "core": Color(1.3, 1.3, 1.3), "rainbow": true},
	"frost": {"display_name": "Frost", "outer": Color(0.6, 0.85, 1.0), "core": Color(0.9, 1.2, 1.6), "frost": true},
}

## Portrait radius in pixels; set before adding the node to the tree.
var radius := 60.0
var head_id := ""
var aura_id := "none"
## Follow the mouse with the head (off in tests and screenshots).
var follow_mouse := true

var vp: SubViewport
var head: Node3D
var jaw: Node3D
var eye_mat: StandardMaterial3D
var rim_light: OmniLight3D
var back_flames: GPUParticles2D
var core_flames: GPUParticles2D
var frost: GPUParticles2D
var aura_col := Color(0.55, 0.5, 0.45)
## Front layer of the aura; the owner adds it as its child (freed with this node).
var front := Node2D.new()
var _t := randf() * 10.0
var _laugh := 0.0
var _float := 0.04  # how much the head bobs


# ------------------------------------------------------------------ kinds

static func kind_of(p_head: String, p_aura: String) -> String:
	if p_head == CLASSIC or p_head == "":
		return ""
	return "%s%s:%s" % [PREFIX, p_head, p_aura]


## [head id, aura id] of an avatar kind, or [] when the kind is not a valid avatar.
static func parse(kind: String) -> Array:
	if not kind.begins_with(PREFIX):
		return []
	var parts := kind.substr(PREFIX.length()).split(":")
	if parts.size() != 2 or not AURAS.has(parts[1]):
		return []
	for h in HEADS:
		if h["id"] == parts[0]:
			return [parts[0], parts[1]]
	return []


static func is_valid(kind: String) -> bool:
	return not parse(kind).is_empty()


## Options for the settings menus: the classic animal first, then the heads.
static func head_options() -> Array:
	return [{"id": CLASSIC, "display_name": "Classic animal"}] + HEADS


static func aura_options() -> Array:
	var out := []
	for id in AURAS:
		out.append({"id": id, "display_name": AURAS[id]["display_name"]})
	return out


## [head id, aura id] the player chose (saved in the settings file).
static func saved() -> Array:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	return [str(cfg.get_value("profile", "avatar_head", DEFAULT_HEAD)),
		str(cfg.get_value("profile", "avatar_aura", DEFAULT_AURA))]


static func save(p_head: String, p_aura: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("profile", "avatar_head", p_head)
	cfg.set_value("profile", "avatar_aura", p_aura)
	cfg.save(SETTINGS)


static func saved_kind() -> String:
	var s := saved()
	var k := kind_of(s[0], s[1])
	return k if is_valid(k) else ""


## Draws the rendered head clipped to a circle of radius `r` around `at`.
static func draw_face(ci: CanvasItem, r: float, tex: Texture2D, at := Vector2.ZERO) -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 64:
		var d := Vector2.from_angle(TAU * i / 64.0)
		pts.append(at + d * r)
		uvs.append(Vector2(0.5, 0.5) + d * 0.43)
	ci.draw_polygon(pts, PackedColorArray([Color.WHITE]), uvs, tex)


# ------------------------------------------------------------------ node

func _ready() -> void:
	show_behind_parent = true
	vp = SubViewport.new()
	var px := int(clampf(radius * 3.4, 128.0, 320.0))
	vp.size = Vector2i(px, px)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.05, 4.3)
	cam.fov = 34.0
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 35, 0)
	sun.light_energy = 1.3
	vp.add_child(sun)
	rim_light = OmniLight3D.new()
	rim_light.position = Vector3(-1.3, 0.8, -0.8)
	rim_light.omni_range = 5.0
	rim_light.light_energy = 4.0
	vp.add_child(rim_light)
	var fill := OmniLight3D.new()
	fill.position = Vector3(1.0, -1.0, 1.5)
	fill.omni_range = 5.0
	fill.light_energy = 0.6
	fill.light_color = Color(1.0, 0.85, 0.7)
	vp.add_child(fill)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.35, 0.45)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	back_flames = _flames(false)
	core_flames = _flames(true)
	frost = _frost()
	if head_id != "":
		set_head(head_id)
	set_aura(aura_id)


func _exit_tree() -> void:
	if is_instance_valid(front):
		front.queue_free()


func texture() -> Texture2D:
	return vp.get_texture()


## Shows the avatar of a "head:<head>:<aura>" kind.
func set_kind(kind: String) -> void:
	var p := parse(kind)
	if p.is_empty():
		return
	if vp == null:
		head_id = p[0]
		aura_id = p[1]
		return
	if p[0] != head_id or head == null:
		set_head(p[0])
	set_aura(p[1])


func set_head(id: String) -> void:
	head_id = id
	if vp == null:
		return
	if head != null:
		head.queue_free()
	head = Node3D.new()
	vp.add_child(head)
	jaw = null
	eye_mat = null
	_float = 0.04
	match id:
		"skull":
			_skull(_bone())
		"ice_skull":
			_skull(_ice())
		"demon":
			_demon()
		"wraith":
			_wraith()
		"pumpkin":
			_pumpkin()
		"raider":
			_raider()
		"robot":
			_robot()
		"knight":
			_knight()
	_apply_colour()


func set_aura(id: String) -> void:
	aura_id = id if AURAS.has(id) else "none"
	if vp == null:
		return
	var a: Dictionary = AURAS[aura_id]
	var flames_on: bool = a.has("outer") and not a.get("frost", false)
	for p in [back_flames, core_flames]:
		p.emitting = flames_on
		p.visible = flames_on
	frost.emitting = a.get("frost", false)
	frost.visible = frost.emitting
	if a.has("outer"):
		aura_col = a.get("eyes", a["outer"])
		var o: Color = a["outer"]
		var c: Color = a["core"]
		var back_m := back_flames.process_material as ParticleProcessMaterial
		var core_m := core_flames.process_material as ParticleProcessMaterial
		back_m.color_ramp = _ramp([Color(o, 0.0), Color(o, 0.8), Color(o.darkened(0.4), 0.5), Color(o.darkened(0.8), 0.0)])
		core_m.color_ramp = _ramp([Color(c, 0.0), Color(c, 0.55), Color(o, 0.25), Color(o, 0.0)])
		# rainbow: every flame gets its own hue
		var hues: GradientTexture1D = null
		if a.get("rainbow", false):
			var cols := []
			for i in 7:
				cols.append(Color.from_hsv(i / 6.0, 0.85, 1.0))
			hues = _ramp(cols)
		back_m.color_initial_ramp = hues
		core_m.color_initial_ramp = hues
	else:
		aura_col = Color(0.55, 0.5, 0.45)
	_apply_colour()


func laugh() -> void:
	_laugh = 1.0


## The aura's colour also lights the head from behind and fills the eyes.
func _apply_colour() -> void:
	if rim_light:
		rim_light.light_color = aura_col
	if eye_mat:
		eye_mat.emission = aura_col
		eye_mat.albedo_color = aura_col


func _process(delta: float) -> void:
	_t += delta
	_laugh = maxf(0.0, _laugh - delta * 1.2)
	if head == null:
		return
	if AURAS[aura_id].get("rainbow", false):
		aura_col = Color.from_hsv(fmod(_t * 0.15, 1.0), 0.8, 1.0)
		_apply_colour()
	var yaw := 0.0
	var pitch := 0.0
	if follow_mouse:
		var m := get_local_mouse_position()
		yaw = clampf(m.x / 700.0, -0.45, 0.45)
		pitch = clampf(m.y / 900.0, -0.25, 0.25)
	else:
		yaw = sin(_t * 0.5) * 0.25
	head.rotation.y = lerpf(head.rotation.y, yaw, minf(1.0, delta * 4.0))
	head.rotation.x = lerpf(head.rotation.x, pitch, minf(1.0, delta * 4.0))
	head.position.y = sin(_t * 1.6) * _float
	if jaw:
		var chatter := maxf(0.0, sin(_t * 2.1)) * 0.12
		if _laugh > 0.0:
			chatter = absf(sin(_t * 28.0)) * 0.35 * _laugh
		jaw.rotation.x = chatter
	else:
		# jawless heads shake with laughter instead
		head.rotation.z = sin(_t * 30.0) * 0.12 * _laugh
		head.position.y += absf(sin(_t * 15.0)) * 0.08 * _laugh
	if eye_mat:
		eye_mat.emission_energy_multiplier = 2.5 + 1.2 * sin(_t * 3.0) + 3.0 * _laugh
	rim_light.light_energy = 4.0 + 1.0 * sin(_t * 5.0) * sin(_t * 1.7)


# ------------------------------------------------------------ 3D building blocks

func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D = null, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.rotation_degrees = rot
	(parent if parent else head).add_child(mi)
	return mi


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 40
	s.rings = 20
	return s


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _cone(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 24
	return c


func _cyl(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 32
	return c


func _mat(col: Color, rough := 0.6, metal := 0.0, rim := 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if rim > 0.0:
		m.rim_enabled = true
		m.rim = rim
	return m


func _bone() -> StandardMaterial3D:
	return _mat(Color(0.9, 0.85, 0.74), 0.55, 0.0, 0.4)


func _ice() -> StandardMaterial3D:
	var m := _mat(Color(0.55, 0.82, 1.0, 0.82), 0.08, 0.3, 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(0.15, 0.4, 0.8)
	m.emission_energy_multiplier = 0.4
	m.rim_tint = 0.2
	return m


func _dark() -> StandardMaterial3D:
	return _mat(Color(0.04, 0.03, 0.03), 1.0, 0.0, 0.0)


func _steel() -> StandardMaterial3D:
	return _mat(Color(0.7, 0.72, 0.78), 0.35, 0.55, 0.3)


func _gold() -> StandardMaterial3D:
	return _mat(Color(0.9, 0.7, 0.3), 0.3, 1.0, 0.0)


## Glowing material in the aura's colour (eyes, lights); one per head.
func _eyes() -> StandardMaterial3D:
	if eye_mat == null:
		eye_mat = StandardMaterial3D.new()
		eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		eye_mat.emission_enabled = true
		eye_mat.emission_energy_multiplier = 3.0
	return eye_mat


func _new_jaw(pivot: Vector3) -> Node3D:
	jaw = Node3D.new()
	jaw.position = pivot
	head.add_child(jaw)
	return jaw


# ------------------------------------------------------------------ heads

func _skull(mat: StandardMaterial3D) -> void:
	var dark := _dark()
	_mesh(_sphere(0.78), mat, Vector3(0, 0.28, -0.05), null, Vector3(1.0, 1.0, 1.08))      # cranium
	_mesh(_sphere(0.56), mat, Vector3(0, -0.18, 0.2), null, Vector3(1.05, 0.85, 0.92))     # face
	for sx in [-1.0, 1.0]:
		_mesh(_sphere(0.2), mat, Vector3(0.42 * sx, -0.22, 0.42))                          # cheekbones
		_mesh(_sphere(0.2), dark, Vector3(0.27 * sx, -0.04, 0.6), null, Vector3(1.0, 1.1, 0.8))  # sockets
		_mesh(_sphere(0.075), _eyes(), Vector3(0.27 * sx, -0.04, 0.7))
	var nose := PrismMesh.new()
	nose.size = Vector3(0.17, 0.2, 0.1)
	_mesh(nose, dark, Vector3(0, -0.3, 0.72), null, Vector3.ONE, Vector3(0, 0, 180))
	_mesh(_box(Vector3(0.62, 0.16, 0.42)), mat, Vector3(0, -0.55, 0.36))                   # upper jaw
	for i in 8:
		var x := -0.245 + i * 0.07
		_mesh(_box(Vector3(0.06, 0.12, 0.05)), mat, Vector3(x, -0.66, 0.56 - absf(x) * 0.35))
	var j := _new_jaw(Vector3(0, -0.5, 0.0))
	_mesh(_box(Vector3(0.6, 0.14, 0.5)), mat, Vector3(0, -0.32, 0.34), j)
	for i in 8:
		var x := -0.245 + i * 0.07
		_mesh(_box(Vector3(0.06, 0.1, 0.05)), mat, Vector3(x, -0.22, 0.56 - absf(x) * 0.35), j)


## Red-skinned demon: curled horns, pointed ears, a heavy brow and fangs.
func _demon() -> void:
	var skin := _mat(Color(0.72, 0.12, 0.08), 0.45, 0.0, 0.5)
	var horn := _mat(Color(0.16, 0.12, 0.1), 0.35, 0.2, 0.3)
	var dark := _dark()
	var fang := _bone()
	_mesh(_sphere(0.7), skin, Vector3(0, 0.18, 0), null, Vector3(1.0, 1.05, 1.0))          # head
	_mesh(_sphere(0.46), skin, Vector3(0, -0.3, 0.22), null, Vector3(1.0, 0.8, 0.9))        # muzzle
	_mesh(_box(Vector3(0.95, 0.14, 0.3)), skin, Vector3(0, 0.12, 0.52), null, Vector3.ONE, Vector3(-12, 0, 0))  # brow
	for sx in [-1.0, 1.0]:
		# horns: three cone segments curling out and up
		var base := Vector3(0.4 * sx, 0.5, 0.1)
		_mesh(_cone(0.17, 0.36), horn, base, null, Vector3.ONE, Vector3(0, 0, -60 * sx))
		_mesh(_cone(0.12, 0.3), horn, base + Vector3(0.26 * sx, 0.14, 0), null, Vector3.ONE, Vector3(0, 0, -25 * sx))
		_mesh(_cone(0.08, 0.24), horn, base + Vector3(0.34 * sx, 0.36, 0), null, Vector3.ONE, Vector3(0, 0, 10 * sx))
		# pointed ears
		_mesh(_cone(0.1, 0.42), skin, Vector3(0.72 * sx, 0.1, -0.05), null, Vector3(1, 1, 0.5), Vector3(0, 0, -75 * sx))
		# slanted glowing eyes in dark sockets
		_mesh(_sphere(0.15), dark, Vector3(0.24 * sx, 0.0, 0.56), null, Vector3(1.3, 0.7, 0.6), Vector3(0, 0, -18 * sx))
		_mesh(_box(Vector3(0.2, 0.06, 0.05)), _eyes(), Vector3(0.24 * sx, 0.0, 0.64), null, Vector3.ONE, Vector3(0, 0, -18 * sx))
		_mesh(_sphere(0.05), dark, Vector3(0.07 * sx, -0.26, 0.64))                         # nostrils
	var j := _new_jaw(Vector3(0, -0.42, 0.1))
	_mesh(_sphere(0.34), skin, Vector3(0, -0.12, 0.18), j, Vector3(1.1, 0.55, 0.9))          # chin
	for sx in [-1.0, 1.0]:
		var f := PrismMesh.new()
		f.size = Vector3(0.08, 0.2, 0.06)
		_mesh(f, fang, Vector3(0.16 * sx, -0.45, 0.6), null, Vector3.ONE, Vector3(0, 0, 180))  # upper fangs
		_mesh(_cone(0.04, 0.14), fang, Vector3(0.24 * sx, 0.02, 0.42), j)                   # lower tusks


## A hood with nothing inside but two glowing eyes; floats more than the rest.
func _wraith() -> void:
	_float = 0.09
	var cloth := _mat(Color(0.26, 0.22, 0.32), 0.95, 0.0, 0.8)
	var void_m := StandardMaterial3D.new()
	void_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	void_m.albedo_color = Color(0.0, 0.0, 0.01)
	_mesh(_sphere(0.78), cloth, Vector3(0, 0.12, -0.08), null, Vector3(1.0, 1.15, 1.0))     # hood
	_mesh(_cone(0.42, 0.7), cloth, Vector3(0, 0.78, -0.45), null, Vector3.ONE, Vector3(-55, 0, 0))  # hood tip
	_mesh(_sphere(0.56), void_m, Vector3(0, -0.02, 0.36), null, Vector3(0.95, 1.15, 0.7))   # the dark inside
	var rim := TorusMesh.new()
	rim.inner_radius = 0.5
	rim.outer_radius = 0.62
	_mesh(rim, cloth, Vector3(0, -0.02, 0.5), null, Vector3(1.0, 1.2, 1.0), Vector3(90, 0, 0))  # hood edge
	for sx in [-1.0, 1.0]:
		_mesh(_sphere(0.09), _eyes(), Vector3(0.2 * sx, 0.06, 0.78), null, Vector3(1.0, 0.75, 0.5))
	# shoulders of the cloak
	_mesh(_sphere(0.8), cloth, Vector3(0, -1.05, -0.1), null, Vector3(1.3, 0.6, 0.9))


## A carved pumpkin lit from inside by the aura's colour.
func _pumpkin() -> void:
	var rind := _mat(Color(0.95, 0.45, 0.08), 0.5, 0.0, 0.35)
	var stem := _mat(Color(0.25, 0.35, 0.12), 0.8)
	for i in 8:
		var a := TAU * i / 8.0
		_mesh(_sphere(0.44), rind, Vector3(sin(a) * 0.32, -0.02, cos(a) * 0.32), null,
			Vector3(0.75, 1.15, 0.75), Vector3(0, rad_to_deg(a), 0))                       # ribs
	_mesh(_sphere(0.6), rind, Vector3(0, -0.02, 0), null, Vector3(1.05, 0.85, 1.05))
	_mesh(_cyl(0.07, 0.32), stem, Vector3(0.03, 0.56, 0), null, Vector3.ONE, Vector3(0, 0, -12))
	# carved face: everything glows in the aura's colour
	var glow := _eyes()
	for sx in [-1.0, 1.0]:
		var eye := PrismMesh.new()
		eye.size = Vector3(0.26, 0.22, 0.05)
		_mesh(eye, glow, Vector3(0.24 * sx, 0.14, 0.7), null, Vector3.ONE, Vector3(-12, 0, 0))
	var nose := PrismMesh.new()
	nose.size = Vector3(0.12, 0.12, 0.05)
	_mesh(nose, glow, Vector3(0, -0.04, 0.74), null, Vector3.ONE, Vector3(-8, 0, 0))
	_mesh(_box(Vector3(0.62, 0.13, 0.05)), glow, Vector3(0, -0.28, 0.69), null, Vector3.ONE, Vector3(8, 0, 0))  # grin
	for i in 2:
		var x := -0.1 + i * 0.2
		_mesh(_box(Vector3(0.08, 0.07, 0.06)), rind, Vector3(x, -0.24, 0.71), null, Vector3.ONE, Vector3(8, 0, 0))  # teeth
	for sx in [-1.0, 1.0]:
		_mesh(_box(Vector3(0.12, 0.09, 0.05)), glow, Vector3(0.33 * sx, -0.2, 0.64), null, Vector3.ONE, Vector3(8, 0, 30 * sx))  # grin corners
	var inner := OmniLight3D.new()
	inner.position = Vector3(0, 0, 0.9)
	inner.omni_range = 1.4
	inner.light_energy = 0.8
	head.add_child(inner)


## Bearded raider in a horned helmet with a nose guard.
func _raider() -> void:
	var skin := _mat(Color(0.86, 0.62, 0.48), 0.6, 0.0, 0.2)
	var beard := _mat(Color(0.72, 0.36, 0.12), 0.9, 0.0, 0.4)
	var steel := _steel()
	var horn := _mat(Color(0.92, 0.86, 0.72), 0.45)
	var leather := _mat(Color(0.35, 0.2, 0.1), 0.8)
	_mesh(_sphere(0.62), skin, Vector3(0, 0.02, 0.05))                                      # face
	_mesh(_sphere(0.68), steel, Vector3(0, 0.3, 0), null, Vector3(1.0, 0.78, 1.0))          # helmet dome
	var band := TorusMesh.new()
	band.inner_radius = 0.6
	band.outer_radius = 0.72
	_mesh(band, leather, Vector3(0, 0.22, 0), null, Vector3(1.0, 1.4, 1.0))
	_mesh(_box(Vector3(0.1, 0.4, 0.08)), steel, Vector3(0, 0.08, 0.66))                     # nose guard
	for sx in [-1.0, 1.0]:
		var base := Vector3(0.62 * sx, 0.42, 0)
		_mesh(_cone(0.17, 0.46), horn, base, null, Vector3.ONE, Vector3(0, 0, -70 * sx))
		_mesh(_cone(0.11, 0.38), horn, base + Vector3(0.34 * sx, 0.24, 0), null, Vector3.ONE, Vector3(0, 0, -25 * sx))
		_mesh(_sphere(0.1), _dark(), Vector3(0.22 * sx, 0.05, 0.55), null, Vector3(1.1, 0.7, 0.6))
		_mesh(_sphere(0.05), _eyes(), Vector3(0.22 * sx, 0.05, 0.62))
		_mesh(_box(Vector3(0.26, 0.07, 0.08)), beard, Vector3(0.22 * sx, 0.17, 0.6), null, Vector3.ONE, Vector3(0, 0, 10 * sx))  # brows
		_mesh(_sphere(0.17), beard, Vector3(0.16 * sx, -0.24, 0.6), null, Vector3(1.3, 0.55, 0.7), Vector3(0, 0, -15 * sx))  # moustache
	var j := _new_jaw(Vector3(0, -0.3, 0.05))
	_mesh(_sphere(0.5), beard, Vector3(0, -0.28, 0.25), j, Vector3(1.05, 1.0, 0.75))         # beard
	for sx in [-1.0, 1.0]:
		_mesh(_cyl(0.07, 0.4), beard, Vector3(0.18 * sx, -0.72, 0.38), j)                   # braids
		_mesh(_cyl(0.08, 0.06), _gold(), Vector3(0.18 * sx, -0.86, 0.38), j)


## Boxy robot with a visor screen, antenna and a grille mouth.
func _robot() -> void:
	var body := _mat(Color(0.32, 0.5, 0.62), 0.4, 0.4, 0.3)
	var plate := _mat(Color(0.8, 0.82, 0.85), 0.35, 0.5, 0.2)
	var screen := _mat(Color(0.02, 0.03, 0.05), 0.15, 0.4)
	_mesh(_box(Vector3(1.18, 1.0, 1.0)), body, Vector3(0, 0.12, 0))                         # head
	_mesh(_box(Vector3(1.24, 0.1, 1.06)), plate, Vector3(0, 0.6, 0))                         # top trim
	_mesh(_box(Vector3(0.96, 0.4, 0.06)), screen, Vector3(0, 0.22, 0.51))                    # visor
	var eye_mesh := _box(Vector3(0.2, 0.14, 0.03))
	for sx in [-1.0, 1.0]:
		_mesh(eye_mesh, _eyes(), Vector3(0.22 * sx, 0.24, 0.55))
		var bolt := _cyl(0.17, 0.12)
		_mesh(bolt, plate, Vector3(0.64 * sx, 0.12, 0), null, Vector3.ONE, Vector3(0, 0, 90))  # ear bolts
		_mesh(_cyl(0.08, 0.14), _eyes(), Vector3(0.7 * sx, 0.12, 0), null, Vector3.ONE, Vector3(0, 0, 90))
	_mesh(_cyl(0.03, 0.4), plate, Vector3(0.3, 0.85, 0))                                     # antenna
	_mesh(_sphere(0.07), _eyes(), Vector3(0.3, 1.08, 0))
	var j := _new_jaw(Vector3(0, -0.3, 0.0))
	_mesh(_box(Vector3(1.0, 0.26, 0.9)), plate, Vector3(0, -0.12, 0.08), j)                   # jaw plate
	for i in 5:
		_mesh(_box(Vector3(0.1, 0.12, 0.04)), screen, Vector3(-0.3 + i * 0.15, -0.1, 0.54), j)  # grille slots


func _knight() -> void:
	var steel := _steel()
	var gold := _gold()
	var body := CylinderMesh.new()
	body.top_radius = 0.66
	body.bottom_radius = 0.6
	body.height = 1.0
	body.radial_segments = 48
	_mesh(body, steel, Vector3(0, -0.15, 0))
	_mesh(_sphere(0.66), steel, Vector3(0, 0.35, 0), null, Vector3(1.0, 0.8, 1.0))
	_mesh(_box(Vector3(0.08, 1.2, 0.1)), gold, Vector3(0, 0.1, 0.64))                       # nose guard
	_mesh(_box(Vector3(1.0, 0.12, 0.2)), _dark(), Vector3(0, 0.05, 0.56))                   # visor slit
	for sx in [-1.0, 1.0]:
		_mesh(_box(Vector3(0.22, 0.05, 0.05)), _eyes(), Vector3(0.24 * sx, 0.05, 0.64))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.6
	ring.outer_radius = 0.7
	_mesh(ring, gold, Vector3(0, -0.62, 0))
	_mesh(_box(Vector3(0.1, 0.32, 1.0)), gold, Vector3(0, 0.95, -0.05))                     # crest
	for i in 6:
		_mesh(_sphere(0.05), gold, Vector3(0.45, -0.35 + i * 0.12, 0.42))
		_mesh(_sphere(0.05), gold, Vector3(-0.45, -0.35 + i * 0.12, 0.42))


# ------------------------------------------------------------ aura particles

static func _ramp(cols: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array()
	g.colors = PackedColorArray()
	for i in cols.size():
		g.add_point(float(i) / (cols.size() - 1), cols[i])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


## Flames rising from the rim of the portrait. `core`: the brighter, smaller
## inner layer drawn in front with additive light.
func _flames(core: bool) -> GPUParticles2D:
	var k := radius / 92.0
	var m := ParticleProcessMaterial.new()
	m.particle_flag_disable_z = true
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	m.emission_ring_axis = Vector3(0, 0, 1)
	# the outer layer starts at the frame's edge (owners draw a rim to about R + 14)
	m.emission_ring_radius = radius + (2.0 * k if core else 16.0)
	m.emission_ring_inner_radius = radius - (6.0 * k if core else -6.0)
	m.emission_ring_height = 0.0
	m.direction = Vector3(0, -1, 0)
	m.spread = 15.0
	m.initial_velocity_min = (25.0 if core else 40.0) * k
	m.initial_velocity_max = (55.0 if core else 90.0) * k
	m.gravity = Vector3(0, -50, 0) * k
	m.scale_min = (0.25 if core else 0.5) * maxf(k, 0.8)
	m.scale_max = (0.45 if core else 0.9) * maxf(k, 0.8)
	var c := Curve.new()
	c.add_point(Vector2(0, 0.5))
	c.add_point(Vector2(0.3, 1.0))
	c.add_point(Vector2(1, 0.0))
	var ct := CurveTexture.new()
	ct.curve = c
	m.scale_curve = ct
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 8.0
	m.turbulence_noise_scale = 2.0
	m.turbulence_influence_min = 0.05
	m.turbulence_influence_max = 0.15
	var p := GPUParticles2D.new()
	p.amount = int((70 if core else 110) * clampf(k, 0.6, 1.0))
	p.lifetime = 0.8 if core else 1.1
	p.process_material = m
	p.texture = flame_texture()
	p.visibility_rect = Rect2(-radius * 4, -radius * 4, radius * 8, radius * 8)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD if core else CanvasItemMaterial.BLEND_MODE_MIX
	p.material = mat
	p.emitting = false
	p.visible = false
	(front if core else self as Node).add_child(p)
	return p


## Frost aura: snowflakes circling the portrait and glinting.
func _frost() -> GPUParticles2D:
	var k := radius / 92.0
	var m := ParticleProcessMaterial.new()
	m.particle_flag_disable_z = true
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	m.emission_ring_axis = Vector3(0, 0, 1)
	m.emission_ring_radius = radius + 16.0 * k
	m.emission_ring_inner_radius = radius + 4.0 * k
	m.emission_ring_height = 0.0
	m.gravity = Vector3.ZERO
	m.orbit_velocity_min = 0.12
	m.orbit_velocity_max = 0.22
	m.scale_min = 0.12 * k
	m.scale_max = 0.3 * k
	m.angular_velocity_min = -90.0
	m.angular_velocity_max = 90.0
	m.color_ramp = _ramp([Color(1.2, 1.5, 2.0, 0.0), Color(1.2, 1.5, 2.0, 1.0), Color(0.7, 0.9, 1.3, 0.0)])
	var p := GPUParticles2D.new()
	p.amount = int(60 * clampf(k, 0.6, 1.0))
	p.lifetime = 2.5
	p.process_material = m
	p.texture = flake_texture()
	p.visibility_rect = Rect2(-radius * 4, -radius * 4, radius * 8, radius * 8)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = add
	p.emitting = false
	p.visible = false
	front.add_child(p)
	return p


# ------------------------------------------------------------ particle textures

static var _flame_tex: ImageTexture
static var _flake_tex: ImageTexture


static func flame_texture() -> ImageTexture:
	if _flame_tex == null:
		var w := 48
		var h := 96
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		for y in h:
			for x in w:
				var v := float(y) / h
				var half := 0.5 * pow(v, 0.7) * (1.0 - smoothstep(0.75, 1.0, v) * 0.6)
				var u := absf(x - w / 2.0 + 0.5) / (w / 2.0) * 0.5
				var a := clampf(1.0 - u / half, 0.0, 1.0) if half > 0.0 else 0.0
				a = a * a * smoothstep(0.0, 0.3, v) * (1.0 - smoothstep(0.85, 1.0, v))
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_flame_tex = ImageTexture.create_from_image(img)
	return _flame_tex


## A six-armed snowflake.
static func flake_texture() -> ImageTexture:
	if _flake_tex == null:
		var n := 48
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var p := Vector2(x - n / 2.0 + 0.5, y - n / 2.0 + 0.5) / (n / 2.0)
				var r := p.length()
				var ang := atan2(p.y, p.x)
				var arm := absf(sin(ang * 3.0))  # 0 on the six arms
				var a := (1.0 - smoothstep(0.0, 0.12 / maxf(r, 0.15), arm)) * (1.0 - smoothstep(0.8, 1.0, r))
				a = maxf(a, 1.0 - smoothstep(0.0, 0.22, r))
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_flake_tex = ImageTexture.create_from_image(img)
	return _flake_tex
