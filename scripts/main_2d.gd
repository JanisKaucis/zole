extends Node2D
## 2D top-down game table and game flow.
## Seat 0 is the human (bottom); seat 1 top-left, seat 2 top-right; play goes clockwise.
##
## Command line (after "--"): --autoplay (bots play every seat), --quickstart
## (skip the menu), --fast, --shot=<file.png> [--shot-delay=<s>],
## --cards=<skin id>, --table=<skin id>.

signal _human_bid(bid: int)
signal _human_card(card: int)
signal _discard_done
signal _next

const DESIGN := Vector2(1600, 900)
const ROSTER := [
	{"kind": "bear", "name": "Brencis", "boldness": 0.5},
	{"kind": "fox", "name": "Lība", "boldness": 1.0},
	{"kind": "hare", "name": "Ziķeris", "boldness": -0.8},
	{"kind": "hedgehog", "name": "Edgars", "boldness": -0.3},
]
const PORTRAIT_POS := [Vector2(240, 752), Vector2(290, 150), Vector2(1310, 150)]
const BUBBLE_OFFSET := [Vector2(-30, -150), Vector2(90, 40), Vector2(-260, 40)]
const OPP_HAND := [Vector2.ZERO, Vector2(555, 165), Vector2(1045, 165)]
const TRICK_POS := [Vector2(800, 560), Vector2(688, 418), Vector2(912, 418)]
const TRICK_ROT := [0.03, -0.14, 0.14]
const PILE_POS := [Vector2(1335, 765), Vector2(290, 335), Vector2(1310, 335)]
const TALON_POS := Vector2(800, 200)
const HAND_Y := 800.0
const HAND_SCALE := 0.5
const TABLE_SCALE := 0.42
const OPP_SCALE := 0.26
const PILE_SCALE := 0.2

var hud: Hud
var table: Node2D
var board: Board2D
var card_layer: Node2D
var art: CardArt
var game: ZoleMatch
var deal: ZoleDeal
var bots := [null, null, null]
var portraits := [null, null, null]
var names := ["You", "", ""]
var cards := {}          # card id -> Card2D
var piles := [0, 0, 0]
var autoplay := false
var quickstart := false
var speed := 1.0
var shot_path := ""
var shot_delay := 9.0
var face_skin_id := CardSkin.saved_id("face")
var back_skin_id := CardSkin.saved_id("back")
var board_skin_id := BoardSkin.saved_id()
var _mode := ""          # "", "play", "discard"
var _legal := []
var _selected := []
var _hovered: Card2D
const RESULT_SECONDS := 5.0  # how long the result stays before the next deal
const THROW_IN := -1  # sent through _human_card when the player throws in
var start_away := false      # dev: the player starts as timed out (away)
var autothrow := false       # dev: the player throws in as soon as possible
var autobid := false         # dev: a bot bids and buries for the player
var clocks := [null, null, null]  # TurnClock per human seat
var timer_enabled := true
var _clock_seat := -1             # seat whose decision is being timed, or -1
var _clock_elapsed := 0.0
var _clock_warned := false
var _clock_timeout: Callable      # makes the bot move when time runs out
var _substitute: ZoleBot          # plays for away humans
var _leaving := false        # casual game: leave after the current deal
var _next_requested := false  # the result panel's button was pressed
var _awaiting_next := false  # the result panel is open between deals


