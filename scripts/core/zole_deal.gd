class_name ZoleDeal
extends RefCounted
## One deal (deal -> bidding -> discard -> play).
## Pure logic, no graphics. Seats 0..2, play goes clockwise.

enum Phase { BIDDING, DISCARD, PLAY, DONE }
enum Contract { NONE, LIELAIS, ZOLE, SMALL_ZOLE, TABLE }
enum Bid { PASS, TAKE, ZOLE, SMALL_ZOLE }

var rules: ZoleRules
var dealer := 0
var hands := []          # 3 arrays of cards
var talon := []          # 2 talon cards
var discarded := []      # cards buried by the declarer (lielais)
var phase: int = Phase.BIDDING
var contract: int = Contract.NONE
var declarer := -1
var bids := [-1, -1, -1]
var turn := 0
var trick := []          # current trick in play order
var trick_leader := 0
var tricks := [0, 0, 0]  # tricks taken per seat
var points := [0, 0, 0]  # card points taken per seat
var history := []        # [{seat, card}] every card played
var voids := []          # voids[seat][group]: seat is known to be out of this group
var all_passed := false
var thrown_in := false   # the declarer laid the cards down before the last trick
var thrown_points := 0   # card points handed to the defenders by the throw-in


func _init(p_rules: ZoleRules, p_dealer: int, deck: Array) -> void:
	rules = p_rules
	dealer = p_dealer
	hands = [[], [], []]
	voids = [[false, false, false, false], [false, false, false, false], [false, false, false, false]]
	assert(deck.size() == 26)
	# Deal 4 each, 2 to the talon, then 4 more each, starting left of the dealer.
	var i := 0
	for pass_i in 2:
		for k in 3:
			var seat: int = (dealer + 1 + k) % 3
			for n in 4:
				hands[seat].append(deck[i])
				i += 1
		if pass_i == 0:
			talon = [deck[i], deck[i + 1]]
			i += 2
	turn = first_hand()
	trick_leader = turn


func first_hand() -> int:
	return (dealer + 1) % 3


func legal_bids() -> Array:
	var b := [Bid.TAKE, Bid.ZOLE] if rules.allow_take else [Bid.ZOLE]
	if rules.allow_small_zole:
		b.append(Bid.SMALL_ZOLE)
	b.append(Bid.PASS)
	return b


func apply_bid(seat: int, bid: int) -> void:
	assert(phase == Phase.BIDDING and seat == turn)
	assert(bid in legal_bids())
	bids[seat] = bid
	if bid == Bid.PASS:
		if seat == dealer:
			_all_pass()
		else:
			turn = (seat + 1) % 3
		return
	declarer = seat
	match bid:
		Bid.TAKE:
			contract = Contract.LIELAIS
			hands[seat].append_array(talon)
			phase = Phase.DISCARD
			turn = seat
			return
		Bid.ZOLE:
			contract = Contract.ZOLE
		Bid.SMALL_ZOLE:
			contract = Contract.SMALL_ZOLE
	_start_play()


func _all_pass() -> void:
	all_passed = true
	if rules.all_pass == ZoleRules.AllPass.TABLE:
		contract = Contract.TABLE
		_start_play()
	else:
		phase = Phase.DONE


func _start_play() -> void:
	phase = Phase.PLAY
	turn = first_hand()
	trick_leader = turn


func apply_discard(seat: int, cards: Array) -> void:
	assert(phase == Phase.DISCARD and seat == declarer)
	assert(cards.size() == 2 and cards[0] != cards[1])
	for c in cards:
		assert(c in hands[seat])
		hands[seat].erase(c)
	discarded = cards.duplicate()
	_start_play()


func legal_plays(seat: int) -> Array:
	return Cards.legal_plays(hands[seat], trick)


## Play a card. Returns {trick_done, winner, cards, leader}.
func play_card(seat: int, card: int) -> Dictionary:
	assert(phase == Phase.PLAY and seat == turn)
	assert(card in legal_plays(seat))
	if not trick.is_empty():
		var g := Cards.group_of(trick[0])
		if Cards.group_of(card) != g:
			voids[seat][g] = true
	hands[seat].erase(card)
	trick.append(card)
	history.append({"seat": seat, "card": card})
	if trick.size() < 3:
		turn = (turn + 1) % 3
		return {"trick_done": false}
	var w := (trick_leader + Cards.trick_winner(trick)) % 3
	tricks[w] += 1
	points[w] += Cards.sum_points(trick)
	var res := {"trick_done": true, "winner": w, "cards": trick.duplicate(), "leader": trick_leader}
	trick = []
	trick_leader = w
	turn = w
	if hands[0].is_empty() or (contract == Contract.SMALL_ZOLE and w == declarer):
		phase = Phase.DONE
	return res


## Unplayed card points: every hand plus the cards of an unfinished trick.
func remaining_points() -> int:
	var p := Cards.sum_points(trick)
	for h in hands:
		p += Cards.sum_points(h)
	return p


## Tricks still to be played, counting an unfinished one.
func remaining_tricks() -> int:
	var n := trick.size()
	for h in hands:
		n += h.size()
	return n / 3


## The declarer of Lielais or Zole may stop playing at any time during play
## ("throw in the cards"), e.g. once enough points are counted.
func can_throw_in(seat: int) -> bool:
	return phase == Phase.PLAY and seat == declarer 		and (contract == Contract.LIELAIS or contract == Contract.ZOLE)


## Stake the declarer would get by throwing in now.
func throw_in_stake() -> int:
	return ZoleScoring.declarer_stake(rules, contract, declarer_points(), tricks[declarer])


## Best stake the declarer could still reach by playing on (all remaining tricks).
func best_possible_stake() -> int:
	return ZoleScoring.declarer_stake(rules, contract, declarer_points() + remaining_points(),
		tricks[declarer] + remaining_tricks())


## Throw in: every unplayed trick and its points go to the defenders, and the
## deal ends. The defenders' share is recorded on the seat after the declarer.
func throw_in(seat: int) -> void:
	assert(can_throw_in(seat))
	var d := (declarer + 1) % 3
	thrown_points = remaining_points()
	points[d] += thrown_points
	tricks[d] += remaining_tricks()
	thrown_in = true
	phase = Phase.DONE


func is_declarer_team(a: int, b: int) -> bool:
	return a == b or (a != declarer and b != declarer)


## Declarer's card points (buried cards count for lielais).
func declarer_points() -> int:
	if declarer < 0:
		return 0
	var p: int = points[declarer]
	if contract == Contract.LIELAIS:
		p += Cards.sum_points(discarded)
	return p


## Deal result, before pools (pules).
func result() -> Dictionary:
	assert(phase == Phase.DONE)
	var r := {
		"contract": contract, "declarer": declarer, "all_passed": all_passed,
		"deltas": [0, 0, 0], "won": false, "stake": 0,
		"tricks": tricks.duplicate(), "points": points.duplicate(),
		"thrown_in": thrown_in, "thrown_points": thrown_points,
	}
	if contract == Contract.NONE:
		return r
	if contract == Contract.TABLE:
		r["deltas"] = ZoleScoring.table_deltas(rules, tricks, points)
		r["losers"] = ZoleScoring.table_losers(tricks, points)
		return r
	var dp := declarer_points()
	var stake := ZoleScoring.declarer_stake(rules, contract, dp, tricks[declarer])
	r["declarer_points"] = dp
	r["declarer_tricks"] = tricks[declarer]
	r["stake"] = stake
	r["won"] = stake > 0
	r["deltas"] = ZoleScoring.spread(declarer, stake)
	return r
