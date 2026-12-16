# Ranks: how they are calculated

Online Zole shows ranks the way Counter-Strike's competitive mode does. Nobody has a rank at first. After **5 ranked placement matches** in a mode, the player gets one of 18 ranks, from Wood I to Legend. The rank then moves up and down as the player keeps playing.

The rank sits on top of a hidden skill rating. This document explains both layers, the numbers behind them, and how the numbers were tested.

| Layer | What it is | Who sees it |
|---|---|---|
| Skill rating | Glicko-2: a number around 1500, plus how sure the system is about it | the server only |
| Rank | one of 18 named steps, moved by fixed rules from the skill rating | everyone |

There are two reasons for having two layers. A rating that moves after every match feels noisy in a game with as much luck as Zole, and a rank with rules for moving is calmer. Hiding the number also stops players from obsessing over ±3 points.

Each mode (Hot Potato, Jackpot, All-In) has its own rating and its own rank. Casual tables change neither.

Code: [rank_system.gd](../scripts/net/rank_system.gd) (rules), [glicko2.gd](../scripts/net/glicko2.gd) (rating), [player_store.gd](../scripts/net/player_store.gd) (stored state), [rank_badge.gd](../scripts/view/rank_badge.gd) (emblems), [rank_sim.gd](../tools/rank_sim.gd) (simulation), and the `test_ranks` checks in [run_tests.gd](../tests/run_tests.gd).

## 1. The hidden skill rating (Glicko-2)

Each player has three numbers per mode:

- **r**, the rating. Everyone starts at 1500. If A's rating is 200 above B's, A is expected to finish ahead of B about 76 % of the time.
- **RD**, the rating deviation: how unsure the system is about r. It starts at 350 (knows nothing) and shrinks as the player plays; the minimum is 30. Roughly, the real skill is within r ± 2·RD.
- **σ**, the volatility: how erratic the player's results are. It starts at 0.06, with τ = 0.5.

**A 3-player match as pairs.** Glicko-2 rates one-on-one games, so a match is split into the three pairs of players. Within each pair, whoever has the higher final match score wins; equal scores are a draw. So 1st place wins against both others, 2nd wins against 3rd and loses to 1st, and 3rd loses both. Each match is one Glicko-2 rating period.

**What moves the rating:**
- Beating a stronger player gains more than beating a weaker one, and losing to a weaker player costs more.
- A player with a large RD (new or returning) moves a lot; one with a small RD moves little.
- Results against opponents with a large RD count for less, because their strength is still unknown.

**Leavers.** A player who leaves a ranked match counts as losing to both others and loses a further 15 rating points.

**Time away.** Every idle day after the first week counts as a rating period with no games. RD grows as RD' = √(RD² + (σ·173.7)² · days), up to 350. After a month away, an RD of 50 grows to about 71, so the next results move the rating more and it catches up with any change in skill.

## 2. The 18 ranks and their floors

Each rank starts at a **floor**, a rating value. The floors are not fixed numbers: they are set so that each rank holds a planned share of the placed players. The shape is a bell, like CS: most players are in Silver and Gold, and few reach the top three ranks.

| Rank | Share of players | Top % at this rank or above | Default floor |
|---|---|---|---|
| Wood I | 3 % | 100 % | – |
| Wood II | 4 % | 97 % | 1218 |
| Wood III | 5 % | 93 % | 1279 |
| Copper I | 6 % | 88 % | 1324 |
| Copper II | 7 % | 82 % | 1363 |
| Copper III | 7 % | 75 % | 1399 |
| Silver I | 8 % | 68 % | 1430 |
| Silver II | 8 % | 60 % | 1462 |
| Silver III | 8 % | 52 % | 1492 |
| Gold I | 8 % | 44 % | 1523 |
| Gold II | 7 % | 36 % | 1554 |
| Gold III | 7 % | 29 % | 1583 |
| Amber I | 6 % | 22 % | 1616 |
| Amber II | 5 % | 16 % | 1649 |
| Amber III | 4 % | 11 % | 1684 |
| Master | 4 % | 7 % | 1721 |
| Grandmaster | 2.25 % | 3 % | 1782 |
| Legend | 0.75 % | 0.75 % | 1865 |

