class_name Glicko2
extends RefCounted
## Glicko-2 rating system (Mark Glickman), one rating period per match.
## A 3-player match is scored as pairwise results by final score.

const SCALE := 173.7178
const START_RATING := 1500.0
const START_RD := 350.0
const START_VOL := 0.06
const TAU := 0.5
const MIN_RD := 30.0
const EPS := 0.000001


static func new_rating() -> Dictionary:
	return {"r": START_RATING, "rd": START_RD, "vol": START_VOL, "n": 0}


## Rating used for entry checks and matchmaking: rating - 2 * RD.
static func conservative(rt: Dictionary) -> float:
	return float(rt["r"]) - 2.0 * float(rt["rd"])


static func _g(phi: float) -> float:
	return 1.0 / sqrt(1.0 + 3.0 * phi * phi / (PI * PI))


static func _e(mu: float, mu_j: float, phi_j: float) -> float:
	return 1.0 / (1.0 + exp(-_g(phi_j) * (mu - mu_j)))


## One player's update. results: [{r, rd, score}] with score 1 / 0.5 / 0.
## Returns a new rating dictionary (n is increased by one).
static func update(rt: Dictionary, results: Array) -> Dictionary:
	var mu := (float(rt["r"]) - START_RATING) / SCALE
	var phi := float(rt["rd"]) / SCALE
	var sigma := float(rt["vol"])
	var out := {"r": rt["r"], "rd": rt["rd"], "vol": rt["vol"], "n": int(rt.get("n", 0)) + 1}
	if results.is_empty():
		out["rd"] = minf(START_RD, sqrt(phi * phi + sigma * sigma) * SCALE)
		return out
	var v_inv := 0.0
	var sum := 0.0
	for res in results:
		var mu_j := (float(res["r"]) - START_RATING) / SCALE
		var phi_j := float(res["rd"]) / SCALE
		var g := _g(phi_j)
		var e := _e(mu, mu_j, phi_j)
		v_inv += g * g * e * (1.0 - e)
		sum += g * (float(res["score"]) - e)
	var v := 1.0 / v_inv
	var delta := v * sum
	# new volatility (Illinois algorithm)
	var a := log(sigma * sigma)
	var f := func(x: float) -> float:
		var ex := exp(x)
		return ex * (delta * delta - phi * phi - v - ex) / (2.0 * pow(phi * phi + v + ex, 2)) - (x - a) / (TAU * TAU)
	var big_a := a
	var big_b: float
	if delta * delta > phi * phi + v:
		big_b = log(delta * delta - phi * phi - v)
	else:
		var k := 1.0
		while f.call(a - k * TAU) < 0.0:
			k += 1.0
		big_b = a - k * TAU
	var fa: float = f.call(big_a)
	var fb: float = f.call(big_b)
	var guard := 0
	while absf(big_b - big_a) > EPS and guard < 100:
		var c := big_a + (big_a - big_b) * fa / (fb - fa)
		var fc: float = f.call(c)
		if fc * fb <= 0.0:
			big_a = big_b
			fa = fb
		else:
			fa /= 2.0
		big_b = c
		fb = fc
		guard += 1
	var new_sigma := exp(big_a / 2.0)
	var phi_star := sqrt(phi * phi + new_sigma * new_sigma)
	var new_phi := 1.0 / sqrt(1.0 / (phi_star * phi_star) + 1.0 / v)
	var new_mu := mu + new_phi * new_phi * sum
	out["r"] = new_mu * SCALE + START_RATING
	out["rd"] = clampf(new_phi * SCALE, MIN_RD, START_RD)
	out["vol"] = new_sigma
	return out


## Updates three players from final scores. `ratings` are the ratings before
## the match; equal scores are a draw. Returns the new ratings in seat order.
static func rate_match(ratings: Array, scores: Array) -> Array:
	var out := []
	for s in 3:
		var results := []
		for o in 3:
			if o == s:
				continue
			var score := 0.5
			if scores[s] > scores[o]:
				score = 1.0
			elif scores[s] < scores[o]:
				score = 0.0
			results.append({"r": ratings[o]["r"], "rd": ratings[o]["rd"], "score": score})
		out.append(update(ratings[s], results))
	return out
