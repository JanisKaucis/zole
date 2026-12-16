class_name Hud
extends CanvasLayer
## 2D overlay: main menu, scoreboard, bidding buttons, discard prompt, results, rules.

signal start_requested(settings: Dictionary)
signal bid_chosen(bid: int)
signal discard_confirmed
signal next_pressed
signal skins_changed(card_face: String, card_back: String, board_skin: String)
signal avatar_changed(kind: String)
signal leave_requested
signal throw_in_requested   # the declarer pressed "Throw in" (no second question)
signal online_requested    # main menu: go to the online lobby
signal back_pressed         # "I'm back" after a timeout

const RULES_TEXT := """[b]ZOLE — how to play[/b]

[b]Cards.[/b] 3 players, 26 cards. There are 14 trumps (gold border), from highest to lowest:
Q♣ Q♠ Q♥ Q♦ · J♣ J♠ J♥ J♦ · A♦ 10♦ K♦ 9♦ 8♦ 7♦.
The plain suits ♣ ♠ ♥ rank A, 10, K, 9.
Card points: Ace 11, Ten 10, King 4, Queen 3, Jack 2. There are 120 points in the deck.

[b]Play.[/b] You must follow the suit that was led (all trumps count as one suit). If you can't, play any card. The highest trump wins the trick, otherwise the highest card of the led suit.

[b]Bidding.[/b] Starting left of the dealer, each player in turn may:
• [b]Take[/b] — become the [i]Big One[/i]: pick up the 2 talon cards, bury 2 cards, and play alone against the other two, the [i]Underdogs[/i]. You need 61+ points. Buried cards count for you.
• [b]Lone Wolf[/b] — play alone without the talon (its points go to your opponents). Bigger stakes.
• [b]Ghost[/b] — play alone and take no tricks at all. Stay invisible!
• [b]Pass[/b] — let the next player decide.

[b]If everyone passes[/b], depending on the variant:
• [i]Hot Potato[/i] — everyone plays alone, and whoever takes the most tricks loses.
• [i]Jackpot[/i] — a jackpot is written down, and the next winning soloist collects it.

[b]All-In mode.[/b] Nobody may take the talon: you can only go Lone Wolf, Ghost, or pass. If everyone passes, Hot Potato is played and the loser pays each other player 1 point for every trick they took.

[b]Bonuses.[/b] Making 91+ points ([i]Midsummer[/i]) or taking all tricks scores extra; so does the defenders holding the soloist to 30 or fewer points.

[b]Throwing in.[/b] Playing as the Big One or Lone Wolf, you can stop at any time on your turn ("Throw in"), e.g. once you have counted enough points. All remaining tricks and their points go to the defenders, and the deal is scored at once."""

var _root: Control
var _menu: Control
var _status: Label
var _score_box: VBoxContainer
var _bid_layer: Control
var _bid_buttons: BoxContainer
var _bid_prompt: Label
var _discard_layer: Control
var _discard_btn: Button
var _result_layer: Control
var _result_title: Label
var _result_body: RichTextLabel
var _rules_layer: Control
var _all_pass_opt: OptionButton
var _level_opt: OptionButton
var _timer_check: CheckButton
var _face_opt: OptionButton
var _back_opt: OptionButton
var _board_skin_opt: OptionButton
var _head_opts: Array[OptionButton] = []
var _aura_opts: Array[OptionButton] = []
var _info: Label
var _result_btn: Button
var _leave_btn: Button
var _throw_btn: Button
var _away_layer: Control
var _score_panel: PanelContainer
var _discard_text: Label
## The table layout shared by online play and the tutorial: bids in a
## column, scoreboard bottom right, hints in the status line, not in panels.
var compact := false
## Online: no explanatory texts at all (only important status messages).
var quiet := false
var _settings_layer: Control
var _set_face_opt: OptionButton
var _set_back_opt: OptionButton
var _set_board_opt: OptionButton


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = make_theme()
	add_child(_root)
	_build_status()
	_build_scores()
	_build_bid()
	_build_discard()
	_build_result()
	_build_menu()
	_build_rules()
	_build_settings()
	_build_corner_buttons()
	_build_throw_in()
	_build_away()


