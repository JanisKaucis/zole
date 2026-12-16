extends Node2D
## Online client: lobby screens plus the game table, driven by server messages.
##
## The client never knows the opponents' cards. Face-down cards get
## placeholder ids; when a card is revealed (played, thrown in, talon) the
## placeholder labels are swapped so the right node shows the real card.
## Seats are shown rotated so that you always sit at the bottom (view seat 0).
##
## Command line (after "--"): --name=<name> --server=<ws://host:port>
## --autoconnect, --autocreate (dev), --show-ranks (dev), --shot=<file.png> [--shot-delay=<s>]

const T := preload("res://scripts/main_2d.gd")  # table layout shared with the tutorial
const RESULT_SECONDS := 5.0

var net: NetClient
var ui: LobbyUi
var hud: Hud
var table: Node2D
var board: Board2D
var card_layer: Node2D
var art: CardArt
var portraits := [null, null, null]
var cards := {}            # card id -> Card2D
var piles := [0, 0, 0]

var my_name := ""
var server_url := "ws://127.0.0.1:%d" % NetProtocol.DEFAULT_PORT
var autoconnect := false
var autocreate := false        # dev: create a one-round table and get ready
var demo := false              # run a local server and two bot players in this window
const DEMO_PORT := 24682
var shot_path := ""
var shot_delay := 8.0

var names := ["You", "", ""]   # view seats
var my_seat := 0              # server seat
var match_info := {}
var in_match := false          # a match is running on the server
var hands := [[], [], []]      # view seats; opponents hold placeholders
var talon := []
var buried := []
var trick := []
var dealer := 0
var _deal_no := 0
var _guest := false    # logged in as a guest (casual tables only)
var contract := 0
var declarer := -1
var _banner := ""

var _queue := []
var _busy := false
var _mode := ""                # "", "bid", "discard", "play"
var _legal := []
var _selected := []
var _hovered: Card2D
var _clock_v := -1
var _clock_t := 0.0
var _clock_grace := 0.0
var _clock_extra := 0.0
var _clock_warned := false
var _result_skip := false
var _reconnecting := false
var _pending_reset := false    # clear the table once the running animation ends


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--name="):
			my_name = a.substr(7)
		elif a.begins_with("--server="):
			server_url = a.substr(9)
		elif a == "--autoconnect":
			autoconnect = true
		elif a == "--autocreate":
			autocreate = true
		elif a == "--demo":
			demo = true
		elif a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a.begins_with("--shot-delay="):
			shot_delay = a.substr(13).to_float()
	table = Node2D.new()
	add_child(table)
	board = Board2D.new()
	table.add_child(board)
	board.set_skin(BoardSkin.by_id(BoardSkin.saved_id()))  # the table chosen in the main menu
	card_layer = Node2D.new()
	table.add_child(card_layer)
	get_viewport().size_changed.connect(_on_resized)
	_on_resized()

	hud = Hud.new()
	add_child(hud)
	hud.set_compact(true)
	hud.set_quiet(true)
	hud.skins_changed.connect(_on_skins_changed)
	hud.avatar_changed.connect(_on_avatar_changed)
	hud.bid_chosen.connect(func(b: int) -> void:
		if _mode == "bid":
			net.send({"t": "bid", "bid": b})
			_end_turn_ui())
	hud.discard_confirmed.connect(func() -> void:
		if _mode == "discard" and _selected.size() == 2:
			net.send({"t": "discard", "cards": _selected.duplicate()})
			_end_turn_ui())
	hud.throw_in_requested.connect(func() -> void:
		if _mode == "play":
			net.send({"t": "throw_in"})
			_end_turn_ui())
	hud.back_pressed.connect(func() -> void: net.send({"t": "back"}))
	hud.next_pressed.connect(func() -> void: _result_skip = true)
	hud.leave_requested.connect(_leave_match)

	art = CardArt.new()
	add_child(art)
	await art.generate(CardSkin.by_id(CardSkin.saved_id("face")), CardSkin.by_id(CardSkin.saved_id("back")))

	ui = LobbyUi.new()
	add_child(ui)
	ui.demo_requested.connect(func() -> void:
		if not demo:
			demo = true
			_start_demo()
		ui.set_url(server_url))
	ui.connect_requested.connect(func(n: String, url: String) -> void:
		_guest = false
		_connect(n, url))
	ui.guest_requested.connect(func(url: String) -> void:
		_guest = true
		_connect("", url))
	ui.create_requested.connect(func(o: Dictionary) -> void:
		o["t"] = "create_lobby"
		net.send(o))
	ui.join_requested.connect(func(id: int) -> void: net.send({"t": "join_lobby", "id": id}))
	ui.leave_lobby_requested.connect(func() -> void: net.send({"t": "leave_lobby"}))
	ui.ready_toggled.connect(func(on: bool) -> void: net.send({"t": "ready", "on": on}))
	ui.refresh_requested.connect(func() -> void: net.send({"t": "list_lobbies"}))
	ui.tutorial_requested.connect(func() -> void:
		net.close()
		get_tree().change_scene_to_file("res://scenes/main_2d.tscn"))
	ui.logout_requested.connect(func() -> void:
		net.close()
		ui.ratings = {}
		ui.show_connect("", my_name, server_url))

	net = NetClient.new()
	add_child(net)
	net.connected.connect(func() -> void: net.send({"t": "hello", "name": my_name, "guest": _guest, "avatar": Avatar3D.saved_kind()}))
	net.disconnected.connect(_on_disconnected)
	net.message.connect(_on_message)

	if demo:
		_start_demo()
	ui.show_connect("", my_name, server_url)
	if autoconnect and my_name != "":
		_connect(my_name, server_url)
	if shot_path != "":
		_screenshot_later()


