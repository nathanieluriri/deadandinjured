# 2. Design

Before designing or building any screen, open every image in `web/design/references/` at full size and read `web/design/studio-notes.md`. They hold the owner's taste: the interface is part of the world, never a panel laid over it. Images 07, 08 and 09 are other games and are for principles only.

## Principles

1. **Everything is an object.** Wood, brass, paper, canvas, clay. No Material widgets, cards, chips, snack bars, dropdowns or glass.
2. **One thumb.** Everything used every turn is in the lower half of the screen.
3. **Never hide the evidence.** Past volleys stay visible while you type.
4. **One continuous take.** The camera travels between places and never cuts, except under reduced motion.
5. **Solid states.** Unavailable is dimmed clay, a padlock or grey clay with the reason in words. Never see-through.

## Look

Reuse the web tokens in one Dart file, `lib/ui/theme/tokens.dart`.

| Role | Value |
|---|---|
| Dead | `#FF5A3C`, on paper `#B3301C` |
| Injured | `#FFB547`, on paper `#9A5C10` |
| Your side, their side | `#E8E0D2`, `#E0583A` |
| Paper, ink on paper | `#EFE8D6`, `#2B241D` |
| Brass light, mid, dark | `#E7C97F`, `#B58D3C`, `#6D4F1C` |
| Selected | `#FFC15A` |
| Painted or stamped words | Stardos Stencil 700 |
| Typed words | Courier Prime |
| Chalk and pencil | Caveat 700 |
| Small print, numbers | Archivo |

All four fonts are under the Open Font License. The repository has them as WOFF2; Flutter needs TTF, so download the originals from Google Fonts and keep `OFL.txt` beside them.

**Lighter than the web.** The web field is hard to read outdoors. Keep the dusk, but raise the exposure, add a warm rim light to both squads, and aim for soldiers that stand out clearly from the ground at half screen brightness.

## The map

```
                      THE ENEMY LINE (commanders)
                               |
 NOTICE BOARD ---- THE TRENCH CORNER ---- MAP TABLE (campaign)
 (leaderboard,       (banner, signpost,        |
  medals)             dog tag, daily code)  WAR ROOM (orders)
                       |            |
              SIGNALS DUGOUT     RADIO POST
              (friends, letters) (quick match)
```

These are the web game's places, plus a campaign map on the war room table and the daily code as a sealed envelope nailed to the signpost.

## Screens

| Screen | What is there | Must do |
|---|---|---|
| **Way in** | The two block logos, the loading bar | Under 3 seconds on a mid-range phone, no tap needed to continue |
| **First launch** | Straight into boot camp, skippable. No sign-in | First shot in under 60 seconds |
| **Trench corner** | Signpost: Campaign, Computer, Friend, Quick match. Envelope: today's code. Dog tag: profile. Book: manual | One tap to play whatever you played last |
| **War room** | Orders dossier, crates and tokens that follow it | Remember your last orders |
| **Campaign map** | Table map with pins, medals beside each | Show the next battle without scrolling |
| **Enemy line** | Three commanders | One tap starts the match |
| **Signals dugout** | Open a room, dial a code, people you have played | Share sheet, QR code, five tiles that accept a paste |
| **Radio post** | Needle searching, your orders on a clipboard | Offer a practice match after 20 seconds |
| **Daily code** | The envelope opens onto the keypad | Result as a shareable card; streak; the day's spread of shots |
| **Dog tag** | Callsign, record, rank, medals, kit, linked accounts, delete account | Delete must be reachable here (store rule) |
| **Match** | Below | |
| **End** | Surrender staged on the field, stamp, telegram, telephone (again), signpost (home), film reel (replay) | Skippable after the stamp lands |
| **Pause** | Clipboard: resume, manual, sound, music, haptics, graphics, quit | Freezes solo matches; shows live clocks otherwise |

## The match, portrait

Phones stay in portrait. A window wider than it is tall (computers, tablets on their side) keeps the field on the left and docks the same console in a column on the right, with the notebook always open. Heights are for a 390 x 844 screen.

