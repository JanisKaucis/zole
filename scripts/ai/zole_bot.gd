class_name ZoleBot
extends RefCounted
## Computer player.
## Bidding: hand strength evaluation.
## Play: Monte Carlo (PIMC) - deal out the unseen cards consistent with what
## is known, then play the deal to the end with a fast heuristic.

enum Level { EASY, NORMAL, HARD }

var level: int = Level.NORMAL
## >0 bids more boldly, <0 more cautiously.
var boldness := 0.0
var rng := RandomNumberGenerator.new()


func _init(p_level: int = Level.NORMAL, p_boldness: float = 0.0, p_seed: int = -1) -> void:
	level = p_level
	boldness = p_boldness
	if p_seed >= 0:
		rng.seed = p_seed
	else:
		rng.randomize()


# ---------------------------------------------------------------- bidding

static func trump_value(c: int) -> float:
	var r := Cards.rank_of(c)
	var s := Cards.suit_of(c)
	if r == Cards.QUEEN:
		return [4.0, 3.5, 3.0, 3.0][s]
	if r == Cards.JACK:
		return [2.5, 2.5, 2.0, 2.0][s]
	if r == Cards.ACE:
		return 2.0
	if r == Cards.TEN:
		return 1.8
	if r == Cards.KING:
		return 1.2
	return 1.0


## Hand strength for playing as lielais or zole.
static func hand_strength(hand: Array) -> float:
	var v := 0.0
	var trumps := 0
	var plain := [[], [], []]
	for c in hand:
		if Cards.is_trump(c):
			v += trump_value(c)
			trumps += 1
		else:
			plain[Cards.suit_of(c)].append(Cards.rank_of(c))
	for s in 3:
		var ranks: Array = plain[s]
		if ranks.is_empty():
			if trumps >= 4:
				v += 0.8
			continue
		if Cards.ACE in ranks:
			v += 2.0
			if Cards.TEN in ranks:
				v += 1.2
		elif Cards.TEN in ranks:
			v += 0.3
		if Cards.KING in ranks:
			v += 0.2
		if ranks.size() >= 3:
			v -= 0.5
	return v


## Risk for small zole (lower = better).
static func small_zole_risk(hand: Array) -> float:
	var risk := 0.0
	var trumps := 0
	for c in hand:
		var r := Cards.rank_of(c)
		if Cards.is_trump(c):
			trumps += 1
			if r == Cards.QUEEN:
				risk += 3.0
			elif r == Cards.JACK:
				risk += 2.0
			elif r == Cards.ACE or r == Cards.TEN:
				risk += 1.6
			elif r == Cards.KING:
				risk += 1.0
			else:
				risk += 0.5
		else:
			if r == Cards.ACE:
				risk += 2.0
			elif r == Cards.TEN:
				risk += 1.2
			elif r == Cards.KING:
				risk += 0.6
			else:
				risk += 0.1
	risk += maxf(0.0, trumps - 2) * 1.0
	return risk


func _noise() -> float:
	match level:
		Level.EASY:
			return rng.randf_range(-2.0, 2.0)
		Level.NORMAL:
			return rng.randf_range(-0.6, 0.6)
	return 0.0


func choose_bid(deal: ZoleDeal, seat: int) -> int:
	var hand: Array = deal.hands[seat]
	var s := hand_strength(hand) + _noise() + boldness
	if seat == deal.first_hand():
		s += 0.5
	var legal := deal.legal_bids()
	if ZoleDeal.Bid.SMALL_ZOLE in legal and small_zole_risk(hand) + _noise() * 0.5 <= 3.2:
		return ZoleDeal.Bid.SMALL_ZOLE
	if s >= 21.0:
		return ZoleDeal.Bid.ZOLE
	if s >= 13.0 and ZoleDeal.Bid.TAKE in legal:
		return ZoleDeal.Bid.TAKE
	return ZoleDeal.Bid.PASS


