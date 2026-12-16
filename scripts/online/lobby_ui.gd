class_name LobbyUi
extends CanvasLayer
## Online screens before a match, full screen over an opaque backdrop (the game
## table is never visible behind them): the home / log-in screen, the lobby
## browser, the "create table" dialog and the table you are seated at.
## Online play is the main game; the tutorial vs bots is a side entrance.

signal connect_requested(player_name: String, url: String)
signal guest_requested(url: String)    # play without an account: casual tables only
signal create_requested(opts: Dictionary)
signal join_requested(id: int)
signal leave_lobby_requested
signal ready_toggled(on: bool)
signal refresh_requested
signal tutorial_requested     # open the tutorial vs bots
signal logout_requested
signal demo_requested         # start a local practice server with bots first

const GOLD := Color(0.95, 0.76, 0.36)
const MUTED := Color(0.8, 0.75, 0.68)
const WARN := Color(1, 0.75, 0.6)

var _root: Control
var _backdrop: Control
var _connect: Control
var _name_edit: LineEdit
var _url_edit: LineEdit
var _connect_btn: Button
var _connect_status: Label
var _browser: Control
var _profile_name: Label
var _profile_ratings: HBoxContainer
var _online: Label
var _tree: Tree
var _join_btn: Button
var _only_joinable: CheckBox
var _create: Control
var _mode_opt: OptionButton
var _len_opt: OptionButton
var _ranked_check: CheckBox
var _min_opt: OptionButton
var _min_hint: Label
var _ranks_info: Control
var _seat_panel: Control
var _seat_title: Label
var _seat_info: Label
var _seat_rows: VBoxContainer
var _ready_btn: Button
var _toast: Label
var _toast_t := 0.0

var ratings := {}         # my rank per mode (RankSystem.view, from "welcome")
var _lobbies := []
var _my_name := ""
var _is_ready := false
var guest := false        # guests play casual tables only


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE  # clicks must reach the game when no screen is open
	_root.theme = Hud.make_theme()
	add_child(_root)
	_backdrop = Backdrop.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP  # nothing behind the lobby can be clicked
	_backdrop.visible = false
	_root.add_child(_backdrop)
	_build_connect()
	_build_browser()
	_build_create()
	_build_seat_panel()
	_build_ranks_info()
	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.offset_top = -70
	_toast.offset_left = -500
	_toast.offset_right = 500
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_color_override("font_color", WARN)
	_toast.add_theme_font_size_override("font_size", 22)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_toast)


func _process(delta: float) -> void:
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			_toast.text = ""


# ------------------------------------------------------------------ helpers

## A full-screen page drawn over the backdrop.
func _page() -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 48)
	m.add_theme_constant_override("margin_right", 48)
	m.add_theme_constant_override("margin_top", 30)
	m.add_theme_constant_override("margin_bottom", 36)
	m.visible = false
	_root.add_child(m)
	return m


## A dialog over the dimmed page (create table, seated at a table).
## Returns [the dim layer, the dialog's VBox].
func _dialog(min_size: Vector2) -> Array:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.visible = false
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var p := PanelContainer.new()
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.custom_minimum_size = min_size
	p.add_child(v)
	return [dim, v]


func _label(parent: Control, text: String, size: int = 20, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, cb: Callable, size: int = 20) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	b.add_theme_font_size_override("font_size", size)
	parent.add_child(b)
	return b


func _row(parent: Control, sep: int = 12) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", sep)
	parent.add_child(r)
	return r


func _logo(parent: Control, size: int, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := _label(parent, "ZOLE", size, align)
	l.add_theme_color_override("font_color", GOLD)
	l.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.02))
	l.add_theme_constant_override("outline_size", maxi(6, size / 9))
	return l


func toast(text: String) -> void:
	_toast.text = text
	_toast_t = 4.0


## Hides every online screen, backdrop included (a match is starting).
func hide_all() -> void:
	for c in [_backdrop, _connect, _browser, _create, _seat_panel, _ranks_info]:
		c.visible = false


func _show_page(page: Control) -> void:
	hide_all()
	_backdrop.visible = true
	page.visible = true


static func rank_text(v: Dictionary) -> String:
	return RankSystem.text(v) if not v.is_empty() else "–"


