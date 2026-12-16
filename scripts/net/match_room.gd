class_name MatchRoom
extends RefCounted
## One online match with three human seats. Server-authoritative: it owns the
## deck, the rules core, the turn clocks and the substitute bot, and emits a
## message stream per seat (see NetProtocol). Each client only ever learns its
## own cards, plus what is revealed by play.
##
## A seat whose player timed out, disconnected or left is played instantly by
## the substitute bot until the player presses "I'm back".

signal outbound(seat: int, msg: Dictionary)
signal finished(room: MatchRoom)

const RESULT_PAUSE := 7.0    # seconds between deals (clients show the result)
const SHOW_TIMEOUT := 12.0   # start the clock even if the client never confirms the prompt
const NET_SLACK := 1.0       # extra server-side allowance for network delay
const KINDS := ["bear", "fox", "hare", "hedgehog"]

var id := 0
var names := ["", "", ""]
var kinds := ["", "", ""]
var ranks := [{}, {}, {}]    # each player's rank in this mode at the start (RankSystem.view)
var mode := "table"
var minutes := 20
var ranked := true
var rules: ZoleRules
var game: ZoleMatch
var deal: ZoleDeal
var clocks := []
var connected := [true, true, true]
var left := [false, false, false]
var substitute: ZoleBot
var pause_scale := 1.0       # tests shorten the pauses
var clock_scale := 1.0       # tests shorten the turn clocks
var elapsed := 0.0
var over := false
var aborted := false
var deals_done := 0

var _wait_seat := -1
var _wait_kind := ""
var _wait_shown := false
var _wait_time := 0.0
var _pause := 0.0


func _init(p_id: int, p_names: Array, p_mode: String, p_minutes: int, p_ranked: bool, p_seed: int = -1) -> void:
	id = p_id
	names = p_names.duplicate()
	mode = p_mode
	minutes = p_minutes
	ranked = p_ranked
	rules = ZoleRules.create(NetProtocol.rules_mode_of(mode))
	game = ZoleMatch.new(rules, p_seed)
	for s in 3:
		clocks.append(TurnClock.new())
	substitute = ZoleBot.new(ZoleBot.Level.NORMAL, 0.0, p_seed)
	var k := KINDS.duplicate()
	k.shuffle()
	kinds = [k[0], k[1], k[2]]


# ------------------------------------------------------------------ messaging

func _send(seat: int, msg: Dictionary) -> void:
	outbound.emit(seat, msg)


func _all(msg: Dictionary) -> void:
	for s in 3:
		_send(s, msg)


func _names_for(seat: int) -> Array:
	var n := names.duplicate()
	n[seat] = "You"
	return n


func start_info(seat: int) -> Dictionary:
	return {"t": "match_start", "id": id, "seat": seat, "names": names, "kinds": kinds, "ranks": ranks,
		"mode": mode, "minutes": minutes, "ranked": ranked}


func start() -> void:
	for s in 3:
		_send(s, start_info(s))
	_start_deal()


# ------------------------------------------------------------------ time

func tick(delta: float) -> void:
	if over:
		return
	elapsed += delta
	if _pause > 0.0:
		_pause -= delta
		if _pause <= 0.0:
			_next_deal_or_end()
		return
	if _wait_seat < 0:
		return
	_wait_time += delta
	if not _wait_shown:
		if _wait_time >= SHOW_TIMEOUT * clock_scale:
			_start_clock()
	elif _wait_time >= clocks[_wait_seat].total() * clock_scale + NET_SLACK * clock_scale:
		_timeout()


func time_up() -> bool:
	return elapsed >= minutes * 60.0


func _start_clock() -> void:
	_wait_shown = true
	_wait_time = 0.0
	var clk: TurnClock = clocks[_wait_seat]
	for s in 3:
		if s != _wait_seat:
			_send(s, {"t": "clock", "seat": _wait_seat, "grace": clk.grace() * clock_scale, "extra": clk.extra() * clock_scale})


func _timeout() -> void:
	var seat := _wait_seat
	clocks[seat].record(_wait_time, true)
	_wait_seat = -1
	_all({"t": "away", "seat": seat, "on": true})
	_bot_act(seat)
	_advance()


# ------------------------------------------------------------------ players