func _ready() -> void:
	_parse_args()
	table = Node2D.new()
	add_child(table)
	board = Board2D.new()
	table.add_child(board)
	board.set_skin(BoardSkin.by_id(board_skin_id))
	card_layer = Node2D.new()
	table.add_child(card_layer)
	get_viewport().size_changed.connect(_on_resized)
	_on_resized()

	hud = Hud.new()
	add_child(hud)
	hud.set_compact(true)  # the same table layout as online
	hud.start_requested.connect(_start)
	hud.bid_chosen.connect(func(b: int) -> void: _human_bid.emit(b))
	hud.discard_confirmed.connect(func() -> void: _discard_done.emit())
	hud.next_pressed.connect(func() -> void:
		_next_requested = true
		_next.emit())
	hud.skins_changed.connect(_on_skins_changed)
	hud.avatar_changed.connect(_on_avatar_changed)
	hud.leave_requested.connect(_on_leave_requested)
	hud.throw_in_requested.connect(func() -> void:
		if _mode == "play" and deal.can_throw_in(0):
			_human_card.emit(THROW_IN))
	hud.back_pressed.connect(_on_back_pressed)
	hud.online_requested.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/online.tscn"))

	_place_portraits([0, 1, 2, 3])
	art = CardArt.new()
	add_child(art)
	await art.generate(CardSkin.by_id(face_skin_id), CardSkin.by_id(back_skin_id))
	if autoplay or quickstart:
		_start({"mode": ZoleRules.Mode.TABLE, "small_zole": true, "level": ZoleBot.Level.NORMAL,
			"card_face": face_skin_id, "card_back": back_skin_id, "board_skin": board_skin_id})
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
		elif a == "--away":
			start_away = true
		elif a == "--autothrow":
			autothrow = true
		elif a == "--autobid":
			autobid = true
		elif a == "--fast":
			speed = 3.0
		elif a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a.begins_with("--shot-delay="):
			shot_delay = a.substr(13).to_float()
		elif a.begins_with("--cards="):
			face_skin_id = a.substr(8)
			back_skin_id = face_skin_id
		elif a.begins_with("--table="):
			board_skin_id = a.substr(8)


func _screenshot_later() -> void:
	await get_tree().create_timer(shot_delay).timeout
	get_viewport().get_texture().get_image().save_png(shot_path)
	print("Screenshot saved: ", shot_path)
	get_tree().quit()


func _wait(t: float) -> void:
	await get_tree().create_timer(t / speed).timeout


func _on_resized() -> void:
	var vs := get_viewport_rect().size
	table.position = ((vs - DESIGN) / 2.0).round()
	board.extent = Rect2(-table.position - Vector2(40, 40), vs + Vector2(80, 80))
	board.queue_redraw()


## Your own portrait shows the avatar chosen in the settings (or the animal).
func _on_avatar_changed(kind: String) -> void:
	if portraits[0] != null:
		portraits[0].set_kind(kind if kind != "" else _my_animal)


func _on_skins_changed(face_id: String, back_id: String, board_id: String) -> void:
	board_skin_id = board_id
	BoardSkin.save_id(board_id)
	board.set_skin(BoardSkin.by_id(board_id))
	for p in portraits:
		if p != null:
			p.metal = board.skin.metal
			p.queue_redraw()
	if face_id != face_skin_id or back_id != back_skin_id:
		face_skin_id = face_id
		back_skin_id = back_id
		CardSkin.save_id("face", face_id)
		CardSkin.save_id("back", back_id)
		await art.generate(CardSkin.by_id(face_id), CardSkin.by_id(back_id))
		for cn in cards.values():
			cn.refresh_textures()


# ------------------------------------------------------------------ setup

var _my_animal := "bear"


func _place_portraits(order: Array) -> void:
	for p in portraits:
		if p != null:
			p.queue_free()
	# seat 0 (you) gets the animal not used by the two opponents
	var kinds := [ROSTER[order[2]]["kind"], ROSTER[order[0]]["kind"], ROSTER[order[1]]["kind"]]
	_my_animal = kinds[0]
	if Avatar3D.saved_kind() != "":
		kinds[0] = Avatar3D.saved_kind()
	for s in 3:
		var p := Portrait2D.new()
		table.add_child(p)
		p.position = PORTRAIT_POS[s]
		p.metal = board.skin.metal
		p.show_score = false  # scores are on the scoreboard, as online
		if s > 0:
			names[s] = ROSTER[order[s - 1]]["name"]
		p.setup(kinds[s], names[s], BUBBLE_OFFSET[s])
		portraits[s] = p
	# portraits above the board, below the cards
	table.move_child(card_layer, -1)