# ------------------------------------------------------------------ theme

static func make_theme() -> Theme:
	var t := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "DejaVu Sans", "Arial"])
	t.default_font = font
	t.default_font_size = 20
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.1, 0.075, 0.055, 0.9)
	panel.set_corner_radius_all(14)
	panel.set_content_margin_all(18)
	panel.border_color = Color(0.85, 0.66, 0.32, 0.55)
	panel.set_border_width_all(2)
	panel.shadow_color = Color(0, 0, 0, 0.35)
	panel.shadow_size = 8
	t.set_stylebox("panel", "PanelContainer", panel)
	for type in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, _btn_style(Color(0.84, 0.62, 0.29)))
		t.set_stylebox("hover", type, _btn_style(Color(0.93, 0.73, 0.38)))
		t.set_stylebox("pressed", type, _btn_style(Color(0.7, 0.5, 0.22)))
		t.set_stylebox("disabled", type, _btn_style(Color(0.38, 0.34, 0.3)))
		t.set_stylebox("focus", type, StyleBoxEmpty.new())
		t.set_color("font_color", type, Color(0.13, 0.08, 0.04))
		t.set_color("font_hover_color", type, Color(0.13, 0.08, 0.04))
		t.set_color("font_pressed_color", type, Color(0.13, 0.08, 0.04))
		t.set_color("font_focus_color", type, Color(0.13, 0.08, 0.04))
		t.set_color("font_disabled_color", type, Color(0.6, 0.56, 0.5))
	t.set_color("font_color", "Label", Color(0.97, 0.93, 0.86))
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		t.set_stylebox(st, "CheckBox", StyleBoxEmpty.new())
	t.set_color("font_color", "CheckBox", Color(0.97, 0.93, 0.86))
	t.set_color("font_hover_pressed_color", "CheckBox", Color(1, 0.9, 0.7))
	t.set_color("font_hover_color", "CheckBox", Color(1, 0.9, 0.7))
	t.set_color("font_pressed_color", "CheckBox", Color(0.97, 0.93, 0.86))
	t.set_color("default_color", "RichTextLabel", Color(0.97, 0.93, 0.86))
	return t


