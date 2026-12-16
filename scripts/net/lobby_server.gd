class_name LobbyServer
extends Node
## The game server: WebSocket connections, log-in, the lobby browser, lobbies
## with a ready check, running matches (MatchRoom), ratings and ranks (PlayerStore).
## Run headless: godot --headless --path . res://scenes/server.tscn

signal log_line(text: String)

var port := NetProtocol.DEFAULT_PORT
var store: PlayerStore
var peer: WebSocketMultiplayerPeer
var pause_scale := 1.0
var clock_scale := 1.0

var sessions := {}  # peer id -> {name, key, lobby, match}
var by_key := {}    # name key -> peer id (online players)
var lobbies := {}   # id -> {id, host, mode, minutes, min_rank, ranked, players: [names], ready: [bools]}
var matches := {}   # id -> MatchRoom
var seat_of := {}   # name key -> [match id, seat] while a match runs (survives disconnects)
var avatars := {}   # name key -> avatar kind ("" = a random animal)
var guests := {}    # name key -> true for guest players (not saved, casual tables only)
var _next_id := 1


func start(p_port: int, store_path: String) -> int:
	port = p_port
	store = PlayerStore.new(store_path)
	peer = WebSocketMultiplayerPeer.new()
	var err := peer.create_server(port)
	if err != OK:
		_log("Could not listen on port %d (error %d)" % [port, err])
		return err
	peer.peer_connected.connect(_on_connected)
	peer.peer_disconnected.connect(_on_disconnected)
	_log("Zole server listening on port %d" % port)
	return OK


func stop() -> void:
	if peer != null:
		peer.close()


func _log(text: String) -> void:
	print("[server] ", text)
	log_line.emit(text)


func _process(delta: float) -> void:
	if peer == null:
		return
	peer.poll()
	while peer.get_available_packet_count() > 0:
		var pid := peer.get_packet_peer()
		var msg := NetProtocol.decode(peer.get_packet())
		if not msg.is_empty():
			_handle(pid, msg)
	for room in matches.values():
		room.tick(delta)


func send(pid: int, msg: Dictionary) -> void:
	if peer == null or not sessions.has(pid) and msg.get("t") != "error":
		return
	peer.set_target_peer(pid)
	peer.put_packet(NetProtocol.encode(msg))


# ------------------------------------------------------------------ connections

func _on_connected(pid: int) -> void:
	sessions[pid] = {"name": "", "key": "", "lobby": -1, "match": -1}


func _on_disconnected(pid: int) -> void:
	if not sessions.has(pid):
		return
	var s: Dictionary = sessions[pid]
	if s["lobby"] >= 0:
		_leave_lobby(pid)
	if s["match"] >= 0 and matches.has(s["match"]) and seat_of.has(s["key"]):
		var room: MatchRoom = matches[s["match"]]
		room.set_connected(seat_of[s["key"]][1], false)
		_log("%s disconnected from match %d" % [s["name"], room.id])
	if by_key.get(s["key"], -1) == pid:
		by_key.erase(s["key"])
		if s.get("guest", false) and not seat_of.has(s["key"]):
			guests.erase(s["key"])
	sessions.erase(pid)


func _handle(pid: int, msg: Dictionary) -> void:
	if not sessions.has(pid):
		return
	var s: Dictionary = sessions[pid]
	var t: String = msg.get("t", "")
	if t == "hello":
		_hello(pid, str(msg.get("name", "")), bool(msg.get("guest", false)))
		_set_avatar(pid, str(msg.get("avatar", "")))
		return
	if s["name"] == "":
		send(pid, {"t": "error", "text": "Log in first."})
		return
	match t:
		"list_lobbies":
			send(pid, _lobby_list_msg())
		"create_lobby":
			_create_lobby(pid, msg)
		"join_lobby":
			_join_lobby(pid, NetProtocol.i(msg.get("id")))
		"leave_lobby":
			_leave_lobby(pid)
		"ready":
			_set_ready(pid, bool(msg.get("on", false)))
		"avatar":
			_set_avatar(pid, str(msg.get("kind", "")))
		_:
			if s["match"] >= 0 and matches.has(s["match"]):
				var seat: int = seat_of[s["key"]][1]
				var room: MatchRoom = matches[s["match"]]
				room.handle(seat, msg)
				if t == "leave_match" and matches.has(room.id):
					_detach(pid)


## Log-in. Prototype: an account is just a name. Later the name is replaced by a
## verified provider identity (Steam ticket, Google ID token); see
## docs/multiplayer-design.md "Accounts". Guests get a generated name, are not
## saved and may only play casual tables.
func _hello(pid: int, name: String, guest: bool = false) -> void:
	name = name.strip_edges()
	if guest:
		name = _guest_name()
	if not PlayerStore.valid_name(name):
		send(pid, {"t": "error", "text": "Choose a name of 2-16 letters or digits."})
		return
	var k := PlayerStore.key(name)
	if by_key.has(k) and by_key[k] != pid:
		send(pid, {"t": "error", "text": "That name is already playing."})
		return
	var s: Dictionary = sessions[pid]
	if guest:
		guests[k] = true
		s["name"] = name
	else:
		var p := store.get_or_create(name)
		store.save()
		s["name"] = p["name"]
	s["key"] = k
	s["guest"] = guest
	by_key[k] = pid
	_send_welcome(pid)
	_log("%s logged in%s" % [s["name"], " (guest)" if guest else ""])
	# back into a running match after a disconnect
	if seat_of.has(k) and matches.has(seat_of[k][0]):
		var room: MatchRoom = matches[seat_of[k][0]]
		var seat: int = seat_of[k][1]
		if not room.left[seat]:
			s["match"] = room.id
			room.connected[seat] = true
			send(pid, room.snapshot(seat))
			return
	send(pid, _lobby_list_msg())


