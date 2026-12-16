extends SceneTree
## Run: godot --headless --path . -s res://tests/run_tests.gd

var _fails := 0
var _checks := 0


func _initialize() -> void:
	print("== Zole tests ==")
	test_deck()
	test_trump_order()
	test_trick_winner()
	test_legal_plays()
	test_scoring()
	test_table_scoring()
	test_bidding_flow()
	test_discard_counts()
	test_pules()
	test_throw_in()
	test_turn_clock()
	test_glicko2()
	test_gm_mode()
	test_ranks()
	test_simulation()
	print("== %d checks, %d failures ==" % [_checks, _fails])
	quit(1 if _fails > 0 else 0)


func check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("  FAIL: " + msg)


func c(label: String) -> int:
	for card in Cards.full_deck():
		if Cards.label(card) == label:
			return card
	assert(false, "no such card " + label)
	return -1


func test_deck() -> void:
	var d := Cards.full_deck()
	check(d.size() == 26, "26 cards")
	var uniq := {}
	var trumps := 0
	for card in d:
		uniq[card] = true
		if Cards.is_trump(card):
			trumps += 1
	check(uniq.size() == 26, "cards are unique")
	check(trumps == 14, "14 trumps, got %d" % trumps)
	check(Cards.sum_points(d) == 120, "120 card points")


func test_trump_order() -> void:
	var order := ["Q♣", "Q♠", "Q♥", "Q♦", "J♣", "J♠", "J♥", "J♦", "A♦", "10♦", "K♦", "9♦", "8♦", "7♦"]
	for i in order.size() - 1:
		check(Cards.beats(c(order[i]), c(order[i + 1])), "%s > %s" % [order[i], order[i + 1]])
		check(not Cards.beats(c(order[i + 1]), c(order[i])), "%s < %s" % [order[i + 1], order[i]])
	var plain := ["A♣", "10♣", "K♣", "9♣"]
	for i in plain.size() - 1:
		check(Cards.beats(c(plain[i]), c(plain[i + 1])), "%s > %s" % [plain[i], plain[i + 1]])


func test_trick_winner() -> void:
	check(Cards.trick_winner([c("A♣"), c("10♣"), c("7♦")]) == 2, "trump beats an ace")
	check(Cards.trick_winner([c("K♠"), c("A♠"), c("A♥")]) == 1, "off-suit card does not win")
	check(Cards.trick_winner([c("9♦"), c("A♥"), c("Q♣")]) == 2, "Q♣ is highest")
	check(Cards.trick_winner([c("Q♦"), c("A♦"), c("J♣")]) == 0, "Q♦ > A♦ and J♣")
	check(Cards.trick_winner([c("9♥"), c("K♥"), c("J♦")]) == 2, "jacks are trumps")


func test_legal_plays() -> void:
	var hand := [c("9♣"), c("Q♣"), c("A♥")]
	var lp := Cards.legal_plays(hand, [c("A♣")])
	check(lp.size() == 1 and lp[0] == c("9♣"), "must follow ♣; Q♣ is a trump, not a club")
	hand = [c("Q♣"), c("A♥"), c("7♦")]
	lp = Cards.legal_plays(hand, [c("J♦")])
	check(lp.size() == 2 and c("Q♣") in lp and c("7♦") in lp, "must follow trumps")
	lp = Cards.legal_plays([c("A♥"), c("K♠")], [c("10♣")])
	check(lp.size() == 2, "void in led suit: any card")


func test_scoring() -> void:
	var r := ZoleRules.new()
	var L := ZoleDeal.Contract.LIELAIS
	var Z := ZoleDeal.Contract.ZOLE
	check(ZoleScoring.declarer_stake(r, L, 61, 4) == 1, "lielais 61")
	check(ZoleScoring.declarer_stake(r, L, 60, 4) == -2, "lielais 60")
	check(ZoleScoring.declarer_stake(r, L, 91, 6) == 2, "lielais 91")
	check(ZoleScoring.declarer_stake(r, L, 120, 8) == 3, "lielais all tricks")
	check(ZoleScoring.declarer_stake(r, L, 30, 2) == -3, "lielais 30")
	check(ZoleScoring.declarer_stake(r, L, 11, 0) == -4, "lielais no tricks (points only from buried cards)")
	check(ZoleScoring.declarer_stake(r, Z, 61, 4) == 4, "zole 61")
	check(ZoleScoring.declarer_stake(r, Z, 45, 4) == -5, "zole 45")
	check(ZoleScoring.declarer_stake(r, ZoleDeal.Contract.SMALL_ZOLE, 0, 0) == 6, "small zole made")
	check(ZoleScoring.declarer_stake(r, ZoleDeal.Contract.SMALL_ZOLE, 4, 1) == -7, "small zole lost")
	check(ZoleScoring.spread(1, 2) == [-2, 4, -2], "spread")


