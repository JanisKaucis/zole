extends Node
## Runs a bot player that connects to a server like a real client, for trying
## the online mode alone. It joins open tables and plays random legal moves.
## godot --headless --path . res://scenes/bot_client.tscn -- --name=Bot1 [--server=ws://127.0.0.1:24680]

func _ready() -> void:
	var bot := BotClient.new()
	bot.player_name = "Bot"
	bot.url = "ws://127.0.0.1:%d" % NetProtocol.DEFAULT_PORT
	bot.repeat = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--name="):
			bot.player_name = a.substr(7)
		elif a.begins_with("--server="):
			bot.url = a.substr(9)
		elif a == "--create":
			bot.creates = true
	add_child(bot)
	bot.net.disconnected.connect(func() -> void: get_tree().quit())
