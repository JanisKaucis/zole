class_name TurnClock
extends RefCounted
## A player's personal turn limit, kept for the whole match.
##
## Every decision (bid, burying, playing a card) has two stages:
##   1. Grace: 5-10 s of calm thinking, no countdown shown.
##   2. Warning: a signal (shake / vibration), then 10-45 s more on a visible
##      countdown. When it runs out, a bot makes the move for the player.
##
## A single timeout marks the player as away ("disconnected"): the bot keeps
## playing for them, without waiting, until they report back (come_back()).
##
## Both stages scale with the player's `reliability` (0..1): players who act
## quickly earn more time, players who stall or time out get less.
## Pure logic, so the match server can use the same rules.

const GRACE_MIN := 5.0
const GRACE_MAX := 10.0
const EXTRA_MIN := 10.0
const EXTRA_MAX := 45.0
const START_RELIABILITY := 0.5

const REWARD_QUICK := 0.04      # acted within the grace time
const PENALTY_SLOW := 0.10      # used more than 75 % of the warning time
const SLOW_SHARE := 0.75

var reliability := START_RELIABILITY
var away := false               # timed out and has not come back yet
var total_timeouts := 0


## Calm thinking time before the warning signal.
func grace() -> float:
	return lerpf(GRACE_MIN, GRACE_MAX, reliability)


## Extra time after the warning signal.
func extra() -> float:
	return lerpf(EXTRA_MIN, EXTRA_MAX, reliability)


func total() -> float:
	return grace() + extra()


## Stage at a given elapsed time: 0 = grace, 1 = warning, 2 = timed out.
func stage(elapsed: float) -> int:
	if elapsed < grace():
		return 0
	if elapsed < total():
		return 1
	return 2


## Seconds left on the visible countdown (warning stage).
func seconds_left(elapsed: float) -> float:
	return maxf(0.0, total() - elapsed)


## Updates reliability after a decision. `used` is the time taken in seconds.
func record(used: float, timed_out: bool) -> void:
	if timed_out:
		reliability *= 0.5
		total_timeouts += 1
		away = true
		return
	if used <= grace():
		reliability += REWARD_QUICK
	elif used > grace() + extra() * SLOW_SHARE:
		reliability -= PENALTY_SLOW
	reliability = clampf(reliability, 0.0, 1.0)


## The player pressed "I'm back": they take over from the bot again.
func come_back() -> void:
	away = false