func _start(settings: Dictionary) -> void:
	var face: String = settings.get("card_face", face_skin_id)
	var back: String = settings.get("card_back", back_skin_id)
	var table_id: String = settings.get("board_skin", board_skin_id)
	if table_id != board_skin_id or face != face_skin_id or back != back_skin_id:
		await _on_skins_changed(face, back, table_id)
	var rules := ZoleRules.create(settings["mode"], settings["small_zole"])
	game = ZoleMatch.new(rules)
	var order := [0, 1, 2, 3]
	order.shuffle()
	_place_portraits(order)
	var level: int = settings["level"]
	for s in 3:
		bots[s] = null
		if s == 0 and not autoplay:
			continue
		var boldness: float = ROSTER[order[s - 1]]["boldness"] if s > 0 else 0.0
		bots[s] = ZoleBot.new(level, boldness)
	timer_enabled = settings.get("turn_timer", true)
	for s in 3:
		clocks[s] = TurnClock.new() if bots[s] == null else null
	if start_away and clocks[0] != null:
		clocks[0].away = true
		portraits[0].away = true
		hud.show_away(true)
	_leaving = false
	hud.set_leave_available(not autoplay)
	_game_loop()


func _is_bot(seat: int) -> bool:
	return bots[seat] != null


## The bot that decides for a seat: its own bot, or the substitute that plays
## for a human who is away (timed out) or uses a dev flag.
func _helper(seat: int) -> ZoleBot:
	if bots[seat] != null:
		return bots[seat]
	if _substitute == null:
		_substitute = ZoleBot.new(ZoleBot.Level.NORMAL, 0.0)
	return _substitute


## A human seat whose player timed out and has not pressed "I'm back".
func _is_away(seat: int) -> bool:
	return clocks[seat] != null and clocks[seat].away


func _on_back_pressed() -> void:
	if clocks[0] != null:
		clocks[0].come_back()
	portraits[0].away = false
	hud.show_away(false)


# ------------------------------------------------------------------ turn timer

## Starts timing a human decision; `on_timeout` makes a bot move instead.
func _start_clock(seat: int, on_timeout: Callable) -> void:
	if not timer_enabled or clocks[seat] == null:
		return
	_clock_seat = seat
	_clock_elapsed = 0.0
	_clock_warned = false
	_clock_timeout = on_timeout


## The player acted in time.
func _stop_clock() -> void:
	if _clock_seat < 0:
		return
	clocks[_clock_seat].record(_clock_elapsed, false)
	portraits[_clock_seat].clear_clock()
	_clock_seat = -1


func _process(delta: float) -> void:
	if _clock_seat < 0:
		return
	var seat := _clock_seat
	var clk: TurnClock = clocks[seat]
	_clock_elapsed += delta
	match clk.stage(_clock_elapsed):
		1:
			if not _clock_warned:
				_clock_warned = true
				_warn(seat)
			var left := clk.seconds_left(_clock_elapsed)
			portraits[seat].set_clock(left / clk.extra(), ceili(left))
		2:
			clk.record(_clock_elapsed, true)  # marks the player as away
			portraits[seat].clear_clock()
			portraits[seat].away = true
			_clock_seat = -1
			if seat == 0:
				hud.show_away(true)
			_clock_timeout.call()


## The warning signal: the portrait and the hand shake, and pads/phones vibrate.
func _warn(seat: int) -> void:
	portraits[seat].shake()
	if deal != null:
		for c in deal.hands[seat]:
			cards[c].wiggle()
	Input.vibrate_handheld(250)
	for j in Input.get_connected_joypads():
		Input.start_joy_vibration(j, 0.4, 0.7, 0.35)


func _game_loop() -> void:
	while true:
		await _play_deal()
		if autoplay:
			await _wait(2.5)
			continue
		# The next deal starts by itself after a short look at the result;
		# the button skips the wait.
		_awaiting_next = true
		_next_requested = false
		var t0 := Time.get_ticks_msec()
		while not _next_requested and not _leaving:
			var left := RESULT_SECONDS - (Time.get_ticks_msec() - t0) / 1000.0
			if left <= 0.0:
				break
			hud.set_result_button_text("Next deal (%d)" % ceili(left))
			await get_tree().create_timer(0.1).timeout
		if _leaving:
			if not _next_requested:
				await _next  # "Back to lobby"
			_awaiting_next = false
			_return_to_lobby()
			return
		_awaiting_next = false
		hud.hide_result()


## Casual games can be left at any time: the current deal is played out first.
func _on_leave_requested() -> void:
	if _leaving or game == null:
		return
	_leaving = true
	hud.set_leave_pending()
	if _awaiting_next:
		hud.show_result("Final standings", _standings_text(), "Back to lobby")