func test_table_scoring() -> void:
	var r := ZoleRules.new()
	check(ZoleScoring.table_deltas(r, [4, 2, 2], [60, 30, 30]) == [-4, 2, 2], "table: most tricks loses")
	check(ZoleScoring.table_deltas(r, [3, 3, 2], [50, 40, 30]) == [-4, 2, 2], "table: tied tricks, more points loses")
	check(ZoleScoring.table_deltas(r, [3, 3, 2], [45, 45, 30]) == [-2, -2, 4], "table: full tie")


func test_bidding_flow() -> void:
	var rules := ZoleRules.create(ZoleRules.Mode.TABLE, false)
	var d := ZoleDeal.new(rules, 0, Cards.full_deck())
	check(d.turn == 1, "first hand is left of the dealer")
	d.apply_bid(1, ZoleDeal.Bid.PASS)
	d.apply_bid(2, ZoleDeal.Bid.PASS)
	d.apply_bid(0, ZoleDeal.Bid.PASS)
	check(d.contract == ZoleDeal.Contract.TABLE and d.phase == ZoleDeal.Phase.PLAY, "all pass -> table game")
	check(d.turn == 1, "first hand leads the table game")

	rules = ZoleRules.create(ZoleRules.Mode.PULE, false)
	d = ZoleDeal.new(rules, 0, Cards.full_deck())
	d.apply_bid(1, ZoleDeal.Bid.PASS)
	d.apply_bid(2, ZoleDeal.Bid.PASS)
	d.apply_bid(0, ZoleDeal.Bid.PASS)
	check(d.contract == ZoleDeal.Contract.NONE and d.phase == ZoleDeal.Phase.DONE, "all pass -> pool")

	d = ZoleDeal.new(rules, 0, Cards.full_deck())
	d.apply_bid(1, ZoleDeal.Bid.PASS)
	d.apply_bid(2, ZoleDeal.Bid.ZOLE)
	check(d.contract == ZoleDeal.Contract.ZOLE and d.declarer == 2 and d.turn == 1, "zole; first hand leads")
	check(not (ZoleDeal.Bid.SMALL_ZOLE in d.legal_bids()), "small zole disabled")


func test_discard_counts() -> void:
	var rules := ZoleRules.create(ZoleRules.Mode.TABLE, false)
	var d := ZoleDeal.new(rules, 2, Cards.full_deck())
	d.apply_bid(0, ZoleDeal.Bid.TAKE)
	check(d.phase == ZoleDeal.Phase.DISCARD and d.hands[0].size() == 10, "lielais picks up the talon")
	var disc := [d.hands[0][0], d.hands[0][1]]
	d.apply_discard(0, disc)
	check(d.hands[0].size() == 8, "8 cards after burying")
	check(d.declarer_points() == Cards.sum_points(disc), "buried points count for lielais")


func test_pules() -> void:
	var rules := ZoleRules.create(ZoleRules.Mode.PULE, false)
	var m := ZoleMatch.new(rules, 1)
	m.dealer = 0
	# all pass -> common pool
	var d := m.new_deal()
	d.apply_bid(1, ZoleDeal.Bid.PASS)
	d.apply_bid(2, ZoleDeal.Bid.PASS)
	d.apply_bid(0, ZoleDeal.Bid.PASS)
	var r := m.finish_deal(d)
	check(m.collective_pules == 1 and r["pule_event"] == "pule_written", "common pool written")
	check(m.scores == [0, 0, 0], "a pool does not change scores")
	# play out a deal with bots and check pool handling
	var bot := ZoleBot.new(ZoleBot.Level.EASY, 0.0, 7)
	d = m.new_deal()
	d.apply_bid(d.turn, ZoleDeal.Bid.TAKE)
	var decl := d.declarer
	d.apply_discard(decl, bot.choose_discard(d, decl))
	while d.phase == ZoleDeal.Phase.PLAY:
		d.play_card(d.turn, bot.choose_play(d, d.turn))
	r = m.finish_deal(d)
	if r["won"]:
		check(m.collective_pules == 0 and r["pule_event"] == "collective_won", "winner takes the common pool")
		check(r["deltas"][decl] == ZoleScoring.spread(decl, r["stake"])[decl] + 2, "common pool bonus")
	else:
		check(m.personal_pules[decl] == 1 and r["pule_event"] == "personal_added", "loser gets a personal pool")
	check(m.scores[0] + m.scores[1] + m.scores[2] == 0, "pools: zero sum")


