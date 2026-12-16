class_name ZoleScoring
extends RefCounted
## Scoring for one deal (pools are handled by ZoleMatch).


## Stake per opponent: >0 declarer wins, <0 declarer loses.
static func declarer_stake(rules: ZoleRules, contract: int, decl_points: int, decl_tricks: int) -> int:
	match contract:
		ZoleDeal.Contract.LIELAIS:
			return _stake(rules.lielais_win, rules.lielais_lose, decl_points, decl_tricks)
		ZoleDeal.Contract.ZOLE:
			return _stake(rules.zole_win, rules.zole_lose, decl_points, decl_tricks)
		ZoleDeal.Contract.SMALL_ZOLE:
			return rules.small_zole_win if decl_tricks == 0 else -rules.small_zole_lose
	return 0


static func _stake(win: Array, lose: Array, pts: int, tricks: int) -> int:
	if pts >= 61:
		if tricks == 8:
			return win[2]
		if pts >= 91:
			return win[1]
		return win[0]
	if tricks == 0:
		return -lose[2]
	if pts <= 30:
		return -lose[1]
	return -lose[0]


## Score changes for all three seats from a stake.
static func spread(declarer: int, stake: int) -> Array:
	var d := [-stake, -stake, -stake]
	d[declarer] = stake * 2
	return d


## Table game losers: most tricks; on a tie, most card points.
static func table_losers(tricks: Array, points: Array) -> Array:
	var max_t: int = tricks.max()
	var cands := []
	for s in 3:
		if tricks[s] == max_t:
			cands.append(s)
	if cands.size() > 1:
		var max_p := -1
		for s in cands:
			max_p = maxi(max_p, points[s])
		var c2 := []
		for s in cands:
			if points[s] == max_p:
				c2.append(s)
		cands = c2
	return cands


static func table_deltas(rules: ZoleRules, tricks: Array, points: Array) -> Array:
	var losers := table_losers(tricks, points)
	var d := [0, 0, 0]
	if rules.table_per_trick:
		# GM: each loser pays every winner 1 per trick the loser took
		for l in losers:
			for s in 3:
				if not (s in losers):
					d[s] += tricks[l]
					d[l] -= tricks[l]
		return d
	var v := rules.table_loss
	if losers.size() == 1:
		for s in 3:
			d[s] = -2 * v if s == losers[0] else v
	else:
		# two tied losers: each pays the third player
		for s in 3:
			d[s] = -v if s in losers else 2 * v
	return d
