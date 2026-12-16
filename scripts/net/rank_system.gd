class_name RankSystem
extends RefCounted
## Visible ranks (Wood I … Legend) on top of the hidden Glicko-2 skill rating.
## Everything here is pure functions; the server keeps the state (PlayerStore).
## The reasoning behind every number is in docs/ranks.md.

const UNRANKED := -1
const PLACEMENT_MATCHES := 5     # ranked matches in a mode before its rank is shown
const PLACEMENT_CAP := 11        # the highest rank placement can give (Gold III)
const DEMOTE_BUFFER := 1.0       # demoted only once a full rank width below the floor
const INACTIVE_DAYS := 28        # rank hidden after this long without a ranked match
const IDLE_GRACE_DAYS := 7       # idle days before the rating's uncertainty grows again
const MIN_CALIBRATION := 200     # placed players needed to set rank floors from real data
const DEFAULT_MEAN := 1500.0
const DEFAULT_SPREAD := 150.0    # assumed rating spread until there is real data
const DAY := 86400

const NAMES := [
	"Wood I", "Wood II", "Wood III",
	"Copper I", "Copper II", "Copper III",
	"Silver I", "Silver II", "Silver III",
	"Gold I", "Gold II", "Gold III",
	"Amber I", "Amber II", "Amber III",
	"Master", "Grandmaster", "Legend",
]
## Target share of placed players in each rank, in percent (sums to 100):
## a bell shape, most players in Silver and Gold, the top three ranks rare.
const SHARE := [3.0, 4.0, 5.0, 6.0, 7.0, 7.0, 8.0, 8.0, 8.0, 8.0, 7.0, 7.0, 6.0, 5.0, 4.0, 4.0, 2.25, 0.75]
const GROUP_NAMES := ["Wood", "Copper", "Silver", "Gold", "Amber", "Master", "Grandmaster", "Legend"]
const GROUP_COLORS := [
	Color(0.62, 0.42, 0.24), Color(0.85, 0.5, 0.3), Color(0.78, 0.82, 0.88), Color(0.98, 0.8, 0.32),
	Color(1.0, 0.58, 0.12), Color(0.32, 0.85, 0.7), Color(0.7, 0.52, 1.0), Color(1.0, 0.36, 0.3),
]
const UNRANKED_COLOR := Color(0.6, 0.58, 0.55)


# ------------------------------------------------------------------ rank floors

## Rank floors (the rating where each rank starts) if ratings were normally
## distributed: the SHARE percentiles of N(mean, spread).
static func floors_from_normal(mean: float = DEFAULT_MEAN, spread: float = DEFAULT_SPREAD) -> Array:
	var out := [-1.0e9]
	var cum := 0.0
	for i in range(1, NAMES.size()):
		cum += SHARE[i - 1] / 100.0
		out.append(mean + spread * _inv_norm(cum))
	return out


## Rank floors from the ratings of real placed players, so each rank holds
## its SHARE of them. Too few players: the normal-distribution guess.
static func calibrate(values: Array) -> Array:
	if values.size() < MIN_CALIBRATION:
		return floors_from_normal()
	var v := values.duplicate()
	v.sort()
	var out := [-1.0e9]
	var cum := 0.0
	for i in range(1, NAMES.size()):
		cum += SHARE[i - 1] / 100.0
		out.append(float(v[clampi(int(cum * v.size()), 0, v.size() - 1)]))
	for i in range(2, out.size()):
		out[i] = maxf(out[i], out[i - 1] + 1.0)  # strictly increasing
	return out


## The highest rank whose floor `value` reaches.
static func tier_of(value: float, floors: Array) -> int:
	var t := 0
	for i in floors.size():
		if value >= floors[i]:
			t = i
	return t


# ------------------------------------------------------------------ moving between ranks

## The first rank, given after the last placement match, never above
## PLACEMENT_CAP. Five matches say little, and a Glicko-2 rating starts with a
## very wide prior (RD 350), so early ratings scatter far wider than players
## really differ. The estimate is shrunk toward the population average by how
## unsure it still is (Bayes with a normal prior from the rank floors):
## est = mean + (r - mean) * spread² / (spread² + RD²).
static func placement_tier(rt: Dictionary, floors: Array) -> int:
	var pop := population(floors)
	var s2: float = pop[1] * pop[1]
	var rd := float(rt["rd"])
	var est: float = pop[0] + (float(rt["r"]) - pop[0]) * s2 / (s2 + rd * rd)
	return mini(tier_of(est, floors), PLACEMENT_CAP)


