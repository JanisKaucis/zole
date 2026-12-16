# Ranked multiplayer — design

Status: draft, decisions from 2026-12-06. Open questions are listed at the end.

## Principles

- **Server-authoritative.** Clients only ever receive their own cards. The match server runs the existing rules core (`scripts/core/`) in a headless Godot instance.
- **No bots as opponents in ranked play.** Every seat is a human. A bot only *substitutes* for a player whose turn timer runs out (see Turn timer).
- **Ghost (small zole) is always enabled** in every mode.

## Names (decided 2026-12-08)

Only the game's name, **Zole**, stays Latvian. Every other term is shown in English for now; translations into several languages come later. Code ids (enums such as `Contract.LIELAIS`, mode ids `table` / `pule` / `gm`) keep their old names, only the player-facing text changes.

| Latvian | In the game | Why |
|---|---|---|
| Lielais | **Big One** | literally "the big one": takes the talon and plays alone |
| Mazie / mazais | **Underdogs** / UNDERDOG | literally "the small ones": the two defenders |
| Zole (the game) | **Zole** | the game's name stays |
| Zole (the bid: alone, without the talon) | **Lone Wolf** | one against all |
| Mazā zole | **Ghost** | win by taking no tricks: stay invisible |
| Galdiņš (galds) | **Hot Potato** | nobody wants the tricks: the most tricks loses |
| Pules | **Jackpot** | a pot written down, collected by the next winning soloist |
| GM | **All-In** | no talon: Lone Wolf, Ghost or Hot Potato only |
| Jāņi | **Midsummer** | 91+ points (or held to 30 or fewer); Jāņi is the Latvian midsummer feast |
| Talons, norakt, nomest | talon, bury, throw in | standard card-game words |

## Business model (decided 2026-12-06)

- **Rating only, no coins.** Multiplayer is played for rating, not for an in-game currency. Coins plus rating together would make each other pointless, and coins that can be bought and wagered bring gambling-law and age-rating risks.
- **Free to play** (decided 2026-12-07), to reach as many players as possible. Income only from **cosmetics** (cards, tables, portraits, emotes); nothing that affects play is sold. Agreed plan: a direct-purchase cosmetics shop (no loot boxes), a seasonal pass tied to ranked seasons (free and paid track), a founder pack during Early Access; later clubs/tournaments and a mobile version (same servers, cross-play). No ads on PC, nothing pay-to-win.
- **Platform:** PC (Steam) only for now (decided 2026-12-07). A mobile version may come later, so player accounts must not depend on Steam alone: Steam (and later Google/Apple) log-ins link to our own account.
- Playing against bots is the **tutorial / practice mode**; the real game is online multiplayer.
- **Card styles** (decided 2026-12-08): the player chooses the card face style as well as the back. Paid card styles come as **sets** (face + back in one style); 1–2 sets stay free. Proposal (to confirm): owned faces and backs can be mixed. Rank and suit symbols are always drawn by the game, so every style stays equally readable.

## Accounts (decided 2026-12-08)

Every player has **our own account** (an internal account id). Log-in providers are linked to it; no part of the game depends on one provider.

| Way in | Where | How the server knows who it is | Ranked |
|---|---|---|---|
| **Steam** | PC | the client sends a Steam session ticket; the server verifies it with the Steam Web API (`ISteamUser/AuthenticateUserTicket`) and gets the Steam ID | yes |
| **Google** | mobile, later | Google Sign-In ID token, verified by the server | yes |
| **Apple** | iOS, later (required by the App Store when Google is offered) | Sign in with Apple token | yes |
| **Guest** | everywhere | a random device token kept on the device | **no**: casual tables only |

- A guest gets a generated name ("Guest 4821"), so nobody can play under someone else's name.
- A guest can later **upgrade** by linking Steam or Google; their casual history stays.
- Ranked needs a verified account, so ranks cannot be farmed with throwaway guests.
- One account can link several providers (Steam on PC + Google on a phone = the same player and the same ranks: cross-play).

Prototype status: log-in by name stands in for Steam/Google. **Guest mode works:** generated name, not saved, the server refuses ranked tables, and the UI greys them out.

## Game types: casual and ranked

| | Casual | Ranked |
|---|---|---|
| Opponents | humans, or bots to fill seats | humans only |
| Rating | none | per mode (see below) |
| Leaving | **any time**: the current deal is played out, then the player gets a "Back to lobby" button with the final standings | counts as a leaver (see Turn timer) |
| Length | open-ended | 20 / 40 / 60 minutes |