func _standings_text() -> String:
	var order := [0, 1, 2]
	order.sort_custom(func(a: int, b: int) -> bool: return game.scores[a] > game.scores[b])
	var lines := ["Deals played: %d" % game.deal_no, ""]
	for i in 3:
		var s: int = order[i]
		lines.append("%d.  %s   [b]%+d[/b]" % [i + 1, names[s], game.scores[s]])
	return "\n".join(lines)


func _return_to_lobby() -> void:
	for cn in cards.values():
		cn.queue_free()
	cards.clear()
	deal = null
	game = null
	_mode = ""
	_leaving = false
	_clock_seat = -1
	hud.show_away(false)
	for p in portraits:
		p.clear_clock()
		p.away = false
		p.active = false
		p.role = ""
		p.is_dealer = false
		p.set_score(0)
		p.pules = 0
	hud.set_leave_available(false)
	hud.set_status("")
	hud.set_info("")
	hud.show_menu()


# ------------------------------------------------------------------ layout

func _hand_place(i: int, n: int) -> Array:
	var spacing := minf(96.0, 740.0 / maxf(1.0, n - 1))
	var k := i - (n - 1) / 2.0
	return [Vector2(800 + k * spacing, HAND_Y + k * k * 3.0), k * 0.04]


func _opp_place(seat: int, i: int, n: int) -> Array:
	var k := i - (n - 1) / 2.0
	var c: Vector2 = OPP_HAND[seat]
	return [c + Vector2(k * 24, -k * k * 1.6), PI - k * 0.07]


func _layout_hand(seat: int, dur: float = 0.25) -> void:
	var h: Array = deal.hands[seat]
	if seat == 0:
		h = Cards.sorted_hand(h)
	for i in h.size():
		var cn: Card2D = cards[h[i]]
		var pr: Array = _hand_place(i, h.size()) if seat == 0 else _opp_place(seat, i, h.size())
		cn.set_home_z(10 + i)
		cn.move_to(pr[0], pr[1], HAND_SCALE if seat == 0 else OPP_SCALE, dur / speed)


func _to_pile(cn: Card2D, seat: int) -> void:
	var k: int = piles[seat]
	piles[seat] += 1
	cn.set_home_z(5 + k)
	cn.flip_to(false)
	cn.move_to(PILE_POS[seat] + Vector2(k * 0.6, -k * 0.9), 0.25 + (k % 3) * 0.05, PILE_SCALE, 0.35 / speed)


# ------------------------------------------------------------------ game flow

func _refresh_portraits() -> void:
	for s in 3:
		var p: Portrait2D = portraits[s]
		p.set_score(game.scores[s])
		p.pules = game.personal_pules[s] if game.rules.all_pass == ZoleRules.AllPass.PULE else 0
		p.is_dealer = s == game.dealer
	var is_pule := game.rules.all_pass == ZoleRules.AllPass.PULE
	var pp := [0, 0, 0]
	if is_pule:
		pp = game.personal_pules.duplicate()
	hud.update_scores(names, game.scores, game.dealer, pp, game.collective_pules, game.deal_no, is_pule)
	hud.set_info("Tutorial · %s   ·   Deal %d" % [ZoleRules.mode_name(game.rules.mode), game.deal_no + 1])


## Shows who is the Big One (or Lone Wolf / Ghost) and who are the Underdogs.
## A table game (everyone passed) has no teams.
func _set_roles() -> void:
	var declarer_role := ""
	if deal != null and deal.declarer >= 0:
		match deal.contract:
			ZoleDeal.Contract.LIELAIS:
				declarer_role = "lielais"
			ZoleDeal.Contract.ZOLE:
				declarer_role = "zole"
			ZoleDeal.Contract.SMALL_ZOLE:
				declarer_role = "small_zole"
	for s in 3:
		if declarer_role == "":
			portraits[s].role = ""
		else:
			portraits[s].role = declarer_role if s == deal.declarer else "mazais"


func _set_active(seat: int) -> void:
	for s in 3:
		portraits[s].active = s == seat


