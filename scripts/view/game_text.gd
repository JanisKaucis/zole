class_name GameText
extends RefCounted
## Player-facing text for bids, contracts and results (English).


static func bid_speech(bid: int) -> String:
	match bid:
		ZoleDeal.Bid.TAKE:
			return "I'll take it!"
		ZoleDeal.Bid.ZOLE:
			return "Lone Wolf!"
		ZoleDeal.Bid.SMALL_ZOLE:
			return "Ghost!"
	return "Pass"


## `you_seat` is the seat of the player reading the text (named "You").
## The question shown with the bid buttons.
static func bid_prompt(legal: Array) -> String:
	if ZoleDeal.Bid.TAKE in legal:
		return "Take the talon as the Big One, go Lone Wolf, or pass?"
	return "Go Lone Wolf or Ghost, or pass? (If everyone passes, it's Hot Potato.)"


static func contract_banner(deal: ZoleDeal, names: Array, you_seat: int = 0) -> String:
	var d := deal.declarer
	var you := d == you_seat
	match deal.contract:
		ZoleDeal.Contract.LIELAIS:
			return "%s %s the Big One — needs 61 points" % [names[d], "are" if you else "is"]
		ZoleDeal.Contract.ZOLE:
			return "%s %s Lone Wolf — alone, without the talon" % [names[d], "play" if you else "plays"]
		ZoleDeal.Contract.SMALL_ZOLE:
			return "%s %s Ghost — must take no tricks" % [names[d], "play" if you else "plays"]
		ZoleDeal.Contract.TABLE:
			return "Hot Potato — the most tricks loses"
	return ""


## Returns [title, bbcode body].
static func result_text(r: Dictionary, deal: ZoleDeal, game: ZoleMatch, names: Array, you_seat: int = 0) -> Array:
	var title := ""
	var lines := []
	var d: int = r["declarer"]
	match r["contract"]:
		ZoleDeal.Contract.NONE:
			title = "Everyone passed"
			lines.append("A common jackpot is written." if r["pule_event"] == "pule_written" else "The cards are dealt again.")
		ZoleDeal.Contract.TABLE:
			var losers: Array = r["losers"]
			var who := []
			for s in losers:
				who.append(names[s])
			title = "Hot Potato: %s lose%s" % [" & ".join(who), "" if losers.size() > 1 or losers[0] == you_seat else "s"]
			for s in 3:
				lines.append("%s: %d tricks, %d points" % [names[s], r["tricks"][s], r["points"][s]])
			if deal.rules.table_per_trick:
				lines.append("The loser pays 1 for every trick taken.")
		_:
			var what: String = {ZoleDeal.Contract.LIELAIS: "Big One", ZoleDeal.Contract.ZOLE: "Lone Wolf",
				ZoleDeal.Contract.SMALL_ZOLE: "Ghost"}[r["contract"]]
			var won: bool = r["won"]
			var as_what := "as the " + what
			if d == you_seat:
				title = "You %s %s!" % ["win" if won else "lose", as_what]
			else:
				title = "%s %s %s" % [names[d], "wins" if won else "loses", as_what]
			if r["contract"] == ZoleDeal.Contract.SMALL_ZOLE:
				lines.append("Tricks taken: %d" % r["declarer_tricks"])
			else:
				var extra := ""
				if r["contract"] == ZoleDeal.Contract.LIELAIS:
					extra = " (incl. %d buried)" % Cards.sum_points(deal.discarded)
				lines.append("Card points: [b]%d[/b]%s, tricks: %d" % [r["declarer_points"], extra, r["declarer_tricks"]])
				if r.get("thrown_in", false):
					lines.append("Cards thrown in — the remaining %d points went to the defenders." % r["thrown_points"])
				var p: int = r["declarer_points"]
				if r["declarer_tricks"] == 8:
					lines.append("All tricks!")
				elif r["declarer_tricks"] == 0:
					lines.append("Not a single trick!")
				elif p >= 91:
					lines.append("Midsummer! The defenders took 29 or fewer.")
				elif p <= 30:
					lines.append("Midsummer for the defenders — held to 30 or fewer!")
	match r["pule_event"]:
		"personal_added":
			lines.append("%s gets a personal jackpot." % names[d])
		"own_removed":
			lines.append("%s clears a personal jackpot." % names[d])
		"collective_won":
			lines.append("%s collects a common jackpot!" % names[d])
		"personal_won":
			lines.append("%s collects a jackpot from %s!" % [names[d], names[r["pule_victim"]]])
	lines.append("")
	var deltas: Array = r["deltas"]
	for s in 3:
		var col := "#9be39b" if deltas[s] > 0 else ("#ff8f80" if deltas[s] < 0 else "#dddddd")
		lines.append("%s  [color=%s]%+d[/color]   (total %d)" % [names[s], col, deltas[s], game.scores[s]])
	return [title, "\n".join(lines)]