## Demo: a server and two bot players inside this window, so the online mode
## can be tried alone (the bots join open tables and play random legal moves).
func _start_demo() -> void:
	var srv := LobbyServer.new()
	add_child(srv)
	var port := DEMO_PORT
	while srv.start(port, "user://demo_players.json") != OK:
		port += 1  # another window already runs a demo
		if port >= DEMO_PORT + 10:
			return
	server_url = "ws://127.0.0.1:%d" % port
	var bot_names := ["Brencis", "Lība"]
	for i in 2:
		var b := BotClient.new()
		b.player_name = bot_names[i]
		b.url = server_url
		b.repeat = true
		b.creates = i == 0 and not autocreate  # one bot opens a table for you to join
		add_child(b)


func _screenshot_later() -> void:
	await get_tree().create_timer(shot_delay).timeout
	get_viewport().get_texture().get_image().save_png(shot_path)
	print("Screenshot saved: ", shot_path)
	get_tree().quit()


func _on_resized() -> void:
	var vs := get_viewport_rect().size
	table.position = ((vs - T.DESIGN) / 2.0).round()
	board.extent = Rect2(-table.position - Vector2(40, 40), vs + Vector2(80, 80))
	board.queue_redraw()


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func v(seat) -> int:
	return (int(seat) - my_seat + 3) % 3


# ------------------------------------------------------------------ connection

func _connect(player_name: String, url: String) -> void:
	my_name = player_name
	server_url = url
	if net.connect_to(url) != OK:
		ui.show_connect("That server address does not work.", my_name, url)


func _on_disconnected() -> void:
	if in_match:
		# keep the table; try to get back in (the server keeps our seat)
		hud.set_status("Connection lost — reconnecting…", true)
		_reconnecting = true
		await _wait(2.0)
		net.connect_to(server_url)
		return
	ui.show_connect("Could not reach the server." if not _reconnecting else "Disconnected from the server.", my_name, server_url)


