class_name BotClient
extends Node
## A headless test client that logs in, creates or joins a table and plays
## random legal moves. Used by tests/net_test.gd.

signal finished(bot: BotClient)

var player_name := ""
var url := ""
var creates := false         # create the table instead of joining one
var mode := "table"
var sleepy := false          # ignore the first turn (forces a timeout), then come back
var net: NetClient
var hand := []
var seat := -1
var got_away := false
var came_back := false
var match_end := {}
var start_ranks := []        # ranks shown at the table (from match_start)
var start_kinds := []        # portraits shown at the table (from match_start)
var avatar := ""             # avatar kind sent with hello
var deals := 0
var errors := []
var guest := false           # log in as a guest
var welcome_name := ""
var repeat := false          # demo: after a match, look for the next table
var _joined := false


func _ready() -> void:
	net = NetClient.new()
	add_child(net)
	net.connected.connect(func() -> void: net.send({"t": "hello", "name": player_name, "guest": guest, "avatar": avatar}))
	net.message.connect(_on_message)
	net.connect_to(url)


func _on_message(m: Dictionary) -> void:
	match m.get("t", ""):
		"welcome":
			welcome_name = m["name"]
			if creates and not _joined and match_end.is_empty():
				_joined = true
				net.send({"t": "create_lobby", "mode": mode, "minutes": 0, "ranked": true, "min_rank": -1})
		"lobbies":
			if not creates and not _joined and match_end.is_empty():
				for lb in m["list"]:
					if lb["players"].size() < 3:
						_joined = true
						net.send({"t": "join_lobby", "id": lb["id"]})
						break
		"lobby":
			for p in m["players"]:
				if p["name"] == player_name and not p["ready"]:
					net.send({"t": "ready", "on": true})
		"match_start":
			seat = NetProtocol.i(m["seat"])
			start_ranks = m.get("ranks", [])
			start_kinds = m.get("kinds", [])
		"deal_start":
			hand = NetProtocol.ints(m["hand"])
			deals += 1
		"talon":
			hand.append_array(NetProtocol.ints(m["cards"]))
		"discard":
			if NetProtocol.i(m["seat"]) == seat and m.has("cards"):
				for c in NetProtocol.ints(m["cards"]):
					hand.erase(c)
		"play":
			if NetProtocol.i(m["seat"]) == seat:
				hand.erase(NetProtocol.i(m["card"]))
		"away":
			if NetProtocol.i(m["seat"]) == seat and m["on"]:
				got_away = true
				came_back = true
				net.send({"t": "back"})
		"turn":
			if sleepy and not got_away:
				return  # never answer: the server times out and a bot plays
			net.send({"t": "turn_shown"})
			_answer(m)
		"error":
			errors.append(m["text"])
		"match_end":
			match_end = m
			finished.emit(self)
			if repeat:
				match_end = {}
				_joined = false
				got_away = false


func _answer(m: Dictionary) -> void:
	var legal := NetProtocol.ints(m["legal"])
	match m["kind"]:
		"bid":
			var bid := ZoleDeal.Bid.TAKE if randf() < 0.35 else ZoleDeal.Bid.PASS
			net.send({"t": "bid", "bid": bid})
		"discard":
			net.send({"t": "discard", "cards": [hand[0], hand[1]]})
		"play":
			if m.get("can_throw_in", false) and randf() < 0.08:
				net.send({"t": "throw_in"})
			else:
				net.send({"t": "play", "card": legal[randi() % legal.size()]})
