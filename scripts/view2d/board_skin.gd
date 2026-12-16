class_name BoardSkin
extends RefCounted
## A table design ("skin"): colours for the floor, frame, metal trim,
## playing field, gems and emblem. Add new skins in all(). A skin with a
## `scene` replaces the drawn table with an animated board ("winter": WinterBoard, "midsummer": MidsummerBoard).

const SETTINGS := "user://settings.cfg"
const DEFAULT_ID := "winter"

var id := "tavern"
var display_name := "Tavern"
var floor_tint := Color(0.3, 0.17, 0.09)
var stone := Color(0.58, 0.53, 0.47)
var wood := Color(0.46, 0.24, 0.12)
var metal := Color(0.84, 0.64, 0.28)
var field := Color(0.8, 0.6, 0.38)
var field_edge := Color(0.12, 0.05, 0.0, 0.55)
var stitch := Color(0.98, 0.88, 0.62, 0.45)
var ring := Color(0.92, 0.72, 0.35, 0.55)
var ring_fill := Color(0.25, 0.12, 0.04, 0.16)
var emblem := Color(0.95, 0.78, 0.4, 0.22)
var emblem_style := "auseklis"  # auseklis | sun | oak
var corner_gem := Color(0.1, 0.55, 0.5)
var side_gem := Color(0.7, 0.1, 0.12)
var scene := ""


static func all() -> Array:
	var tavern := BoardSkin.new()

	var midsummer := BoardSkin.new()
	midsummer.id = "midsummer"
	midsummer.display_name = "Midsummer"
	midsummer.floor_tint = Color(0.22, 0.16, 0.08)
	midsummer.stone = Color(0.5, 0.52, 0.42)
	midsummer.wood = Color(0.36, 0.22, 0.1)
	midsummer.metal = Color(0.86, 0.72, 0.3)
	midsummer.field = Color(0.38, 0.6, 0.3)
	midsummer.field_edge = Color(0.02, 0.1, 0.02, 0.6)
	midsummer.stitch = Color(0.95, 0.92, 0.6, 0.4)
	midsummer.ring = Color(1.0, 0.88, 0.45, 0.6)
	midsummer.ring_fill = Color(0.05, 0.15, 0.03, 0.2)
	midsummer.emblem = Color(1.0, 0.9, 0.5, 0.3)
	midsummer.emblem_style = "oak"
	midsummer.corner_gem = Color(0.95, 0.75, 0.15)
	midsummer.side_gem = Color(0.85, 0.25, 0.4)
	midsummer.scene = "midsummer"

	var winter := BoardSkin.new()
	winter.id = "winter"
	winter.display_name = "Winter"
	winter.floor_tint = Color(0.16, 0.16, 0.2)
	winter.stone = Color(0.5, 0.56, 0.66)
	winter.wood = Color(0.26, 0.2, 0.2)
	winter.metal = Color(0.78, 0.82, 0.88)
	winter.field = Color(0.3, 0.42, 0.6)
	winter.field_edge = Color(0.0, 0.02, 0.1, 0.6)
	winter.stitch = Color(0.9, 0.95, 1.0, 0.4)
	winter.ring = Color(0.85, 0.92, 1.0, 0.55)
	winter.ring_fill = Color(0.0, 0.05, 0.15, 0.2)
	winter.emblem = Color(0.9, 0.96, 1.0, 0.25)
	winter.emblem_style = "sun"
	winter.corner_gem = Color(0.4, 0.7, 1.0)
	winter.side_gem = Color(0.7, 0.85, 1.0)
	winter.scene = "winter"

	return [tavern, midsummer, winter]


## The table the player chose last (kept between sessions, also used online).
static func saved_id() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) != OK:
		return DEFAULT_ID
	return cfg.get_value("skins", "board", DEFAULT_ID)


static func save_id(skin_id: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("skins", "board", skin_id)
	cfg.save(SETTINGS)


static func by_id(skin_id: String) -> BoardSkin:
	for s in all():
		if s.id == skin_id:
			return s
	return BoardSkin.new()