func test_simulation() -> void:
	var configs := [
		ZoleRules.create(ZoleRules.Mode.TABLE, false),
		ZoleRules.create(ZoleRules.Mode.PULE, false),
		ZoleRules.create(ZoleRules.Mode.TABLE, true),
		ZoleRules.create(ZoleRules.Mode.GM, true),
	]
	var t0 := Time.get_ticks_msec()
	var stats := {}
	var lielais_won := 0
	var lielais_games := 0
	for ci in configs.size():
		var m := ZoleMatch.new(configs[ci], 100 + ci)
		var bots := [ZoleBot.new(ZoleBot.Level.NORMAL, 0.0, 1), ZoleBot.new(ZoleBot.Level.NORMAL, 0.0, 2), ZoleBot.new(ZoleBot.Level.EASY, 0.0, 3)]
		for n in 60:
			var d := m.new_deal()
			while d.phase == ZoleDeal.Phase.BIDDING:
				d.apply_bid(d.turn, bots[d.turn].choose_bid(d, d.turn))
			if d.phase == ZoleDeal.Phase.DISCARD:
				d.apply_discard(d.declarer, bots[d.declarer].choose_discard(d, d.declarer))
			var played := 0
			while d.phase == ZoleDeal.Phase.PLAY:
				var seat := d.turn
				var card: int = bots[seat].choose_play(d, seat)
				check(card in d.legal_plays(seat), "bot plays a legal card")
				d.play_card(seat, card)
				played += 1
			if d.contract in [ZoleDeal.Contract.LIELAIS, ZoleDeal.Contract.ZOLE, ZoleDeal.Contract.TABLE]:
				check(played == 24, "24 cards played")
				var total: int = d.points[0] + d.points[1] + d.points[2]
				var expect := 120 - Cards.sum_points(d.discarded if d.contract == ZoleDeal.Contract.LIELAIS else d.talon)
				check(total == expect, "card point sum %d == %d" % [total, expect])
			var r := m.finish_deal(d)
			var dl: Array = r["deltas"]
			check(dl[0] + dl[1] + dl[2] == 0, "scores sum to zero")
			var key: String = ZoleDeal.Contract.keys()[d.contract]
			stats[key] = stats.get(key, 0) + 1
			if d.contract == ZoleDeal.Contract.LIELAIS:
				lielais_games += 1
				if r["won"]:
					lielais_won += 1
	print("  simulation: %s, lielais won %d/%d, %d ms" % [str(stats), lielais_won, lielais_games, Time.get_ticks_msec() - t0])