func _on_message(m: Dictionary) -> void:
	var t: String = m.get("t", "")
	match t:
		"welcome":
			my_name = m["name"]
			ui.set_profile(m["name"], m["ratings"], m.get("guest", false))
			_reconnecting = false
			if not in_match and not _busy and _queue.is_empty():
				ui.show_browser()
				if OS.get_cmdline_user_args().has("--show-ranks"):
					ui.show_ranks_info()
			if autocreate:
				autocreate = false
				net.send({"t": "create_lobby", "mode": "table", "minutes": 0, "ranked": true, "min_rank": -1})
		"lobbies":
			ui.set_lobbies(m["list"], NetProtocol.i(m.get("online", 0)), NetProtocol.i(m.get("playing", 0)))
		"lobby":
			ui.show_lobby(m)
			if m["players"].size() == 3 and OS.get_cmdline_user_args().has("--autocreate"):
				net.send({"t": "ready", "on": true})
		"lobby_left":
			ui.show_browser()
		"error":
			if in_match:
				hud.set_status(m["text"], true)
			elif ui.ratings.is_empty():
				ui.show_connect(m["text"], my_name, server_url)
				net.close()
			else:
				ui.toast(m["text"])
		"snapshot":
			_queue.clear()
			in_match = true
			_reconnecting = false
			_queue.append(m)
			_pump()
		_:
			if t == "match_start":
				in_match = true
			elif not in_match:
				return  # left the match: ignore what was still on the way
			_queue.append(m)
			_pump()


## Game events are played one after another, each with its animation.
func _pump() -> void:
	if _busy:
		return
	_busy = true
	while not _queue.is_empty():
		var m: Dictionary = _queue.pop_front()
		await _apply(m)
		if _pending_reset:
			_pending_reset = false
			_reset_table()
	_busy = false


func _apply(m: Dictionary) -> void:
	match m.get("t", ""):
		"match_start":
			_on_match_start(m)
		"snapshot":
			_on_snapshot(m)
		"deal_start":
			await _on_deal_start(m)
		"bid":
			var s := v(m["seat"])
			_stop_clock(s)
			if s == 0:
				_end_turn_ui()
			portraits[s].say(GameText.bid_speech(NetProtocol.i(m["bid"])))
			await _wait(0.35)
		"contract":
			await _on_contract(m)
		"talon":
			await _on_talon(m)
		"turn":
			_on_turn(m)
		"clock":
			var s := v(m["seat"])
			_set_active(s)
			_start_clock(s, float(m["grace"]), float(m["extra"]))
		"discard":
			await _on_discard(m)
		"play":
			await _on_play(m)
		"throw_in":
			await _on_throw_in(m)
		"deal_end":
			await _on_deal_end(m)
		"away":
			var s := v(m["seat"])
			portraits[s].away = bool(m["on"])
			if s == 0:
				hud.show_away(bool(m["on"]))
				if m["on"]:
					_end_turn_ui()
		"match_end":
			await _on_match_end(m)


# ------------------------------------------------------------------ table setup

func _clear_cards() -> void:
	for cn in cards.values():
		cn.queue_free()
	cards.clear()
	hands = [[], [], []]
	talon = []
	buried = []
	trick = []
	piles = [0, 0, 0]


## Cards and table changed in the settings panel.
## The server keeps the avatar for your next tables; your own portrait changes now.
func _on_avatar_changed(kind: String) -> void:
	net.send({"t": "avatar", "kind": kind})
	if portraits[0] != null and kind != "":
		portraits[0].set_kind(kind)


func _on_skins_changed(face_id: String, back_id: String, board_id: String) -> void:
	BoardSkin.save_id(board_id)
	board.set_skin(BoardSkin.by_id(board_id))
	for p in portraits:
		if p != null:
			p.metal = board.skin.metal
			p.queue_redraw()
	if face_id != CardSkin.saved_id("face") or back_id != CardSkin.saved_id("back"):
		CardSkin.save_id("face", face_id)
		CardSkin.save_id("back", back_id)
		await art.generate(CardSkin.by_id(face_id), CardSkin.by_id(back_id))
		for cn in cards.values():
			cn.refresh_textures()


func _build_portraits(kinds_v: Array) -> void:
	for p in portraits:
		if p != null:
			p.queue_free()
	for s in 3:
		var p := Portrait2D.new()
		table.add_child(p)
		p.position = T.PORTRAIT_POS[s]
		p.metal = board.skin.metal
		p.setup(kinds_v[s], names[s], T.BUBBLE_OFFSET[s])
		p.show_score = false
		portraits[s] = p
	table.move_child(card_layer, -1)