func _my_tier(mode: String) -> int:
	return NetProtocol.i(ratings.get(mode, {}).get("tier", RankSystem.UNRANKED))


## A rank emblem with its name (and optionally a caption above it).
func _rank_item(parent: Control, v: Dictionary, badge: float, font: int, caption: String = "") -> HBoxContainer:
	var h := _row(parent, 8)
	var b := RankBadge.new(badge)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.set_rank(v)
	h.add_child(b)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -2)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(col)
	if caption != "":
		_label(col, caption, 14).add_theme_color_override("font_color", MUTED)
	var l := _label(col, rank_text(v), font)
	var t := NetProtocol.i(v.get("tier", RankSystem.UNRANKED))
	l.add_theme_color_override("font_color", RankSystem.color_of(t).lightened(0.2) if t >= 0 and not v.get("inactive", false) else MUTED)
	return h


# ------------------------------------------------------------------ home / log in

func _build_connect() -> void:
	_connect = _page()
	var center := CenterContainer.new()
	_connect.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.custom_minimum_size = Vector2(540, 0)
	center.add_child(v)
	_logo(v, 120, HORIZONTAL_ALIGNMENT_CENTER)
	_label(v, "The Latvian card game · play online", 24, HORIZONTAL_ALIGNMENT_CENTER).add_theme_color_override("font_color", MUTED)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 16)
	v.add_child(gap)
	var p := PanelContainer.new()
	v.add_child(p)
	var f := VBoxContainer.new()
	f.add_theme_constant_override("separation", 10)
	p.add_child(f)
	_label(f, "Your name")
	_name_edit = LineEdit.new()
	_name_edit.max_length = 16
	_name_edit.placeholder_text = "2-16 letters"
	_name_edit.add_theme_font_size_override("font_size", 26)
	f.add_child(_name_edit)
	_label(f, "Server", 16).add_theme_color_override("font_color", MUTED)
	_url_edit = LineEdit.new()
	_url_edit.text = "ws://127.0.0.1:%d" % NetProtocol.DEFAULT_PORT
	_url_edit.add_theme_font_size_override("font_size", 16)
	f.add_child(_url_edit)
	_connect_status = _label(f, "", 18, HORIZONTAL_ALIGNMENT_CENTER)
	_connect_status.add_theme_color_override("font_color", WARN)
	_connect_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_connect_btn = _button(f, "PLAY ONLINE", _on_connect_pressed, 34)
	_connect_btn.custom_minimum_size = Vector2(0, 70)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _on_connect_pressed())
	var g := _button(f, "Play as guest", func() -> void:
		_connect_btn.disabled = true
		_connect_status.text = "Connecting…"
		guest_requested.emit(_url_edit.text.strip_edges()), 20)
	g.tooltip_text = "No account needed. Guests play casual tables only."
	var r := _row(v, 16)
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	var demo := _button(r, "Test with bots", func() -> void:
		demo_requested.emit()
		_on_connect_pressed(), 18)
	demo.tooltip_text = "Starts a practice server with two bot players on this computer"
	var tut := _button(r, "Tutorial vs bots", func() -> void: tutorial_requested.emit(), 18)
	tut.tooltip_text = "Learn the game offline against computer players"


func _on_connect_pressed() -> void:
	_connect_btn.disabled = true
	_connect_status.text = "Connecting…"
	connect_requested.emit(_name_edit.text.strip_edges(), _url_edit.text.strip_edges())


func set_url(url: String) -> void:
	_url_edit.text = url


func show_connect(status: String = "", player_name: String = "", url: String = "") -> void:
	_show_page(_connect)
	_connect_btn.disabled = false
	_connect_status.text = status
	if player_name != "":
		_name_edit.text = player_name
	if url != "":
		_url_edit.text = url


# ------------------------------------------------------------------ lobby browser