func _human_controls(seat: int) -> bool:
	return connected[seat] and not left[seat] and not clocks[seat].away


func set_connected(seat: int, on: bool) -> void:
	connected[seat] = on
	if not on:
		clocks[seat].away = true
		_all({"t": "away", "seat": seat, "on": true})
		if _wait_seat == seat:
			_wait_seat = -1
			_bot_act(seat)
			_advance()


## Everything a reconnecting client needs to rebuild the table.
func snapshot(seat: int) -> Dictionary:
	var snap := start_info(seat)
	snap["t"] = "snapshot"
	snap["scores"] = game.scores
	snap["pules"] = game.personal_pules
	snap["collective"] = game.collective_pules
	snap["away"] = [clocks[0].away, clocks[1].away, clocks[2].away]
	if deal == null or deal.phase == ZoleDeal.Phase.DONE:
		return snap
	var d := {"deal_no": game.deal_no, "dealer": deal.dealer, "phase": deal.phase,
		"contract": deal.contract, "declarer": deal.declarer, "hand": deal.hands[seat],
		"counts": [deal.hands[0].size(), deal.hands[1].size(), deal.hands[2].size()],
		"trick": [], "piles": [[], [], []], "buried": deal.discarded.size()}
	var done := deal.history.size() - deal.trick.size()
	for i in range(0, done, 3):
		var cards := [deal.history[i]["card"], deal.history[i + 1]["card"], deal.history[i + 2]["card"]]
		var w: int = deal.history[i + Cards.trick_winner(cards)]["seat"]
		d["piles"][w].append_array(cards)
	for i in range(done, deal.history.size()):
		d["trick"].append(deal.history[i])
	if seat == deal.declarer:
		d["buried_cards"] = deal.discarded
	if deal.contract != ZoleDeal.Contract.NONE:
		d["banner"] = GameText.contract_banner(deal, _names_for(seat), seat)
	snap["deal"] = d
	return snap


## A message from the player in `seat`.
func handle(seat: int, msg: Dictionary) -> void:
	if over:
		return
	var t: String = msg.get("t", "")
	match t:
		"turn_shown":
			if seat == _wait_seat and not _wait_shown:
				_start_clock()
		"back":
			if not left[seat] and connected[seat] and clocks[seat].away:
				clocks[seat].come_back()
				_all({"t": "away", "seat": seat, "on": false})
		"leave_match":
			left[seat] = true
			clocks[seat].away = true
			_all({"t": "away", "seat": seat, "on": true})
			if left.count(true) == 3:
				aborted = true
				_finish_match()
				return
			if _wait_seat == seat:
				_wait_seat = -1
				_bot_act(seat)
				_advance()
		"bid", "discard", "play", "throw_in":
			_human_move(seat, t, msg)


func _human_move(seat: int, t: String, msg: Dictionary) -> void:
	var kind := "play" if t == "throw_in" else t
	if seat != _wait_seat or kind != _wait_kind:
		_send(seat, {"t": "error", "text": "Not your turn."})
		return
	match t:
		"bid":
			var bid := NetProtocol.i(msg.get("bid"))
			if not (bid in deal.legal_bids()):
				_send(seat, {"t": "error", "text": "Illegal bid."})
				return
			_done_waiting(seat)
			_apply_bid(seat, bid)
		"discard":
			var cards := NetProtocol.ints(msg.get("cards"))
			if cards.size() != 2 or cards[0] == cards[1] or not (cards[0] in deal.hands[seat]) or not (cards[1] in deal.hands[seat]):
				_send(seat, {"t": "error", "text": "Choose two of your cards."})
				return
			_done_waiting(seat)
			_apply_discard(seat, cards)
		"play":
			var card := NetProtocol.i(msg.get("card"))
			if not (card in deal.legal_plays(seat)):
				_send(seat, {"t": "error", "text": "Illegal card."})
				return
			_done_waiting(seat)
			_apply_play(seat, card)
		"throw_in":
			if not deal.can_throw_in(seat):
				_send(seat, {"t": "error", "text": "You cannot throw in now."})
				return
			_done_waiting(seat)
			_apply_throw_in(seat)
	_advance()


