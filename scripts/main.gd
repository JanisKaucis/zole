extends Node3D
## Game table: builds the 3D room and drives the game flow.
## Seat 0 is the human player (camera side); play goes clockwise 0 -> 1 -> 2.
##
## Command line (after "--"): --autoplay (bots play every seat), --fast,
## --shot=<file.png> [--shot-delay=<seconds>] to save a screenshot and quit.

signal _human_bid(bid: int)
signal _human_card(card: int)
signal _discard_done
signal _next

const TABLE_Y := 0.768
const SEAT_RADIUS := 1.38
const SEAT_YAW := [0.0, -120.0, 120.0]
const TABLE_CARD_SCALE := 2.2
const HAND_CARD_SCALE := 1.22
const ROSTER := [
	{"kind": "bear", "name": "Brencis the Bear", "boldness": 0.5},
	{"kind": "fox", "name": "Lība the Fox", "boldness": 1.0},
	{"kind": "hare", "name": "Ziķeris the Hare", "boldness": -0.8},
	{"kind": "hedgehog", "name": "Edgars the Hedgehog", "boldness": -0.3},
]

var hud: Hud
var camera: Camera3D
var game: ZoleMatch
var deal: ZoleDeal
var bots := [null, null, null]
var animals := [null, null, null]
var names := ["You", "", ""]
var cards := {}          # card id -> CardNode
var piles := [0, 0, 0]   # cards in each seat's won-tricks pile
var dealer_chip: MeshInstance3D
var autoplay := false
var quickstart := false
var speed := 1.0
var shot_path := ""
var shot_delay := 9.0
var _mode := ""          # "", "play", "discard"
var _legal := []
var _selected := []


func _ready() -> void:
	_parse_args()
	get_viewport().physics_object_picking = true
	_build_world()
	hud = Hud.new()
	add_child(hud)
	hud.start_requested.connect(_start)
	hud.bid_chosen.connect(func(b: int) -> void: _human_bid.emit(b))
	hud.discard_confirmed.connect(func() -> void: _discard_done.emit())
	hud.next_pressed.connect(func() -> void: _next.emit())
	_place_animals(0, 1)
	var art := CardArt.new()
	add_child(art)
	await art.generate()
	if autoplay or quickstart:
		_start({"all_pass": ZoleRules.AllPass.TABLE, "small_zole": false, "level": ZoleBot.Level.NORMAL})
	else:
		hud.show_menu()
	if shot_path != "":
		_screenshot_later()


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--autoplay":
			autoplay = true
		elif a == "--quickstart":
			quickstart = true
		elif a == "--fast":
			speed = 3.0
		elif a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a.begins_with("--shot-delay="):
			shot_delay = a.substr(13).to_float()


func _screenshot_later() -> void:
	await get_tree().create_timer(shot_delay).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png(shot_path)
	print("Screenshot saved: ", shot_path)
	get_tree().quit()


func _wait(t: float) -> void:
	await get_tree().create_timer(t / speed).timeout


# ------------------------------------------------------------------ world