## Lielais chooses 2 cards to bury.
func choose_discard(deal: ZoleDeal, seat: int) -> Array:
	var hand: Array = deal.hands[seat]
	var best := []
	var best_v := -INF
	for i in hand.size():
		for j in range(i + 1, hand.size()):
			var rest := hand.duplicate()
			rest.erase(hand[i])
			rest.erase(hand[j])
			var v := hand_strength(rest) + Cards.sum_points([hand[i], hand[j]]) * 0.06
			if level == Level.EASY:
				v += rng.randf_range(-1.0, 1.0)
			if v > best_v:
				best_v = v
				best = [hand[i], hand[j]]
	return best


# ---------------------------------------------------------------- play

## Throw in once playing on can no longer change the result.
func should_throw_in(deal: ZoleDeal, seat: int) -> bool:
	return deal.can_throw_in(seat) and deal.throw_in_stake() == deal.best_possible_stake()


func choose_play(deal: ZoleDeal, seat: int) -> int:
	var legal := deal.legal_plays(seat)
	if legal.size() == 1:
		return legal[0]
	if level == Level.EASY:
		if rng.randf() < 0.25:
			return legal[rng.randi_range(0, legal.size() - 1)]
		return heuristic_play(deal.hands[seat], deal.trick, deal.trick_leader, seat, deal.contract, deal.declarer)
	var samples := 20 if level == Level.NORMAL else 60
	return _pimc(deal, seat, legal, samples)


func _pimc(deal: ZoleDeal, seat: int, legal: Array, samples: int) -> int:
	var totals := {}
	for c in legal:
		totals[c] = 0.0
	for i in samples:
		var world := _sample_world(deal, seat)
		for c in legal:
			var s := world.copy()
			s.play(c)
			s.rollout()
			totals[c] += _value(deal.rules, s, seat)
	var best: int = legal[0]
	for c in legal:
		if totals[c] > totals[best]:
			best = c
	return best


## Outcome for a seat (stake + small card-point bonus).
static func _value(rules: ZoleRules, s: Sim, seat: int) -> float:
	var deltas := s.deltas(rules)
	var v: float = deltas[seat]
	match s.contract:
		ZoleDeal.Contract.LIELAIS, ZoleDeal.Contract.ZOLE:
			var dp := s.declarer_points()
			v += (dp if seat == s.declarer else 120 - dp) * 0.01
		ZoleDeal.Contract.TABLE:
			v -= s.points[seat] * 0.005
	return v


## Deal out unseen cards, respecting known voids.
func _sample_world(deal: ZoleDeal, seat: int) -> Sim:
	var known := {}
	for c in deal.hands[seat]:
		known[c] = true
	for h in deal.history:
		known[h["card"]] = true
	var i_buried := deal.contract == ZoleDeal.Contract.LIELAIS and deal.declarer == seat
	if i_buried:
		for c in deal.discarded:
			known[c] = true
	var unknown := []
	for c in Cards.full_deck():
		if not known.has(c):
			unknown.append(c)
	var caps := [0, 0, 0, 0]
	for s in 3:
		if s != seat:
			caps[s] = deal.hands[s].size()
	caps[3] = unknown.size() - caps[0] - caps[1] - caps[2]

	var out := []
	for attempt in 30:
		out = _try_assign(deal, unknown, caps, attempt < 29)
		if not out.is_empty():
			break

	var sim := Sim.new()
	sim.hands = [[], [], []]
	for s in 3:
		sim.hands[s] = deal.hands[s].duplicate() if s == seat else out[s]
	sim.trick = deal.trick.duplicate()
	sim.leader = deal.trick_leader
	sim.turn = deal.turn
	sim.tricks = deal.tricks.duplicate()
	sim.points = deal.points.duplicate()
	sim.contract = deal.contract
	sim.declarer = deal.declarer
	if deal.contract == ZoleDeal.Contract.LIELAIS:
		sim.extra_points = Cards.sum_points(deal.discarded) if i_buried else Cards.sum_points(out[3])
	return sim