func _play_deal() -> void:
	for cn in cards.values():
		cn.queue_free()
	cards.clear()
	piles = [0, 0, 0]
	deal = game.new_deal()
	_refresh_portraits()
	_set_roles()

	var deck_pos: Vector2 = PORTRAIT_POS[deal.dealer].lerp(Vector2(800, 470), 0.3)
	var all := Cards.full_deck()
	for i in all.size():
		var cn := Card2D.new()
		card_layer.add_child(cn)
		cn.setup(all[i])
		cn.move_to(deck_pos + Vector2(0, -i * 0.5), 0.0, 0.3, 0.0)
		cn.set_home_z(i)
		cards[all[i]] = cn

	hud.set_status("%s deal%s" % [names[deal.dealer], "" if deal.dealer == 0 else "s"])
	await _animate_deal()

	# ---- bidding
	while deal.phase == ZoleDeal.Phase.BIDDING:
		var seat := deal.turn
		var bid: int
		_set_active(seat)
		if _is_bot(seat) or _is_away(seat) or autobid:
			bid = _helper(seat).choose_bid(deal, seat)  # bots act instantly
			if seat == 0 and autothrow:
				bid = ZoleDeal.Bid.TAKE  # dev: make the player the declarer
		else:
			hud.set_status("Your call")
			hud.show_bids(deal.legal_bids(), GameText.bid_prompt(deal.legal_bids()))
			_start_clock(seat, func() -> void:
				hud.hide_bids()
				_human_bid.emit(_helper(seat).choose_bid(deal, seat)))
			bid = await _human_bid
			_stop_clock()
		deal.apply_bid(seat, bid)
		portraits[seat].say(GameText.bid_speech(bid))
		await _wait(0.35)  # just long enough to read each speech bubble appear

	if deal.phase == ZoleDeal.Phase.DONE:
		_set_active(-1)
		await _finish_deal()
		return

	_set_roles()
	hud.set_status(GameText.contract_banner(deal, names))

	# ---- talon pickup and burying
	if deal.phase == ZoleDeal.Phase.DISCARD:
		var d := deal.declarer
		_set_active(d)
		if d == 0:
			for c in deal.talon:
				cards[c].flip_to(true)
		_layout_hand(d, 0.35)
		await _wait(0.35)
		var bury: Array
		if _is_bot(d) or _is_away(d) or autobid:
			bury = _helper(d).choose_discard(deal, d)
		else:
			_mode = "discard"
			_selected = []
			hud.show_discard(true)
			_start_clock(d, func() -> void:
				for c in _selected:
					cards[c].set_lifted(false)
				_selected = _helper(d).choose_discard(deal, d)
				_discard_done.emit())
			await _discard_done
			_stop_clock()
			hud.show_discard(false)
			_mode = ""
			bury = _selected.duplicate()
		deal.apply_discard(d, bury)
		for c in bury:
			_to_pile(cards[c], d)
		_layout_hand(d)
		await _wait(0.3)

	# ---- play
	while deal.phase == ZoleDeal.Phase.PLAY:
		var seat := deal.turn
		var card: int
		_set_active(seat)
		if _is_bot(seat) or _is_away(seat):
			if _helper(seat).should_throw_in(deal, seat):
				card = THROW_IN
			else:
				card = _helper(seat).choose_play(deal, seat)  # bots act instantly
		else:
			hud.set_status("Your turn — play a card")
			_legal = deal.legal_plays(seat)
			_mode = "play"
			_refresh_dim()
			hud.set_throw_in_available(deal.can_throw_in(seat))
			if autothrow and deal.can_throw_in(seat):
				await _wait(1.0)
				card = THROW_IN
			else:
				_start_clock(seat, func() -> void:
					_human_card.emit(_helper(seat).choose_play(deal, seat)))
				card = await _human_card
				_stop_clock()
			hud.set_throw_in_available(false)
			_mode = ""
			_hovered = null
			_refresh_dim()
			hud.set_status(GameText.contract_banner(deal, names))
		if card == THROW_IN:
			await _throw_in(seat)
			break
		var order := deal.trick.size()
		var res := deal.play_card(seat, card)
		var cn: Card2D = cards[card]
		cn.set_home_z(30 + order)
		cn.flip_to(true)
		cn.move_to(TRICK_POS[seat], TRICK_ROT[seat] + randf_range(-0.04, 0.04), TABLE_SCALE, 0.3 / speed)
		_layout_hand(seat)
		await _wait(0.3)  # card flight
		if res["trick_done"]:
			var w: int = res["winner"]
			_set_active(w)
			hud.set_status("%s %s the trick" % [names[w], "take" if w == 0 else "takes"])
			await _wait(0.75)  # let the player see the finished trick
			for c in res["cards"]:
				_to_pile(cards[c], w)
			await _wait(0.35)
			hud.set_status(GameText.contract_banner(deal, names))

	_set_active(-1)
	await _finish_deal()