```
+--------------------------------------+
| NATTY ##         8:42    SERGEANT ###|  top bar 44, inside the safe area
|--------------------------------------|
|                                      |
|        their squad                   |
|              the field               |  field, about 390
|        your squad, from behind       |
|                                      |
|  [ hint strip, one line ]            |  28
|--------------------------------------|
|  3   5 6 7 8      0 dead   2 injured |  notebook peek: last 3 volleys
|  4   6 7 8 2      0 dead   0 injured |  84, pull up for all of them
|  5   5 9 0 1      1 dead   3 injured |
|--------------------------------------|
|   [5] [0] [_] [_]          [ FIRE ]  |  code drums 56
|   1  2  3  4  5                      |
|   6  7  8  9  0                      |  two rows of 52
|   plane x2   scope   smoke   pencil  |  tools 52
+--------------------------------------+
```

- **Notebook peek.** Your last three volleys, newest at the bottom, always there. Drag up for the full notebook: yours, theirs, and compare. Supply reports appear in it in order. Volleys are numbered 1, 2, 3; supply rows are not counted.
- **Reuse a guess.** Tap a volley to load its digits into the drums.
- **Slot editing.** Tap any drum to change that digit alone. Drag one drum onto another to swap. The web keypad only deletes from the end.
- **Pencil grid.** Long-press a key to mark it out or in, as on the web. The pencil tool opens a grid of 10 digits by 4 spots to cross off or circle. Recon and sniper answers mark themselves, since those are facts you paid for.
- **Firing.** Tap FIRE. An optional setting adds "pull the lanyard": drag down and release. Tap stays the default.
- **Supplies.** Recon: tap the plane, tap a digit. Sniper: tap the scope, tap a soldier on the field, tap a digit. Smoke: tap, confirm. Each opens in the notebook's place, so the field and the keypad stay put.
- **Opponent's turn.** The keypad stays live so you can line up your reply. Their aiming shows as their gun moving.
- **Taunts.** Long-press your own squad.
- **Speed.** A volley plays in about 6 seconds the first three times a player sees one, then 3.5. Tap to hurry. Live play never lets one player's animation hold up the other's clock.
- **Small phones** (320 x 568): two volleys in the peek, 48-point keys. **Tall phones** give the extra height to the field.

## Motion

- Port the web camera: `SHOTS` and moves from `scene/director.js`, springs from `scene/rig.js`, routes from `title.js`. Those numbers were tuned with the owner, so start from them and re-frame only what the new match layout needs.
- **Lean**: tilting the phone shifts the camera by up to 1.5 degrees, smoothed. Off under reduced motion.
- **Moments worth the effort**: the slow-motion first kill, the recon plane from below, the scope, the last stand, the white flag.

## Haptics

| Moment | Feel |
|---|---|
| Key | selection click |
| Fire | heavy, then four light taps as the shells leave |
| Hit on you | heavy for a dead, medium for an injured |
| Your turn | two light taps |
| Code cracked | heavy, pause, heavy |
| Last ten seconds | one light tap a second |

One switch turns them all off.

## Sound

The web game's sounds are synthesised. Render them once to files (see the architecture document) so the app sounds the same. Separate levels for effects, music and ambience. Respect the silent switch and other apps' music. Sound must never be needed to understand an event.

## Words

Short, dry, in the voice of the field. Keep the web game's wording where it exists. Every string goes through Flutter's localisation files from the first day, even with English alone. No em dashes.

## Accessibility

- Every object has a semantic label, role and state. The field announces results: "Volley 5: 1 dead, 3 injured."
- A whole match can be played with VoiceOver or TalkBack.
- Dead and injured never differ by colour alone: the words, plus a skull and a bandage.
- Text follows the system size up to 1.6 times in the notebook, manual and sheets.
- Targets are at least 48 points. The only exceptions are the pencil grid's cells, which must also be reachable from the keypad's long press.
- Reduced motion: fades instead of travel, no shake, no lean, no slow motion.
