class_name PlayerStore
extends RefCounted
## Server-side player accounts, hidden skill ratings (Glicko-2) and visible
## ranks (RankSystem), saved as a JSON file. Prototype stand-in for the
## PostgreSQL tables in docs/multiplayer-design.md.

const LEAVER_PENALTY := 15.0
const CALIBRATE_EVERY := 50  # ranked matches between rank floor updates

var path := ""
## name key (lower case) -> {name, matches, ratings: {mode: {r, rd, vol, n, tier, last}}}
var players := {}
var floors := {}   # mode -> rank floors (RankSystem.calibrate)
var _since_calibration := 0


func _init(p_path: String = "user://zole_server/players.json") -> void:
	path = p_path
	load_file()
	calibrate()


func load_file() -> void:
	players = {}
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	var v = JSON.parse_string(f.get_as_text())
	if v is Dictionary:
		players = v


func save() -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(players, "  "))


static func key(name: String) -> String:
	return name.strip_edges().to_lower()


## Valid display names: 2-16 characters, letters, digits, space, _ or -.
static func valid_name(name: String) -> bool:
	var n := name.strip_edges()
	if n.length() < 2 or n.length() > 16:
		return false
	var re := RegEx.create_from_string("^[\\p{L}\\p{N} _-]+$")
	return re.search(n) != null


static func now() -> int:
	return int(Time.get_unix_time_from_system())


## Sets each mode's rank floors from the ratings of its placed players.
func calibrate() -> void:
	for m in NetProtocol.MODES:
		var values := []
		for p in players.values():
			var rt: Dictionary = p["ratings"].get(m, {})
			if int(rt.get("n", 0)) >= RankSystem.PLACEMENT_MATCHES:
				values.append(float(rt["r"]))
		floors[m] = RankSystem.calibrate(values)
	_since_calibration = 0


func get_or_create(name: String) -> Dictionary:
	var k := key(name)
	if not players.has(k):
		players[k] = {"name": name.strip_edges(), "ratings": {}, "matches": 0}
	var p: Dictionary = players[k]
	for m in NetProtocol.MODES:
		if not p["ratings"].has(m):
			p["ratings"][m] = Glicko2.new_rating()
		var rt: Dictionary = p["ratings"][m]
		if not rt.has("tier"):  # older files: no ranks yet
			rt["tier"] = RankSystem.UNRANKED
			if int(rt["n"]) >= RankSystem.PLACEMENT_MATCHES:
				rt["tier"] = RankSystem.placement_tier(rt, floors[m])
			rt["last"] = 0
	return p


func rating(name: String, mode: String) -> Dictionary:
	return get_or_create(name)["ratings"][mode]


func tier(name: String, mode: String) -> int:
	return int(rating(name, mode)["tier"])


## What other players may see of one mode: the rank, never the rating.
func rank_view(name: String, mode: String) -> Dictionary:
	return RankSystem.view(rating(name, mode), now())


## The player's ranks in every mode, for the client.
func ratings_view(name: String) -> Dictionary:
	var out := {}
	for m in NetProtocol.MODES:
		out[m] = rank_view(name, m)
	return out


## Applies a finished ranked match: ratings first (Glicko-2, pairwise by
## final score; leavers count as last and lose an extra penalty), then ranks.
## Returns [{name, score, place, leaver, rank_before, rank_after}] in seat order.
func apply_match(names: Array, scores: Array, mode: String, leavers: Array) -> Array:
	var t := now()
	var eff := []
	for s in 3:
		eff.append(-100000 + scores[s] if leavers[s] else scores[s])
	var before := []
	for s in 3:
		before.append(RankSystem.with_idle_uncertainty(rating(names[s], mode), t))
	var after := Glicko2.rate_match(before, eff)
	var out := []
	for s in 3:
		if leavers[s]:
			after[s]["r"] = float(after[s]["r"]) - LEAVER_PENALTY
		after[s]["tier"] = RankSystem.next_tier(int(before[s]["tier"]), before[s], after[s], floors[mode])
		after[s]["last"] = t
		var p := get_or_create(names[s])
		p["ratings"][mode] = after[s]
		p["matches"] = int(p["matches"]) + 1
		var place := 1
		for o in 3:
			if eff[o] > eff[s]:
				place += 1
		out.append({"name": names[s], "score": scores[s], "place": place, "leaver": leavers[s],
			"rank_before": RankSystem.view(before[s], t), "rank_after": RankSystem.view(after[s], t)})
	_since_calibration += 1
	if _since_calibration >= CALIBRATE_EVERY:
		calibrate()
	save()
	return out