func _guest_name() -> String:
	while true:
		var n := "Guest %04d" % randi_range(1, 9999)
		if not by_key.has(PlayerStore.key(n)) and not store.players.has(PlayerStore.key(n)):
			return n
	return ""


func _is_guest(name: String) -> bool:
	return guests.has(PlayerStore.key(name))


## A player's rank in a mode as others see it ("Guest" for guests).
func _rank_of(name: String, mode: String) -> Dictionary:
	if _is_guest(name):
		return {"tier": RankSystem.UNRANKED, "n": 0, "guest": true}
	return store.rank_view(name, mode)


func _send_welcome(pid: int) -> void:
	var s: Dictionary = sessions[pid]
	var guest: bool = s.get("guest", false)
	send(pid, {"t": "welcome", "name": s["name"], "guest": guest,
		"ratings": {} if guest else store.ratings_view(s["name"])})


# ------------------------------------------------------------------ lobbies

func _lobby_view(lb: Dictionary) -> Dictionary:
	var players := []
	var total := 0
	var placed := 0
	for i in lb["players"].size():
		var n: String = lb["players"][i]
		var rank := _rank_of(n, lb["mode"])
		if rank["tier"] >= 0:
			total += int(rank["tier"])
			placed += 1
		players.append({"name": n, "rank": rank, "ready": lb["ready"][i]})
	return {"id": lb["id"], "host": lb["host"], "mode": lb["mode"], "minutes": lb["minutes"],
		"min_rank": lb["min_rank"], "ranked": lb["ranked"], "players": players,
		"avg_tier": roundi(float(total) / placed) if placed > 0 else RankSystem.UNRANKED,
		"status": "waiting" if players.size() < 3 else "ready check"}


func _lobby_list_msg() -> Dictionary:
	var list := []
	for lb in lobbies.values():
		list.append(_lobby_view(lb))
	return {"t": "lobbies", "list": list, "online": sessions.size(), "playing": seat_of.size()}


func _broadcast_lobbies() -> void:
	var msg := _lobby_list_msg()
	for pid in sessions:
		var s: Dictionary = sessions[pid]
		if s["name"] != "" and s["match"] < 0:
			send(pid, msg)


func _send_lobby_state(lb: Dictionary) -> void:
	var view := _lobby_view(lb)
	view["t"] = "lobby"
	for n in lb["players"]:
		var pid: int = by_key.get(PlayerStore.key(n), -1)
		if pid >= 0:
			send(pid, view)


func _create_lobby(pid: int, msg: Dictionary) -> void:
	var s: Dictionary = sessions[pid]
	if s["lobby"] >= 0 or s["match"] >= 0:
		send(pid, {"t": "error", "text": "You are already at a table."})
		return
	var mode: String = msg.get("mode", "table")
	var minutes := NetProtocol.i(msg.get("minutes", 20))
	if not (mode in NetProtocol.MODES) or not (minutes in NetProtocol.DURATIONS):
		send(pid, {"t": "error", "text": "Unknown game settings."})
		return
	var ranked := bool(msg.get("ranked", true))
	if ranked and s.get("guest", false):
		send(pid, {"t": "error", "text": "Guests play casual tables only."})
		return
	# the minimum rank can be no higher than the creator's own rank
	var min_rank := RankSystem.UNRANKED
	if ranked:
		min_rank = clampi(NetProtocol.i(msg.get("min_rank", RankSystem.UNRANKED)), RankSystem.UNRANKED, store.tier(s["name"], mode))
	var lb := {"id": _next_id, "host": s["name"], "mode": mode, "minutes": minutes, "min_rank": min_rank,
		"ranked": ranked, "players": [s["name"]], "ready": [false]}
	_next_id += 1
	lobbies[lb["id"]] = lb
	s["lobby"] = lb["id"]
	_send_lobby_state(lb)
	_broadcast_lobbies()