## [mean, spread] of placed ratings implied by the floors: where Silver I and
## Amber I start, read as percentiles of a normal distribution.
static func population(floors: Array) -> Array:
	var z_lo := _inv_norm(_cum_share(6))
	var z_hi := _inv_norm(_cum_share(12))
	var spread: float = maxf(1.0, (floors[12] - floors[6]) / (z_hi - z_lo))
	return [floors[6] - z_lo * spread, spread]


## Share of players below rank `tier`, 0..1.
static func _cum_share(tier: int) -> float:
	var cum := 0.0
	for i in tier:
		cum += SHARE[i] / 100.0
	return cum


## The rank after one ranked match. `tier` is the rank before it; `before` and
## `after` are the Glicko-2 ratings around the match (after["n"] counts it).
## At most one step per match: up only after a match that raised the rating
## and only to a rank whose floor it reached; down only after a match that
## lowered it, and only once it is clearly below the floor (DEMOTE_BUFFER).
static func next_tier(tier: int, before: Dictionary, after: Dictionary, floors: Array,
		buffer: float = DEMOTE_BUFFER) -> int:
	if int(after["n"]) < PLACEMENT_MATCHES:
		return UNRANKED
	if tier == UNRANKED:
		return placement_tier(after, floors)
	var r0 := float(before["r"])
	var r1 := float(after["r"])
	if r1 > r0 and tier < floors.size() - 1 and r1 >= floors[tier + 1]:
		return tier + 1
	if r1 < r0 and tier > 0:
		var width: float = floors[tier] - floors[tier - 1] if tier >= 2 else floors[2] - floors[1]
		if r1 < floors[tier] - buffer * width:
			return tier - 1
	return tier


## Glicko-2 for time away: each idle day past the grace period counts as a
## rating period without games, so the rating's uncertainty (RD) grows and the
## next results move it more.
static func with_idle_uncertainty(rt: Dictionary, now: int) -> Dictionary:
	var out := rt.duplicate()
	var last := int(rt.get("last", 0))
	if last <= 0:
		return out
	var days := int((now - last) / DAY) - IDLE_GRACE_DAYS
	if days > 0:
		var s := float(rt["vol"]) * Glicko2.SCALE
		out["rd"] = minf(Glicko2.START_RD, sqrt(pow(float(rt["rd"]), 2) + s * s * days))
	return out


# ------------------------------------------------------------------ what players see

## Public view of one mode's rank (the rating itself stays on the server).
static func view(rt: Dictionary, now: int) -> Dictionary:
	var last := int(rt.get("last", 0))
	return {"tier": int(rt.get("tier", UNRANKED)), "n": int(rt.get("n", 0)),
		"inactive": last > 0 and now - last > INACTIVE_DAYS * DAY}


static func name_of(tier: int) -> String:
	return "Unranked" if tier < 0 else NAMES[tier]


static func text(v: Dictionary) -> String:
	if v.get("guest", false):
		return "Guest"
	var t := int(v.get("tier", UNRANKED))
	if t < 0:
		return "Unranked %d/%d" % [mini(int(v.get("n", 0)), PLACEMENT_MATCHES), PLACEMENT_MATCHES]
	if v.get("inactive", false):
		return "Inactive"
	return NAMES[t]


## 0-4 for Wood … Amber, 5 Master, 6 Grandmaster, 7 Legend; -1 unranked.
static func group(tier: int) -> int:
	if tier < 0:
		return -1
	return tier / 3 if tier < 15 else tier - 10


## 1-3 inside Wood … Amber, 0 for the top three ranks.
static func division(tier: int) -> int:
	return tier % 3 + 1 if tier >= 0 and tier < 15 else 0


static func color_of(tier: int) -> Color:
	return UNRANKED_COLOR if tier < 0 else GROUP_COLORS[group(tier)]


# ------------------------------------------------------------------ maths

## Standard normal CDF (Abramowitz-Stegun 7.1.26, error < 1.5e-7).
static func _norm_cdf(x: float) -> float:
	var z := absf(x) / sqrt(2.0)
	var t := 1.0 / (1.0 + 0.3275911 * z)
	var y := 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * exp(-z * z)
	return 0.5 * (1.0 + (y if x >= 0.0 else -y))


static func _inv_norm(p: float) -> float:
	var lo := -8.0
	var hi := 8.0
	for i in 60:
		var mid := (lo + hi) / 2.0
		if _norm_cdf(mid) < p:
			lo = mid
		else:
			hi = mid
	return (lo + hi) / 2.0
