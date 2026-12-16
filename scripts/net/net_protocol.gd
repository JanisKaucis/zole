class_name NetProtocol
extends RefCounted
## Shared constants and helpers for the client/server protocol.
##
## Every message is a JSON object with a "t" (type) field, sent over a
## WebSocket. JSON numbers arrive as floats, so use ints()/i() when reading.
##
## Client -> server
##   hello {name, guest, avatar}        log in (prototype: by name only; guest: casual only);
##                                      avatar: "head:<head>:<aura>" or "" for an animal
##   avatar {kind}                      change the avatar (shown from the next table)
##   create_lobby {mode, minutes, min_rank, ranked}
##   join_lobby {id} · leave_lobby · ready {on}
##   turn_shown                         the prompt is on screen: start my clock
##   bid {bid} · discard {cards} · play {card} · throw_in · back · leave_match
##
## Server -> client
##   welcome {name, guest, ratings: {mode: rank view}} · error {text} · lobbies {list} · lobby {...} · lobby_left
##   match_start {seat, names, kinds, ranks, mode, minutes, ranked}
##   deal_start {deal_no, dealer, hand, scores, pules, collective}
##   bid {seat, bid} · contract {contract, declarer, banner} · talon {cards}
##   discard {seat[, cards]} · turn {kind, legal, can_throw_in, grace, extra}
##   clock {seat, grace, extra} · play {seat, card, trick_done, winner}
##   throw_in {seat, hands} · deal_end {title, body, scores, deltas, talon, pules, collective}
##   away {seat, on} · match_end {standings: [{name, score, place, leaver, rank_before, rank_after}], ranked, aborted} · snapshot {...}

const DEFAULT_PORT := 24680
const VERSION := 1
const MODES := ["table", "pule", "gm"]
const MODE_NAMES := {"table": "Hot Potato", "pule": "Jackpot", "gm": "All-In"}
const DURATIONS := [0, 20, 40, 60]  # minutes; 0 = one round (3 deals), for testing


static func encode(msg: Dictionary) -> PackedByteArray:
	return JSON.stringify(msg).to_utf8_buffer()


static func decode(data: PackedByteArray) -> Dictionary:
	var v = JSON.parse_string(data.get_string_from_utf8())
	return v if v is Dictionary else {}


static func i(v) -> int:
	return int(v) if v != null else 0


static func ints(arr) -> Array:
	var out := []
	if arr is Array:
		for v in arr:
			out.append(int(v))
	return out


static func rules_mode_of(mode: String) -> int:
	match mode:
		"pule":
			return ZoleRules.Mode.PULE
		"gm":
			return ZoleRules.Mode.GM
	return ZoleRules.Mode.TABLE


static func duration_text(minutes: int) -> String:
	return "1 round" if minutes == 0 else "%d min" % minutes