**Calibration.** The server computes each mode's floors from the ratings of that mode's placed players. If "Gold I" should start at the 56th percentile, its floor is the rating that 56 % of placed players are below. The floors are recomputed when the server starts and after every 50 ranked matches.

Until a mode has 200 placed players, the server uses the default floors in the table. These assume ratings are spread normally around 1500 with a standard deviation of 150, which is a guess between the two simulated cases below.

Recalibration never changes anyone's rank by itself. A rank moves only after a match, by the rules in section 4, so moving floors only affect the next step.

## 3. Placement: the first rank

After the 5th ranked match in a mode, the player gets a first rank:

```
estimate = mean + (r − mean) · spread² / (spread² + RD²)
first rank = rank of the estimate, but at most Gold III
```

`mean` and `spread` describe the population of placed players. They are read back from the floors: the Silver I floor is the 32nd percentile and the Amber I floor the 78th.

**Why shrink toward the mean.** After 5 matches the RD is still about 200, and Glicko-2 starts from a very wide prior (RD 350), so early ratings scatter far more widely than players really differ. In the simulation, ratings after 5 matches had a standard deviation of 200; the long-run spread was about 107.

The formula is the Bayesian answer to this. It treats the population as the prior and the player's 5 matches as the evidence, and it pulls an unsure result toward the average in proportion to how unsure it is.

Example: after 5 good matches, r = 1620 with RD = 200. The estimate is 1500 + 120 · 150² / (150² + 200²) = **1543**, so the player is placed in **Gold I**. Without shrinking, 1620 would be Amber I, capped to Gold III.

**Why a cap.** Five matches of Zole are mostly luck. A player who really is better climbs from Gold III one step per good match, and a lucky beginner does not land among the best and then fall. Counter-Strike caps placements in the same way.

**Alternatives that were tested.** A "cautious" placement that subtracts RD (r − RD) put 42 % of players in Wood and placed them worse than the raw rating did. Shrinking toward the mean placed them better than either.

## 4. Moving up and down

After every ranked match, once the player is placed, the rules are:

- **Up one step** if the match raised the rating **and** the rating has reached the next rank's floor.
- **Down one step** if the match lowered the rating **and** the rating is more than one rank width below the current floor. The width is the distance between the current floor and the floor below it.
- **Otherwise the rank stays.** It moves at most one step per match.

What this means for the player:

- **They never rank down after a match they did well in, and never rank up after one they did badly in.** That follows from the first two rules.
- **Rank flicker is limited.** The one-width buffer below the floor stops a player who sits on a boundary from switching between two ranks every match.
- **A big jump in rating still means only one step.** A player whose rating is far above their rank climbs one rank per good match. Each step-up is a visible event.

The buffer only works downwards, so ranks lean slightly high. In the simulation, about 3 % more players ended up in Amber and above than planned, and 3 % fewer in Wood. This is deliberate: it is a small effect that feels fair to players.

**Inactivity.** After 4 weeks without a ranked match in a mode, the rank shows as "Inactive" until the player plays one again. The rank itself is kept, and so is the right to join tables with a minimum rank. When the player comes back, the larger RD from section 1 lets the rating catch up quickly.

## 5. What players see

- **Profile:** the emblem and rank name for each mode, or "Unranked 2/5" during placement.
- **At the table:** every player's emblem and rank name on their name plate, in ranked and casual matches. They show the rank each player had when the match started.
- **Lobby list:** players' ranks, the table's minimum rank, and the average rank of the placed players at the table.
- **Creating a ranked table:** the minimum rank can be "Anyone" or any rank up to the creator's own. Unranked players can only join tables with no minimum.
- **After a match:** "placement match 3 of 5", "rank revealed: Gold I", "▲ ranked up to Gold II" or "▼ ranked down to Silver III".
- **"How ranks work" page:** all 18 emblems and a short explanation.

The rating, RD and volatility are never sent to players.

## 6. The simulation behind the numbers