func _mat(c: Color, rough: float = 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cyl(r_top: float, r_bot: float, h: float, segments: int = 48) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segments
	return c


func _build_world() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.08, 0.06, 0.05)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.5, 0.42)
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.ssao_enabled = true
	e.glow_enabled = true
	e.glow_intensity = 0.3
	e.glow_hdr_threshold = 1.6
	we.environment = e
	add_child(we)

	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.25, 0)
	lamp.light_color = Color(1.0, 0.84, 0.62)
	lamp.light_energy = 2.4
	lamp.omni_range = 7.0
	lamp.shadow_enabled = true
	add_child(lamp)
	var shade_mat := _mat(Color(0.75, 0.45, 0.2), 0.6)
	shade_mat.emission_enabled = true
	shade_mat.emission = Color(1.0, 0.6, 0.3)
	shade_mat.emission_energy_multiplier = 0.4
	shade_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var shade := _mesh(_cyl(0.12, 0.36, 0.24), shade_mat, Vector3(0, 2.42, 0))
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh(_cyl(0.006, 0.006, 1.2, 8), _mat(Color(0.1, 0.1, 0.1)), Vector3(0, 3.1, 0))

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-50, 35, 0)
	fill.light_energy = 0.3
	fill.light_color = Color(0.7, 0.78, 1.0)
	add_child(fill)

	# room
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(12, 12)
	_mesh(floor_mesh, _mat(Color(0.33, 0.2, 0.12), 0.7), Vector3.ZERO)
	var wall_mat := _mat(Color(0.22, 0.3, 0.24), 0.95)
	for i in 4:
		var wall := BoxMesh.new()
		wall.size = Vector3(12, 3.6, 0.1)
		var w := _mesh(wall, wall_mat, Vector3(0, 1.8, 0))
		w.rotation.y = i * PI / 2.0
		w.position = w.basis * Vector3(0, 0, -4.2) + Vector3(0, 1.8, 0)

	# table
	var wood := _mat(Color(0.4, 0.23, 0.12), 0.55)
	_mesh(_cyl(1.06, 1.06, 0.06), wood, Vector3(0, 0.73, 0))
	_mesh(_cyl(0.93, 0.93, 0.006), _mat(Color(0.1, 0.32, 0.2), 0.95), Vector3(0, 0.763, 0))
	_mesh(_cyl(0.09, 0.12, 0.7), wood, Vector3(0, 0.35, 0))
	_mesh(_cyl(0.45, 0.5, 0.05), wood, Vector3(0, 0.025, 0))

	var chip_mat := _mat(Color(0.95, 0.9, 0.75), 0.4)
	dealer_chip = _mesh(_cyl(0.035, 0.035, 0.012, 24), chip_mat, Vector3(0, TABLE_Y, 0))
	var chip_label := Label3D.new()
	chip_label.text = "D"
	chip_label.font_size = 48
	chip_label.pixel_size = 0.0008
	chip_label.outline_size = 0
	chip_label.modulate = Color(0.5, 0.1, 0.1)
	chip_label.rotation_degrees.x = -90
	chip_label.position.y = 0.0065
	dealer_chip.add_child(chip_label)
	dealer_chip.visible = false

	camera = Camera3D.new()
	camera.fov = 50.0
	add_child(camera)
	camera.position = Vector3(0, 1.58, 1.72)
	camera.look_at(Vector3(0, 0.7, -0.05))


func _seat_basis(seat: int) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(SEAT_YAW[seat]))


func _place_animals(first: int, second: int) -> void:
	for s in [1, 2]:
		if animals[s] != null:
			animals[s].queue_free()
	var picks := [first, second]
	for k in 2:
		var seat: int = k + 1
		var info: Dictionary = ROSTER[picks[k]]
		var a := Animal.new()
		add_child(a)
		a.build(info["kind"])
		a.transform = Transform3D(_seat_basis(seat), _seat_basis(seat) * Vector3(0, 0, SEAT_RADIUS))
		a.look_target = Vector3(0, TABLE_Y, 0)
		animals[seat] = a
		names[seat] = info["name"]


# ------------------------------------------------------------------ layout

func _hand_transform(seat: int, i: int, n: int) -> Transform3D:
	var k := i - (n - 1) / 2.0
	if seat == 0:
		# The player's hand is held in front of the camera, facing it squarely.
		var spacing := minf(0.072, 0.58 / maxf(1.0, n - 1))
		var cb := Basis(Vector3.RIGHT, deg_to_rad(78.0)) * Basis(Vector3.UP, deg_to_rad(-k * 2.2))
		# later cards sit slightly in front, so the fan overlaps left-to-right
		# The arc is applied within the card plane (along the card's "up" axis) so every
		# card stays parallel; the offset along the normal then sets a clean stacking order.
		var cp := Vector3(k * spacing, -0.18, -0.75) - cb.z * (-k * k * 0.003) + cb.y * (i * 0.004)
		return camera.global_transform * Transform3D(cb.scaled(Vector3.ONE * HAND_CARD_SCALE), cp)
	var b := Basis(Vector3.RIGHT, deg_to_rad(72.0)) * Basis(Vector3.UP, deg_to_rad(-k * 6.0))
	var pos := Vector3(0, 1.0, 1.12) + Vector3(k * 0.026, -k * k * 0.0025, 0) + b.y * (i * 0.004)
	return Transform3D(_seat_basis(seat), Vector3.ZERO) * Transform3D(b.scaled(Vector3.ONE * 0.75), pos)


func _trick_transform(seat: int, order: int) -> Transform3D:
	# trick area sits a little toward the far side so the player's hand never covers it
	var p := _seat_basis(seat) * Vector3(0, 0, 0.3) + Vector3(0, 0, -0.1)
	p.y = TABLE_Y + 0.003 * (order + 1)
	return Transform3D(Basis(Vector3.UP, deg_to_rad(randf_range(-7, 7))).scaled(Vector3.ONE * TABLE_CARD_SCALE), p)


