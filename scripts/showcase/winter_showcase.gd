extends Node2D
## Engine showcase for the "winter" table theme: the WinterBoard with large
## props spread around, plus five cards with a frozen foil finish that lift
## under the mouse. The game itself uses the same WinterBoard (the "Winter"
## table skin) with smaller props placed around the edges.
## Run: godot --path . res://scenes/showcase.tscn [-- --shot=<file.png> --shot-delay=<s> --poke-all]

const SIZE := Vector2(1600, 900)
const CARDS := ["Q♣", "Q♠", "J♥", "A♦", "10♦"]

var board: WinterBoard
var card_sprites := []
var _t := 0.0


func _ready() -> void:
	board = WinterBoard.new([
		WinterBoard.Pond.new(Vector2(250, 800)), WinterBoard.Snowman.new(Vector2(110, 540)),
		WinterBoard.Cottage.new(Vector2(160, 190)), WinterBoard.Pine.new(Vector2(1330, 95), 0.8),
		WinterBoard.Pine.new(Vector2(1500, 150), 1.1), WinterBoard.Pine.new(Vector2(1410, 230), 0.9),
		WinterBoard.CrystalBall.new(Vector2(1470, 650))])
	board.field_center = Vector2(800, 430)
	board.field_radii = Vector2(560, 290)
	board.etching = false
	board.extent = Rect2(Vector2.ZERO, SIZE)
	add_child(board)
	_cards()
	await _make_card_art()
	_dev_args()


func _dev_args() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--shot="):
			var delay := 3.0
			for b in args:
				if b.begins_with("--shot-delay="):
					delay = float(b.get_slice("=", 1))
			await get_tree().create_timer(delay).timeout
			get_viewport().get_texture().get_image().save_png(a.get_slice("=", 1))
			get_tree().quit()


func _process(delta: float) -> void:
	_t += delta
	var mouse := get_local_mouse_position()
	# cards lift under the mouse
	for i in card_sprites.size():
		var sp: Sprite2D = card_sprites[i]
		var home: Vector2 = sp.get_meta("home")
		var over := Rect2(home - Vector2(75, 106), Vector2(150, 212)).has_point(mouse)
		var target := home + (Vector2(0, -36) if over else Vector2.ZERO) + Vector2(0, sin(_t * 1.3 + i) * 3.0)
		sp.position = sp.position.lerp(target, minf(1.0, delta * 10.0))
		var sc := 0.5 * (1.12 if over else 1.0)
		sp.scale = sp.scale.lerp(Vector2(sc, sc), minf(1.0, delta * 10.0))


func _cards() -> void:
	var shader: Shader = load("res://shaders/ice_foil.gdshader")
	for i in CARDS.size():
		var sp := Sprite2D.new()
		var home := Vector2(800 + (i - 2) * 118, 800 + absf(i - 2) * 14)
		sp.position = home
		sp.rotation = (i - 2) * 0.09
		sp.scale = Vector2(0.5, 0.5)
		sp.set_meta("home", home)
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("phase", i * 0.13)
		sp.material = mat
		add_child(sp)
		card_sprites.append(sp)


func _make_card_art() -> void:
	var art := CardArt.new()
	add_child(art)
	await art.generate(CardSkin.by_id("classic"))
	for i in CARDS.size():
		for c in Cards.full_deck():
			if Cards.label(c) == CARDS[i]:
				card_sprites[i].texture = CardArt.faces[c]