func _build_browser() -> void:
	_browser = _page()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	_browser.add_child(v)
	# header: logo · profile with a rating per mode
	var head := _row(v, 16)
	_logo(head, 60)
	var sub := _label(head, "ONLINE", 22)
	sub.add_theme_color_override("font_color", MUTED)
	sub.size_flags_vertical = Control.SIZE_SHRINK_END
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var prof := PanelContainer.new()
	prof.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(prof)
	var pv := _row(prof, 22)
	_profile_name = _label(pv, "", 26)
	_profile_name.add_theme_color_override("font_color", GOLD)
	_profile_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_profile_ratings = _row(pv, 18)
	var out := _button(pv, "Log out", func() -> void: logout_requested.emit(), 16)
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# body: table list · actions
	var body := _row(v, 24)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var lt := _row(left)
	var t := _label(lt, "Open tables", 30)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_online = _label(lt, "", 17)
	_online.add_theme_color_override("font_color", MUTED)
	_online.size_flags_vertical = Control.SIZE_SHRINK_END
	_tree = Tree.new()
	_tree.columns = 7
	_tree.hide_root = true
	_tree.column_titles_visible = true
	_tree.select_mode = Tree.SELECT_ROW
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var titles := ["Table", "Players", "Mode", "Length", "Type", "Min rank", "Avg rank"]
	var widths := [180, 330, 100, 90, 90, 130, 130]
	for i in titles.size():
		_tree.set_column_title(i, titles[i])
		_tree.set_column_custom_minimum_width(i, widths[i])
		_tree.set_column_expand(i, i == 1)
	_tree.add_theme_font_size_override("font_size", 19)
	_tree.add_theme_font_size_override("title_button_font_size", 17)
	_tree.add_theme_constant_override("v_separation", 12)
	_tree.add_theme_color_override("font_color", Color(0.97, 0.93, 0.86))
	_tree.add_theme_color_override("font_selected_color", Color(1, 0.95, 0.8))
	_tree.add_theme_color_override("title_button_color", GOLD)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.045, 0.035, 0.92)
	bg.border_color = Color(0.85, 0.66, 0.32, 0.45)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(10)
	bg.set_content_margin_all(8)
	_tree.add_theme_stylebox_override("panel", bg)
	var sel := StyleBoxFlat.new()
	sel.bg_color = Color(0.55, 0.38, 0.15, 0.85)
	sel.set_corner_radius_all(4)
	_tree.add_theme_stylebox_override("selected", sel)
	_tree.add_theme_stylebox_override("selected_focus", sel)
	_tree.item_selected.connect(_update_join)
	_tree.item_activated.connect(_on_join_pressed)
	left.add_child(_tree)
	_only_joinable = CheckBox.new()
	_only_joinable.text = "Only tables I can join"
	_only_joinable.toggled.connect(func(_on: bool) -> void: _fill_tree())
	left.add_child(_only_joinable)
	# actions
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 14)
	side.custom_minimum_size = Vector2(300, 0)
	body.add_child(side)
	var top_gap := Control.new()
	top_gap.custom_minimum_size = Vector2(0, 40)
	side.add_child(top_gap)
	var quick := _button(side, "QUICK MATCH", func() -> void: pass, 28)
	quick.custom_minimum_size = Vector2(0, 74)
	quick.disabled = true
	quick.tooltip_text = "Coming in the next step"
	_label(side, "Coming soon: a game found for you by rating", 15, HORIZONTAL_ALIGNMENT_CENTER).add_theme_color_override("font_color", MUTED)
	_button(side, "Create table", _open_create, 24).custom_minimum_size = Vector2(0, 58)
	_join_btn = _button(side, "Join table", _on_join_pressed, 24)
	_join_btn.custom_minimum_size = Vector2(0, 58)
	_join_btn.disabled = true
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(fill)
	_button(side, "How ranks work", show_ranks_info, 18)
	_button(side, "Refresh list", func() -> void: refresh_requested.emit(), 18)
	_button(side, "Tutorial vs bots", func() -> void: tutorial_requested.emit(), 18)


func show_browser() -> void:
	_show_page(_browser)
	_fill_tree()


func set_profile(player_name: String, p_ratings: Dictionary, p_guest: bool = false) -> void:
	_my_name = player_name
	ratings = p_ratings
	guest = p_guest
	_profile_name.text = player_name
	for c in _profile_ratings.get_children():
		c.queue_free()
	if guest:
		var l := _label(_profile_ratings, "Guest · casual tables only", 18)
		l.add_theme_color_override("font_color", MUTED)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return
	for m in NetProtocol.MODES:
		_rank_item(_profile_ratings, ratings.get(m, {}), 46, 18, NetProtocol.MODE_NAMES[m])