func _on_match_start(m: Dictionary) -> void:
	match_info = m
	my_seat = NetProtocol.i(m["seat"])
	var kinds_v := ["", "", ""]
	for s in 3:
		names[v(s)] = "You" if s == my_seat else m["names"][s]
		kinds_v[v(s)] = m["kinds"][s]
	_clear_cards()
	_build_portraits(kinds_v)
	var ranks: Array = m.get("ranks", [])
	if ranks.size() == 3:
		for s in 3:
			portraits[v(s)].set_rank(ranks[s])
	ui.hide_all()
	hud.hide_result()
	hud.set_leave_available(true)
	_update_info(0)


func _update_info(deal_no: int) -> void:
	hud.set_info("%s · %s · %s   ·   Deal %d" % ["Ranked" if match_info.get("ranked", true) else "Casual",
		NetProtocol.MODE_NAMES.get(match_info.get("mode", "table"), ""),
		NetProtocol.duration_text(NetProtocol.i(match_info.get("minutes", 20))), deal_no + 1])


## Scores go to the scoreboard in the bottom right corner.
func _set_scores(m: Dictionary) -> void:
	var is_pule: bool = match_info.get("mode", "") == "pule"
	var sc := [0, 0, 0]
	var pp := [0, 0, 0]
	for s in 3:
		sc[v(s)] = NetProtocol.i(m["scores"][s])
		pp[v(s)] = NetProtocol.i(m["pules"][s]) if is_pule else 0
		portraits[v(s)].pules = pp[v(s)]
	if m.has("deal_no"):
		_deal_no = NetProtocol.i(m["deal_no"])
	hud.update_scores(names, sc, dealer, pp, NetProtocol.i(m.get("collective", 0)), _deal_no, is_pule)


func _new_card(id: int, pos: Vector2, rot: float, scl: float, z: int, face_up: bool) -> Card2D:
	var cn := Card2D.new()
	card_layer.add_child(cn)
	cn.setup(id)
	cn.move_to(pos, rot, scl, 0.0)
	cn.set_home_z(z)
	cn.set_face_up(face_up)
	cards[id] = cn
	return cn


func _set_active(seat: int) -> void:
	for s in 3:
		portraits[s].active = s == seat


func _set_roles() -> void:
	var role := ""
	match contract:
		ZoleDeal.Contract.LIELAIS:
			role = "lielais"
		ZoleDeal.Contract.ZOLE:
			role = "zole"
		ZoleDeal.Contract.SMALL_ZOLE:
			role = "small_zole"
	for s in 3:
		portraits[s].role = "" if role == "" or declarer < 0 else (role if s == declarer else "mazais")


# ------------------------------------------------------------------ hidden cards

func _swap_identity(x: int, y: int) -> void:
	if x == y:
		return
	var nx: Card2D = cards[x]
	var ny: Card2D = cards[y]
	cards[x] = ny
	cards[y] = nx
	nx.card = y
	ny.card = x
	nx.refresh_textures()
	ny.refresh_textures()
	for loc in [hands[0], hands[1], hands[2], talon, buried]:
		for i in loc.size():
			if loc[i] == x:
				loc[i] = y
			elif loc[i] == y:
				loc[i] = x


## Makes sure the revealed card `x` is shown in seat `s`'s hand.
func _bring(x: int, s: int) -> void:
	if x in hands[s] or hands[s].is_empty():
		return
	_swap_identity(x, hands[s].back())


# ------------------------------------------------------------------ layout

func _hand_place(i: int, n: int) -> Array:
	var spacing := minf(96.0, 740.0 / maxf(1.0, n - 1))
	var k := i - (n - 1) / 2.0
	return [Vector2(800 + k * spacing, T.HAND_Y + k * k * 3.0), k * 0.04]


func _opp_place(seat: int, i: int, n: int) -> Array:
	var k := i - (n - 1) / 2.0
	var c: Vector2 = T.OPP_HAND[seat]
	return [c + Vector2(k * 24, -k * k * 1.6), PI - k * 0.07]


