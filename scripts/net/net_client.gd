class_name NetClient
extends Node
## Client side of the WebSocket connection: connects, sends and receives
## JSON messages (see NetProtocol).

signal connected
signal disconnected
signal message(msg: Dictionary)

var peer: WebSocketMultiplayerPeer
var _was_connected := false


func connect_to(url: String) -> int:
	close()
	peer = WebSocketMultiplayerPeer.new()
	_was_connected = false
	return peer.create_client(url)


func close() -> void:
	if peer != null:
		peer.close()
		peer = null


func is_online() -> bool:
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func send(msg: Dictionary) -> void:
	if not is_online():
		return
	peer.set_target_peer(MultiplayerPeer.TARGET_PEER_SERVER)
	peer.put_packet(NetProtocol.encode(msg))


func _process(_delta: float) -> void:
	if peer == null:
		return
	peer.poll()
	var status := peer.get_connection_status()
	if status == MultiplayerPeer.CONNECTION_CONNECTED and not _was_connected:
		_was_connected = true
		connected.emit()
	elif status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		peer = null
		_was_connected = false
		disconnected.emit()
		return
	while peer != null and peer.get_available_packet_count() > 0:
		var msg := NetProtocol.decode(peer.get_packet())
		if not msg.is_empty():
			message.emit(msg)