In single-player (vs bots) the same casual rule applies: "Leave table" finishes the current deal and then returns to the main menu, which acts as the lobby for now. In casual multiplayer the leaver's seat is taken over by a bot, or the table closes if no humans remain.

## Shared table rules

- **Bid buttons**, top to bottom: Ghost, Lone Wolf, Take (Big One), Pass.
- **Legal cards are highlighted** on the player's turn (pulsing glow); illegal ones are dimmed. A card is **never played automatically**, even when only one is legal.
- **Throw-in:** the declarer of a Big One or Lone Wolf may stop on their turn at any time with one click (no confirmation). All remaining tricks and their points go to the defenders, and the deal is scored immediately by the normal rules from the points and tricks the declarer has after the throw-in, no matter when it happens (so throwing in with no tricks is scored as "no tricks"). In ranked play this also covers a timed-out declarer's bot, which throws in once the result can no longer change.
- **Roles are always visible:** the declarer's portrait carries a red banner (BIG ONE / LONE WOLF / GHOST) and the two defenders a blue UNDERDOG banner. Hot Potato has no teams, so no banners.

## Modes and ranks

| Mode | When everyone passes | Rank |
|---|---|---|
| Hot Potato | Hot Potato | own rank |
| Jackpot | a common jackpot is written | own rank |
| All-In (Lone Wolf, Ghost or Hot Potato) | Hot Potato; nobody may take the talon as the Big One, and the loser pays each other player **1 per trick the loser took** | own rank |

All-In replaced the earlier "redeal" option (decided 2026-12-07). In the ordinary Hot Potato mode the loser still pays a fixed 2 to each other player. Ties in both: equal tricks → more card points loses; fully tied → each tied player pays the third (All-In: their own trick count).

Each mode has a **separate rank**, shown like Counter-Strike's competitive ranks (decided 2026-12-07): 18 ranks from Wood I to Legend, nobody has one at first, and **5 ranked placement matches** in a mode reveal it. Behind the rank is a hidden **Glicko-2** skill rating per mode; players see only ranks, never the number. A 3-player match is scored as three pairwise results by final match score: 1st beats 2nd and 3rd, 2nd beats 3rd. Equal final scores count as a draw for that pair.

The full method (placement, moving up and down, rank floors, inactivity) and the simulation behind its numbers: **[ranks.md](ranks.md)**.

- Entry checks use ranks: a ranked table may require a minimum rank, at most the creator's own. Unranked players can join tables without a minimum.
- Seasons and leaderboards (global and per country) can be added later.

## Match length (time-based)

A ranked match lasts a chosen time: **20, 40 or 60 minutes**.

- When the time runs out, play continues until the current **round** of 3 deals is complete. That way every player has dealt the same number of times. No new round starts after that.
- In Jackpot mode, jackpots still open at the end are settled by a fixed rule (see Open questions).
- Final placement is by total score. Tie-breaks: more deals won as soloist, then fewer personal pools, then a shared place (a draw in rating).

## Lobbies

**Browser list:** each row shows
- players seated (x/3) with their avatars and ranks for this mode;
- mode, duration and turn-timer settings;
- minimum rank, plus the average rank at the table;
- status (waiting / ready check / in progress);
- later: region and ping.

Filters: "only lobbies I can join", mode, duration, rank range. Lobbies you cannot join (rank below the minimum) are shown greyed out.

**Creating a lobby:**
- mode, duration;
- minimum rank, which can be no higher than the creator's own rank;
- public or private (invite Steam friends). Private lobbies **may be ranked** (decided).

**Start:** the host can remove players before the start. There is a ready check, and the match starts when all 3 are ready.

## Quick match

There is one queue per (mode, duration).

- The matchmaker looks for 3 players with close hidden ratings. The allowed rating spread starts at ±100 and grows by 50 every 15 s of waiting.
- With a small player base, a quick-match player can also be placed into a compatible **open public lobby**: same mode and duration, meets the lobby's minimum rank, and close in rating to the players already seated.
- The client shows an estimate of how many players are searching in each queue.

## Turn timer (two stages, adaptive)

Every decision (bidding, burying, playing a card) has two stages:

1. **Grace: 5–10 s** of calm thinking. No countdown is shown.
2. **Warning:** a signal (the portrait and the hand shake; gamepads and phones vibrate), then **10–45 s** more on a visible countdown ring with seconds around the portrait. When it runs out, **a bot makes the move** for the player.

Both stages scale with the player's personal *reliability* (0–1, starting at 0.5 = 7.5 s + 27.5 s), kept for the whole match:

| What happened | Change |
|---|---|
| Acted within the grace time | reliability +0.04 (more time) |
| Used more than 75 % of the warning time | reliability −0.10 |
| **Timed out** | reliability halved, and the bot moves |

So a reliable player drifts toward 10 + 45 s, while one who stalls drops toward 5 + 10 s. Rules live in `scripts/core/turn_clock.gd`, so the match server uses the same code; the server owns the clock.

- **One timeout = away.** After a single timeout the player is shown as **disconnected** (a "no connection" sign and a DISCONNECTED ribbon over the portrait). From then on the bot plays for them **instantly**, without any timer, until they press **"I'm back"**.
- **Real disconnects** look and work the same; on reconnecting the player also has to press "I'm back".
- **Leaver:** still being away when the match ends marks the player as a leaver: last place plus an extra rating penalty. The other players are rated normally.
- In single-player casual games the timer can be switched off in the menu.

## Collusion (3-player risk)

Two players can team up against the third. This is more likely now that private ranked lobbies are allowed.

- Limit rating gains between the same trio: after N rated matches together in 24 h, rating changes are scaled down.
- The server stores every deal (deck, bids, plays) so matches can be replayed and reviewed. There will also be a report button.
- Flag pairs whose results against third players look abnormal (for example, a player consistently feeding points to one partner).

## Architecture

```
Steam client ──(Steam auth ticket)──▶ Backend API ──▶ PostgreSQL
      │                                 │  accounts, ratings, lobbies, queues
      └────── WebSocket ──────────▶ Match server (headless Godot, rules core)
```

- **Backend:** log-in through Steam (later Google/Apple) or as a guest, lobby list and quick-match queues pushed live, rating updates, history.
- **Match servers:** run matches. Many matches per process; scale by adding processes.

### Prototype (step 1, built 2026-12-07)

One Godot project holds the client and the server:

| Part | File | What it does |
|---|---|---|
| Protocol | `scripts/net/net_protocol.gd` | JSON messages over WebSocket; the full message list is in the file header |
| Server | `scripts/net/lobby_server.gd`, `scenes/server.tscn` | log-in by name, lobby browser, create/join/leave, ready check, starts matches, saves ratings |
| Match | `scripts/net/match_room.gd` | server-authoritative game using the rules core; turn clocks, away/"I'm back", substitute bot, round-based match end, reconnect snapshot |
| Ratings | `scripts/net/glicko2.gd`, `scripts/net/player_store.gd` | Glicko-2 per mode; players stored in a JSON file (stand-in for PostgreSQL) |
| Ranks | `scripts/net/rank_system.gd`, `scripts/view/rank_badge.gd`, `tools/rank_sim.gd` | visible ranks, placement, rank floors; the emblems; the simulation behind the numbers |
| Client | `scripts/online/online_main.gd`, `scripts/online/lobby_ui.gd`, `scenes/online.tscn` | connect screen, table browser, create dialog, ready check, online table; opponents' cards are placeholders until revealed |
| Test bots | `scripts/net/bot_client.gd`, `scenes/bot_client.tscn` | headless clients that join tables and play random legal moves |

How to run:
- **Alone:** main menu → *Play online* is the normal path; `godot --path . res://scenes/online.tscn -- --demo` starts a server and two bot players inside the window.
- **Several windows / LAN:** `tools/run_local.ps1` (server + windows + optional bots).
- **Automatic test:** `godot --headless --path . -s res://tests/net_test.gd` plays a full ranked round with three bot clients, including a timeout.

Not yet in the prototype: quick match, leaderboards and history, host kicking players, Steam/Google log-in (names are not protected; guests work), TLS, a real database.

**Tables (sketch):**
- `accounts(id, name, country, created_at, guest)`
- `account_links(account_id, provider, provider_user_id)` — provider = steam / google / apple / device
- `ratings(account_id, mode, rating, rd, volatility, matches, rank, last_ranked_at)`
- `matches(id, mode, duration, private, started_at, ended_at, status)`
- `match_players(match_id, account_id, seat, final_score, place, rating_before, rating_after, rank_before, rank_after, timeouts, leaver)`
- `deals(match_id, deal_no, dealer, deck, bids, discards, plays, result)` — used for replays and anti-cheat

## Open questions

1. Pules mode at the end of a match: what happens to **open pools**? Proposal: common pools are dropped, and each personal pool costs its owner the personal pool value, split among the other two players.
2. Should quick match offer all three durations, or a single standard one (for example 40 min) so the queues don't split a small player base?
3. ~~Should a move with only one legal card be played automatically?~~ Decided: no, never; legal cards are highlighted instead.