func _join_lobby(pid: int, lid: int) -> void:
	var s: Dictionary = sessions[pid]
	if s["lobby"] >= 0 or s["match"] >= 0:
		send(pid, {"t": "error", "text": "You are already at a table."})
		return
	if not lobbies.has(lid):
		send(pid, {"t": "error", "text": "That table is gone."})
		return
	var lb: Dictionary = lobbies[lid]
	if lb["players"].size() >= 3:
		send(pid, {"t": "error", "text": "That table is full."})
		return
	if lb["ranked"] and s.get("guest", false):
		send(pid, {"t": "error", "text": "Guests play casual tables only."})
		return
	if lb["ranked"] and lb["min_rank"] >= 0 and store.tier(s["name"], lb["mode"]) < lb["min_rank"]:
		send(pid, {"t": "error", "text": "This table needs at least %s." % RankSystem.name_of(lb["min_rank"])})
		return
	lb["players"].append(s["name"])
	lb["ready"].append(false)
	s["lobby"] = lid
	_send_lobby_state(lb)
	_broadcast_lobbies()


func _leave_lobby(pid: int) -> void:
	var s: Dictionary = sessions[pid]
	var lid: int = s["lobby"]
	s["lobby"] = -1
	if not lobbies.has(lid):
		return
	var lb: Dictionary = lobbies[lid]
	var i: int = lb["players"].find(s["name"])
	if i >= 0:
		lb["players"].remove_at(i)
		lb["ready"].remove_at(i)
	if lb["players"].is_empty():
		lobbies.erase(lid)
	else:
		if lb["host"] == s["name"]:
			lb["host"] = lb["players"][0]
		for k in lb["ready"].size():
			lb["ready"][k] = false  # the table changed: everyone confirms again
		_send_lobby_state(lb)
	send(pid, {"t": "lobby_left"})
	_broadcast_lobbies()


func _set_ready(pid: int, on: bool) -> void:
	var s: Dictionary = sessions[pid]
	if not lobbies.has(s["lobby"]):
		return
	var lb: Dictionary = lobbies[s["lobby"]]
	var i: int = lb["players"].find(s["name"])
	lb["ready"][i] = on
	if lb["players"].size() == 3 and not (false in lb["ready"]):
		_start_match(lb)
	else:
		_send_lobby_state(lb)
		_broadcast_lobbies()


# ------------------------------------------------------------------ matches

## Avatars are cosmetic: anything that is not a known head and aura is ignored.
## Kept per name key so it survives reconnects within the server's life.
func _set_avatar(pid: int, kind: String) -> void:
	if sessions.has(pid) and sessions[pid]["key"] != "":
		avatars[sessions[pid]["key"]] = kind if Avatar3D.is_valid(kind) else ""


func _start_match(lb: Dictionary) -> void:
	lobbies.erase(lb["id"])
	var names: Array = lb["players"].duplicate()
	names.shuffle()  # random seats
	var room := MatchRoom.new(lb["id"], names, lb["mode"], lb["minutes"], lb["ranked"])
	for seat in 3:
		room.ranks[seat] = _rank_of(names[seat], lb["mode"])
		var av: String = avatars.get(PlayerStore.key(names[seat]), "")
		if av != "":
			room.kinds[seat] = av
	room.pause_scale = pause_scale
	room.clock_scale = clock_scale
	matches[room.id] = room
	room.outbound.connect(_on_room_out.bind(room))
	room.finished.connect(_on_room_finished)
	for seat in 3:
		var k := PlayerStore.key(names[seat])
		seat_of[k] = [room.id, seat]
		var pid: int = by_key.get(k, -1)
		if pid >= 0:
			sessions[pid]["lobby"] = -1
			sessions[pid]["match"] = room.id
	_log("Match %d started: %s (%s, %s)" % [room.id, ", ".join(names), lb["mode"], NetProtocol.duration_text(lb["minutes"])])
	_broadcast_lobbies()
	room.start()


func _on_room_out(seat: int, msg: Dictionary, room: MatchRoom) -> void:
	var pid: int = by_key.get(PlayerStore.key(room.names[seat]), -1)
	if pid >= 0 and sessions[pid]["match"] == room.id:
		send(pid, msg)


## A player left a match: they go back to the lobby browser.
func _detach(pid: int) -> void:
	var s: Dictionary = sessions[pid]
	s["match"] = -1
	_send_welcome(pid)
	send(pid, _lobby_list_msg())


func _on_room_finished(room: MatchRoom) -> void:
	var standings := []
	if room.aborted:
		_log("Match %d aborted" % room.id)
	elif room.ranked:
		standings = store.apply_match(room.names, room.game.scores, room.mode, room.left)
	else:
		for s in 3:
			var place := 1
			for o in 3:
				if room.game.scores[o] > room.game.scores[s]:
					place += 1
			standings.append({"name": room.names[s], "score": room.game.scores[s], "place": place, "leaver": room.left[s]})
	if not room.aborted:
		_log("Match %d finished: %s" % [room.id, str(room.game.scores)])
	for seat in 3:
		var k := PlayerStore.key(room.names[seat])
		if seat_of.has(k) and seat_of[k][0] == room.id:
			seat_of.erase(k)  # (a leaver may already sit in a newer match)
		var pid: int = by_key.get(k, -1)
		if pid >= 0 and sessions[pid]["match"] == room.id:
			send(pid, {"t": "match_end", "standings": standings, "ranked": room.ranked, "aborted": room.aborted,
				"deals": room.deals_done})
			_detach(pid)
	matches.erase(room.id)
	_broadcast_lobbies()