func _done_waiting(seat: int) -> void:
	clocks[seat].record(_wait_time / clock_scale if _wait_shown else 0.0, false)
	_wait_seat = -1


# ------------------------------------------------------------------ game flow

func _start_deal() -> void:
	deal = game.new_deal()
	for s in 3:
		_send(s, {"t": "deal_start", "deal_no": game.deal_no, "dealer": deal.dealer, "hand": deal.hands[s],
			"scores": game.scores, "pules": game.personal_pules, "collective": game.collective_pules})
	_advance()


## Runs the deal until a connected human has to decide, or the deal ends.
func _advance() -> void:
	if over or _wait_seat >= 0 or deal == null:
		return
	while deal.phase != ZoleDeal.Phase.DONE:
		var seat := deal.turn
		if _human_controls(seat):
			_request(seat)
			return
		_bot_act(seat)
	_end_deal()


func _request(seat: int) -> void:
	_wait_seat = seat
	_wait_shown = false
	_wait_time = 0.0
	var clk: TurnClock = clocks[seat]
	var msg := {"t": "turn", "grace": clk.grace() * clock_scale, "extra": clk.extra() * clock_scale, "can_throw_in": false}
	match deal.phase:
		ZoleDeal.Phase.BIDDING:
			_wait_kind = "bid"
			msg["legal"] = deal.legal_bids()
		ZoleDeal.Phase.DISCARD:
			_wait_kind = "discard"
			msg["legal"] = deal.hands[seat]
		_:
			_wait_kind = "play"
			msg["legal"] = deal.legal_plays(seat)
			msg["can_throw_in"] = deal.can_throw_in(seat)
	msg["kind"] = _wait_kind
	_send(seat, msg)


func _bot_act(seat: int) -> void:
	match deal.phase:
		ZoleDeal.Phase.BIDDING:
			_apply_bid(seat, substitute.choose_bid(deal, seat))
		ZoleDeal.Phase.DISCARD:
			_apply_discard(seat, substitute.choose_discard(deal, seat))
		ZoleDeal.Phase.PLAY:
			if substitute.should_throw_in(deal, seat):
				_apply_throw_in(seat)
			else:
				_apply_play(seat, substitute.choose_play(deal, seat))


func _apply_bid(seat: int, bid: int) -> void:
	deal.apply_bid(seat, bid)
	_all({"t": "bid", "seat": seat, "bid": bid})
	if deal.phase == ZoleDeal.Phase.BIDDING or deal.contract == ZoleDeal.Contract.NONE:
		return
	for s in 3:
		_send(s, {"t": "contract", "contract": deal.contract, "declarer": deal.declarer,
			"banner": GameText.contract_banner(deal, _names_for(s), s)})
	if deal.contract == ZoleDeal.Contract.LIELAIS:
		_send(deal.declarer, {"t": "talon", "cards": deal.talon})


func _apply_discard(seat: int, cards: Array) -> void:
	deal.apply_discard(seat, cards)
	for s in 3:
		var m := {"t": "discard", "seat": seat}
		if s == seat:
			m["cards"] = cards
		_send(s, m)


func _apply_play(seat: int, card: int) -> void:
	var res := deal.play_card(seat, card)
	_all({"t": "play", "seat": seat, "card": card, "trick_done": res["trick_done"], "winner": res.get("winner", -1)})


func _apply_throw_in(seat: int) -> void:
	deal.throw_in(seat)
	_all({"t": "throw_in", "seat": seat, "hands": deal.hands, "trick": deal.trick})


func _end_deal() -> void:
	var r := game.finish_deal(deal)
	deals_done += 1
	for s in 3:
		var text := GameText.result_text(r, deal, game, _names_for(s), s)
		_send(s, {"t": "deal_end", "title": text[0], "body": text[1], "scores": game.scores,
			"deltas": r["deltas"], "talon": deal.talon, "contract": deal.contract,
			"pules": game.personal_pules, "collective": game.collective_pules})
	_pause = RESULT_PAUSE * pause_scale


func _next_deal_or_end() -> void:
	# a match ends only after a full round, so everyone dealt equally often
	if time_up() and deals_done % 3 == 0:
		_finish_match()
	else:
		_start_deal()


func _finish_match() -> void:
	over = true
	_wait_seat = -1
	finished.emit(self)