## The declarer of Lielais/Zole may throw in: remaining tricks go to the defenders.
func test_throw_in() -> void:
	var rules := ZoleRules.create(ZoleRules.Mode.TABLE)
	var m := ZoleMatch.new(rules, 55)
	var bots := [ZoleBot.new(ZoleBot.Level.EASY, 0.0, 11), ZoleBot.new(ZoleBot.Level.EASY, 0.0, 12), ZoleBot.new(ZoleBot.Level.EASY, 0.0, 13)]
	var thrown := 0
	for n in 120:
		var d := m.new_deal()
		# force a contract: first hand takes (or plays zole on odd deals)
		d.apply_bid(d.turn, ZoleDeal.Bid.TAKE if n % 2 == 0 else ZoleDeal.Bid.ZOLE)
		var decl := d.declarer
		if d.phase == ZoleDeal.Phase.DISCARD:
			check(not d.can_throw_in(decl), "no throw-in while burying")
		if d.phase == ZoleDeal.Phase.DISCARD:
			d.apply_discard(decl, bots[decl].choose_discard(d, decl))
		var stop_after := n % 8  # throw in after this many tricks (when on turn)
		var expected_stake := 999
		while d.phase == ZoleDeal.Phase.PLAY:
			var seat := d.turn
			check(not d.can_throw_in((decl + 1) % 3), "defenders cannot throw in")
			if seat == decl and d.tricks[0] + d.tricks[1] + d.tricks[2] >= stop_after:
				expected_stake = d.throw_in_stake()
				check(d.best_possible_stake() >= expected_stake, "playing on can only help the declarer")
				var before := d.declarer_points()
				d.throw_in(seat)
				check(d.declarer_points() == before, "throw-in keeps the declarer's points")
				thrown += 1
				break
			d.play_card(seat, bots[seat].choose_play(d, seat))
		var total: int = d.points[0] + d.points[1] + d.points[2]
		var expect := 120 - Cards.sum_points(d.discarded if d.contract == ZoleDeal.Contract.LIELAIS else d.talon)
		check(total == expect, "throw-in: card point sum %d == %d" % [total, expect])
		check(d.tricks[0] + d.tricks[1] + d.tricks[2] == 8, "throw-in: 8 tricks accounted for")
		var r := m.finish_deal(d)
		if d.thrown_in:
			check(r["stake"] == expected_stake and r["thrown_in"], "throw-in scores as previewed")
		var dl: Array = r["deltas"]
		check(dl[0] + dl[1] + dl[2] == 0, "throw-in: scores sum to zero")
	check(thrown > 50, "throw-ins happened (%d)" % thrown)

	# a bot throws in only when the result can no longer change
	var bot := ZoleBot.new(ZoleBot.Level.NORMAL, 0.0, 3)
	var d2 := ZoleDeal.new(rules, 2, Cards.full_deck())
	d2.apply_bid(0, ZoleDeal.Bid.ZOLE)
	check(not bot.should_throw_in(d2, 1), "only the declarer throws in")
	check(bot.should_throw_in(d2, 0) == (d2.throw_in_stake() == d2.best_possible_stake()), "bot throw-in rule")


func test_turn_clock() -> void:
	var t := TurnClock.new()
	check(t.grace() >= 5.0 and t.grace() <= 10.0, "grace within 5-10 s")
	check(t.extra() >= 10.0 and t.extra() <= 45.0, "extra within 10-45 s")
	check(t.stage(0.0) == 0 and t.stage(t.grace() + 0.1) == 1 and t.stage(t.total() + 0.1) == 2, "stages")
	# quick players drift to the maximum
	for i in 100:
		t.record(1.0, false)
	check(is_equal_approx(t.grace(), 10.0) and is_equal_approx(t.extra(), 45.0), "reliable player gets 10 + 45 s")
	# slow decisions cut the time
	var before := t.total()
	t.record(t.grace() + t.extra() * 0.9, false)
	check(t.total() < before, "slow decision reduces time")
	# one timeout: away until the player comes back
	check(not t.away, "not away before a timeout")
	var r0 := t.reliability
	t.record(99.0, true)
	check(t.away and is_equal_approx(t.reliability, r0 * 0.5), "a timeout: away, reliability halved")
	t.come_back()
	check(not t.away, "come back")
	for i in 20:
		t.record(99.0, true)
	check(t.grace() >= 5.0 and t.extra() >= 10.0, "never below 5 + 10 s")
	check(t.total_timeouts == 21, "timeouts counted")


func test_glicko2() -> void:
	# worked example from Glickman's Glicko-2 paper
	var me := {"r": 1500.0, "rd": 200.0, "vol": 0.06, "n": 0}
	var out := Glicko2.update(me, [
		{"r": 1400.0, "rd": 30.0, "score": 1.0},
		{"r": 1550.0, "rd": 100.0, "score": 0.0},
		{"r": 1700.0, "rd": 300.0, "score": 0.0}])
	check(absf(out["r"] - 1464.06) < 0.1, "glicko2 rating %f" % out["r"])
	check(absf(out["rd"] - 151.52) < 0.1, "glicko2 rd %f" % out["rd"])
	check(absf(out["vol"] - 0.05999) < 0.0001, "glicko2 volatility %f" % out["vol"])
	check(out["n"] == 1, "glicko2 counts matches")
	# a 3-player match: the winner gains, the last loses, total roughly conserved
	var rs := [Glicko2.new_rating(), Glicko2.new_rating(), Glicko2.new_rating()]
	var after := Glicko2.rate_match(rs, [10, 0, -10])
	check(after[0]["r"] > 1500.0 and after[2]["r"] < 1500.0 and absf(after[1]["r"] - 1500.0) < 1.0, "3-player rating order")
	check(Glicko2.conservative(Glicko2.new_rating()) == 800.0, "conservative rating of a new player")
	check(PlayerStore.valid_name("Jānis") and not PlayerStore.valid_name("x") and not PlayerStore.valid_name("a<b>"), "name validation")