func set_lobbies(list: Array, online: int, playing: int) -> void:
	_lobbies = list
	_online.text = "%d online · %d playing" % [online, playing]
	_fill_tree()


func can_join(lb: Dictionary) -> bool:
	if lb["players"].size() >= 3:
		return false
	if lb["ranked"] and guest:
		return false
	var need := NetProtocol.i(lb.get("min_rank", RankSystem.UNRANKED))
	return not lb["ranked"] or need < 0 or _my_tier(lb["mode"]) >= need


func _fill_tree() -> void:
	_tree.clear()
	var root := _tree.create_item()
	for lb in _lobbies:
		var ok := can_join(lb)
		if _only_joinable.button_pressed and not ok:
			continue
		var it := _tree.create_item(root)
		var players := []
		for p in lb["players"]:
			players.append("%s (%s)" % [p["name"], rank_text(p.get("rank", {}))])
		it.set_text(0, "%s's table" % lb["host"])
		it.set_text(1, "%d/3  %s" % [lb["players"].size(), ", ".join(players)])
		it.set_text(2, NetProtocol.MODE_NAMES.get(lb["mode"], lb["mode"]))
		it.set_text(3, NetProtocol.duration_text(NetProtocol.i(lb["minutes"])))
		it.set_text(4, "Ranked" if lb["ranked"] else "Casual")
		var need := NetProtocol.i(lb.get("min_rank", RankSystem.UNRANKED))
		var avg := NetProtocol.i(lb.get("avg_tier", RankSystem.UNRANKED))
		it.set_text(5, RankSystem.name_of(need) if lb["ranked"] and need >= 0 else "Anyone")
		it.set_text(6, RankSystem.name_of(avg) if avg >= 0 else "–")
		if need >= 0:
			it.set_custom_color(5, RankSystem.color_of(need).lightened(0.2))
		if avg >= 0:
			it.set_custom_color(6, RankSystem.color_of(avg).lightened(0.2))
		it.set_metadata(0, NetProtocol.i(lb["id"]))
		if not ok:
			for c in 7:
				it.set_custom_color(c, Color(0.55, 0.5, 0.45))
			var why := "Your rank is below the minimum"
			if lb["players"].size() >= 3:
				why = "Full"
			elif guest and lb["ranked"]:
				why = "Guests play casual tables only"
			it.set_tooltip_text(0, why)
	if root.get_child_count() == 0:
		var it := _tree.create_item(root)
		it.set_text(0, "No open tables yet")
		it.set_text(1, "Create one, and other players can join it")
		for c in 7:
			it.set_selectable(c, false)
			it.set_custom_color(c, Color(0.7, 0.65, 0.58))
	_update_join()


func _selected_lobby() -> Dictionary:
	var it := _tree.get_selected()
	if it == null or it.get_metadata(0) == null:
		return {}
	for lb in _lobbies:
		if NetProtocol.i(lb["id"]) == it.get_metadata(0):
			return lb
	return {}


func _update_join() -> void:
	var lb := _selected_lobby()
	_join_btn.disabled = lb.is_empty() or not can_join(lb)


func _on_join_pressed() -> void:
	var lb := _selected_lobby()
	if not lb.is_empty() and can_join(lb):
		join_requested.emit(NetProtocol.i(lb["id"]))


# ------------------------------------------------------------------ create a table

func _build_create() -> void:
	var d := _dialog(Vector2(460, 0))
	_create = d[0]
	var v: VBoxContainer = d[1]
	_label(v, "Create a table", 30, HORIZONTAL_ALIGNMENT_CENTER)
	_label(v, "Game mode:")
	_mode_opt = OptionButton.new()
	for m in NetProtocol.MODES:
		_mode_opt.add_item(NetProtocol.MODE_NAMES[m])
		_mode_opt.set_item_metadata(_mode_opt.item_count - 1, m)
	_mode_opt.item_selected.connect(func(_i: int) -> void: _update_min())
	v.add_child(_mode_opt)
	_label(v, "Match length:")
	_len_opt = OptionButton.new()
	for dur in NetProtocol.DURATIONS:
		_len_opt.add_item(NetProtocol.duration_text(dur) + (" (test)" if dur == 0 else ""))
		_len_opt.set_item_metadata(_len_opt.item_count - 1, dur)
	_len_opt.select(1)
	v.add_child(_len_opt)
	_ranked_check = CheckBox.new()
	_ranked_check.text = "Ranked (changes your rating)"
	_ranked_check.button_pressed = true
	_ranked_check.toggled.connect(func(_on: bool) -> void: _update_min())
	v.add_child(_ranked_check)
	var r := _row(v)
	_label(r, "Minimum rank:")
	_min_opt = OptionButton.new()
	_min_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(_min_opt)
	_min_hint = _label(v, "", 16)
	_min_hint.add_theme_color_override("font_color", MUTED)
	_min_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var b := _row(v)
	b.alignment = BoxContainer.ALIGNMENT_CENTER
	_button(b, "Cancel", func() -> void: _create.visible = false)
	_button(b, "Create", _on_create_pressed)