static func _btn_style(c: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(10)
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


# ------------------------------------------------------------------ layout helpers

func _layer(top: float = 0.0, bottom: float = 0.0) -> CenterContainer:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_top = top
	c.offset_bottom = bottom
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(c)
	return c


func _panel(parent: Control) -> VBoxContainer:
	var p := PanelContainer.new()
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	return v


func _label(parent: Control, text: String, size: int = 20, align: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = align
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


# ------------------------------------------------------------------ widgets

func _build_status() -> void:
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 18
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(top)
	_status = Label.new()
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(0.08, 0.05, 0.03, 0.72)
	pill.set_corner_radius_all(18)
	pill.content_margin_left = 22
	pill.content_margin_right = 22
	pill.content_margin_top = 4
	pill.content_margin_bottom = 6
	_status.add_theme_stylebox_override("normal", pill)
	_status.add_theme_font_size_override("font_size", 26)
	_status.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_status.add_theme_constant_override("outline_size", 8)
	top.add_child(_status)
	_info = Label.new()
	_info.position = Vector2(24, 14)
	_info.add_theme_font_size_override("font_size", 18)
	_info.add_theme_color_override("font_color", Color(1, 0.88, 0.62))
	_info.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_info.add_theme_constant_override("outline_size", 6)
	# a dark pill, so it stays readable on light tables (snow)
	var info_bg := StyleBoxFlat.new()
	info_bg.bg_color = Color(0.04, 0.06, 0.12, 0.55)
	info_bg.set_corner_radius_all(14)
	info_bg.content_margin_left = 12
	info_bg.content_margin_right = 12
	info_bg.content_margin_top = 3
	info_bg.content_margin_bottom = 3
	_info.add_theme_stylebox_override("normal", info_bg)
	_info.visible = false
	_root.add_child(_info)


func _build_scores() -> void:
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	p.offset_left = 18
	p.offset_bottom = -18
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(p)
	_score_panel = p
	_score_box = VBoxContainer.new()
	_score_box.add_theme_constant_override("separation", 4)
	p.add_child(_score_box)
	p.visible = false


func _build_bid() -> void:
	_bid_layer = _layer(260, -230)
	var v := _panel(_bid_layer)
	_bid_prompt = _label(v, "Your call")
	_bid_buttons = BoxContainer.new()
	_bid_buttons.add_theme_constant_override("separation", 14)
	_bid_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_bid_buttons)
	_bid_layer.visible = false


func _build_discard() -> void:
	_discard_layer = _layer(260, -230)
	var v := _panel(_discard_layer)
	_discard_text = _label(v, "Choose 2 cards to bury.\nBuried card points count for you.")
	_discard_btn = _button(v, "Bury", func() -> void: discard_confirmed.emit())
	_discard_layer.visible = false


func _build_result() -> void:
	_result_layer = _layer()
	var v := _panel(_result_layer)
	v.custom_minimum_size = Vector2(520, 0)
	_result_title = _label(v, "", 30)
	_result_body = RichTextLabel.new()
	_result_body.bbcode_enabled = true
	_result_body.fit_content = true
	_result_body.scroll_active = false
	_result_body.custom_minimum_size = Vector2(500, 0)
	v.add_child(_result_body)
	_result_btn = _button(v, "Next deal", func() -> void:
		_result_layer.visible = false
		next_pressed.emit())
	_result_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_result_layer.visible = false


func _build_menu() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	_menu = dim
	var v := _panel(center)
	v.custom_minimum_size = Vector2(460, 0)
	_label(v, "ZOLE", 64)
	_label(v, "The Latvian card game", 22)
	v.add_child(HSeparator.new())

	_label(v, "Game mode:", 20, HORIZONTAL_ALIGNMENT_LEFT)
	_all_pass_opt = OptionButton.new()
	_all_pass_opt.add_item("Hot Potato — if all pass, the most tricks loses", ZoleRules.Mode.TABLE)
	_all_pass_opt.add_item("Jackpot — if all pass, a jackpot is written", ZoleRules.Mode.PULE)
	_all_pass_opt.add_item("All-In — no talon: Lone Wolf, Ghost or Hot Potato", ZoleRules.Mode.GM)
	v.add_child(_all_pass_opt)

	_label(v, "Opponents:", 20, HORIZONTAL_ALIGNMENT_LEFT)
	_level_opt = OptionButton.new()
	_level_opt.add_item("Beginners", ZoleBot.Level.EASY)
	_level_opt.add_item("Experienced", ZoleBot.Level.NORMAL)
	_level_opt.add_item("Masters", ZoleBot.Level.HARD)
	_level_opt.select(1)
	v.add_child(_level_opt)

	_timer_check = CheckButton.new()
	_timer_check.text = "Turn timer"
	_timer_check.tooltip_text = "5-10 s to think, then a warning and 10-45 s more. Quick players earn more time."
	_timer_check.button_pressed = true
	v.add_child(_timer_check)

	var skins := GridContainer.new()
	skins.columns = 2
	skins.add_theme_constant_override("h_separation", 12)
	v.add_child(skins)
	var opts := _skin_rows(skins)
	_face_opt = opts[0]
	_back_opt = opts[1]
	_board_skin_opt = opts[2]
	for o in opts.slice(0, 3):
		o.item_selected.connect(func(_i: int) -> void: _pick_skins(_opt_id(_face_opt), _opt_id(_back_opt), _opt_id(_board_skin_opt)))
	_avatar_rows(opts[3], opts[4])

	v.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	_button(row, "How to play", func() -> void: _rules_layer.visible = true)
	var tut := _button(row, "Tutorial vs bots", _on_start_pressed)
	tut.tooltip_text = "Learn and practise against computer opponents"
	var online := _button(row, "Play online", func() -> void: online_requested.emit())
	online.tooltip_text = "Rated games against real players"
	_menu.visible = false


func _build_rules() -> void:
	_rules_layer = _layer()
	var v := _panel(_rules_layer)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.text = RULES_TEXT
	text.custom_minimum_size = Vector2(760, 560)
	text.add_theme_font_size_override("normal_font_size", 18)
	text.add_theme_font_size_override("bold_font_size", 18)
	text.add_theme_font_size_override("italics_font_size", 18)
	v.add_child(text)
	var b := _button(v, "Close", func() -> void: _rules_layer.visible = false)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_rules_layer.visible = false


## In-game settings: change the cards and the table at any time.
func _build_settings() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	_settings_layer = dim
	var v := _panel(center)
	v.custom_minimum_size = Vector2(440, 0)
	_label(v, "Settings", 30)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	v.add_child(grid)
	var opts := _skin_rows(grid)
	_set_face_opt = opts[0]
	_set_back_opt = opts[1]
	_set_board_opt = opts[2]
	for o in opts.slice(0, 3):
		o.item_selected.connect(func(_i: int) -> void: _pick_skins(_opt_id(_set_face_opt), _opt_id(_set_back_opt), _opt_id(_set_board_opt)))
	_avatar_rows(opts[3], opts[4])
	var b := _button(v, "Close", func() -> void: _settings_layer.visible = false)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_settings_layer.visible = false


## "Card faces", "Card backs", "Table", "Avatar" and "Aura" rows in a 2-column
## grid; returns the five options.
func _skin_rows(grid: GridContainer) -> Array:
	var avatar := Avatar3D.saved()
	var rows := [["Card faces:", CardSkin.all(), CardSkin.saved_id("face")],
		["Card backs:", CardSkin.all(), CardSkin.saved_id("back")],
		["Table:", BoardSkin.all(), BoardSkin.saved_id()],
		["Avatar:", Avatar3D.head_options(), avatar[0]],
		["Aura:", Avatar3D.aura_options(), avatar[1]]]
	var opts := []
	for r in rows:
		_label(grid, r[0], 20, HORIZONTAL_ALIGNMENT_LEFT)
		var o := _skin_option(r[1], r[2])
		grid.add_child(o)
		opts.append(o)
	return opts


func _skin_option(list: Array, selected_id: String) -> OptionButton:
	var o := OptionButton.new()
	for s in list:
		var id: String = s["id"] if s is Dictionary else s.id
		o.add_item(s["display_name"] if s is Dictionary else s.display_name)
		o.set_item_metadata(o.item_count - 1, id)
		if id == selected_id:
			o.select(o.item_count - 1)
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.custom_minimum_size = Vector2(200, 0)
	return o


static func _opt_id(o: OptionButton) -> String:
	return o.get_item_metadata(o.selected)


static func _select_id(o: OptionButton, id: String) -> void:
	for i in o.item_count:
		if o.get_item_metadata(i) == id:
			o.select(i)


## Keeps the menu and the settings panel in step, then applies the skins.
func _pick_skins(face_id: String, back_id: String, board_id: String) -> void:
	for o in [_face_opt, _set_face_opt]:
		_select_id(o, face_id)
	for o in [_back_opt, _set_back_opt]:
		_select_id(o, back_id)
	for o in [_board_skin_opt, _set_board_opt]:
		_select_id(o, board_id)
	skins_changed.emit(face_id, back_id, board_id)


func _avatar_rows(head_opt: OptionButton, aura_opt: OptionButton) -> void:
	_head_opts.append(head_opt)
	_aura_opts.append(aura_opt)
	var pick := func(_i: int) -> void: _pick_avatar(_opt_id(head_opt), _opt_id(aura_opt))
	head_opt.item_selected.connect(pick)
	aura_opt.item_selected.connect(pick)
	aura_opt.disabled = _opt_id(head_opt) == Avatar3D.CLASSIC


## Keeps both avatar pickers in step, saves the choice and reports the new kind.
func _pick_avatar(head_id: String, aura_id: String) -> void:
	for o in _head_opts:
		_select_id(o, head_id)
	for o in _aura_opts:
		_select_id(o, aura_id)
		o.disabled = head_id == Avatar3D.CLASSIC
	Avatar3D.save(head_id, aura_id)
	avatar_changed.emit(Avatar3D.kind_of(head_id, aura_id))


func show_settings() -> void:
	_settings_layer.visible = true


func _build_corner_buttons() -> void:
	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	box.offset_left = -80
	box.offset_top = 18
	box.offset_right = -18
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)
	box.add_theme_constant_override("separation", 10)
	_leave_btn = _button(box, "Leave table", func() -> void: leave_requested.emit())
	_leave_btn.visible = false
	var gear := _button(box, "Settings", show_settings)
	gear.tooltip_text = "Change the cards and the table"
	_button(box, "?", func() -> void: _rules_layer.visible = true)