## The declarer lays the cards down: every hand is shown face up and the
## deal is scored with the remaining tricks going to the defenders.
func _throw_in(seat: int) -> void:
	deal.throw_in(seat)
	portraits[seat].say("I'm done!" if deal.throw_in_stake() > 0 else "I give up.")
	hud.set_status("%s %s the cards" % [names[seat], "throw in" if seat == 0 else "throws in"])
	for s in 3:
		for c in deal.hands[s]:
			cards[c].flip_to(true)
	await _wait(1.6)


func _animate_deal() -> void:
	var dealer := deal.dealer
	var final_index := []
	for s in 3:
		final_index.append(Cards.sorted_hand(deal.hands[s]) if s == 0 else deal.hands[s].duplicate())
	for pass_i in 2:
		for k in 3:
			var seat: int = (dealer + 1 + k) % 3
			for n in 4:
				var c: int = deal.hands[seat][pass_i * 4 + n]
				var idx: int = final_index[seat].find(c)
				var pr: Array = _hand_place(idx, 8) if seat == 0 else _opp_place(seat, idx, 8)
				var cn: Card2D = cards[c]
				cn.set_home_z(10 + idx)
				cn.move_to(pr[0], pr[1], HAND_SCALE if seat == 0 else OPP_SCALE, 0.32 / speed)
				if seat == 0:
					cn.flip_to(true)
				await _wait(0.05)
		if pass_i == 0:
			for t in 2:
				var cn: Card2D = cards[deal.talon[t]]
				cn.set_home_z(8 + t)
				cn.move_to(TALON_POS + Vector2(-46 + 92 * t, 0), -0.05 + 0.1 * t, 0.3, 0.32 / speed)
				await _wait(0.06)
	await _wait(0.4)


func _finish_deal() -> void:
	if deal.contract != ZoleDeal.Contract.LIELAIS:
		for c in deal.talon:
			cards[c].flip_to(true)
	var r := game.finish_deal(deal)
	_refresh_portraits()
	var deltas: Array = r["deltas"]
	for s in 3:
		if deltas[s] != 0:
			portraits[s].react(deltas[s] > 0)
	var text := GameText.result_text(r, deal, game, names)
	if autoplay:
		hud.set_status(text[0])
	else:
		hud.set_status("")
		if _leaving:
			hud.show_result(text[0], text[1] + "\n\n[b]Final standings[/b]\n" + _standings_text(), "Back to lobby")
		else:
			hud.show_result(text[0], text[1])
	await _wait(0.1)


# ------------------------------------------------------------------ input

## On the player's turn legal cards glow and the rest are dimmed.
## Nothing is ever played automatically, even when only one card is legal.
func _refresh_dim() -> void:
	for c in deal.hands[0]:
		var playing := _mode == "play"
		cards[c].set_dimmed(playing and not (c in _legal))
		cards[c].set_highlight(playing and c in _legal)
		if _mode != "play":
			cards[c].set_lifted(false)


func _card_at(gp: Vector2) -> Card2D:
	if deal == null:
		return null
	var h := Cards.sorted_hand(deal.hands[0])
	for i in range(h.size() - 1, -1, -1):
		var cn: Card2D = cards[h[i]]
		if cn.contains_point(gp):
			return cn
	return null


func _unhandled_input(event: InputEvent) -> void:
	if _mode == "":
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
			_human_card.emit(cn.card)
		elif _mode == "discard":
			if cn.card in _selected:
				_selected.erase(cn.card)
				cn.set_lifted(false)
			elif _selected.size() < 2:
				_selected.append(cn.card)
				cn.set_lifted(true)
			hud.set_discard_ready(_selected.size() == 2)
