extends Node
class_name NetRelay

signal message_received(pkt: Dictionary)
signal status_changed(status: String)

var self_id: String = ""
var room_topic: String = ""
var active: bool = false
var _ws: WebSocketPeer = null
var _http_state: HTTPRequest = null
var _http_chat: HTTPRequest = null
var _state_busy: bool = false
var _reconnect_timer: float = 0.0

func _ready() -> void:
	self_id = "p4k_" + str(randi() % 900000 + 100000)
	_http_state = HTTPRequest.new()
	_http_state.timeout = 4.0
	_http_state.request_completed.connect(func(_r, _c, _h, _b): _state_busy = false)
	add_child(_http_state)

	_http_chat = HTTPRequest.new()
	_http_chat.timeout = 5.0
	add_child(_http_chat)

func connect_room(mode: String, code: String) -> void:
	disconnect_relay()
	if mode == "offline":
		emit_signal("status_changed", "Solo Offline")
		return
	var suffix := "public-city-main" if mode == "public" else "room-" + code.to_upper()
	room_topic = "animecity-4k-native-" + suffix
	active = true
	_open_ws()

func _open_ws() -> void:
	if not active or room_topic.is_empty():
		return
	_ws = WebSocketPeer.new()
	var url := "wss://ntfy.sh/" + room_topic + "/ws"
	var err := _ws.connect_to_url(url)
	if err == OK:
		emit_signal("status_changed", "Connecting " + room_topic.right(10))
	else:
		emit_signal("status_changed", "Offline (Retry)")
		_reconnect_timer = 4.0

func disconnect_relay() -> void:
	active = false
	room_topic = ""
	if _ws != null:
		_ws.close()
		_ws = null

func send_state(pkt: Dictionary) -> void:
	if not active or room_topic.is_empty() or _state_busy:
		return
	_state_busy = true
	var url := "https://ntfy.sh/" + room_topic
	var hdrs := PackedStringArray(["Content-Type: application/json", "Title: sync"])
	var err := _http_state.request(url, hdrs, HTTPClient.METHOD_POST, JSON.stringify(pkt))
	if err != OK:
		_state_busy = false

func send_event(pkt: Dictionary) -> void:
	if not active or room_topic.is_empty():
		return
	var url := "https://ntfy.sh/" + room_topic
	var hdrs := PackedStringArray(["Content-Type: application/json", "Title: evt"])
	_http_chat.request(url, hdrs, HTTPClient.METHOD_POST, JSON.stringify(pkt))

func _process(delta: float) -> void:
	if not active:
		return
	if _ws == null:
		_reconnect_timer -= delta
		if _reconnect_timer <= 0.0:
			_open_ws()
		return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		emit_signal("status_changed", "Live Online")
		while _ws.get_available_packet_count() > 0:
			var raw := _ws.get_packet().get_string_from_utf8()
			var envelope = JSON.parse_string(raw)
			if typeof(envelope) == TYPE_DICTIONARY and envelope.get("event", "") == "message":
				var inner = JSON.parse_string(str(envelope.get("message", "{}")))
				if typeof(inner) == TYPE_DICTIONARY and str(inner.get("peerId", "")) != self_id:
					emit_signal("message_received", inner)
	elif st == WebSocketPeer.STATE_CLOSED:
		_ws = null
		_reconnect_timer = 3.5
		emit_signal("status_changed", "Reconnecting...")