## "Throw in" button at the bottom right: one click, no confirmation.
func _build_throw_in() -> void:
	_throw_btn = Button.new()
	_throw_btn.text = "Throw in"
	_throw_btn.tooltip_text = "Stop playing: the remaining tricks go to the defenders"
	_throw_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_throw_btn.offset_left = -230
	_throw_btn.offset_top = -86
	_throw_btn.offset_right = -40
	_throw_btn.offset_bottom = -34
	_throw_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_throw_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_throw_btn.add_theme_font_size_override("font_size", 22)
	_throw_btn.pressed.connect(func() -> void: throw_in_requested.emit())
	_throw_btn.visible = false
	_root.add_child(_throw_btn)


## The table layout (online and tutorial): the bid choices in a column, the
## scoreboard in the bottom right corner (the throw-in button above it), and
## hints in the status line instead of inside the panels.
func set_compact(on: bool) -> void:
	compact = on
	_bid_buttons.vertical = on
	_bid_buttons.add_theme_constant_override("separation", 10 if on else 14)
	_bid_prompt.visible = not on
	_discard_text.visible = not on
	if on:
		_score_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_score_panel.offset_left = 0
		_score_panel.offset_right = -18
		_score_panel.offset_bottom = -18
		_score_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_throw_btn.offset_top = -300
		_throw_btn.offset_bottom = -248
		_throw_btn.offset_right = -18