func _pile_transform(seat: int, k: int) -> Transform3D:
	var p := _seat_basis(seat) * Vector3(0.52, 0, 0.6)
	p.y = TABLE_Y + 0.0015 * (k + 1)
	var b := _seat_basis(seat) * Basis(Vector3.UP, deg_to_rad(20.0 + (k % 3) * 4.0)) * Basis(Vector3.BACK, PI)
	return Transform3D(b, p)


func _talon_transform(i: int) -> Transform3D:
	# the talon waits on the far side of the table, out of the way of tricks
	return Transform3D(Basis(Vector3.BACK, PI).scaled(Vector3.ONE * 1.4), Vector3(-0.09 + 0.18 * i, TABLE_Y + 0.002, -0.6))


func _layout_hand(seat: int, dur: float = 0.25) -> void:
	var h: Array = deal.hands[seat]
	if seat == 0:
		h = Cards.sorted_hand(h)
	for i in h.size():
		var cn: CardNode = cards[h[i]]
		cn.set_home(_hand_transform(seat, i, h.size()), dur / speed)


# ------------------------------------------------------------------ game flow

func _start(settings: Dictionary) -> void:
	var rules := ZoleRules.create(settings["all_pass"], settings["small_zole"])
	game = ZoleMatch.new(rules)
	var order := [0, 1, 2, 3]
	order.shuffle()
	_place_animals(order[0], order[1])
	var level: int = settings["level"]
	for s in 3:
		if s == 0 and not autoplay:
			continue
		var boldness: float = ROSTER[order[s - 1]]["boldness"] if s > 0 else 0.0
		bots[s] = ZoleBot.new(level, boldness)
	_game_loop()


func _is_bot(seat: int) -> bool:
	return bots[seat] != null


func _game_loop() -> void:
	while true:
		await _play_deal()
		if autoplay:
			await _wait(2.0)
		else:
			await _next


func _refresh_scores() -> void:
	hud.update_scores(names, game.scores, game.dealer, game.personal_pules, game.collective_pules,
		game.deal_no, game.rules.all_pass == ZoleRules.AllPass.PULE)


func _look_all(target: Vector3) -> void:
	for s in [1, 2]:
		if animals[s] != null:
			animals[s].look_target = target


func _seat_head(seat: int) -> Vector3:
	return _seat_basis(seat) * Vector3(0, 1.2, SEAT_RADIUS)


func _say(seat: int, text: String) -> void:
	if seat == 0:
		hud.set_status("You: " + text)
	elif animals[seat] != null:
		animals[seat].say(text)