func _layout_hand(seat: int, dur: float = 0.25) -> void:
	if seat == 0:
		hands[0] = Cards.sorted_hand(hands[0])
	var h: Array = hands[seat]
	for i in h.size():
		var cn: Card2D = cards[h[i]]
		var pr: Array = _hand_place(i, h.size()) if seat == 0 else _opp_place(seat, i, h.size())
		cn.set_home_z(10 + i)
		cn.move_to(pr[0], pr[1], T.HAND_SCALE if seat == 0 else T.OPP_SCALE, dur)


func _to_pile(cn: Card2D, seat: int, dur: float = 0.35) -> void:
	var k: int = piles[seat]
	piles[seat] += 1
	cn.set_home_z(5 + k)
	cn.flip_to(false)
	cn.move_to(T.PILE_POS[seat] + Vector2(k * 0.6, -k * 0.9), 0.25 + (k % 3) * 0.05, T.PILE_SCALE, dur)


# ------------------------------------------------------------------ deal flow

func _on_deal_start(m: Dictionary) -> void:
	_end_turn_ui()
	hud.hide_result()
	_clear_cards()
	contract = 0
	declarer = -1
	dealer = v(m["dealer"])
	_set_roles()
	for s in 3:
		portraits[s].is_dealer = s == dealer
	_set_scores(m)
	_update_info(NetProtocol.i(m["deal_no"]))
	var mine := Cards.sorted_hand(NetProtocol.ints(m["hand"]))
	var unknown := Cards.full_deck()
	for c in mine:
		unknown.erase(c)
	hands = [mine, unknown.slice(0, 8), unknown.slice(8, 16)]
	talon = unknown.slice(16, 18)
	var deck_pos: Vector2 = T.PORTRAIT_POS[dealer].lerp(Vector2(800, 470), 0.3)
	var all := Cards.full_deck()
	for i in all.size():
		_new_card(all[i], deck_pos + Vector2(0, -i * 0.5), 0.0, 0.3, i, false)
	hud.set_status("%s deal%s" % [names[dealer], "" if dealer == 0 else "s"])
	# deal 4 + talon 2 + 4, starting left of the dealer
	for pass_i in 2:
		for k in 3:
			var seat: int = (dealer + 1 + k) % 3
			for n in 4:
				var idx := pass_i * 4 + n
				var cn: Card2D = cards[hands[seat][idx]]
				var pr: Array = _hand_place(idx, 8) if seat == 0 else _opp_place(seat, idx, 8)
				cn.set_home_z(10 + idx)
				cn.move_to(pr[0], pr[1], T.HAND_SCALE if seat == 0 else T.OPP_SCALE, 0.32)
				if seat == 0:
					cn.flip_to(true)
				await _wait(0.05)
		if pass_i == 0:
			for t in 2:
				var cn: Card2D = cards[talon[t]]
				cn.set_home_z(8 + t)
				cn.move_to(T.TALON_POS + Vector2(-46 + 92 * t, 0), -0.05 + 0.1 * t, 0.3, 0.32)
				await _wait(0.06)
	await _wait(0.4)


func _on_contract(m: Dictionary) -> void:
	contract = NetProtocol.i(m["contract"])
	declarer = v(m["declarer"])
	_banner = m.get("banner", "")
	_set_roles()
	hud.set_status(_banner)
	if contract == ZoleDeal.Contract.LIELAIS and declarer != 0:
		_set_active(declarer)
		hands[declarer].append_array(talon)
		talon = []
		_layout_hand(declarer, 0.35)
		await _wait(0.35)


## You took the talon: its two real cards join your hand.
func _on_talon(m: Dictionary) -> void:
	var real := NetProtocol.ints(m["cards"])
	for i in real.size():
		_swap_identity(real[i], talon[i])
	for c in real:
		cards[c].flip_to(true)
	hands[0].append_array(real)
	talon = []
	_layout_hand(0, 0.35)
	await _wait(0.35)


func _on_turn(m: Dictionary) -> void:
	var kind: String = m["kind"]
	_legal = NetProtocol.ints(m["legal"])
	_set_active(0)
	match kind:
		"bid":
			hud.set_status("Your call")
			hud.show_bids(_legal, GameText.bid_prompt(_legal))
		"discard":
			_selected = []
			hud.show_discard(true)
		"play":
			hud.set_status("Your turn — play a card")
			hud.set_throw_in_available(bool(m.get("can_throw_in", false)))
	_mode = kind
	_refresh_dim()
	net.send({"t": "turn_shown"})
	_start_clock(0, float(m["grace"]), float(m["extra"]))