## Online: hide explanatory texts (hints, the bid question).
func set_quiet(on: bool) -> void:
	quiet = on


func set_throw_in_available(on: bool) -> void:
	_throw_btn.visible = on


## The panel shown while a bot plays for the timed-out player.
func _build_away() -> void:
	# left side of the table, above the player's portrait (offsets from the
	# screen centre, so it stays put when the window is wider)
	_away_layer = Control.new()
	_away_layer.set_anchors_preset(Control.PRESET_CENTER)
	_away_layer.offset_left = -665
	_away_layer.offset_top = -55
	_away_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_away_layer)
	var v := _panel(_away_layer)
	_label(v, "You ran out of time.
A bot is playing for you.", 20)
	var b := _button(v, "I'm back", func() -> void: back_pressed.emit())
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 26)
	_away_layer.visible = false


func show_away(on: bool) -> void:
	_away_layer.visible = on


func _on_start_pressed() -> void:
	_menu.visible = false
	start_requested.emit({
		"mode": _all_pass_opt.get_selected_id(),
		"small_zole": true,
		"level": _level_opt.get_selected_id(),
		"turn_timer": _timer_check.button_pressed,
		"card_face": _opt_id(_face_opt),
		"card_back": _opt_id(_back_opt),
		"board_skin": board_skin_id(),
	})


func board_skin_id() -> String:
	return _board_skin_opt.get_item_metadata(_board_skin_opt.selected)


## Small text in the top-left corner (deal number, pools).
func set_info(text: String) -> void:
	_info.text = text
	_info.visible = text != ""