func _play_deal() -> void:
	for cn in cards.values():
		cn.queue_free()
	cards.clear()
	piles = [0, 0, 0]
	deal = game.new_deal()
	_refresh_scores()
	dealer_chip.visible = true
	var chip_pos := _seat_basis(deal.dealer) * Vector3(-0.62, 0, 0.45)
	dealer_chip.position = Vector3(chip_pos.x, TABLE_Y + 0.006, chip_pos.z)

	# create the deck at the dealer's spot
	var deck_spot := _seat_basis(deal.dealer) * Vector3(0.3, 0, 0.62)
	var all := Cards.full_deck()
	for i in all.size():
		var cn := CardNode.new()
		add_child(cn)
		cn.setup(all[i])
		cn.global_transform = Transform3D(Basis(Vector3.BACK, PI), Vector3(deck_spot.x, TABLE_Y + 0.002 + i * 0.0006, deck_spot.z))
		cn.clicked.connect(_on_card_clicked)
		cn.hover_changed.connect(_on_card_hover)
		cards[all[i]] = cn

	hud.set_status("%s deals" % _name(deal.dealer))
	await _animate_deal()

	# ---- bidding
	while deal.phase == ZoleDeal.Phase.BIDDING:
		var seat := deal.turn
		var bid: int
		_look_all(_seat_head(seat) if seat != 0 else camera.global_position)
		if _is_bot(seat):
			hud.set_status("%s is thinking…" % _name(seat))
			_set_thinking(seat, true)
			await _wait(0.9)
			bid = bots[seat].choose_bid(deal, seat)
			_set_thinking(seat, false)
		else:
			hud.set_status("Your call")
			hud.show_bids(deal.legal_bids(), "Take the talon as the Big One, go Lone Wolf, or pass?")
			bid = await _human_bid
		deal.apply_bid(seat, bid)
		_say(seat, _bid_speech(bid))
		await _wait(0.8)

	if deal.phase == ZoleDeal.Phase.DONE:
		# everyone passed, no table game
		await _finish_deal()
		return

	hud.set_status(_contract_banner())

	# ---- talon pickup and burying
	if deal.phase == ZoleDeal.Phase.DISCARD:
		var d := deal.declarer
		_layout_hand(d, 0.4)
		await _wait(0.6)
		var bury: Array
		if _is_bot(d):
			_set_thinking(d, true)
			await _wait(0.8)
			bury = bots[d].choose_discard(deal, d)
			_set_thinking(d, false)
		else:
			_set_hand_interactive(true)
			_mode = "discard"
			_selected = []
			hud.show_discard(true)
			await _discard_done
			hud.show_discard(false)
			_mode = ""
			bury = _selected.duplicate()
			_set_hand_interactive(false)
		deal.apply_discard(d, bury)
		for c in bury:
			var cn: CardNode = cards[c]
			cn.move_to(_pile_transform(d, piles[d]), 0.4 / speed)
			piles[d] += 1
		_layout_hand(d)
		await _wait(0.5)
		hud.set_status(_contract_banner())

	# ---- play
	while deal.phase == ZoleDeal.Phase.PLAY:
		var seat := deal.turn
		var card: int
		if deal.trick.is_empty():
			_look_all(_seat_head(seat) if seat != 0 else camera.global_position)
		else:
			_look_all(Vector3(0, TABLE_Y, 0))
		if _is_bot(seat):
			_set_thinking(seat, true)
			await _wait(0.55)
			card = bots[seat].choose_play(deal, seat)
			_set_thinking(seat, false)
			if animals[seat] != null:
				animals[seat].gesture_play()
		else:
			hud.set_status("Your turn — play a card")
			_legal = deal.legal_plays(seat)
			_mode = "play"
			_set_hand_interactive(true)
			_refresh_dim()
			card = await _human_card
			_mode = ""
			_set_hand_interactive(false)
			_refresh_dim()
		var order := deal.trick.size()
		var res := deal.play_card(seat, card)
		var cn: CardNode = cards[card]
		cn.move_to(_trick_transform(seat, order), 0.3 / speed)
		_layout_hand(seat)
		await _wait(0.35)
		if res["trick_done"]:
			var w: int = res["winner"]
			_look_all(_seat_head(w) if w != 0 else camera.global_position)
			hud.set_status("%s %s the trick" % [_name(w), "take" if w == 0 else "takes"])
			await _wait(0.9)
			for c in res["cards"]:
				cards[c].move_to(_pile_transform(w, piles[w]), 0.35 / speed)
				piles[w] += 1
			await _wait(0.45)
			hud.set_status(_contract_banner())

	await _finish_deal()


func _animate_deal() -> void:
	var sorted_hands := []
	for s in 3:
		sorted_hands.append(Cards.sorted_hand(deal.hands[s]) if s == 0 else deal.hands[s].duplicate())
	for pass_i in 2:
		for k in 3:
			var seat: int = (deal.dealer + 1 + k) % 3
			for n in 4:
				var c: int = deal.hands[seat][pass_i * 4 + n]
				var idx: int = sorted_hands[seat].find(c)
				cards[c].move_to(_hand_transform(seat, idx, 8), 0.35 / speed)
				await _wait(0.05)
		if pass_i == 0:
			for t in 2:
				cards[deal.talon[t]].move_to(_talon_transform(t), 0.35 / speed)
				await _wait(0.06)
	await _wait(0.5)


func _finish_deal() -> void:
	# reveal the talon when nobody used it
	if deal.contract != ZoleDeal.Contract.LIELAIS:
		for t in 2:
			var cn: CardNode = cards[deal.talon[t]]
			var flipped := _talon_transform(t)
			flipped.basis = Basis.IDENTITY.scaled(Vector3.ONE * 1.4)
			cn.move_to(flipped, 0.4 / speed)
	var r := game.finish_deal(deal)
	_refresh_scores()
	_react(r)
	var text := _result_text(r)
	hud.set_status("")
	if autoplay:
		hud.set_status(text[0])
	else:
		hud.show_result(text[0], text[1])
	await _wait(0.1)


func _react(r: Dictionary) -> void:
	var deltas: Array = r["deltas"]
	for s in [1, 2]:
		if animals[s] != null and deltas[s] != 0:
			animals[s].react(deltas[s] > 0)


func _set_thinking(seat: int, on: bool) -> void:
	if animals[seat] != null:
		animals[seat].thinking = on


# ------------------------------------------------------------------ input

func _set_hand_interactive(on: bool) -> void:
	for c in deal.hands[0]:
		var cn: CardNode = cards[c]
		cn.set_interactive(on)
		if not on:
			cn.set_lifted(false)


func _refresh_dim() -> void:
	for c in deal.hands[0]:
		cards[c].set_dimmed(_mode == "play" and not (c in _legal))


