class_name CardSkin
extends RefCounted
## A card design ("skin"): colours and patterns for faces and backs. A skin
## is sold as a set, but the player picks the face style and the back style
## separately, so sets can be mixed. Add a skin to all(); CardArt renders it.

var id := "classic"
var display_name := "Classic"
# faces
var paper_top := Color(1.0, 0.99, 0.95)
var paper_bottom := Color(0.95, 0.92, 0.84)
var ink_red := Color(0.78, 0.07, 0.1)
var ink_black := Color(0.07, 0.07, 0.1)
var frame := Color(0.55, 0.52, 0.48)
var trump_frame := Color(0.86, 0.62, 0.12)
var panel_tint := Color(0.0, 0.0, 0.0, 0.035)
var gem := Color(0.78, 0.1, 0.16)            # studs at the corners of trump frames
var glow := Color(0.3, 0.85, 1.0)            # edge glow of legal / lifted cards
# backs
var back_style := "lattice"  # lattice | linen | sun | ember
var back_fire := false  # animated fire veins on the back (card_back_fire shader)
var back_fire_color := Color(1.0, 0.42, 0.08)
var back_image := ""  # a painted back (300 x 424 PNG); falls back to the drawn one
var back_top := Color(0.16, 0.2, 0.4)
var back_bottom := Color(0.08, 0.1, 0.22)
var back_frame := Color(0.86, 0.68, 0.3)
var back_pattern := Color(0.86, 0.68, 0.3, 0.22)
var back_emblem := Color(0.95, 0.78, 0.38)


static func all() -> Array:
	var classic := CardSkin.new()

	var ember := CardSkin.new()
	ember.id = "ember"
	ember.display_name = "Ember"
	ember.paper_top = Color(1.0, 0.97, 0.9)
	ember.paper_bottom = Color(0.94, 0.88, 0.76)
	ember.frame = Color(0.3, 0.27, 0.28)
	ember.trump_frame = Color(0.92, 0.62, 0.16)
	ember.gem = Color(1.0, 0.35, 0.08)
	ember.glow = Color(1.0, 0.5, 0.12)
	ember.back_style = "ember"
	ember.back_fire = true
	ember.back_image = "res://assets/cards/ember_back.png"
	ember.back_top = Color(0.1, 0.07, 0.07)
	ember.back_bottom = Color(0.03, 0.02, 0.02)
	ember.back_frame = Color(0.32, 0.28, 0.28)
	ember.back_pattern = Color(0.5, 0.2, 0.08, 0.25)
	ember.back_emblem = Color(1.0, 0.55, 0.15)

	var linen := CardSkin.new()
	linen.id = "linen"
	linen.display_name = "Linen"
	linen.paper_top = Color(0.99, 0.98, 0.96)
	linen.paper_bottom = Color(0.93, 0.92, 0.89)
	linen.back_style = "linen"
	linen.back_top = Color(0.97, 0.95, 0.9)
	linen.back_bottom = Color(0.9, 0.87, 0.8)
	linen.back_frame = Color(0.66, 0.08, 0.12)
	linen.back_pattern = Color(0.7, 0.1, 0.14, 0.9)
	linen.back_emblem = Color(0.66, 0.08, 0.12)
	linen.glow = Color(1.0, 0.3, 0.4)

	var amber := CardSkin.new()
	amber.id = "amber"
	amber.display_name = "Amber"
	amber.paper_top = Color(1.0, 0.97, 0.9)
	amber.paper_bottom = Color(0.96, 0.89, 0.74)
	amber.frame = Color(0.6, 0.42, 0.2)
	amber.trump_frame = Color(0.9, 0.55, 0.08)
	amber.back_style = "sun"
	amber.back_top = Color(0.98, 0.68, 0.18)
	amber.back_bottom = Color(0.62, 0.3, 0.05)
	amber.back_frame = Color(0.3, 0.15, 0.04)
	amber.back_pattern = Color(1.0, 0.92, 0.6, 0.35)
	amber.back_emblem = Color(1.0, 0.94, 0.7)
	amber.glow = Color(1.0, 0.72, 0.2)

	return [ember, classic, linen, amber]


## The face or back style the player chose last (`part`: "face" or "back"),
## kept between sessions and also used online.
static func saved_id(part: String) -> String:
	var cfg := ConfigFile.new()
	if cfg.load(BoardSkin.SETTINGS) != OK:
		return "ember"
	return cfg.get_value("skins", "card_" + part, cfg.get_value("skins", "cards", "ember"))


static func save_id(part: String, skin_id: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(BoardSkin.SETTINGS)
	cfg.set_value("skins", "card_" + part, skin_id)
	cfg.save(BoardSkin.SETTINGS)


static func by_id(skin_id: String) -> CardSkin:
	for s in all():
		if s.id == skin_id:
			return s
	return CardSkin.new()