func _open_create() -> void:
	if guest:
		_ranked_check.button_pressed = false
	_ranked_check.disabled = guest
	_update_min()
	_create.visible = true


func _update_min() -> void:
	var mode: String = _mode_opt.get_item_metadata(_mode_opt.selected)
	var mine := _my_tier(mode)
	var keep := NetProtocol.i(_min_opt.get_item_metadata(_min_opt.selected)) if _min_opt.selected >= 0 else RankSystem.UNRANKED
	_min_opt.clear()
	_min_opt.add_item("Anyone")
	_min_opt.set_item_metadata(0, RankSystem.UNRANKED)
	if _ranked_check.button_pressed:
		for t in mine + 1:
			_min_opt.add_item(RankSystem.NAMES[t])
			_min_opt.set_item_metadata(_min_opt.item_count - 1, t)
	_min_opt.select(clampi(keep + 1, 0, _min_opt.item_count - 1))
	_min_opt.disabled = _min_opt.item_count == 1
	if guest:
		_min_hint.text = "Guests play casual tables only. Log in to play ranked."
	elif not _ranked_check.button_pressed:
		_min_hint.text = "Casual tables do not change ranks."
	elif mine < 0:
		_min_hint.text = "Finish your placement matches in %s to set a minimum rank." % NetProtocol.MODE_NAMES[mode]
	else:
		_min_hint.text = "You can ask for at most your own rank (%s)." % RankSystem.NAMES[mine]


func _on_create_pressed() -> void:
	_create.visible = false
	create_requested.emit({
		"mode": _mode_opt.get_item_metadata(_mode_opt.selected),
		"minutes": _len_opt.get_item_metadata(_len_opt.selected),
		"ranked": _ranked_check.button_pressed,
		"min_rank": NetProtocol.i(_min_opt.get_item_metadata(_min_opt.selected)),
	})


# ------------------------------------------------------------------ seated at a table

func _build_seat_panel() -> void:
	var d := _dialog(Vector2(580, 0))
	_seat_panel = d[0]
	var v: VBoxContainer = d[1]
	_seat_title = _label(v, "", 32, HORIZONTAL_ALIGNMENT_CENTER)
	_seat_info = _label(v, "", 18, HORIZONTAL_ALIGNMENT_CENTER)
	_seat_info.add_theme_color_override("font_color", MUTED)
	v.add_child(HSeparator.new())
	_seat_rows = VBoxContainer.new()
	_seat_rows.add_theme_constant_override("separation", 10)
	v.add_child(_seat_rows)
	v.add_child(HSeparator.new())
	var r := _row(v, 16)
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	_button(r, "Leave table", func() -> void: leave_lobby_requested.emit())
	_ready_btn = _button(r, "I'm ready", func() -> void: ready_toggled.emit(not _is_ready), 24)


