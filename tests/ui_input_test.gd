extends SceneTree
## Checks that the online lobby UI does not swallow clicks meant for the game:
## with the lobby screens hidden, a simulated click on a HUD bid button must
## reach it. Run: godot --headless --path . -s res://tests/ui_input_test.gd

var _fails := 0
var _checks := 0
var _bid := -1


func check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("  FAIL: " + msg)


func _initialize() -> void:
	_run()


func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		root.push_input(e, true)  # position in canvas coordinates (headless windows are tiny and scaled)


func _run() -> void:
	print("== Zole UI input test ==")
	var hud := Hud.new()
	root.add_child(hud)
	var ui := LobbyUi.new()
	if not OS.get_cmdline_user_args().has("--no-lobby"):
		root.add_child(ui)
	hud.bid_chosen.connect(func(b: int) -> void: _bid = b)
	await process_frame
	if ui.is_inside_tree():
		ui.show_browser()
		await process_frame
		ui.hide_all()  # what happens when a match starts
	hud.show_bids([ZoleDeal.Bid.TAKE, ZoleDeal.Bid.PASS], "test")
	for i in 3:
		await process_frame
	check(hud._bid_buttons.get_child(1).text == "Pass", "bids in order: Pass at the bottom")
	var btn: Button = hud._bid_buttons.get_child(0)
	check(btn.is_visible_in_tree(), "bid button is visible")
	if OS.get_cmdline_user_args().has("--debug"):
		print("root size ", root.size, " visible rect ", root.get_visible_rect(), " button ", btn.get_global_rect())
	_click(btn.get_global_rect().get_center())
	await process_frame
	check(_bid == ZoleDeal.Bid.TAKE, "a click on 'Take' reaches the HUD (got %d)" % _bid)
	print("== %d checks, %d failures ==" % [_checks, _fails])
	quit(1 if _fails > 0 else 0)