func _end_turn_ui() -> void:
	_mode = ""
	_legal = []
	_hovered = null
	hud.hide_bids()
	hud.show_discard(false)
	hud.set_throw_in_available(false)
	_stop_clock(0)
	_refresh_dim()


func _on_discard(m: Dictionary) -> void:
	var s := v(m["seat"])
	var gone := []
	if s == 0 and m.has("cards"):
		gone = NetProtocol.ints(m["cards"])
		_end_turn_ui()
	else:
		gone = [hands[s][0], hands[s][1]]
		buried.append_array(gone)
	for c in gone:
		hands[s].erase(c)
		_to_pile(cards[c], s)
	_layout_hand(s)
	_set_active(-1)
	await _wait(0.3)


func _on_play(m: Dictionary) -> void:
	var s := v(m["seat"])
	var x := NetProtocol.i(m["card"])
	_stop_clock(s)
	if s == 0:
		_end_turn_ui()
	else:
		_bring(x, s)
	_set_active(s)
	hands[s].erase(x)
	var order := trick.size()
	trick.append(x)
	var cn: Card2D = cards[x]
	cn.set_home_z(30 + order)
	cn.flip_to(true)
	cn.move_to(T.TRICK_POS[s], T.TRICK_ROT[s] + randf_range(-0.04, 0.04), T.TABLE_SCALE, 0.3)
	_layout_hand(s)
	await _wait(0.3)
	if m["trick_done"]:
		var w := v(m["winner"])
		_set_active(w)
		hud.set_status("%s %s the trick" % [names[w], "take" if w == 0 else "takes"])
		await _wait(0.75)
		for c in trick:
			_to_pile(cards[c], w)
		trick = []
		await _wait(0.35)
		hud.set_status(_banner)


func _on_throw_in(m: Dictionary) -> void:
	var s := v(m["seat"])
	_stop_clock(s)
	if s == 0:
		_end_turn_ui()
	for srv in 3:
		var vs := v(srv)
		for x in NetProtocol.ints(m["hands"][srv]):
			_bring(x, vs)
		for c in hands[vs]:
			cards[c].flip_to(true)
	portraits[s].say("Cards down!")
	hud.set_status("%s %s the cards" % [names[s], "throw in" if s == 0 else "throws in"])
	await _wait(1.6)


func _on_deal_end(m: Dictionary) -> void:
	_end_turn_ui()
	for s in 3:
		_stop_clock(s)
	_set_active(-1)
	var real := NetProtocol.ints(m["talon"])
	if NetProtocol.i(m["contract"]) != ZoleDeal.Contract.LIELAIS and talon.size() == real.size():
		for i in real.size():
			_swap_identity(real[i], talon[i])
		for c in real:
			cards[c].flip_to(true)
	_set_scores(m)
	var deltas := NetProtocol.ints(m["deltas"])
	for s in 3:
		if deltas[s] != 0:
			portraits[v(s)].react(deltas[s] > 0)
	hud.set_status("")
	hud.show_result(m["title"], m["body"], "OK")
	_result_skip = false
	var t := 0.0
	while t < RESULT_SECONDS and not _result_skip and in_match:
		await _wait(0.1)
		t += 0.1
	hud.hide_result()


func _on_match_end(m: Dictionary) -> void:
	_end_turn_ui()
	in_match = false
	hud.set_leave_available(false)
	hud.show_away(false)
	var lines := []
	if m.get("aborted", false):
		lines.append("Everyone left, so this match does not count.")
	else:
		lines.append("Deals played: %d" % NetProtocol.i(m.get("deals", 0)))
		lines.append("")
		var st: Array = m["standings"].duplicate()
		st.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return NetProtocol.i(a["place"]) < NetProtocol.i(b["place"]))
		for e in st:
			var line := "%d.  %s   [b]%+d[/b]" % [NetProtocol.i(e["place"]), e["name"], NetProtocol.i(e["score"])]
			if m["ranked"] and e.has("rank_after"):
				line += "     " + _rank_change_text(e["rank_before"], e["rank_after"])
			if e.get("leaver", false):
				line += "  (left)"
			lines.append(line)
	hud.show_result("Match over", "\n".join(lines), "Back to lobby")
	_result_skip = false
	while not _result_skip:
		await _wait(0.1)
	hud.hide_result()
	_back_to_lobby()