## GM: no Lielais; when everyone passes, the table loser pays 1 per own trick.
func test_ranks() -> void:
	var f := RankSystem.floors_from_normal()
	check(f.size() == RankSystem.NAMES.size(), "one floor per rank")
	var increasing := true
	for i in range(1, f.size()):
		increasing = increasing and f[i] > f[i - 1]
	check(increasing, "rank floors increase")
	check(absf(f[9] - 1522.7) < 1.0, "Gold I starts at the 56th percentile (%f)" % f[9])
	check(RankSystem.tier_of(1500.0, f) == 8, "an average rating is Silver III")
	var pop := RankSystem.population(f)
	check(absf(pop[0] - 1500.0) < 1.0 and absf(pop[1] - 150.0) < 1.0, "population read back from floors %s" % str(pop))
	var share := 0.0
	for x in RankSystem.SHARE:
		share += x
	check(absf(share - 100.0) < 0.001, "rank shares sum to 100 %")
	# calibration from real ratings: 1000 players rated 0..999
	var values := []
	for i in 1000:
		values.append(float(i))
	var cf := RankSystem.calibrate(values)
	check(cf[1] == 30.0 and cf[9] == 560.0 and cf[17] == 992.0, "calibrated floors at the target percentiles")
	check(RankSystem.calibrate(values.slice(0, 50)) == f, "too few players: the default floors")
	# placement
	var rt := {"r": 1500.0, "rd": 200.0, "vol": 0.06, "n": 5}
	check(RankSystem.placement_tier(rt, f) == 8, "an average placement is Silver III")
	check(RankSystem.placement_tier({"r": 2300.0, "rd": 30.0, "n": 5}, f) == RankSystem.PLACEMENT_CAP, "placement is capped")
	check(RankSystem.placement_tier({"r": 1700.0, "rd": 250.0, "n": 5}, f) < RankSystem.tier_of(1700.0, f), "an unsure placement is shrunk toward the average")
	check(RankSystem.placement_tier({"r": 1000.0, "rd": 40.0, "n": 5}, f) <= 1, "a weak, sure placement is low")
	# moving between ranks
	var b := {"r": 1500.0, "rd": 80.0, "n": 9}
	check(RankSystem.next_tier(-1, b, {"r": 1600.0, "rd": 150.0, "n": 4}, f) == -1, "no rank before 5 matches")
	check(RankSystem.next_tier(-1, b, {"r": 1500.0, "rd": 150.0, "n": 5}, f) == 8, "rank given after the 5th match")
	check(RankSystem.next_tier(8, b, {"r": f[9] + 1.0, "n": 10}, f) == 9, "promoted on reaching the next floor")
	check(RankSystem.next_tier(8, b, {"r": f[12], "n": 10}, f) == 9, "at most one step up per match")
	check(RankSystem.next_tier(8, b, {"r": f[9] - 1.0, "n": 10}, f) == 8, "no promotion below the next floor")
	check(RankSystem.next_tier(8, {"r": f[11], "n": 9}, {"r": f[10], "n": 10}, f) == 8, "no promotion after a match that lowered the rating")
	var width: float = f[8] - f[7]
	check(RankSystem.next_tier(8, b, {"r": f[8] - 0.9 * width, "n": 10}, f) == 8, "a small drop below the floor keeps the rank")
	check(RankSystem.next_tier(8, b, {"r": f[8] - 1.1 * width, "n": 10}, f) == 7, "a clear drop below the floor loses a rank")
	check(RankSystem.next_tier(8, b, {"r": f[3], "n": 10}, f) == 7, "at most one step down per match")
	check(RankSystem.next_tier(0, b, {"r": 0.0, "n": 10}, f) == 0, "nothing below Wood I")
	check(RankSystem.next_tier(17, {"r": 2500.0}, {"r": 2600.0, "n": 50}, f) == 17, "nothing above Legend")
	# time away
	var now := 2000000000
	var idle := {"r": 1600.0, "rd": 50.0, "vol": 0.06, "n": 30, "last": now - 30 * RankSystem.DAY}
	var back := RankSystem.with_idle_uncertainty(idle, now)
	check(back["rd"] > 65.0 and back["rd"] < 75.0 and back["r"] == 1600.0, "a month away widens RD (%f)" % back["rd"])
	idle["last"] = now - 3 * RankSystem.DAY
	check(RankSystem.with_idle_uncertainty(idle, now)["rd"] == 50.0, "a few days away change nothing")
	idle["tier"] = 10
	idle["last"] = now - 29 * RankSystem.DAY
	check(RankSystem.text(RankSystem.view(idle, now)) == "Inactive", "rank hidden after 4 weeks away")
	idle["last"] = now - RankSystem.DAY
	check(RankSystem.text(RankSystem.view(idle, now)) == "Gold II", "rank shown when active")
	check(RankSystem.text({"tier": -1, "n": 2}) == "Unranked 2/5", "unranked text")
	check(RankSystem.group(0) == 0 and RankSystem.division(0) == 1 and RankSystem.group(14) == 4
		and RankSystem.division(14) == 3 and RankSystem.group(15) == 5 and RankSystem.division(15) == 0
		and RankSystem.group(17) == 7, "rank groups and divisions")
	# the store: five placement matches, then a rank
	var path := "user://rank_test_players.json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var store := PlayerStore.new(path)
	var names := ["Ada", "Ben", "Cid"]
	var st := []
	for i in 5:
		st = store.apply_match(names, [12, 0, -12], "pule", [false, false, false])
		if i < 4:
			check(store.tier("Ada", "pule") == -1 and NetProtocol.i(st[0]["rank_after"]["n"]) == i + 1, "unranked during placement")
	check(store.tier("Ada", "pule") >= store.tier("Ben", "pule") and store.tier("Ben", "pule") >= store.tier("Cid", "pule")
		and store.tier("Cid", "pule") >= 0, "ranked after 5 matches, in finishing order")
	check(int(st[0]["rank_before"]["tier"]) == -1 and int(st[0]["rank_after"]["tier"]) >= 0, "standings show the reveal")
	check(store.tier("Ada", "table") == -1, "each mode has its own rank")
	var again := PlayerStore.new(path)
	check(again.tier("Ada", "pule") == store.tier("Ada", "pule"), "ranks are saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_gm_mode() -> void:
	var rules := ZoleRules.create(ZoleRules.Mode.GM)
	check(not rules.allow_take and rules.table_per_trick and rules.all_pass == ZoleRules.AllPass.TABLE, "GM settings")
	var d := ZoleDeal.new(rules, 0, Cards.full_deck())
	check(not (ZoleDeal.Bid.TAKE in d.legal_bids()), "GM: nobody may take the talon")
	check(ZoleDeal.Bid.ZOLE in d.legal_bids() and ZoleDeal.Bid.SMALL_ZOLE in d.legal_bids() and ZoleDeal.Bid.PASS in d.legal_bids(), "GM: zole, small zole, pass")
	d.apply_bid(1, ZoleDeal.Bid.PASS)
	d.apply_bid(2, ZoleDeal.Bid.PASS)
	d.apply_bid(0, ZoleDeal.Bid.PASS)
	check(d.contract == ZoleDeal.Contract.TABLE, "GM: all pass -> table game")
	# one loser with 5 tricks pays 5 to each other player
	check(ZoleScoring.table_deltas(rules, [5, 2, 1], [70, 30, 20]) == [-10, 5, 5], "GM table: 1 per trick")
	check(ZoleScoring.table_deltas(rules, [1, 6, 1], [10, 90, 20]) == [6, -12, 6], "GM table: loser in seat 1")
	# tie on tricks: more card points loses
	check(ZoleScoring.table_deltas(rules, [3, 3, 2], [50, 40, 30]) == [-6, 3, 3], "GM table: card points break a trick tie")
	# full tie: each tied loser pays the third player their own tricks
	check(ZoleScoring.table_deltas(rules, [3, 3, 2], [45, 45, 30]) == [-3, -3, 6], "GM table: full tie")
	# the classic table game is unchanged: the loser pays 2 to each
	var classic := ZoleRules.create(ZoleRules.Mode.TABLE)
	check(ZoleScoring.table_deltas(classic, [5, 2, 1], [70, 30, 20]) == [-4, 2, 2], "Galdiņš: fixed 2 to each")
	# bots never bid Lielais in GM
	var bot := ZoleBot.new(ZoleBot.Level.NORMAL, 3.0, 5)
	var m := ZoleMatch.new(rules, 9)
	for n in 40:
		var dd := m.new_deal()
		check(bot.choose_bid(dd, dd.turn) in dd.legal_bids(), "GM: bot bids legally")
