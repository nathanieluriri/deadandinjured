# 1. Product

## The promise

The best code-breaking duel on a phone: a clay battlefield you can feel in your hand, a real opponent in seconds, and something worth coming back for tomorrow.

A port of the website would not be worth installing. The app earns its place with five things the web game does not do.

| # | Improvement | Why it matters |
|---|---|---|
| 1 | **Think and type in one view** | On a phone the web game shows either the keypad or the notebook. This is a deduction game: your past volleys are the game, and they are hidden exactly when you need them. |
| 2 | **Play without waiting** | Offline campaign, a daily code, and letters (a match played over days). Today a live match needs both players online at once, and quick match depends on someone else searching. |
| 3 | **A reason to return** | Daily code with a streak, a campaign, ranks, medals, match replays. |
| 4 | **It feels physical** | Haptics on every key, shell and hit, real-time shadows, a camera that leans with the phone, 60 fps. |
| 5 | **It reaches you** | Notifications for your turn, a friend's call, and the daily code. Links that open straight into a room. |

## What the web game gets wrong on a phone

Seen by running the current build at 390 x 844.

| Seen | The app's answer |
|---|---|
| The notebook covers or is covered by fire control | Last volleys always above the keypad, full notebook one swipe up |
| Fire control and the plank take half the screen; the enemy squad is tiny | A shorter console, and a portrait camera framed for this layout |
| The opponent's name is cut to "REC..." | Names get their own row and shrink before they truncate |
| Signpost lettering is small and dim; paper tags overlap each other | Portrait framing closer to the post, brighter paint, tags laid out without collisions |
| Tool icons are small and dark on a dark plank | Bigger objects, rim light, only the tools this match uses |
| The hint slip hangs over the enemy | Hints sit in one reserved strip |
| A callsign without a password lives in one browser only | Session kept in the Keychain or Keystore, and a prompt to link an account after the first win |

## Rules: unchanged

The app plays exactly the web game's rules, defined by `web/src/shared/rules.js` and `game.js`:

- Four different digits. **Dead** is right digit, right place. **Injured** is right digit, wrong place.
- Rock, paper, scissors draw. The winner takes the crates in the orders, the loser one fewer and the first shot. With no supplies on, the winner fires first.
- **Recon**: is this digit in their code? **Sniper**: is this digit in this spot? **Smoke**: their next volley only counts hits. One a turn.
- Orders: each supply on or off, 1 to 5 crates, 5, 10 or 15 minutes with 30, 45 or 60 seconds a turn.
- Last stand for the side that fired second. Three misfires in a row forfeit.
- On time: most dead, then most injured, then fewer shots, otherwise a draw.
- Friend room: the host's orders. Quick match: the draw decides whose orders stand.

If the documents and the code ever disagree on a rule, the code wins.

## Modes

### At launch (version 1.0)

| Mode | What it is | Online |
|---|---|---|
| **Boot camp** | The nine-lesson drill from the web game (`web/src/client/drill.js`), offered on first launch | No |
| **The computer** | Recruit, Sergeant, General, with your orders | No |
| **Campaign** | 24 battles in four fronts, each with fixed orders and one twist (below) | No |
| **Daily code** | One code a day for everyone, seven shots, no supplies, one try. A shareable result with no spoilers | Yes |
| **Quick match** | As the web game. After 20 seconds it offers a practice match while the search goes on | Yes |
| **Play a friend** | Room code, link, QR code, and one-tap calls to people you have played | Yes |

### After launch (version 1.1)

| Mode | What it is |
|---|---|
| **Letters** | A match by post: 24 hours a turn, several at once, a notification when it is your move |
| **Ranked** | Quick match with fixed standard orders, an Elo rating and eight-week seasons |

Ranked waits until quick match has enough players, since an empty ladder is worse than none.

### The campaign

Four fronts of six battles. Each battle has up to three medals: win, win within a set number of shots, win under a special condition.

| Front | Teaches | Example twists |
|---|---|---|
| **The Trench** | Reading dead and injured | No supplies; the enemy opens with a known volley |
| **The Airfield** | Recon and smoke | Every enemy turn is smoked; one crate only |
| **The Marsh** | Sniper and position | Fog hides who fell; the last soldier's digit is given |
| **The Capital** | Everything, on a clock | Five minutes; the General with five crates |

Battles are data (`assets/campaign.json`), not code: enemy level, orders, seed, par, twist flags. Twists reuse engine rules wherever possible. A twist that needs a new engine flag lives in the Dart engine only and must default to off.

## Keeping players

- **Rank by service**: Private to Field Marshal on experience from every mode. Cosmetic only.
- **Medals**: about 30, for example "Crack a code in four shots", "Win from a last stand", "Win without a crate".
- **Kit**: uniforms, flags, stamps and banners, earned by playing. Never an advantage.
- **Replays**: every finished match can be watched again or shared. A replay is the list of moves, not a video, so it costs a few kilobytes.
- **Notifications**, asked for only when they become useful (after a first friend match or a first daily code), each kind with its own switch, at most one reminder a day.

## Fair play

- Bots are never shown as people.
- Solo results are reported by the phone and cannot be trusted, so they never touch the leaderboard or a rating.
- Deduction help that does the thinking (counting the codes still possible, warning that a guess contradicts the notebook) exists **only** in boot camp, against the computer and in the campaign. In matches between people you get the notebook and your own pencil marks.
- The daily code is scored on the server. The answer is never sent to the phone before the try is over.

## Not in 1.0

Ads, purchases, a chat box (six fixed taunts are enough and need no moderation), clans, tablets as a separate design. The web game stays as it is. A desktop app was on this list until the owner asked for every operating system, so Windows, macOS and Linux are in.

## How we know it worked

| Measure | Target |
|---|---|
| First launch to first shot | under 60 seconds |
| Boot camp finished | 70% of those who start |
| Back the next day | 35% |
| Crash-free sessions | 99.5% |
| Frame rate on a mid-range Android phone | 60 fps in 95% of battle frames |
| Store size | under 60 MB |

The percentages are goals to judge by, not forecasts.