## "Placement 3/5", "Rank revealed: Gold I", "▲ Silver III → Gold I" …
func _rank_change_text(before: Dictionary, after: Dictionary) -> String:
	var t0 := NetProtocol.i(before.get("tier", RankSystem.UNRANKED))
	var t1 := NetProtocol.i(after.get("tier", RankSystem.UNRANKED))
	var name := "[color=#%s]%s[/color]" % [RankSystem.color_of(t1).lightened(0.2).to_html(false), RankSystem.name_of(t1)]
	if t1 < 0:
		return "placement match %d of %d" % [NetProtocol.i(after.get("n", 0)), RankSystem.PLACEMENT_MATCHES]
	if t0 < 0:
		return "rank revealed: [b]%s[/b]" % name
	if t1 > t0:
		return "[color=#9be39b]▲ ranked up[/color] to [b]%s[/b]" % name
	if t1 < t0:
		return "[color=#ff8f80]▼ ranked down[/color] to %s" % name
	return name


func _back_to_lobby() -> void:
	in_match = false
	_queue.clear()
	_end_turn_ui()
	ui.show_browser()
	if _busy:
		_pending_reset = true  # an animation still uses the cards
	else:
		_reset_table()


func _reset_table() -> void:
	_clear_cards()
	for p in portraits:
		if p != null:
			p.queue_free()
	portraits = [null, null, null]
	hud.set_status("")
	hud.set_info("")
	hud.set_leave_available(false)
	hud.show_away(false)


## Leaving an online match: a bot plays your seat until the match ends.
func _leave_match() -> void:
	if not in_match:
		return
	net.send({"t": "leave_match"})
	_back_to_lobby()


# ------------------------------------------------------------------ reconnect

func _on_snapshot(m: Dictionary) -> void:
	_on_match_start(m)
	_set_scores(m)
	var away: Array = m.get("away", [false, false, false])
	for s in 3:
		portraits[v(s)].away = bool(away[s])
	hud.show_away(bool(away[my_seat]))
	if not m.has("deal"):
		return
	var d: Dictionary = m["deal"]
	_update_info(NetProtocol.i(d["deal_no"]))
	dealer = v(d["dealer"])
	contract = NetProtocol.i(d["contract"])
	declarer = v(d["declarer"]) if NetProtocol.i(d["declarer"]) >= 0 else -1
	_banner = d.get("banner", "")
	hud.set_status(_banner)
	_set_roles()
	for s in 3:
		portraits[s].is_dealer = s == dealer
	var known := []
	var mine := Cards.sorted_hand(NetProtocol.ints(d["hand"]))
	known.append_array(mine)
	for e in d["trick"]:
		known.append(NetProtocol.i(e["card"]))
	for srv in 3:
		known.append_array(NetProtocol.ints(d["piles"][srv]))
	var my_buried := NetProtocol.ints(d.get("buried_cards", []))
	known.append_array(my_buried)
	var unknown := Cards.full_deck()
	for c in known:
		unknown.erase(c)
	var counts := NetProtocol.ints(d["counts"])
	hands = [mine, [], []]
	for srv in 3:
		var vs := v(srv)
		if vs != 0:
			for i in counts[srv]:
				hands[vs].append(unknown.pop_back())
	for c in mine:
		_new_card(c, Vector2.ZERO, 0.0, T.HAND_SCALE, 10, true)
	for s in [1, 2]:
		for c in hands[s]:
			_new_card(c, Vector2.ZERO, 0.0, T.OPP_SCALE, 10, false)
	for s in 3:
		_layout_hand(s, 0.0)
	# piles of finished tricks, plus the declarer's buried cards
	for srv in 3:
		for c in NetProtocol.ints(d["piles"][srv]):
			_to_pile(_new_card(c, T.PILE_POS[v(srv)], 0.0, T.PILE_SCALE, 5, false), v(srv), 0.0)
	var phase := NetProtocol.i(d["phase"])
	if declarer >= 0 and contract == ZoleDeal.Contract.LIELAIS and phase == ZoleDeal.Phase.PLAY:
		var bc := my_buried if declarer == 0 else [unknown.pop_back(), unknown.pop_back()]
		for c in bc:
			_to_pile(_new_card(c, T.PILE_POS[declarer], 0.0, T.PILE_SCALE, 5, false), declarer, 0.0)
			if declarer != 0:
				buried.append(c)
	# the talon lies on the table until someone takes it as Lielais
	if contract != ZoleDeal.Contract.LIELAIS:
		for t in 2:
			if unknown.is_empty():
				break
			var c: int = unknown.pop_back()
			talon.append(c)
			_new_card(c, T.TALON_POS + Vector2(-46 + 92 * t, 0), -0.05 + 0.1 * t, 0.3, 8 + t, false)
	var order := 0
	for e in d["trick"]:
		var c := NetProtocol.i(e["card"])
		var s := v(e["seat"])
		_new_card(c, T.TRICK_POS[s], T.TRICK_ROT[s], T.TABLE_SCALE, 30 + order, true)
		trick.append(c)
		order += 1


