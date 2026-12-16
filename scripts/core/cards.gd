class_name Cards
extends RefCounted
## Zole card core. A card is an int: suit * 8 + rank.
## 26 cards: all queens and jacks, all diamonds (A,10,K,9,8,7)
## and A, 10, K, 9 of clubs, spades and hearts. 14 trumps.

enum { CLUBS, SPADES, HEARTS, DIAMONDS }
enum { SEVEN, EIGHT, NINE, JACK, QUEEN, KING, TEN, ACE }

const TRUMP_GROUP := 3
const SUIT_SYMBOLS := ["♣", "♠", "♥", "♦"]
const RANK_LABELS := ["7", "8", "9", "J", "Q", "K", "10", "A"]
const RANK_POINTS := [0, 0, 0, 2, 3, 4, 10, 11]


static func make(suit: int, rank: int) -> int:
	return suit * 8 + rank


static func suit_of(c: int) -> int:
	return c >> 3


static func rank_of(c: int) -> int:
	return c & 7


static func is_trump(c: int) -> bool:
	var r := c & 7
	return (c >> 3) == DIAMONDS or r == QUEEN or r == JACK


## Follow group: 0-2 plain suits, 3 = trumps.
static func group_of(c: int) -> int:
	return TRUMP_GROUP if is_trump(c) else (c >> 3)


static func points_of(c: int) -> int:
	return RANK_POINTS[c & 7]


## Strength for comparing cards within one group (higher = stronger).
## Trumps: Q♣ Q♠ Q♥ Q♦ J♣ J♠ J♥ J♦ A♦ 10♦ K♦ 9♦ 8♦ 7♦.
## Plain suits: A 10 K 9.
static func strength(c: int) -> int:
	var r := c & 7
	var s := c >> 3
	if r == QUEEN:
		return 200 - s
	if r == JACK:
		return 190 - s
	if s == DIAMONDS:
		return 170 + r
	return r


static func full_deck() -> Array:
	var d := []
	for s in 4:
		d.append(make(s, QUEEN))
	for s in 4:
		d.append(make(s, JACK))
	for r in [ACE, TEN, KING, NINE, EIGHT, SEVEN]:
		d.append(make(DIAMONDS, r))
	for s in [CLUBS, SPADES, HEARTS]:
		for r in [ACE, TEN, KING, NINE]:
			d.append(make(s, r))
	return d


static func label(c: int) -> String:
	return RANK_LABELS[c & 7] + SUIT_SYMBOLS[c >> 3]


static func is_red(c: int) -> bool:
	var s := c >> 3
	return s == HEARTS or s == DIAMONDS


static func sum_points(cards: Array) -> int:
	var p := 0
	for c in cards:
		p += RANK_POINTS[c & 7]
	return p


## Does card a beat the current best card b (b is a trump or of the led suit)?
static func beats(a: int, b: int) -> bool:
	var ta := is_trump(a)
	var tb := is_trump(b)
	if ta != tb:
		return ta
	if not ta and (a >> 3) != (b >> 3):
		return false
	return strength(a) > strength(b)


## Index of the winning card in the trick (0 = leader).
static func trick_winner(trick: Array) -> int:
	var best := 0
	for i in range(1, trick.size()):
		if beats(trick[i], trick[best]):
			best = i
	return best


static func legal_plays(hand: Array, trick: Array) -> Array:
	if trick.is_empty():
		return hand.duplicate()
	var g := group_of(trick[0])
	var same := []
	for c in hand:
		if group_of(c) == g:
			same.append(c)
	return same if not same.is_empty() else hand.duplicate()


## Sort a hand for display: trumps (strongest first), then ♣, ♠, ♥.
static func sorted_hand(hand: Array) -> Array:
	var h := hand.duplicate()
	h.sort_custom(func(a: int, b: int) -> bool:
		var ga := group_of(a)
		var gb := group_of(b)
		if ga != gb:
			return (ga == TRUMP_GROUP) or (gb != TRUMP_GROUP and ga < gb)
		return strength(a) > strength(b))
	return h