func _on_card_clicked(cn: CardNode) -> void:
	if _mode == "play" and cn.card in _legal:
		_human_card.emit(cn.card)
	elif _mode == "discard" and cn.card in deal.hands[0]:
		if cn.card in _selected:
			_selected.erase(cn.card)
			cn.set_lifted(false)
		elif _selected.size() < 2:
			_selected.append(cn.card)
			cn.set_lifted(true)
		hud.set_discard_ready(_selected.size() == 2)


func _on_card_hover(cn: CardNode, hovered: bool) -> void:
	if _mode == "play" and cn.card in _legal:
		cn.set_lifted(hovered)


# ------------------------------------------------------------------ text

func _name(seat: int) -> String:
	return names[seat]


func _bid_speech(bid: int) -> String:
	match bid:
		ZoleDeal.Bid.TAKE:
			return "I'll take it!"
		ZoleDeal.Bid.ZOLE:
			return "Lone Wolf!"
		ZoleDeal.Bid.SMALL_ZOLE:
			return "Ghost!"
	return "Pass"


func _contract_banner() -> String:
	var d := deal.declarer
	match deal.contract:
		ZoleDeal.Contract.LIELAIS:
			return "%s %s the Big One — needs 61 points" % [_name(d), "are" if d == 0 else "is"]
		ZoleDeal.Contract.ZOLE:
			return "%s %s Lone Wolf — alone, without the talon" % [_name(d), "play" if d == 0 else "plays"]
		ZoleDeal.Contract.SMALL_ZOLE:
			return "%s %s Ghost — must take no tricks" % [_name(d), "play" if d == 0 else "plays"]
		ZoleDeal.Contract.TABLE:
			return "Hot Potato — the most tricks loses"
	return ""


func _result_text(r: Dictionary) -> Array:
	var title := ""
	var lines := []
	var d: int = r["declarer"]
	match r["contract"]:
		ZoleDeal.Contract.NONE:
			title = "Everyone passed"
			lines.append("A common jackpot is written." if r["pule_event"] == "pule_written" else "The cards are dealt again.")
		ZoleDeal.Contract.TABLE:
			var losers: Array = r["losers"]
			var who := []
			for s in losers:
				who.append(_name(s))
			title = "Hot Potato: %s lose%s" % [" & ".join(who), "" if losers.size() > 1 or losers[0] == 0 else "s"]
			for s in 3:
				lines.append("%s: %d tricks, %d points" % [_name(s), r["tricks"][s], r["points"][s]])
		_:
			var what: String = {ZoleDeal.Contract.LIELAIS: "Big One", ZoleDeal.Contract.ZOLE: "Lone Wolf",
				ZoleDeal.Contract.SMALL_ZOLE: "Ghost"}[r["contract"]]
			var won: bool = r["won"]
			if d == 0:
				title = "You %s %s!" % ["win" if won else "lose", "as the " + what]
			else:
				title = "%s %s %s" % [_name(d), "wins" if won else "loses", "as the " + what]
			if r["contract"] == ZoleDeal.Contract.SMALL_ZOLE:
				lines.append("Tricks taken: %d" % r["declarer_tricks"])
			else:
				var extra := ""
				if r["contract"] == ZoleDeal.Contract.LIELAIS:
					extra = " (incl. %d buried)" % Cards.sum_points(deal.discarded)
				lines.append("Card points: [b]%d[/b]%s, tricks: %d" % [r["declarer_points"], extra, r["declarer_tricks"]])
				var p: int = r["declarer_points"]
				if r["declarer_tricks"] == 8:
					lines.append("All tricks!")
				elif r["declarer_tricks"] == 0:
					lines.append("Not a single trick!")
				elif p >= 91:
					lines.append("Midsummer! The defenders took 29 or fewer.")
				elif p <= 30:
					lines.append("Midsummer for the defenders — held to 30 or fewer!")
	match r["pule_event"]:
		"personal_added":
			lines.append("%s gets a personal jackpot." % _name(d))
		"own_removed":
			lines.append("%s clears a personal jackpot." % _name(d))
		"collective_won":
			lines.append("%s collects a common jackpot!" % _name(d))
		"personal_won":
			lines.append("%s collects a jackpot from %s!" % [_name(d), _name(r["pule_victim"])])
	lines.append("")
	var deltas: Array = r["deltas"]
	for s in 3:
		var col := "#9be39b" if deltas[s] > 0 else ("#ff8f80" if deltas[s] < 0 else "#dddddd")
		lines.append("%s  [color=%s]%+d[/color]   (total %d)" % [_name(s), col, deltas[s], game.scores[s]])
	return [title, "\n".join(lines)]