[tools/rank_sim.gd](../tools/rank_sim.gd) simulates 1200 players playing 60 ranked matches each, with random tables of 3. Run it with `godot --headless --path . -s res://tools/rank_sim.gd`.

**The model.** Every player has a hidden true skill s drawn from N(0, 1). A player's final score in a match is `W·s + luck`, where luck is drawn from N(0, 1). W says how much skill counts against the cards:

- **W = 0.45:** a player one standard deviation better finishes ahead about 62 % of the time. This is a guess at Zole, a game with a lot of luck.
- **W = 0.8:** a game with more skill.

**The measures:**
- "Off by": how many ranks a player's rank is from the rank their true skill deserves, on average.
- "Within 1": the share of players whose rank is at most one step from that.
- "Changes": how often a player's rank changes per match, measured over the second half of the simulation.

| Case | Placement | Buffer | Off by after 5 | after 20 | after 60 | Within 1 after 60 | Changes |
|---|---|---|---|---|---|---|---|
| W 0.45 | raw rating | 0.5 | 3.26 | 2.12 | 1.47 | 59 % | 26 % |
| W 0.45 | **shrunk** | 0.5 | 2.98 | 2.00 | 1.45 | 61 % | 26 % |
| W 0.45 | **shrunk** | **1.0** | 3.01 | 2.22 | 1.57 | 56 % | **18 %** |
| W 0.8 | raw rating | 0.5 | 2.80 | 1.47 | 0.92 | 80 % | 12 % |
| W 0.8 | **shrunk** | 0.5 | 2.39 | 1.42 | 0.91 | 78 % | 13 % |
| W 0.8 | **shrunk** | **1.0** | 2.37 | 1.47 | 1.00 | 75 % | **8 %** |

**Chosen: shrunk placement and a buffer of 1.0.** With W = 0.45, the rank changes in about 1 match of 5 instead of 1 of 4, and accuracy is only slightly lower.

**What the numbers say honestly:**
- In a game with as much luck as Zole, no rank system can be exact after a few matches. After 60 matches, about 6 players in 10 are within one rank of where their true skill belongs.
- A rank becomes reliable over dozens of matches, not five. This is the main reason for capping placement and moving at most one step per match.

## 7. Once real players exist

These numbers are starting points to measure and tune, not facts about Zole.

- **Measure W from real matches.** Compare a player's results in their odd and even matches (split-half reliability), or measure how well the rating before a match predicts its result. Then rerun the simulation with the real W.
- **Watch the real rank distribution against the planned shares.** Recalibration should keep them close; a large gap means something is wrong.
- **Watch how often ranks change.** If players feel stuck, lower the buffer; if ranks flicker, raise it. The constants are at the top of `rank_system.gd`.
- **Collusion.** In a 3-player game, two players can work together against the third. Planned countermeasure, from the multiplayer design: scale down rating changes after many ranked matches between the same three players within 24 hours.
- **Seasons** (optional, later). Each season could keep the rating but widen RD a little and replay 1–2 placement matches, like CS's season resets.

## Constants

| Constant | Value | Meaning |
|---|---|---|
| `PLACEMENT_MATCHES` | 5 | ranked matches per mode before a rank is shown |
| `PLACEMENT_CAP` | 11 (Gold III) | highest possible first rank |
| `DEMOTE_BUFFER` | 1.0 | rank widths below the floor before a step down |
| `INACTIVE_DAYS` | 28 | days without a ranked match before the rank is hidden |
| `IDLE_GRACE_DAYS` | 7 | idle days before RD starts to grow |
| `MIN_CALIBRATION` | 200 | placed players needed to calibrate floors from real data |
| `DEFAULT_MEAN`, `DEFAULT_SPREAD` | 1500, 150 | the assumed rating distribution before that |
| `CALIBRATE_EVERY` (store) | 50 | ranked matches between floor recalculations |
| `LEAVER_PENALTY` (store) | 15 | extra rating loss for leaving a ranked match |
| Glicko-2 | start 1500 / 350 / 0.06, τ 0.5, minimum RD 30 | see `glicko2.gd` |