func _try_assign(deal: ZoleDeal, unknown: Array, caps_in: Array, use_voids: bool) -> Array:
	var cards := unknown.duplicate()
	# shuffle
	for i in range(cards.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = cards[i]
		cards[i] = cards[j]
		cards[j] = t
	# constrained cards first
	if use_voids:
		var constrained := []
		var free := []
		for c in cards:
			var g := Cards.group_of(c)
			if deal.voids[0][g] or deal.voids[1][g] or deal.voids[2][g]:
				constrained.append(c)
			else:
				free.append(c)
		cards = constrained + free
	var caps := caps_in.duplicate()
	var out := [[], [], [], []]
	for c in cards:
		var g := Cards.group_of(c)
		var total := 0
		for sl in 4:
			if caps[sl] > 0 and not (use_voids and sl < 3 and deal.voids[sl][g]):
				total += caps[sl]
		if total == 0:
			return []
		var pick := rng.randi_range(1, total)
		for sl in 4:
			if caps[sl] > 0 and not (use_voids and sl < 3 and deal.voids[sl][g]):
				pick -= caps[sl]
				if pick <= 0:
					out[sl].append(c)
					caps[sl] -= 1
					break
	return out


# ---------------------------------------------------------------- heuristics

static func _same_team(a: int, b: int, declarer: int) -> bool:
	return a == b or (a != declarer and b != declarer)


static func _min_by_points(cards: Array) -> int:
	var best: int = cards[0]
	for c in cards:
		var pc := Cards.points_of(c)
		var pb := Cards.points_of(best)
		if pc < pb or (pc == pb and _rank_key(c) < _rank_key(best)):
			best = c
	return best


static func _max_by_points(cards: Array) -> int:
	var best: int = cards[0]
	for c in cards:
		var pc := Cards.points_of(c)
		var pb := Cards.points_of(best)
		if pc > pb or (pc == pb and _rank_key(c) < _rank_key(best)):
			best = c
	return best


## Overall card rank (trumps rank above plain cards).
static func _rank_key(c: int) -> int:
	return Cards.strength(c) + (100 if Cards.is_trump(c) else 0)


static func _lowest(cards: Array) -> int:
	var best: int = cards[0]
	for c in cards:
		if _rank_key(c) < _rank_key(best):
			best = c
	return best


static func _highest(cards: Array) -> int:
	var best: int = cards[0]
	for c in cards:
		if _rank_key(c) > _rank_key(best):
			best = c
	return best


static func heuristic_play(hand: Array, trick: Array, leader: int, seat: int, contract: int, declarer: int) -> int:
	var legal := Cards.legal_plays(hand, trick)
	if legal.size() == 1:
		return legal[0]
	if contract == ZoleDeal.Contract.TABLE or (contract == ZoleDeal.Contract.SMALL_ZOLE and seat == declarer):
		return _play_avoid(legal, trick)
	if contract == ZoleDeal.Contract.SMALL_ZOLE:
		return _play_force(legal, trick, leader, declarer)
	return _play_team(legal, trick, leader, seat, declarer)


## Avoid taking tricks (table game, small zole declarer).
static func _play_avoid(legal: Array, trick: Array) -> int:
	if trick.is_empty():
		return _lowest(legal)
	var best: int = trick[Cards.trick_winner(trick)]
	var safe := []
	for c in legal:
		if not Cards.beats(c, best):
			safe.append(c)
	if not safe.is_empty():
		return _highest(safe)
	if trick.size() == 2:
		return _highest(legal)
	return _lowest(legal)


## Small zole defenders: try to force the declarer to take a trick.
static func _play_force(legal: Array, trick: Array, leader: int, declarer: int) -> int:
	if trick.is_empty():
		return _lowest(legal)
	var decl_idx := (declarer - leader + 3) % 3
	if decl_idx < trick.size():
		var w := Cards.trick_winner(trick)
		if w == decl_idx:
			var safe := []
			for c in legal:
				if not Cards.beats(c, trick[w]):
					safe.append(c)
			if not safe.is_empty():
				return _highest(safe)
	return _lowest(legal)


## Team play (lielais / zole).
static func _play_team(legal: Array, trick: Array, leader: int, seat: int, declarer: int) -> int:
	if trick.is_empty():
		var trumps := []
		var aces := []
		for c in legal:
			if Cards.is_trump(c):
				trumps.append(c)
			elif Cards.rank_of(c) == Cards.ACE:
				aces.append(c)
		if seat == declarer:
			if not trumps.is_empty() and Cards.strength(_highest(trumps)) >= 198:
				return _highest(trumps)
			if not aces.is_empty():
				return aces[0]
			if not trumps.is_empty():
				return _lowest(trumps)
			return _min_by_points(legal)
		if not aces.is_empty():
			return aces[0]
		var plain := []
		for c in legal:
			if not Cards.is_trump(c):
				plain.append(c)
		if not plain.is_empty():
			return _min_by_points(plain)
		return _lowest(legal)

	var w := Cards.trick_winner(trick)
	var winner_seat := (leader + w) % 3
	var best: int = trick[w]
	var last := trick.size() == 2
	var winners := []
	for c in legal:
		if Cards.beats(c, best):
			winners.append(c)
	if _same_team(winner_seat, seat, declarer):
		# partner is winning: if safe (last to play or partner has a queen), add points
		if last or Cards.strength(best) >= 197:
			return _max_by_points(legal)
		return _min_by_points(legal)
	if winners.is_empty():
		return _min_by_points(legal)
	if last:
		return _lowest(winners)
	var next_seat := (seat + 1) % 3
	if _same_team(next_seat, seat, declarer):
		# partner plays after me
		if Cards.sum_points(trick) >= 10:
			return _highest(winners)
		return _min_by_points(legal)
	# an opponent still plays: win high if worth it
	if Cards.sum_points(trick) >= 4 or Cards.is_trump(best):
		return _highest(winners)
	return _lowest(winners)


# ---------------------------------------------------------------- simulation

class Sim:
	var hands := []
	var trick := []
	var leader := 0
	var turn := 0
	var tricks := [0, 0, 0]
	var points := [0, 0, 0]
	var contract := 0
	var declarer := -1
	var extra_points := 0  # points buried by lielais
	var done := false

	func copy() -> Sim:
		var s := Sim.new()
		s.hands = [hands[0].duplicate(), hands[1].duplicate(), hands[2].duplicate()]
		s.trick = trick.duplicate()
		s.leader = leader
		s.turn = turn
		s.tricks = tricks.duplicate()
		s.points = points.duplicate()
		s.contract = contract
		s.declarer = declarer
		s.extra_points = extra_points
		s.done = done
		return s

	func play(card: int) -> void:
		hands[turn].erase(card)
		trick.append(card)
		if trick.size() < 3:
			turn = (turn + 1) % 3
			return
		var w := (leader + Cards.trick_winner(trick)) % 3
		tricks[w] += 1
		points[w] += Cards.sum_points(trick)
		trick = []
		leader = w
		turn = w
		if hands[w].is_empty() or (contract == ZoleDeal.Contract.SMALL_ZOLE and w == declarer):
			done = true

	func rollout() -> void:
		while not done:
			play(ZoleBot.heuristic_play(hands[turn], trick, leader, turn, contract, declarer))

	func declarer_points() -> int:
		var p: int = points[declarer]
		if contract == ZoleDeal.Contract.LIELAIS:
			p += extra_points
		return p

	func deltas(rules: ZoleRules) -> Array:
		if contract == ZoleDeal.Contract.TABLE:
			return ZoleScoring.table_deltas(rules, tricks, points)
		var stake := ZoleScoring.declarer_stake(rules, contract, declarer_points(), tricks[declarer])
		return ZoleScoring.spread(declarer, stake)