## The table you sit at, while waiting for players and the ready check.
func show_lobby(lb: Dictionary) -> void:
	_show_page(_browser)
	_seat_panel.visible = true
	_seat_title.text = "%s's table" % lb["host"]
	var need := NetProtocol.i(lb.get("min_rank", RankSystem.UNRANKED))
	_seat_info.text = "%s · %s · %s%s" % [NetProtocol.MODE_NAMES.get(lb["mode"], lb["mode"]),
		NetProtocol.duration_text(NetProtocol.i(lb["minutes"])), "Ranked" if lb["ranked"] else "Casual",
		(" · at least %s" % RankSystem.name_of(need)) if lb["ranked"] and need >= 0 else ""]
	for c in _seat_rows.get_children():
		c.queue_free()
	_is_ready = false
	for i in 3:
		var row := _row(_seat_rows)
		if i < lb["players"].size():
			var p: Dictionary = lb["players"][i]
			var n := _label(row, "%s%s" % [p["name"], "  (host)" if p["name"] == lb["host"] else ""], 22)
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var rank := _rank_item(row, p.get("rank", {}), 38, 18)
			rank.custom_minimum_size = Vector2(190, 0)
			var st := _label(row, "✔ Ready" if p["ready"] else "Waiting", 20)
			st.custom_minimum_size = Vector2(110, 0)
			st.add_theme_color_override("font_color", Color(0.6, 0.95, 0.6) if p["ready"] else MUTED)
			if p["name"] == _my_name:
				_is_ready = p["ready"]
		else:
			_label(row, "Empty seat: waiting for a player…", 20).add_theme_color_override("font_color", Color(0.7, 0.65, 0.58))
	_ready_btn.text = "Not ready" if _is_ready else "I'm ready"


# ------------------------------------------------------------------ how ranks work

const RANKS_TEXT := "Every game mode has its own rank. Play [b]5 ranked matches[/b] in a mode to get it; until then you are Unranked.\n\n" \
	+ "Behind your rank is a hidden skill rating. It goes up when you finish ahead of other players and down when you finish behind them, and more so against stronger players. Luck counts a lot in Zole, so it judges you over many matches, not one.\n\n" \
	+ "Your rank moves at most one step per match: up only after a match that raised your rating, down only after one that lowered it and only once you are clearly below your rank. After 4 weeks without a ranked match your rank is hidden until you play again."


func show_ranks_info() -> void:
	_ranks_info.visible = true


func _build_ranks_info() -> void:
	var d := _dialog(Vector2(980, 0))
	_ranks_info = d[0]
	var v: VBoxContainer = d[1]
	_label(v, "Ranks", 32, HORIZONTAL_ALIGNMENT_CENTER)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.text = RANKS_TEXT
	text.add_theme_font_size_override("normal_font_size", 18)
	text.add_theme_font_size_override("bold_font_size", 18)
	v.add_child(text)
	v.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	for t in RankSystem.NAMES.size():
		var cell := VBoxContainer.new()
		cell.custom_minimum_size = Vector2(150, 0)
		cell.add_theme_constant_override("separation", 2)
		grid.add_child(cell)
		var b := RankBadge.new(58)
		b.set_tier(t)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cell.add_child(b)
		var l := _label(cell, RankSystem.NAMES[t], 16, HORIZONTAL_ALIGNMENT_CENTER)
		l.add_theme_color_override("font_color", RankSystem.color_of(t).lightened(0.2))
	var b := _row(v)
	b.alignment = BoxContainer.ALIGNMENT_CENTER
	_button(b, "Close", func() -> void: _ranks_info.visible = false)


# ------------------------------------------------------------------ backdrop

## Opaque background of the online screens: dark wood with a faint
## Auseklis star, so the game table never shows through.
class Backdrop:
	extends Control

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var top := Color(0.2, 0.12, 0.07)
		var bottom := Color(0.07, 0.04, 0.025)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
			PackedColorArray([top, top.darkened(0.2), bottom, bottom]))
		# fine wood grain
		var y := 0.0
		var i := 0
		while y < size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y + 6.0 * sin(i * 0.7)), Color(0, 0, 0, 0.08 + 0.04 * (i % 3)), 1.0)
			y += 9.0
			i += 1
		# faint emblem
		var c := Vector2(size.x * 0.8, size.y * 0.6)
		var big := minf(size.x, size.y) * 0.42
		draw_arc(c, big, 0, TAU, 96, Color(0.95, 0.76, 0.36, 0.06), 6, true)
		draw_arc(c, big * 0.93, 0, TAU, 96, Color(0.95, 0.76, 0.36, 0.04), 2, true)
		Ornament.draw_auseklis(self, c, big * 0.75, Color(0.95, 0.76, 0.36, 0.06), 10)
		# vignette
		for k in 6:
			var g := 30.0 * k + 15.0
			draw_rect(Rect2(g, g, size.x - 2 * g, size.y - 2 * g), Color(0, 0, 0, 0.05), false, 30.0)
