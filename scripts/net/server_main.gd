extends Node
## Entry point of the dedicated server scene (scenes/server.tscn).
## godot --headless --path . res://scenes/server.tscn -- [--port=24680] [--data=<file.json>]

func _ready() -> void:
	var port := NetProtocol.DEFAULT_PORT
	var data := "user://zole_server/players.json"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			port = a.substr(7).to_int()
		elif a.begins_with("--data="):
			data = a.substr(7)
	var server := LobbyServer.new()
	add_child(server)
	if server.start(port, data) != OK:
		get_tree().quit(1)