# ------------------------------------------------------------------ turn clock display

func _start_clock(seat: int, grace: float, extra: float) -> void:
	_clock_v = seat
	_clock_t = 0.0
	_clock_grace = grace
	_clock_extra = extra
	_clock_warned = false


func _stop_clock(seat: int) -> void:
	if _clock_v == seat:
		_clock_v = -1
	if portraits[seat] != null:
		portraits[seat].clear_clock()


func _process(delta: float) -> void:
	if _clock_v < 0 or portraits[_clock_v] == null:
		return
	_clock_t += delta
	if _clock_t < _clock_grace:
		return
	if not _clock_warned:
		_clock_warned = true
		portraits[_clock_v].shake()
		if _clock_v == 0:
			for c in hands[0]:
				cards[c].wiggle()
			Input.vibrate_handheld(250)
			for j in Input.get_connected_joypads():
				Input.start_joy_vibration(j, 0.4, 0.7, 0.35)
	var left := maxf(0.0, _clock_grace + _clock_extra - _clock_t)
	portraits[_clock_v].set_clock(left / maxf(0.01, _clock_extra), ceili(left))


# ------------------------------------------------------------------ input

func _refresh_dim() -> void:
	for c in hands[0]:
		if not cards.has(c):
			continue
		var playing := _mode == "play"
		cards[c].set_dimmed(playing and not (c in _legal))
		cards[c].set_highlight(playing and c in _legal)
		if _mode != "play" and not (_mode == "discard" and c in _selected):
			cards[c].set_lifted(false)


func _card_at(gp: Vector2) -> Card2D:
	for i in range(hands[0].size() - 1, -1, -1):
		var cn: Card2D = cards[hands[0][i]]
		if cn.contains_point(gp):
			return cn
	return null


func _unhandled_input(event: InputEvent) -> void:
	if _mode != "play" and _mode != "discard":
		return
	var gp := get_global_mouse_position()
	if event is InputEventMouseMotion and _mode == "play":
		var cn := _card_at(gp)
		if cn != null and not (cn.card in _legal):
			cn = null
		if cn != _hovered:
			if _hovered != null:
				_hovered.set_lifted(false)
			_hovered = cn
			if cn != null:
				cn.set_lifted(true)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var cn := _card_at(gp)
		if cn == null:
			return
		if _mode == "play" and cn.card in _legal:
			cn.set_lifted(false)
			net.send({"t": "play", "card": cn.card})
			_end_turn_ui()
		elif _mode == "discard":
			if cn.card in _selected:
				_selected.erase(cn.card)
				cn.set_lifted(false)
			elif _selected.size() < 2:
				_selected.append(cn.card)
				cn.set_lifted(true)
			hud.set_discard_ready(_selected.size() == 2)
