extends SceneTree
## Simulates a player population to check the rank system (docs/ranks.md):
## how well ranks follow true skill after placement and later, how the ranks
## spread out, and how often a rank changes.
## Run: godot --headless --path . -s res://tools/rank_sim.gd [-- --players=1200 --matches=60]
##
## Model: every player has a hidden true skill s ~ N(0, 1). In a match each
## player's final score is W * s + N(0, 1): W is how much skill counts
## against card luck. W = 0.45 means a player one standard deviation better
## than another finishes ahead of them about 62 % of the time.

var players := 1200
var matches := 60


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--players="):
			players = int(a.get_slice("=", 1))
		elif a.begins_with("--matches="):
			matches = int(a.get_slice("=", 1))
	seed(7)
	print("== Rank simulation: %d players, %d matches each ==" % [players, matches])
	# [skill weight, placement shrinks toward the average, demotion buffer]
	for cfg in [[0.45, false, 0.5], [0.45, true, 0.5], [0.45, true, 1.0], [0.8, false, 0.5], [0.8, true, 0.5], [0.8, true, 1.0]]:
		_run(cfg[0], cfg[1], cfg[2])
	quit()


func _run(w: float, shrink: bool, buffer: float) -> void:
	var skill := []
	var rts := []
	for i in players:
		skill.append(randfn(0.0, 1.0))
		var rt := Glicko2.new_rating()
		rt["tier"] = RankSystem.UNRANKED
		rts.append(rt)
	var ideal := _ideal_tiers(skill)
	var floors := RankSystem.floors_from_normal()
	var changes := 0
	var late_matches := 0
	var out := []
	var order := range(players)
	for round in matches:
		order.shuffle()
		for g in players / 3:
			var seats := [order[3 * g], order[3 * g + 1], order[3 * g + 2]]
			var before := []
			var scores := []
			for s in seats:
				before.append(rts[s])
				scores.append(w * skill[s] + randfn(0.0, 1.0))
			var after := Glicko2.rate_match(before, scores)
			for j in 3:
				var old_tier: int = before[j]["tier"]
				var t: int
				if old_tier == RankSystem.UNRANKED and int(after[j]["n"]) >= RankSystem.PLACEMENT_MATCHES:
					if shrink:
						t = RankSystem.placement_tier(after[j], floors)
					else:
						t = mini(RankSystem.tier_of(float(after[j]["r"]), floors), RankSystem.PLACEMENT_CAP)
				else:
					t = RankSystem.next_tier(old_tier, before[j], after[j], floors, buffer)
				after[j]["tier"] = t
				if round >= matches / 2:
					late_matches += 1
					if t != old_tier:
						changes += 1
				rts[seats[j]] = after[j]
		if round % 5 == 4:
			var placed := []
			for rt in rts:
				if rt["tier"] >= 0:
					placed.append(rt["r"])
			floors = RankSystem.calibrate(placed)
		if round + 1 in [5, 10, 20, 40, matches]:
			out.append(_stats(round + 1, skill, rts, ideal))
	print("\nW = %.2f (skill vs luck), placement %s, demotion buffer %.1f" % [w, "shrunk" if shrink else "raw rating", buffer])
	for line in out:
		print("  ", line)
	print("  rank changes in the second half: %.1f %% of matches" % (100.0 * changes / maxf(1, late_matches)))


## The rank each player would have if ranks followed true skill exactly.
func _ideal_tiers(skill: Array) -> Array:
	var idx := range(skill.size())
	idx.sort_custom(func(a: int, b: int) -> bool: return skill[a] < skill[b])
	var out := []
	out.resize(skill.size())
	var cum := 0.0
	var t := 0
	for pos in idx.size():
		while t < RankSystem.NAMES.size() - 1 and float(pos) / idx.size() >= cum + RankSystem.SHARE[t] / 100.0:
			cum += RankSystem.SHARE[t] / 100.0
			t += 1
		out[idx[pos]] = t
	return out


func _stats(n: int, skill: Array, rts: Array, ideal: Array) -> String:
	var rs := []
	var err := 0.0
	var within1 := 0
	var counts := []
	counts.resize(RankSystem.NAMES.size())
	counts.fill(0)
	for i in rts.size():
		rs.append(float(rts[i]["r"]))
		var t: int = rts[i]["tier"]
		if t >= 0:
			counts[t] += 1
			err += absf(t - ideal[i])
			if absi(t - ideal[i]) <= 1:
				within1 += 1
	var mean := 0.0
	for r in rs:
		mean += r
	mean /= rs.size()
	var sd := 0.0
	for r in rs:
		sd += (r - mean) * (r - mean)
	sd = sqrt(sd / rs.size())
	var groups := []
	for g in 6:
		var c := 0
		for t in counts.size():
			if (t / 3 if t < 15 else 5) == g:
				c += counts[t]
		groups.append("%s %d%%" % [["Wood", "Copper", "Silver", "Gold", "Amber", "Top3"][g], roundi(100.0 * c / rts.size())])
	return "after %2d: corr(skill, rating) %.2f · rating sd %3.0f · rank off by %.2f avg, %2d%% within 1 · %s" % [
		n, _corr(skill, rs), sd, err / rts.size(), roundi(100.0 * within1 / rts.size()), ", ".join(groups)]


func _corr(a: Array, b: Array) -> float:
	var n := a.size()
	var ma := 0.0
	var mb := 0.0
	for i in n:
		ma += a[i]
		mb += b[i]
	ma /= n
	mb /= n
	var cov := 0.0
	var va := 0.0
	var vb := 0.0
	for i in n:
		cov += (a[i] - ma) * (b[i] - mb)
		va += (a[i] - ma) * (a[i] - ma)
		vb += (b[i] - mb) * (b[i] - mb)
	return cov / sqrt(va * vb)
