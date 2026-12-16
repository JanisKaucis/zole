class_name ZoleMatch
extends RefCounted
## A session: running scores, dealer rotation, pools (pules), history.

var rules: ZoleRules
var scores := [0, 0, 0]
var dealer := 0
var collective_pules := 0
var personal_pules := [0, 0, 0]
var history := []
var deal_no := 0
var rng := RandomNumberGenerator.new()


func _init(p_rules: ZoleRules, p_seed: int = -1) -> void:
	rules = p_rules
	if p_seed >= 0:
		rng.seed = p_seed
	else:
		rng.randomize()
	dealer = rng.randi_range(0, 2)


func new_deal() -> ZoleDeal:
	var deck := Cards.full_deck()
	for i in range(deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = deck[i]
		deck[i] = deck[j]
		deck[j] = t
	return ZoleDeal.new(rules, dealer, deck)


func pules_on_table() -> bool:
	return collective_pules > 0 or personal_pules[0] + personal_pules[1] + personal_pules[2] > 0


## Finish a deal: apply scores and pools, rotate the dealer.
func finish_deal(deal: ZoleDeal) -> Dictionary:
	var r := deal.result()
	var deltas: Array = r["deltas"].duplicate()
	r["pule_event"] = ""
	if deal.contract == ZoleDeal.Contract.NONE:
		if rules.all_pass == ZoleRules.AllPass.PULE:
			collective_pules += 1
			r["pule_event"] = "pule_written"
		else:
			r["pule_event"] = "redeal"  # not used by the current modes
	elif deal.contract != ZoleDeal.Contract.TABLE and pules_on_table():
		var d := deal.declarer
		if not r["won"]:
			personal_pules[d] += 1
			r["pule_event"] = "personal_added"
		elif personal_pules[d] > 0:
			personal_pules[d] -= 1
			r["pule_event"] = "own_removed"
		elif collective_pules > 0:
			collective_pules -= 1
			var b := rules.pule_collective_bonus
			for s in 3:
				if s != d:
					deltas[s] -= b
					deltas[d] += b
			r["pule_event"] = "collective_won"
		else:
			var victim := -1
			for k in [1, 2]:
				var s: int = (d + k) % 3
				if personal_pules[s] > 0 and (victim < 0 or personal_pules[s] > personal_pules[victim]):
					victim = s
			if victim >= 0:
				personal_pules[victim] -= 1
				deltas[victim] -= rules.pule_personal_value
				deltas[d] += rules.pule_personal_value
				r["pule_event"] = "personal_won"
				r["pule_victim"] = victim
	r["deltas"] = deltas
	for s in 3:
		scores[s] += deltas[s]
	r["dealer"] = deal.dealer
	history.append(r)
	dealer = (dealer + 1) % 3
	deal_no += 1
	return r
