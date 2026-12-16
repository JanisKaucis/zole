class_name ZoleRules
extends RefCounted
## Game variant settings and the score table.
## All stakes are "per opponent": +1 means each of the two opponents
## pays 1 point (+2 in total for the declarer).
## Values follow pagat.com (Anthony Smith / Lasker); change them here
## to match house rules.

## Game modes offered to players:
##   TABLE - Galdiņš: all bids allowed; when everyone passes a table game is played.
##   PULE  - Pules: all bids allowed; when everyone passes a common pool is written.
##   GM    - Zole, small zole or table: nobody may take the talon as Lielais; when
##           everyone passes a table game is played where the loser pays each
##           other player one point per trick the loser took.
enum Mode { TABLE, PULE, GM }
enum AllPass { TABLE, PULE }

var mode: int = Mode.TABLE
## What happens when everyone passes: table game or pool.
var all_pass: int = AllPass.TABLE
## Whether small zole (mazā zole: take no tricks) is allowed.
var allow_small_zole := true
## Whether a player may take the talon and play as Lielais (not in GM).
var allow_take := true
## Table game payment: false = the loser pays `table_loss` to each other player;
## true = the loser pays each other player 1 per trick the loser took (GM).
var table_per_trick := false

# Lielais (with talon) wins: [61-90, 91+ (schneider), all tricks]
var lielais_win := [1, 2, 3]
# Lielais loses: [31-60, 30 or less (schneider), no tricks]
var lielais_lose := [2, 3, 4]
# Zole (solo without talon; talon points go to the opponents)
var zole_win := [4, 5, 6]
var zole_lose := [5, 6, 7]
# Small zole (mazā zole)
var small_zole_win := 6
var small_zole_lose := 7
# Table game (galdiņš): the loser pays each other player
var table_loss := 2
# Pools (pules)
var pule_collective_bonus := 1  # when a common pool is won, each opponent pays
var pule_personal_value := 3    # when a personal pool is won, its owner pays


static func create(p_mode: int, p_small_zole: bool = true) -> ZoleRules:
	var r := ZoleRules.new()
	r.mode = p_mode
	r.all_pass = AllPass.PULE if p_mode == Mode.PULE else AllPass.TABLE
	r.allow_small_zole = p_small_zole
	r.allow_take = p_mode != Mode.GM
	r.table_per_trick = p_mode == Mode.GM
	return r


static func mode_name(p_mode: int) -> String:
	match p_mode:
		Mode.PULE:
			return "Jackpot"
		Mode.GM:
			return "All-In"
	return "Hot Potato"