# ------------------------------------------------------------------ public API

func show_menu() -> void:
	_menu.visible = true


## Status line over the table. On the online table only `important` messages
## (connection trouble, errors) are shown.
func set_status(text: String, important: bool = false) -> void:
	if quiet and not important:
		text = ""
	_status.text = text
	_status.visible = text != ""


func update_scores(names: Array, scores: Array, dealer: int, personal: Array, collective: int, deal_no: int, show_pules: bool) -> void:
	_score_box.get_parent().visible = true
	for c in _score_box.get_children():
		c.queue_free()
	_label(_score_box, "Deal %d" % (deal_no + 1), 18, HORIZONTAL_ALIGNMENT_LEFT).modulate = Color(1, 0.85, 0.6)
	for s in 3:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_score_box.add_child(row)
		var n := _label(row, names[s] + ("  (dealer)" if s == dealer else ""), 20, HORIZONTAL_ALIGNMENT_LEFT)
		n.custom_minimum_size = Vector2(190, 0)
		var sc := _label(row, ("%+d" % scores[s]) if scores[s] != 0 else "0", 20, HORIZONTAL_ALIGNMENT_RIGHT)
		sc.custom_minimum_size = Vector2(50, 0)
		if show_pules and personal[s] > 0:
			_label(row, "●".repeat(personal[s]), 18).modulate = Color(1, 0.4, 0.35)
	if show_pules:
		_label(_score_box, "Common jackpots: %d" % collective, 18, HORIZONTAL_ALIGNMENT_LEFT).modulate = Color(0.8, 0.9, 1.0)


func show_bids(bids: Array, prompt: String) -> void:
	for c in _bid_buttons.get_children():
		c.queue_free()
	var names := {
		ZoleDeal.Bid.TAKE: "Take (Big One)",
		ZoleDeal.Bid.ZOLE: "Lone Wolf",
		ZoleDeal.Bid.SMALL_ZOLE: "Ghost",
		ZoleDeal.Bid.PASS: "Pass",
	}
	# top to bottom: Ghost, Lone Wolf, Take (Big One), and Pass at the bottom
	var sorted := []
	for b in [ZoleDeal.Bid.SMALL_ZOLE, ZoleDeal.Bid.ZOLE, ZoleDeal.Bid.TAKE, ZoleDeal.Bid.PASS]:
		if b in bids:
			sorted.append(b)
	for b in sorted:
		var bid: int = b
		var btn := _button(_bid_buttons, names[bid], func() -> void:
			_bid_layer.visible = false
			bid_chosen.emit(bid))
		if compact:
			btn.custom_minimum_size = Vector2(240, 0)
			btn.add_theme_font_size_override("font_size", 22)
	_bid_prompt.text = prompt
	if compact:
		set_status(prompt)
	_bid_layer.visible = true


func hide_bids() -> void:
	_bid_layer.visible = false


func show_discard(on: bool) -> void:
	_discard_layer.visible = on
	_discard_btn.disabled = true
	if on and compact:
		set_status(_discard_text.text.replace("
", " "))


func set_discard_ready(ready: bool) -> void:
	_discard_btn.disabled = not ready


func show_result(title: String, body: String, button_text: String = "Next deal") -> void:
	_result_title.text = title
	_result_body.text = body
	_result_btn.text = button_text
	_result_layer.visible = true


func set_result_button_text(text: String) -> void:
	_result_btn.text = text


func hide_result() -> void:
	_result_layer.visible = false


## Shows the "Leave table" button (casual games can be left at any time).
func set_leave_available(on: bool) -> void:
	_leave_btn.visible = on
	_leave_btn.disabled = false
	_leave_btn.text = "Leave table"


## The player asked to leave: the current deal is finished first.
func set_leave_pending() -> void:
	_leave_btn.disabled = true
	_leave_btn.text = "Leaving after this deal…"
	if _result_layer.visible:
		_result_btn.text = "Back to lobby"
