extends SceneTree
## End-to-end network test: a server and three bot clients in one process play
## a one-round ranked match over real WebSockets. One client is "sleepy" and
## times out once, so the away / "I'm back" path is covered too.
## Run: godot --headless --path . -s res://tests/net_test.gd

const PORT := 24699
const DATA := "user://net_test_players.json"
const LIMIT := 120.0

var server: LobbyServer
var bots := []
var guest_bot: BotClient
var done := 0
var t := 0.0
var _fails := 0
var _checks := 0


func check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("  FAIL: " + msg)


func _initialize() -> void:
	print("== Zole network test ==")
	if FileAccess.file_exists(DATA):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DATA))
	server = LobbyServer.new()
	server.pause_scale = 0.02
	server.clock_scale = 0.05
	root.add_child(server)
	check(server.start(PORT, DATA) == OK, "server starts")
	var specs := [["Anna", true, false], ["Bruno", false, false], ["Cilda", false, true]]
	for spec in specs:
		var b := BotClient.new()
		b.player_name = spec[0]
		b.creates = spec[1]
		b.sleepy = spec[2]
		b.url = "ws://127.0.0.1:%d" % PORT
		b.avatar = {"Anna": "head:demon:gold", "Bruno": "head:bogus:x"}.get(spec[0], "")
		b.finished.connect(func(_b: BotClient) -> void: done += 1)
		bots.append(b)
	# a guest tries the same ranked table and must be turned away
	guest_bot = BotClient.new()
	guest_bot.player_name = "Dace"
	guest_bot.guest = true
	guest_bot.url = "ws://127.0.0.1:%d" % PORT
	root.add_child(bots[0])
	# the others connect a moment later, once the table exists
	create_timer(0.5).timeout.connect(func() -> void:
		root.add_child(guest_bot)
		create_timer(0.3).timeout.connect(func() -> void:
			root.add_child(bots[1])
			root.add_child(bots[2])))


func _process(delta: float) -> bool:
	t += delta
	if done == 3:
		_report()
		return true
	if t > LIMIT:
		check(false, "match finished within %d s (done %d/3)" % [LIMIT, done])
		_report()
		return true
	return false


func _report() -> void:
	for b in bots:
		var m: Dictionary = b.match_end
		check(not m.is_empty(), "%s got match_end" % b.player_name)
		if m.is_empty():
			continue
		check(m["ranked"] and not m["aborted"], "%s: ranked, not aborted" % b.player_name)
		check(NetProtocol.i(m["deals"]) == 3, "%s: one round = 3 deals" % b.player_name)
		check(b.deals == 3, "%s saw 3 deals" % b.player_name)
		check(b.start_ranks.size() == 3 and NetProtocol.i(b.start_ranks[0].get("tier", 99)) == RankSystem.UNRANKED,
			"%s: ranks shown at the table" % b.player_name)
		check(b.errors.is_empty(), "%s: no errors %s" % [b.player_name, str(b.errors)])
		check("head:demon:gold" in b.start_kinds and b.start_kinds.filter(func(k: String) -> bool: return k.begins_with("head:")).size() == 1,
			"%s sees Anna's avatar, and only hers %s" % [b.player_name, str(b.start_kinds)])
		var total := 0
		for st in m["standings"]:
			total += NetProtocol.i(st["score"])
			check(st.has("rank_after") and NetProtocol.i(st["rank_after"]["tier"]) == RankSystem.UNRANKED
				and NetProtocol.i(st["rank_after"]["n"]) == 1, "%s: placement 1/5 reported" % st["name"])
			check(not st.has("before") and not st["rank_after"].has("r"), "the hidden rating is not sent to players")
		check(total == 0, "%s: scores sum to zero" % b.player_name)
	check(bots[2].got_away and bots[2].came_back, "sleepy player timed out and came back")
	check(guest_bot.welcome_name.begins_with("Guest "), "a guest gets a guest name (%s)" % guest_bot.welcome_name)
	check("Guests play casual tables only." in guest_bot.errors, "a guest cannot join a ranked table %s" % str(guest_bot.errors))
	check(not PlayerStore.new(DATA).players.has(PlayerStore.key(guest_bot.welcome_name)), "guests are not saved")
	# ratings were stored and changed for every player
	var store := PlayerStore.new(DATA)
	for b in bots:
		var rt := store.rating(b.player_name, "table")
		check(int(rt["n"]) == 1, "%s: one rated match stored" % b.player_name)
		check(float(rt["rd"]) < Glicko2.START_RD, "%s: rating deviation shrank" % b.player_name)
	var standings: Array = bots[0].match_end.get("standings", [])
	if standings.size() == 3:
		var winner: Dictionary = standings[0]
		for st in standings:
			if NetProtocol.i(st["place"]) == 1:
				winner = st
		var tied := 0
		for st in standings:
			if NetProtocol.i(st["score"]) == NetProtocol.i(winner["score"]):
				tied += 1
		if tied == 1:
			check(float(store.rating(winner["name"], "table")["r"]) > Glicko2.START_RATING, "the winner gains rating")
	print("== %d checks, %d failures, %.1f s ==" % [_checks, _fails, t])
	server.stop()
	quit(1 if _fails > 0 else 0)
