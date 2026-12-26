<p align="center"><img src="brand/logo.png" width="160" alt="Wspr logo"></p>

# Wspr

A HUD for Tower Defense X: your towers with live stats, auto-replace for towers that die, automatic abilities, wave skip, an upgrade queue, a strategy recorder with a step-by-step guide, notifications, and a small status card while the window is hidden.

## Load it

Run this in your executor while in TDX:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/WsprOM/TDXHub/main/Wspr.lua"))()
```

Run it in the TDX lobby or in a match. Wspr only runs in Tower Defense X: in any other game it doesn't load and only shows a notification saying why. In the lobby it opens a smaller window with auto join (see below), and it starts by itself when you join a match, and again in every match after that, even if your executor's auto-execute doesn't run after a teleport. If you'd rather it stays hidden in the lobby, switch off **Open in the lobby** in Settings → Starting up and it only shows a notice there, like before 1.5.0. It always loads the newest version. Right after an update, GitHub can serve the old copy for a few minutes. Press **RightShift** to show or hide the window and **End** to unload Wspr. Your settings are saved in `Wspr.json` in your executor's workspace folder, so updates don't reset them.

## The window

The sidebar has five entries. The pages that belong together are **tabs** of one entry, in a row at the top, and an entry opens on the tab you used last. **Towers** always opens on My towers.

- **Overview**: a live match board. A big dial with the waves and your base, your cash as a line with what you earn in a minute, the guide's next step, every automation with its switch (replacing, upgrades, targeting, abilities, wave skip) and what it did, what just happened, and whether Wspr found the game's tower list and remotes.
- **Towers**
  - **My towers**: a card for every kind of tower you have, with its picture, levels, health and what Wspr does with it. Click one to see every single tower of that kind and to switch things for all of them. **One by one** shows the list: sort by hash, name, level or stats, search by name or `#hash`, and click a row to open the inspector.
  - **Setup**: one card for each of your towers, folded until you click it. The card has everything Wspr does with that tower: replace it when it dies (and the least money to have first), the levels to upgrade it to, which enemies it goes for, and its abilities: their keys, what they're aimed at (enemies or your own towers), from which wave, and with how many enemies. Helicopters can follow the enemies by themselves (Auto follow). The line under a folded tower says what's set up. The four main switches are at the top.
  - **Queue**: towers waiting to be replaced and why, the upgrades Wspr will buy next, and this match's numbers. To upgrade just one tower, open it on **My towers** and add it from there.
- **Strategy**
  - **Strategies** (beta): record a match (every place, upgrade, targeting change, ability, sell, skip vote and game speed change, with its wave and cash), make one from a plan with **Add strategy** (type the steps, click where the towers go), follow a saved strategy step by step with **Guide**, add your own notes and map drawings to its steps, and share strategies with friends as a code. Every move is yours, unless you switch on **Auto upgrade** on the guide card: then you place the towers, and Wspr buys their levels and sets their targeting.
  - **Planner** (beta): plan a strategy on a picture of the map from above, alone or for a team of 2 to 4. Draw areas and lines, place tower pictures with their levels, targeting and range, add arrows, text and icons, write the strategy as text wave by wave, and share the plan as a code or a picture. **Make a strategy** turns it into steps for the guide. In a match you can also draw on the real map, and **Hide the voting screen** keeps the vote for the difficulty out of your way while you do. It only draws: nothing is sent to the game.
  - **Battle log**: every match recorded by itself: map, mode, time, game speed, each wave with cash and base health, every move and how it ended. Save any battle as a strategy to follow it again with Guide.
- **Match**
  - **This match**: the match right now, **Wave skip** (click the waves to skip or to keep), **Auto repair** on maps where the base can be repaired, your cash goals, the **Victory screen** that shows how it went when a match ends, and **Back to the lobby**.
  - **Players**: everyone in your server with their loadout as tower pictures.
- **Settings**
  - **General**: sections you click to open: appearance, your **shortcut keys**, the **status card** (what it shows, its size, how see-through it is), tags, glow and notifications, starting up, and troubleshooting with reset.
  - **Theme**: 10 colour themes (Runic Violet, Runic Crimson, Midnight, Graphite, OLED, Abyss, Forest, Nebula, Ember, Mocha), 8 gradient themes (Aurora, Sunset, Ocean, Synthwave, Emerald, Inferno, Twilight, Glacier) and 9 accent colours. They change straight away.
  - **Profiles**: a setup per strategy, switched in one click.
  - **About**: version, what your executor supports, and **Copy report**.

**Minimise** (–) folds the window into a small star seal. Drag it anywhere, click it to open Wspr again. In a guide its ring fills up and its blades light up one by one, it turns green when it's your turn and yellow when the game waits for your vote. A red dot means it's recording, an amber one that a tower waits to be replaced.

**Search Wspr**, at the top of the sidebar, finds any page, switch or section: type "skip" or "tags" and click the result (or press Enter), and Wspr goes there and lights it up.

Saved strategies, plans and battles have their own **search** and a **map** button, and in a match the ones for the map you're on come first. The **star** keeps a strategy or plan on top, **•••** renames or copies it, and **Delete** shows an **Undo** button for 8 seconds.

In the lobby the window only has what makes sense there: **Auto join**, **Strategy** and **Settings**.

- **Auto join** (beta): pick Matchmaking, Party or Solo and a mode, and Wspr joins for you after a short countdown. Every mode is built in.
- **Strategy** (beta): look at, share and import strategies, and **Equip** a strategy's towers. Recording and the guide need a match.
- **Planner** (beta): the same as in a match, except drawing on the real map.
- **Battle log**: your last matches, to look through or save as strategies.
- **Theme**, **Settings** and **About**.

The buttons at the top right work like a Windows window: **–** folds Wspr into a small star seal, **⛶** makes the window bigger, and **×** closes Wspr (click it twice). Drag the window by the strip along the top, the sidebar or any page header.

## Changelog

Versions are `major.minor.patch`, with `-alpha` or `-beta` while Wspr isn't stable yet. The number shown next to the name in the sidebar, on the About page and at the top of a Copy Report is the `VERSION` line near the top of `Wspr.lua`.

- **alpha**: every feature is written, but it hasn't been proven in real matches. Expect things to be detected wrong.
- **beta**: it has run in real matches and mostly works; only bug fixes left before 1.0.
- **1.0**: stable.

### 1.55.1
**Strategies are whole again** when Wspr was loaded a second time during a match, and the Towers page no longer crashes with an Aviator. Tested in a test copy of the game, not in a live match yet.

**Fixed**
- **Missing steps in a strategy.** When you loaded Wspr again in the middle of a match (for an update, for example), the battle log began a second battle, and a strategy made from it had none of the steps before. Now the recording goes on where it was. Towers you placed and levels you bought while Wspr was away are taken in as well.
- **Battles that were saved in two halves are joined** the next time Wspr loads, and so is a strategy you made from the second half, as long as you didn't change its steps. The halves as they were stay in `Wspr_battles_old.json`.
- **My towers:** opening the card of a tower with an ability that needs no aiming (Aviator, EDJ...) stopped the page. Such an ability now has its own switch there.
- After loading Wspr again, auto-replace knows the exact spot of the towers it saw you place. A flying Aviator isn't put back where it just happened to be.
- The battle log no longer shows a wrong game speed like 17.32x.

**New**
- When Wspr was loaded in the middle of a match and has no first half, the battle log says from which wave on it recorded, and so does saving it as a strategy.
- The test report lists the spots the game refused for an ability, with the enemy it was aimed at.

### 1.55.0
The **planner's tools have sounds** too, on the map picture and when you draw in a match, in all three styles. Tested in a test copy of the game, not in a live match yet.

**New**
- **Every tool has its own note** when you pick it, with the mouse or with its number.
- **You hear what you draw:** each corner climbs a note, a finished shape rings, an arrow flies and sticks, a tower or an icon lands, text is written.
- **The pen has a sound while it moves.** It rests when your hand rests and ends when you let go.
- **Changing the plan:** picking something up, putting it down, deleting, undo and redo each have a sound. A tower's levels in the plan play the same notes as on its Setup card.
- **Two more switches** in Settings > General > Sounds: the planner's tools, and the pen by itself.

**Changed**
- The style you picked gets a second small download (up to half a MB), once. The sounds you have already aren't downloaded again. If the second one fails, everything but the planner still sounds.
- When the drawing bar in a match can't do something, you hear that as well as read it.

### 1.54.0
Wspr has **sounds**: short runic ones for what happens, in three styles you can switch between. Tested in a test copy of the game. Whether every executor plays them isn't known yet: if yours can't, Wspr stays silent and everything else works as before.

**New**
- **Three styles: Crystal, Stone and steel, Old voices.** Settings > General > Sounds. Click one to pick it and hear it, with a light that runs through it while it plays. The style you pick is downloaded once (up to 1 MB), the others only when you pick them.
- **What you hear:** your turn in the guide, a vote that waits, a tower that dies, a tower that's back, something that didn't work, victory and defeat, the loading screen opening, Wspr folding into its seal and opening again, the mouse on the seal, buttons and switches.
- **Every level has its own note.** Slide along a line of runes and it climbs, up to the burst on the last level. When the other path falls back, you hear that too.
- **Volume:** Quiet, Medium or Loud. **A switch for everything, and one for each of ten moments,** each with a small button to hear it first.

**Changed**
- Nothing gets loud in a busy match: when several towers die at once you hear it once, and a guide step or a vote is said once, not over and over.
- The test report has a line about the sounds.

### 1.53.0
**Auto follow** for the helicopters: Wspr flies them after the enemies by itself, the way it moves the Hangar's Patrol. Works with the Scout Helicopter, Helicopter, Cryo Helicopter and Jet Trooper. Tested in a test copy of the game, not in a live match yet.

**New**
- **Auto follow on the tower's Setup card.** Switch it on and choose who it follows: **First, Last, Strongest, Weakest, Closest, Biggest crowd, Bosses only** or **Your spot**, where it stays. You can also say from which wave. It's off until you switch it on, because it moves your tower.
- **It flies ahead.** A helicopter needs time to get there, so Wspr sends it to where the enemies will be, along the path, by how fast this helicopter flies and how fast they walk.
- **It doesn't fly to and fro.** On Strongest it stays with the one it's on until that one is gone, or another is clearly stronger. With two crowds of about the same size it stays with the one it's at.
- **Move it yourself and Wspr waits 15 seconds** before it takes over again.

**Changed**
- This used to be the ability **Move to location** on the card. The game's name is still on the line below, and what you had saved for it stays.
- **How many enemies a helicopter reaches** now comes from its own range at its level, instead of one fixed number.
- While Auto follow is on, **Follow player** and **Move to first enemy** of the same tower don't go by themselves, so they don't pull it away. Their line says so.
- When the game says no for a moment (a stunned helicopter), Wspr tries again later instead of stopping for the rest of the match.

### 1.52.0
A new way to pick how far your towers upgrade: click the level you want on a line of runes. No more + and -, and never above what the game allows. Tested in a test copy of the game, not in a live match yet.

**New**
- **Two lines of runes on every tower's Setup card, one for each path.** Click a level and the light runs up to it. You can also hold and slide along the line. The diamond at the start means 0.
- **The last level bursts:** a ring, rays and a star around it, and a light that runs along the whole line.
- **Only one path can go past level 2, and Wspr now shows it.** Levels that are shut have a small lock. Click one anyway and the paths swap: 5-2 becomes 2-5, and a line of text says what happened.
- **5-2, 2-5 and Clear** set both paths with one click.
- A green **now** marks the level your towers have already reached.

**Changed**
- **The rest is under More:** a first stop all of them reach before any goes further, how many of them to send there, and Split. The first stop is shown as a small star on the line.
- **The Upgrade queue on a tower's own panel** (My towers) has the same lines. It can't go below the levels the tower already has.
- Goals are written as 5-2 now.

**Fixed**
- **A goal could go above level 5,** or past level 2 on both paths, which no tower can reach. Goals saved that way are lowered to what the tower can get. Towers with fewer levels, or only one path, stop where they end.

### 1.51.0
Wspr aims abilities by itself, at enemies and at your own towers. How each ability works comes from the game's own data. Tested in a test copy with that data; in a live match only the calls themselves were seen, not Wspr making them.

**New**
- **Abilities that go on one of your towers need no teaching:** Medic's UBER and KRITZ, and the Hotdog Stand's Big Hotdog. Choose **Most damage**, **Lowest health** or **Towers you pick** (the first one you click goes first). Wspr leaves out towers that are too far away, can't be healed or shielded, or are moving.
- **Abilities that help your towers:** the Combat Medic's Medic Drone and the Ghost's grenade, which hides towers. They go where the **most towers** are, on the lowest health, the most damage, towers you pick, or your own spot.
- **Two more ways to aim at enemies:** **Weakest** and **Bosses only**, next to the biggest crowd, first, last, strongest, closest and your spot. A boss is known by its boss music, by the game's data about it, or by its name. If the game never shows any of those, an enemy with ten times the usual health counts as one.
- **Wait for the right moment, for each ability:** at least so many enemies in range (or on the map, or near that tower), and only from a wave you choose. When nothing fits, it waits, and its line says what for.
- **The real size of each ability** decides where the biggest crowd is: a grenade is 4 wide, a drone 12 to 20.
- Abilities show up on a tower's card before you've placed it.

**Changed**
- **An ability that costs money each time, or sends the tower somewhere else, waits until you switch it on:** the Hangar's Frogfoot, the helicopter's Move to first enemy and Follow player, and the Aviator's Switch flight pattern. Before, they went by themselves.
- UBER and KRITZ can both be on the same tower. Two Medics still don't use the same one on the same tower.
- With nothing picked, an ability for one tower goes on the tower with the most damage.

**Fixed**
- **The main abilities switch also stops the ones that go on a tower.** The page said "Paused", but they went on.
- The Ghost's grenade was aimed at enemies, although it's for your own towers.
- A tower the game keeps refusing is tried after the others, and Wspr says why it was refused.

**Still yours**
- Psycho Slayer's jump, and turning or moving a tower: how the game sends those was never seen.
- Abilities along a line (Tan Bomber, Phantom, B1 Lancer, MLRS): use one yourself once, then Wspr keeps that direction.

### 1.50.0
Auto join knows TDX's new PLAY screens, and nobody has to teach it anything. Tested in a test copy of the new lobby. What TDX does after the very last press wasn't seen in the live game yet, so Wspr handles each way it could go.

**New**
- **Every mode is built in,** for Matchmaking, Party and Solo: Easy, Intermediate, Elite, Expert, Nightmare, Endless, Xenon Invasion and the 15 past events. Pick one on the Auto join page and press **Join now**, also right after loading Wspr for the first time.
- **Wspr presses the game's own cards:** PLAY, Solo or Find A Team, Survival or Events, and the mode. If the match doesn't start after that, it presses the game's Start button, and only when there is none it asks the server itself, after the server has confirmed the mode.
- **New events are added by themselves** when you open PLAY, Solo, Events in the game.
- **It says why it can't join:** a locked card (with the game's reason), an event that isn't there, or someone else leading your party.
- The test report has **LAST JOIN**: each step of the last join, with its time.

**Changed**
- What you taught on the old screens stays saved, but no longer goes before what's built in, because those screens are gone. What you teach on the new screens does.
- While the game is looking for players, Wspr waits as long as it takes instead of trying again after 3 minutes.
- **Cancel** also closes the PLAY screen and stops the search, even right after the last press.

### 1.49.1
The newest maps and the newest tower.

**New**
- **Four more maps in the list:** Cyber Quarters, Midnight Road, Space 303 and Xenon Invasion.
- **Space 303 has its picture from above** in the planner, in the sharp version too. The other three don't have one yet: you plan those on a grid.
- **Eradicator II+ (Eradicator MK 2+)** has its picture, and it's in the tower list of the planner and the strategy maker. The game calls it "Eradicator II" in a match, so that's the name Wspr shows.
- When you write a plan or a strategy you can call it Eradicator II, Eradicator II+, Eradicator MK 2+ or just Eradicator.

### 1.49.0
The minimized Wspr is a star seal now: a steel ring with four blades, stars that go round on it, and a big W that stands out of it.

**New**
- **It moves.** Minimizing: the window shrinks into it and the blades strike into place one after the other. Opening: the blades shoot out, the ring bursts open and the window grows out of it.
- **It answers the mouse.** The blades come out, the ring speeds up and a light runs over the W. The W leans towards the mouse, and the blade on that side reaches out further. While you drag it the blades are folded in; they strike out again where you let go.
- **It shows how far the guide is.** The ring fills up with every step, and a blade slams into place with each quarter.
- **Your turn:** everything turns green and the blades beat until you've done the step.
- **The game waits for a vote:** yellow. At the vote before a match the ring runs down with the game's own countdown, once Wspr can read it.
- **The drawing bar in a match** has a small one. Its ring fills up with what you draw.

**Changed**
- The W is much bigger than on the rune stone, and there are no tiny symbols any more. Everything is drawn at twice the size it's shown at, so it's sharp on a 4K screen.
- It takes the colour of your theme, and it stands still when Animations is off.
- The rune stone is still there as a stand-in: if the seal's picture can't be loaded or something in it fails, Wspr goes on with the stone.

**Fixed**
- Opening Wspr with its key while the mouse was on the minimized button left the small "Open Wspr" label hanging on the screen.

### 1.48.4
What a test in a real match showed.

**Fixed**
- **Clicks went through Wspr's window.** A click on an empty part of it also reached the game, so a tower in your hand was placed underneath. The status card had the same fault.
- **An opened tower card was cut off** at the right, with its switches half outside the window. So was the count beside "On this plan" in the plan window.
- **"Not placed yet" in Setup** for a tower that stands on the map but has no ability at its level yet.

**Changed**
- **Wave skip leaves the last wave alone**: there's no next one to skip to. If the game asks anyway, it still votes.
- **Wave skip says "already voted"** when the vote came from you or from the game's own auto skip, and not from Wspr.
- **The status card** no longer shows "0 upgrades" beside Auto-replace. Only towers that were upgraded again after a replacement are counted there.
- **A plan with drawings from a match** says so in the plan window, instead of "Empty so far".

### 1.48.3
Plans open again, a lost Endless match says so, and a check of everything else.

**Fixed**
- **A plan didn't open, and Start drawing did nothing.** Roblox refused the hint on the plan's name, and the window stopped there. The same fault hid the drawing bar.
- **Endless said Victory after a defeat.** The game shows its victory picture there whatever happened, so Wspr goes by the wave now: reaching the last one is a win, anything before it a defeat. Endless battles saved wrongly as won are put right in your battle log.
- **After a rewind** the battle goes on, and its second end counts.
- **Targeting set by Wspr didn't show on the tower.** The game only tells you about your own clicks, so its window kept the old choice, and Wspr could think the game had refused. This goes for auto targeting, the guide and replaced towers.
- **Targeting is named** in recordings ("Last" instead of "option 1").
- **"Wave 50" at the bottom while everyone was still voting.** It says that it's waiting for the match to start.

**Changed**
- **Towers always opens My towers**, with the tower cards. It used to open the tab you were on last, so the cards were easy to miss.
- **Switching auto targeting on** tries again what the game refused before.
- **A strategies or battles file that can't be read is kept** as a copy with "_damaged" in its name, as plans already were, and saving never writes over a file that wasn't read yet.

### 1.48.2
Fix for the main switch of auto-ability.

**Fixed**
- **Switching auto-ability off and on did nothing for an ability that had stopped.** After the game said no a few times, Wspr held that ability back, and the main switch didn't change that. Now switching it on starts every ability afresh, straight away.
- **It says when an ability is off on its own card.** The main switch leaves a bounty or Patrol off when you switched it off yourself. Now a message tells you, with **Turn on** right there, and it's also written under the main switches on the Setup tab.

### 1.48.1
Fixes for the upgrade queue and Golden Mobster's bounty.

**Fixed**
- **Towers went to the upgrade queue, but nothing was bought.** The main Upgrades switch was off, and Wspr hardly said so. Now the Queue page shows a notice with **Turn it on**, every waiting tower says "not bought: upgrades are off", and the Overview says "Off, 3 waiting".
- **Queueing a tower yourself, or switching on a goal, switches upgrades back on**, and Wspr tells you.
- **One tower that couldn't be upgraded held up all the others**, for example while it was rebuilding or using its ability. The others go first now, and it gets its levels when it can. A tower you're still saving up for keeps its turn.
- **Golden Mobster's bounty was refused by the game.** Wspr aimed at the strongest enemy on the whole map, far out of its reach. Now it picks the strongest enemy it can reach, aims exactly on the path, and skips enemies that already have a bounty.
- **Your key for the bounty** works at every level of the tower, and also when Wspr's own aiming is off. Before it only worked for the 45% bounty.
- **After four refusals an ability stopped for the rest of the match.** Now it takes a short break and tries again, and says what the game answered.
- **A replacement that died the moment it was placed** wasn't put back.

**Changed**
- **An ability whose name changes with its level is one ability now**, so your key, your pick and its switch stay when the tower gets better (the 20%, 30% and 45% bounty, or Medic's UBER). What you had set is kept.

### 1.48.0
When a match ends, a victory screen shows how it went.

**New**
- **Victory** and **Defeated**, over the whole screen: the ring of runes draws itself, the W's four blades fly together, and the word comes out of runes. When you lose, the W breaks.
- **How it went**: your time, the base, how many towers you placed and how many Wspr brought back, and the repairs (or your upgrades, on maps without repairs).
- **Beside your last wins** on the same map in the same mode, with **NEW BEST** when you were faster. After a defeat it shows how far you got the times before.
- **Your cash wave by wave**, or the base when you lost. Move the mouse over the line to see each wave.
- **Save as strategy**, **Open the battle log** and **Back to the lobby** right there. A click anywhere else closes it.
- **See it any time**: Match → This match → The lobby → **Show it**. You can switch it off there too.

**Changed**
- **Back to lobby after the match** waits 20 seconds instead of 5 while the victory screen is on, and counts down on it. The button on it leaves at once, and opening the battle log from it gives you 2 more minutes. With the victory screen off it's 5 seconds, as before.
- A saved battle's time stops when the match ends. Before, the time on the end screen was counted too.

### 1.47.0
The planner and the drawing bar are made new, in the Runic look and with more to draw with.

**New**
- **A new planner window.** The tools are on the left (keys `1` to `8`), the map is bigger, and everything about the plan or the thing you picked is on the right.
- **Pen and Erase.** Draw freely with the mouse button down, on the plan and on the real map. Erase takes off what you click.
- **Towers are numbered in the order you place them**, with a line from one to the next. A tower's page has **Place it earlier** and **Place it later**. The numbers can be switched off.
- **Set up each tower on the plan**: its levels, who it aims at, and how far it reaches.
- **Make a strategy** turns the plan into steps for the guide: place, upgrade and targeting, in your order.
- **On this plan** lists everything you drew. Click something to pick it.
- **The drawing bar on the real map unfolds out of Wspr's sign**, and its light slides to the tool you pick. One **Area** button holds all four kinds of area.
- Undo and Redo work on the writing page too.

**Changed**
- Areas, arrows, towers and text look better, in the planner and on the real map: stripes in the areas, a light that runs along the arrows, towers in an eight-sided frame.
- Plans you share carry the pen's lines and the towers' levels, targeting and range. Someone with an older Wspr still sees the rest.

### 1.46.0
The Overview is a live match board now.

**New**
- **The big dial.** The outer ring shows how far you are in the waves, with a light that runs round it when a new wave begins. The inner one is your base: it shakes and turns red when something gets through.
- **Your cash as a line**, over the last waves, with where each wave began, and how much you earn in a minute.
- **The guide's next step** on its own card: the tower's picture, what to do and what it costs, and how much is still missing.
- **The five helpers in one row**: replace, upgrades, targeting, abilities and wave skip. Each has its switch and says what it's doing or what it did. Click one to open its page.
- **What just happened**: replacements, upgrades, abilities and hits on the base, the newest on top.

**Changed**
- What happened earlier, and whether Wspr found the game's tower list and remotes, is below the board.

### 1.45.0
My towers shows cards now: one for every kind of tower, with its picture in a rune ring.

**New**
- **Tower cards.** Each card says how many you have of that tower, how far both upgrade paths are, how they're doing, and what Wspr does with them: replace, upgrade, aim and use abilities. The ring round the picture shows their health.
- **A tower that died shows its way back**: placing it again, waiting for the cash (and how much is still missing), getting its old level back.
- **Click a card to open it.** On the right is every single one with its level and health, and the switches for all of them: bring it back when it dies, upgrade to, targeting, abilities.
- **Show them on the map** lights up all of that kind. **Look at it** moves the camera to one, and **Camera back** brings it back to you.

**Changed**
- The list with every single tower, its search and its sorting are still there: **One by one** at the top of the page.

### 1.44.4
Late waves run smoother again: three more causes of short stutters are gone.

**Fixed**
- **Short stutters in late waves, up to 15 thousandths of a second long.** They came from three things: looking through the game's screen (for the voting room, the skip question and the end screen), looking for the folder the towers are in, and a list of small jobs that all ran in the same picture twice a second. Now each of them does a small piece at a time. Only one piece fits in a picture, and none when Wspr already has something else to do there.

**Changed**
- Looking for the tower folder happens once a minute instead of every 5 seconds, as long as Wspr reads the towers from the game's own list.

### 1.44.3
Late waves run smoother, and auto repair stops holding the button for scratches.

**Fixed**
- **Short stutters in late waves while Wspr aims an ability, like the Hangar's Patrol.** It read every enemy on the map in one single frame, twice a second. With a hundred of them you could see that. Now it reads a few each frame. Just before it aims, it looks up where they are at that moment and leaves out the ones that died.

**Changed**
- **Auto repair waits for real damage on the base.** In a long match more than half of its repairs were for the last 1%. Now it starts when the base drops below 95%, and then goes on until it's whole. A smaller scratch is repaired after half a minute, so the base still gets back to full health.
- The Auto repair card and the status card say so: "Xenon HQ is at 98%  ·  repaired below 95%". The message about a damaged base skips scratches too.
- Shield towers and turrets are repaired at once, like before: the game doesn't show how much health they have.

### 1.44.2
The rune stone finally looks the way it should.

**Fixed**
- **The minimized rune stone was plain white, with blurry runes and no moving glow.** Roblox refused one of its colour blends, so its colours never arrived. Now it takes your theme's colour: green when it's your turn, yellow while the game asks for a vote.
- That same mistake was the real reason why minimizing left an empty box behind. 1.44.1 only cleaned up after it, now it doesn't happen any more.

**Changed**
- The rune stone is drawn again: eight big, clear runes instead of twelve tiny ones, sharp on a 4K screen too, and a little bigger (60 instead of 54). With nothing to show, all its runes glow softly. In a guide they light up one by one as you get further.
- The big rune circle behind the pages and in the guide card has much finer lines and runes.

### 1.44.1
Minimizing can't leave an empty box behind any more.

**Fixed**
- **After a match, minimizing in the lobby could make Wspr disappear and leave an empty box that you couldn't move or click.** The window was hidden first, and when something went wrong on the way to the rune stone, nothing brought it back. Now Wspr checks twice a second that either the window or the stone is there, and puts it right by itself.
- The show and hide key (`RightShift`) always brings Wspr back too.
- If the pictures of the rune stone don't show, a plain button with a W stands there instead, so there is always something to click.
- Hiding Wspr with the key while you pick a tower could leave the window gone.

**New**
- If minimizing goes wrong again, the reason is written down in **Copy report**. With **Save a test report by itself** on, it's also saved as a report, now in the lobby too.

### 1.44.0
The status card and every pop-up in the Runic look. With this the redesign is complete.

**New**
- **The status card** has the frame of the small guide card, with your wave, cash and towers in one strip. Every row has its own sign: green is on, gray is off or has nothing to do, yellow is waiting. A sign glows for as long as Wspr is replacing a tower or recording.
- **Messages** have a sign and a light in the color of what they say: green when something worked, yellow or red when something needs you. A line with a star runs back while the message is up, so you see how long it stays.
- **Small labels, help cards and menus**, the search results, the ability bar, the drawing toolbar and the boxes in the strategy maker match the rest now.

**Changed**
- When you make the status card more see-through, its small words get brighter, so they stay readable on a light map.
- **There is only one Wspr now.** The separate test version is gone: the normal load line always has the newest one. If you still run an old test version, it changes to the normal one by itself.
- **Save a test report by itself** is off until you switch it on. If you had it on, it stays on.

**Fixed**
- The first test report of a match could make the game stutter once for a moment. It's now made in many small pieces, and the report names the piece that took longest.

### 1.43.0
Minimized, Wspr is a glowing rune stone.

**New**
- **The rune stone** takes the place of the small square, at the same size. It glows softly in your theme's color, a light wanders over its runes, and it lifts up under the mouse. Drag it anywhere, click it to open Wspr.
- **In a guide its twelve runes light up one by one**, so you see how far you are.
- **Green: it's your turn.** You have the money and the wave is there. Hold the mouse on the stone to read which step it is.
- **Yellow: the game is waiting for your vote**, to skip a wave or at the start of a match. With **Wave skip** on, Wspr votes itself, so it only turns yellow for the vote at the start.

**Changed**
- **The green dot is gone.** It said that something runs by itself, but green now means it's your turn. The red dot (recording) and the amber dot (a tower waits to be replaced) stay.
- The window folds into the stone more smoothly.

### 1.42.0
The guide card and the signs have the Runic look too.

**New**
- **The guide card:** the step's tower sits in a ring of runes that fills up as you earn the money, with the step, the level and the wave next to it. The bar below shows how much you have and what it costs, and says **Ready** when you can go.
- **The signs on the map** have the same look. The one for your step has the ring, the level and the cost; the ones for later towers are small, with the tower's picture.
- **Off the screen?** A small rune compass at the edge points to the spot, with the sign next to it.
- **Folded, the card is one slim strip** with everything you need: tower, level, wave and money. Drag it anywhere.
- It all follows your theme's color, also when you change it during a guide.
- The new look needs a few small pictures. They download once. Without them you get plain shapes.

**Fixed**
- The sign no longer slides under the guide card when a spot is off the screen or behind the card.

### 1.41.0
Wspr notices when Tower Defense X is updated.

**New**
- **The game's build:** Roblox counts every update of the game. Wspr reads that number when it loads and remembers it. When it has gone up, Wspr tells you once.
- **Wspr checks itself:** in every match it looks if the 12 things it needs from the game are still there, like upgrades, selling, targeting and wave skip. If an update took one away, Wspr says which one, so you know what may not work.
- You find the build on the **About** page and on the **Overview**, and it's in the report.

### 1.40.1
Five things that went wrong in real matches.

**Fixed**
- **A small stutter, about once a second, is gone.** To notice the end of a match, Wspr read everything on your screen in one go, every second. Now it reads only what's open, a little per frame.
- **Base health is right in Nightmare.** It showed 23% while the base was whole, because Wspr took the 100,000 the game shows before the mode is picked for full.
- **The battle log knows the mode**, by the game's own name for it, **and if you won or lost.** When Wspr isn't sure how a match ended, it leaves it open.
- **Your settings are safe from older versions.** When a Wspr from before this one runs, it drops the settings it doesn't know. The next start brings them back.

**New**
- **Turn it on:** when you've picked waves to skip while wave skip is off, there's a button right under them.
- The test report says which part of Wspr took longest, and what was on the end screen.

### 1.40.0
The rune line between the guide's towers comes alive.

**New**
- **The symbols in the middle move:** each one sways in its own time and glows softly by itself, not only when the light passes.
- **They change:** when the light passes, a symbol turns over and becomes another one.
- **Sparks** wind around the line towards the next tower.
- **More symbols:** 20 instead of 8, and more of them on a long line. Four of the plainest old ones, like a single slash, made way for new ones.

**Fixed**
- On a very small screen, like a phone, the line wasn't drawn. Now it is.

### 1.39.1
The wave buttons of wave skip do what you click.

**Fixed**
- **Picking waves works:** a click changes the wave you click, and only that one. Before, the buttons moved up a little when you picked a wave, so Wspr thought you were dragging and took other waves along. Depending on the order the game reports a click in, a pick could also undo itself.
- Dragging over several waves starts once you really move the mouse, and it always stops when you let go, also outside the game's window.
- On maps with something to repair, like Xenon Invasion, the wave buttons no longer jump each time something is damaged or repaired.
- Dragging from "51 and up" to an earlier wave keeps all the waves after 51.

**Changed**
- Waves you haven't picked are easier to read, and a wave lights up when the mouse is on it.
- When you've picked waves while wave skip is off, Wspr says so under the buttons.

### 1.39.0
A thin line of runes on the ground shows the way from tower to tower in a guide.

**New**
- **Rune line:** in a guide, a slim line of runes connects the towers. It's bright from the tower you placed last to the spot you place now, and calmer on to the next two. A light runs along it and wakes the runes, the crystals on it turn, and it has your theme's color.
- When you place a tower, the light writes the next line, and the old one fades.
- It starts at the tower where it really stands, also when that isn't exactly the guide's spot, and it goes up and down hills.
- With "Show all spots" on, the towers further ahead are connected by a plain line, so you see the whole order at once.
- To switch it off: Strategy > Strategies > "Rune line in guides". With Animations off it stands still.

**Changed**
- The guide's circles need about half the work they did while you move the camera, so with the line the guide is about as light as before.

### 1.38.1
Dates in words, and a battle log you can read by day.

**Changed**
- **Dates have the month's name:** "December 25 at 03:17" instead of "2026-12-25 03:17". The year is only there when it isn't this one. This goes for the battle log, the names of strategies (also the ones you already have), what you taught Wspr, and the reports.
- **The Battle log is grouped by day:** Today, Yesterday, then the date, each with its number of battles. In a match the ones on your map still come first.
- A battle's line is shorter: when it started, how long it lasted, the wave, the result and what you did. Things you didn't do aren't listed as 0.
- Search finds dates too: type "december 24" or "yesterday".
- A strategy whose name doesn't say when it was made has the date at the end of its line.
- Test reports are saved as "December 25, 2026 at 03-17-43.txt". Older reports keep their name.

### 1.38.0
Repairs the base for you in the Xenon Invasion event, while you stand next to it.

**New**
- **Auto repair** (Match → This match, off until you switch it on): stand next to something damaged and Wspr holds the game's Repair button (F) until it's whole again. Walk away and it stops. It never moves you.
- **You choose what:** the base, the shield towers and the turrets each have a switch. The base comes first.
- **A message when the base or a shield tower takes damage** and you're not next to it, with how far away it is. It works with auto repair off too, and has its own switch.
- While you hold F yourself, Wspr keeps off the button.
- The status card shows what's being repaired, on maps that have something to repair.
- The game sees it as you pressing F, but it's still a button that's pressed for you. The game checks for macros, so using it is at your own risk.

**Fixed**
- **Base health** said "not found yet" on newer maps. Wspr now reads it from the game's bar at the top.

### 1.37.0
A new loading screen, over the whole screen.

**New**
- **The loading screen covers everything:** a big ring of runes with the Wspr emblem in the middle. The ring fills with light as Wspr loads. Inside it a star of lines and three arcs turn, each at its own speed.
- **Loading lines:** two lines run from the ring to both edges of the screen, and a rune lights up at every step. More lines come in from the edges, with small lights running along them to the ring.
- **It opens like a gate:** when Wspr is ready the ring flashes, the screen parts along the line, and the window is behind it.
- It takes your theme's color, and fits every screen size.
- **Hide this screen** (at the bottom) takes it away early. Wspr goes on loading. Clicks don't reach the game while the screen is up.
- **See it any time:** Settings → General → Starting up → **Play it**. You can switch it off there too.

**Changed**
- The window is built in smaller pieces, so the loading screen keeps moving meanwhile. The 5 seconds right after you join are still there.
- With Animations off the loading screen stands still and goes at once.

### 1.36.1
The guide leaves abilities to you.

**Changed**
- **The guide ignores abilities.** It goes from one tower, upgrade, targeting change or sell to the next, and doesn't ask for an ability or wait for it any more. Use them whenever you like.
- They're still recorded, and still in the strategy when you share or edit it.
- Want them back? Switch on **Ability steps in guides**, above your saved strategies.

### 1.36.0
Look at the map and draw on it while the game still asks for the difficulty.

**New**
- **Hide the voting screen** (Strategy → Planner, and Settings → General → In the world). When a match starts with a vote for the difficulty, Wspr puts that screen away, so the map is free to look at and draw on. It's off until you switch it on.
- **A small bar while it's away:** the seconds left to vote, **Draw on the map**, and **Show voting** to bring it back. Press **Hide voting** to put it away again. Wspr never votes for you.
- **A key for it**, if you want one: Settings → General → Keyboard, "Show / hide the voting screen". It works with the switch off too.
- When the vote is over, everything is back where the game had it. The votes in a match (skipping a wave, game speed) and the map vote stay as they are.

### 1.35.1
The buttons glow, not a box behind them.

**Fixed**
- **Buttons and switches:** the glow was a square box behind them. Now it follows their cut corners and fades out softly.
- The same for the light round the window and the small dots in the sidebar.

**Changed**
- Two more small pictures download once, for the glow.

### 1.35.0
The Runic look, part 1: the window, the logo, the icons and the buttons.

**New**
- **A new window:** dark steel with cut corners, a blade and a star on every corner, and titles in a carved font.
- **A new logo:** a steel W in a rune circle. It takes your theme's color.
- **A rune circle behind the pages.** It turns slowly and glows softly. Switch it on or off in Settings > Appearance > Rune circle.
- **Runes for the menu:** every page has its own sign in a diamond, and a tower's cards, tags and dots match.
- **Two new themes:** Runic Violet (now the standard one) and Runic Crimson. There's a new accent color, Crimson.

**Changed**
- **Buttons:** a light runs round the edge when your mouse is on them, two stars light up, and they flare where you press.
- **Switches:** a star slides over and runes light up.
- **The round window buttons** keep their animations. A star flies the lap now, and small marks light up round them.
- **Recent activity** is a line of time with a diamond for each thing that happened.
- If you used the Midnight theme, you get Runic Violet once. Midnight is still on the Theme page.
- The new look needs seven small pictures. They download once. Without them Wspr still works, with plain shapes.

**Still to come:** the guide card, the signs, the status card and pop-ups (part 2), then the loading screen and the small square (part 3).

### 1.34.0
Wspr can save a test report of every match by itself.

**New**
- **Save a test report by itself** (Settings > About): one text file for every match, in your executor's workspace folder under `Wspr/reports`. The last 10 are kept.
- It has everything **Copy report** has, and also what happened from start to end, every problem with its time and wave, and every step of the guide with how far each tower stands from its spot.
- It's saved while you play, soon after a problem, and when the match ends or you leave it. It's on by itself in a test version, and off in the normal one until you switch it on.
- It stays on your PC. Nothing is sent anywhere.

### 1.33.2
Wspr's snapping is gone.

**Removed**
- **Snap towers into place** is taken out completely, with its switch on the Strategies page and its line in Copy Report. It put every tower on exactly the same spot each match, and that can look like a macro to the game.
- You place every tower yourself. Wspr no longer touches the game's own placing.

**Good to know**
- The guide still shows every spot and follows your steps, also when a tower isn't exactly on its spot.
- When the game itself snaps a tower, like in an event's pods, that still works as always.

### 1.33.1
Guide pins that stay out of the way.

**Fixed**
- The guide's pins no longer cover Roblox's Escape menu. They're away while the menu is open and come back when you close it.
- The same goes for everything else Wspr draws over the match: the circles, the guide's card, your drawings, the status card and the ability bar. The guide keeps following your match behind the menu.
- The pins no longer seem to grow when you move away from them. From 60 studs on, they get smaller with the distance, like everything else on the map, and so does the circle.

### 1.33.0
Snapping in guides is made again from scratch.

**New**
- The tower in your hand jumps onto its spot in the strategy when you bring it close (5 studs), and lets go when you move further away. You see it there before you click, with its range.
- Hold **Alt** to place a tower freely.
- Holding a tower that isn't the step on the card? The small circle moves to that tower's spot.

**Changed**
- Wspr now uses the game's own placing, so it works for every tower, also big ones like the Hangar. The game itself says which tower you hold and whether it fits.
- Each kind of tower fills its spots in the strategy's order. A tower also snaps while the card waits for something else, like an upgrade.
- It works without the remote hook.
- The GUIDE SNAP line in Copy Report says more: what you held, how often a tower snapped, where it landed, and why if it can't snap.

**Removed**
- The old snapping from 1.31.0, which changed the call the game sends and guessed which tower you hold.

### 1.32.0
A new circle on the guide's spots: a dark rune circle in your theme's color.

**New**
- **A new design:** a dark ring with thorns, bright arcs, four white stars and four long spears. Inside it are sharp blades and horns around a dark core with runes.
- **It takes your theme's color.** Change the theme or the accent and the circle changes with it, straight away. The sign above it keeps the color of the step, and its line fades from one into the other.
- **Every part moves:** the ring turns one way and the blades the other, the stars and spears move in and out, the runes flicker, the glow breathes and a light runs around the arcs. On a new step the ring lands first, then the blades shoot out of the core.

**Changed**
- **The bright arcs fill up with your cash.** When all four are lit, you can pay for the step.
- When a tower is about to snap, the stars close in and the whole circle lights up.
- The circle is a bit bigger. Around a tower that's already there, the middle stays free, as before.
- The tower that comes next has a small version of the same circle.

**Good to know**
- The parts are one small picture (127 KB) that Wspr downloads once. If your executor can't load pictures, you get the same circle drawn with plain lines.

### 1.31.0
Towers snap to the strategy's spots while you follow a guide.

**New**
- **Place a tower near its spot and it goes exactly there.** Only to the spots of the strategy you're following, only the tower that belongs there, and only while that spot still needs one. Anywhere else, a tower stays where you put it.
- **The circle closes** and gets brighter when your mouse is near enough. If Wspr finds the tower in your hand, that one jumps to the spot too.
- For a spot worked out from your plan, you have to be a bit closer. That spot can be slightly off, so there's room to place the tower beside it.
- If something is in the way, the guide card says so. If the game doesn't take the exact spot, Wspr stops snapping there and you can place the tower by hand.
- **Snap towers into place** on the Strategies page switches it off.

**Good to know**
- Your executor has to support Wspr's remote hook. Without it, the switch says that it can't snap.
- Copy Report has a new GUIDE SNAP line.

### 1.30.0
A new design for the guide's spots on the map, with parts that turn.

**New**
- **A real circle on the ground** where the step is. Three bright arcs chase each other around it, small marks turn the other way, and in the middle two squares turn against each other like a star that keeps changing.
- **The inner ring fills up with your cash:** when it's all the way round, you can pay for the step. Then everything turns faster.
- **Every kind of step has its own wave:** it closes in on the spot when you place or sell a tower, climbs up the tower when you upgrade it, and spreads out for abilities and targeting. Around a tower that's already there, the middle stays free.
- A new step lands on its spot with a quick spin. A spark runs up the line to the sign, and a light runs around the sign's edge.
- The tower that comes next has a small turning circle of its own. The ones after it have a quiet square.

**Changed**
- From far away the circle stays big enough to see.
- With **Animations** off in Settings, the circle lies still.

### 1.29.0
Every step in the guide shows the picture of its tower.

**Changed**
- **The tower's picture instead of a symbol**, on the step's sign, the guide card, the small signs on the coming spots and the "up next" list. The frame has the step's color: green to place, purple to upgrade, blue for targeting, red to sell.
- **Calmer signs:** the picture, the step and its wave, what to do, the levels and the cost. The small bars for the upgrade paths are only on the guide card now.
- The small signs say their step number in words, next to the wave. When there's no room at all, a sign shows only its picture.
- Steps without a tower, like a wave skip or the game speed, keep a symbol of their own.

### 1.28.1
The guide keeps following when a tower stands in the wrong place.

**Fixed**
- **Selling a misplaced tower and placing it right** counted the new one for a later step and skipped the first one's upgrades. Now the guide asks for the same step again, and its upgrades come back too.
- **A tower that died and was put back a few studs away** wasn't recognised, or not at all when the strategy sells it later. It's the same tower for the guide now, and its levels are steps again.
- **A tower that lands between two spots of its kind** counts for the step you're asked for, not for the later one it happens to be nearer to.
- A sell step no longer counts as done when its tower dies many waves before.
- In a strategy made from a plan, a tower placed far from its ring doesn't move the plan's other spots any more. If you sell a tower to place it somewhere else, the first spot is forgotten.

**New**
- The guide tells you when a tower isn't on its spot and which step it counts as.

### 1.28.0
The guide shows each step as a sign on the map, like "Place Behemoth Factory 2-5".

**New**
- **A sign on the spot of your step**, with a line down to a glowing ring. It says what to do, how far the tower goes later, the wave and the cost. The bar fills up while you save.
- **A color and symbol for every kind of step:** green to place, purple to upgrade, blue for targeting, red to sell, yellow for a wave skip.
- **Small bars show the levels of both upgrade paths:** white for what the tower has, colored for what this step adds.
- **An arrow with the sign** when the spot is off screen or behind the guide card.

**Changed**
- **No tower pictures on the map or the guide card any more.** Towers still to come have a small sign with the step number, name, levels and wave. Your own notes and drawings look the same as before, and so does the picture of your plan.
- **Signs don't cover each other** with Show all spots: they stand higher where it's crowded. When there's no room at all, a sign shows only its number.
- The guide card says the same words as the sign, and "up next" names the levels too.

### 1.27.0
Wave skip sees when the game asks, checks that its vote worked, and lets you click the waves.

**New**
- **Click the waves** (Match → This match): every wave is a button, and green ones are skipped. Click one to change it, or hold and drag over several. Typing still works, also "5 to 10" and "30 and up".
- **It says what it's doing:** waiting for the game to ask, voted, not skipped as you picked, or waiting for a tower. Below that: what comes next, and which waves were skipped this match. The same line is on Overview and the status card.
- **Different waves on this map:** a map can keep its own waves, for boss waves that come at other times there.
- **Wait while a tower is being replaced:** no vote until your dead tower is back. It's off until you switch it on.

**Changed**
- Auto skip is called **Wave skip** everywhere. Your settings stay as they were, and searching "auto skip" still finds it.
- You don't have to press the game's skip button once first: Wspr finds the vote by itself.
- Copy report lists the last waves: when the game asked, when Wspr voted and whether it worked.

**Fixed**
- **A vote that came too early was lost.** The game ignores a vote before it asks, and on big waves it asks after a minute or more. Wspr voted once and thought it was done. Now it votes when the question comes up, and again if the next wave doesn't start.
- **Some waves got no vote at all**, because the question was new on screen and Wspr hadn't looked yet. The same happened with a question left over from the wave before, and in a second match in the same server.
- **Voting no yourself taught Wspr to vote no.** Now a no only means: leave this wave alone.
- **The wave showed 50 before the match began.** The game leaves that number on screen until wave 1. Battles in the Battle log said "50 waves" because of it, and towers placed early were saved with wave 50. New battles are right, and saved ones are repaired when you open Wspr.
- A "wave" number somewhere else on screen could be taken for the real one.
- The bottom bar cut off its text while a tower was being replaced.

### 1.26.1
A tower that dies is replaced right away, whatever else Wspr is doing.

**Fixed**
- **Dead towers could go unnoticed while Wspr was buying upgrades.** With many upgrades in a row (the queue, a goal on a tower's card or the guide's Auto upgrade), a tower that died was only seen once they were done. Replacing now has its own turn, so upgrades, abilities, targeting and the guide can't hold it up.
- The same could happen when the game ran at only a few frames a second.

**Changed**
- **Several towers are replaced at the same time**, up to 5. One the game answers late doesn't hold up the others any more.
- **The money for a dead tower is kept back from the moment it dies.** Upgrades and abilities that cost money leave that much, and carry on with the rest. Before, they could spend it first, and the tower had to wait.
- Upgrades no longer stop completely while a tower is replaced or gets its old levels back: if there's enough money for both, both go on.

### 1.26.0
Set up a tower in one place: click it once and everything Wspr does with it is there.

**New**
- **Setup tab, one card per tower.** Replacing, min money, upgrade goals, targeting and abilities used to be spread over five tabs. Now you click a tower and set all of it on its card. Cards start folded, and the line under the name says what's set up, for example "Replaced · Upgrades to 4 · 2 · Uses Patrol [F] · Targets First".
- **Queue tab**: the towers waiting to be replaced and the upgrades Wspr will buy next, together.
- **Every automation has its switch on Overview**: upgrades, targeting and wave skip joined auto-replace and auto-ability, each with a line about what it's doing. Click a card to open its page.
- **Set up every ...** on a tower you open on My towers takes you to the card for that kind of tower.
- **Search knows your towers.** Type "sniper" or "sniper upgrades" and it opens that card at the right place.

**Changed**
- **Towers has three tabs instead of six**: My towers, Setup and Queue. The Loadout tab is gone, because it changed the same settings as Auto-replace. Everything you had set up is kept.
- **Settings fits on one screen.** Its sections are folded, with the ones you use most at the top. The search opens the right one for you.
- **Back to the lobby** and **Back to lobby after the match** moved from Settings to Match → This match.
- A tower or section you open is scrolled into view.

**Fixed**
- In the lobby, the search could show a tower's ability, although the page it's on only exists in a match.

### 1.25.2
The Abilities tab is one short list.

**New**
- **Every tower on the Abilities tab folds up, and starts folded.** Click a tower to open it, click again to fold it. **Open all** and **Fold all** do them together.
- **A folded tower still tells you what matters**: how many are placed, which of its abilities are on or off, the key you gave them, and whether one is ready, counting down, stopped or needs setting up.
- **Search finds abilities by name.** Type "patrol" and it opens the Hangar for you.

**Changed**
- A tower you open is scrolled into view, and stays open until you fold it or Wspr starts again.

### 1.25.1
The guide shows where your plan's towers go.

**Fixed**
- **The guide's card could stay empty, with no spots on the map.** The game's own code, which Wspr asks for prices and tower limits, could take away Wspr's access to its own windows. Every call like that is kept apart now, for the guide, auto upgrade, abilities, targeting and the status card.
- If a step can't be drawn, the guide tries again by itself and writes the reason in Copy Report.

**New**
- **Your plan is lined up with the real map.** Press **Guide** on a strategy made from a plan and click where two of its towers go. Wspr marks all the others on the map and asks if they look right. Wspr remembers it, and on maps with a picture your next strategy there knows its spots already.
- **Not now** starts the guide with your plan's picture beside the card. **Mark it on the map** on that picture asks again.
- The guide says so when a strategy is for another map than the one you're on.

**Changed**
- The plan's picture is bigger while you click spots, and sits at the side instead of over the map.
- Copy Report shows how many spots are known.

### 1.25.0
Make a strategy from your plan.

**New**
- **Add strategy** (Strategy > Strategies). Pick one of your plans: its towers become spots you can click, and what you wrote in it becomes the first steps. It works in the lobby too. A plan's **•••** has it as well: "Make a strategy from it".
- **Type the steps the way you'd say them:** "place farm 2", "upgrade it to 2-1", "wave 8: hangar, target it strongest, then skip". While you type, Wspr shows how it reads the step and where that tower is on the map. If something is unclear it asks, with buttons to answer.
- **Or click.** Click a tower on the map to place it, then pick its level, targeting, ability or Sell. Clicking a tower while you type puts its name in.
- **Buttons for likely next steps**, so you can make most of a strategy without typing.
- **Play it** shows the strategy on the map, step by step, before you use it.
- **Edit as text:** all steps as one text, to change or to paste a whole list. Lines Wspr doesn't know are kept as notes.
- Click a step to add new ones after it, move it up or down, or delete it. Undo and Redo work, and everything saves by itself.
- Wspr says so when a step can't work: a tower that isn't placed yet, a level that doesn't exist, both paths past 2.
- **Set spots** (in a match on that map): click where the first towers go, and Wspr works out the others from your plan. Or just start the guide: it shows your plan next to the step, and saves each spot when you place the tower. The next time you see the exact spots.
- **Edit the steps** of a recorded strategy, in a copy (**•••** on its row). The recording stays as it is.
- Change the plan later and the strategy follows: moved and new towers are there when you open it again.

**Changed**
- Share codes carry the steps, so a friend can edit them too. If some spots aren't known yet, your friend needs 1.25.0 to open the code.
- A recorded ability is called "uses its ability" instead of the name of the game's call.
- The status card is hidden while you pick a spot on the map, so it isn't in the way.

### 1.24.2
"Your spot" works, and you pick it on the map.

**New**
- **Pick on the map.** Choose **Your spot** for Patrol and click where the jets should go: a ring follows your mouse, and one click sends them there. The spot is kept for that map, so it's there again next time.
- **Each Hangar can have its own spot.** Use Patrol by hand on one Hangar and only that one moves.

**Fixed**
- **"Your spot" was ignored, and the jets stayed on the first enemies.** Wspr sent nothing while no enemy stood on your spot, or while it didn't know the spot yet. Patrol now goes there right away and stays, with or without enemies.
- **Wspr could miss it when you used an ability by hand:** on a tower you placed early in the match, when the game doesn't number its abilities, or when it sends something extra along.
- **Patrol was sent to a spot only once.** It now gets the same spot again every 10 seconds while there are enemies, in case the game lets it run out.
- **Your spot was forgotten after every match.**
- Abilities that go along a line, like Tan Bomber, keep the direction you drew on "Your spot".

**Changed**
- The ability's key asks you to pick a spot if it doesn't have one yet.
- Copy Report shows your spot and the last abilities you used by hand.

### 1.24.1
Hangar's Patrol goes to the right enemy.

**Fixed**
- **"First" could go to the last enemy, and "Last" to the first.** Wspr now watches which way the enemies walk, instead of trusting the game's number or the map's path. If neither helps, it goes by how far each enemy has walked.
- **Patrol only looked at enemies inside the Hangar's own range.** With a Hangar near the start, the "first" one it saw was one of the last. It now looks at the whole map, and only keeps to the range if the game says no.

**Changed**
- **Patrol flies a little ahead of a walking enemy** on First, Last, Strongest and Closest, so the enemy stays in its area for longer.
- Copy Report says how Wspr tells who's in front.

### 1.24.0
A tidier window, auto targeting, a new Abilities page, and Hangar's Patrol aimed at the enemies.

**New**
- **Five entries in the sidebar instead of sixteen:** Overview, Towers, Strategy, Match and Settings. The pages that belong together are tabs at the top now.
  - **Towers:** My towers, Loadout, Upgrades, Auto-replace, Abilities, Targeting.
  - **Strategy:** Strategies, Planner, Battle log. **Match:** This match, Players. **Settings:** General, Theme, Profiles, About.
  - An entry opens on the tab you used last. A tab shows a green dot while it does something by itself, and a number when something is waiting.
  - Search still finds every page and switch, and says where it is.
- **Targeting page.** Pick a tower and what it goes for (First, Last, Strongest...). Wspr sets it about a second after you place one, and on the ones already placed.
  - **One by one** gives a single tower its own pick, for this match. It's in the tower's details on the Towers page too.
  - Change a tower by hand in the game and Wspr leaves that one alone. **Set again** puts them all back on your pick.
  - A guide's own targeting steps go first, and a tower that's put back by auto-replace keeps what it was on.
- **Hangar's Patrol goes where the enemies are.** With "Use abilities automatically" on, Wspr sends the jets by itself and moves them when the enemies move on.
  - Pick what it goes for: **Biggest crowd**, **First**, **Last**, **Strongest**, **Closest** or **Your spot**.
  - Several Hangars spread out over different groups.
  - Set how many enemies have to be together, and from which wave.
- **Other abilities that need a spot** can be aimed the same way. They start switched off, because many cost cash. For one that's aimed along a line, like Hangar's Tan Bomber, use it once yourself first: Wspr sees how it's sent.

**Changed**
- **The Abilities page is sorted by tower.** Each tower shows all the abilities it has: which ones Wspr can use, which are aimed, and which are always on by themselves. Towers you have equipped show up before you place them.
- An ability's key aims it at the enemies too, while Wspr is aiming that ability.
- Copy Report has the enemies Wspr sees and what auto targeting did.
- **Larger minimise:** a click on the top bar only minimises on pages without tabs, so a click beside a tab doesn't fold the window.

**Fixed**
- Targeting names could be one off when the game's list starts at 1.
- The line at the bottom of the window cut off the base health, and so were "How many" in Upgrades and a text on the number tiles.

### 1.23.0
Auto upgrade in guides, and recordings that don't miss your targeting.

**New**
- **Auto upgrade** on the guide card. You place the towers, Wspr upgrades them and sets their targeting, for any strategy: your recordings, battles from the battle log and codes from friends.
  - Levels are bought in the strategy's order, one at a time, as soon as you have the cash. Wspr stops at a tower you still have to place, so the money for it isn't spent.
  - Targeting is set once the tower has the levels that came before it, at the same wave and second as in the recording. (Recordings made before this version know the wave, not always the second.)
  - The card says what it's doing or waiting for: "Waiting for you to place Farm", "Sniper: waiting for cash ($250 more)".
  - Selling, abilities, skip votes and game speed stay yours.
  - It works together with auto-replace, and your own clicks always count. If you took another path on a tower, the levels it can't have any more are skipped and Wspr tells you.
  - The switch is on the card and on the Strategy page. You can give it a key in Settings > Keyboard shortcuts.
- **Targeting is counted on its own** in the battle log ("6 targeting changes"), no longer as abilities.

**Changed**
- **A tower that dies and is put back by you** is the same tower for the guide: its levels are steps again. Before, the new one could be taken for a later step's tower.
- A tower that died and was put back in the recorded match is one tower in the guide, so you aren't asked to place it twice.
- On a small screen the guide card hides "Up next", so its buttons stay on the screen.

**Fixed**
- **Recordings missed some targeting:** what a tower was already on when the recording started, and changes Wspr didn't see you make. Wspr now also reads it from the tower itself.
- **Towers and upgrades Wspr didn't see you make** are added to the recording a few seconds later.
- **Upgrade clicks the game refused** (highest level, locked path, no cash) were recorded as real levels, so guides asked for levels like 6-3. They're marked now and left out of guides, in old recordings too.
- **Guides skipped towers you had equipped** when Wspr couldn't read your loadout.
- Placing a tower you skipped in the guide brings its upgrades back too.

### 1.22.2
New window buttons.

**New**
- **Minimise, bigger and close are little planets:** round, each with a glowing arc like the rings on the loading screen, and each in its own colour (blue, purple, red). Under the mouse the arc flies a lap with a small moon, the button lights up and its sign moves. They sit together in a glass dock.
- The guide card, the plan card in a match and the tower details have the same buttons.

**Changed**
- **Quitting with the close button:** after the first click it stays lit red and "Click again to quit" shows right under it, for as long as the second click counts. Before, that message was a pop-up that could cover the button on small screens.

### 1.22.1
Faster loading, a lighter background, and no more moving squares.

**Fixed**
- **Moving squares** behind the logo while loading and behind the window: they were meant to be soft round lights. They're gone.

**Changed**
- **Loading is quicker:** the loading screen no longer waits a moment when Wspr is already done, and nothing on it slows the loading down. The 5 seconds right after you join are still there, so the game can load first.
- **The loading logo is round** and sits inside its rings.
- **The moving background is much lighter:** fewer dots that only drift. They no longer follow your mouse or draw lines, and they stand still while the game runs slowly.
- The light round the window's edge stays still.
- The logo fills the whole minimised square.

### 1.22.0
A new look.

**New**
- **Loading screen:** a card with the logo, turning rings and a progress bar while Wspr starts. When it's done it grows into the window. It never blocks your clicks.
- **Moving background:** dots drift behind the pages, link up when they come close and reach for your mouse. It slows down by itself when the game runs slowly.
- **Icons on the buttons** everywhere: Guide, Record, Share, Delete, Pause, Skip and more. On your lists, Notes, Share and Delete are just an icon; hold the mouse on one to see its name.
- **The guide card has a minimise button:** it folds to just the step you're on.
- **Settings → Appearance:** Moving background (Off, Calm, Lively), Animations and Loading screen.

**Changed**
- **Minimised, Wspr is a small square with the logo.** The old bar with wave, cash and the auto-replace and auto-ability buttons is gone. A small dot shows what's running. While you teach auto join, or it's joining, the square opens into a bar with the step, then folds back.
- New minimise, bigger and close buttons, on the window and the guide card.
- Smoother movement: pages slide the way you're going, buttons ripple where you press, switches and choices glide, pop-ups have an icon, and the window folds into its square and back.
- Rounder corners, a light that runs round the window's edge, and cards you can see a little through.

**Fixed**
- The window's minimise movement started a bit too high on the screen.
- A long strategy name on the guide card is shown in full.

### 1.21.1
Old drawings only open when you pick them.

**Changed**
- **Start drawing** (and its shortcut key) always begins with an empty map. Before, it opened your last plan for that map, drawings and all.
- **Continue**, next to it, opens your starred or newest plan for the map. **In match** on any plan still puts that one on the map.
- The show / hide drawings key only hides and shows what's on the map now. It no longer opens a saved plan by itself.
- A drawing joins your plans once something is on it, so starting and stopping leaves no empty plans behind.

### 1.21.0
Everyday things made easier.

**New**
- **Undo:** Delete works in one click on strategies, plans, battles and profiles, and shows an Undo button for 8 seconds. Undo puts it back where it was. (Before: two clicks, and it was gone.)
- **Stars, rename and copy:** star a strategy or plan to keep it on top. **•••** on its row renames it right there or makes a copy. "Start drawing" uses your starred plan for the map first.
- **Search your lists:** a search box and a map button on saved strategies, plans and battles. It looks at names, maps, modes and towers. In a match, the ones for the map you're on come first.
- **Search all of Wspr:** the box at the top of the sidebar finds any page, switch or section and takes you to it.
- **Shortcut keys** (Settings → Keyboard): your own keys to switch auto-replace, auto-ability and auto skip, to start or stop drawing on the map, and to show or hide the drawings, without opening the window. They're empty until you set them, and don't react while you type in chat.
- **Your own status card** (Settings → Status card): pick what it shows, its size and how see-through it is. It shows itself for a few seconds when you change something.

**Changed**
- Descriptions, names and details are shown in full on every page: rows grow with their text instead of cutting it off.

**Fixed**
- Auto skip stopped with an error when the wave number couldn't be read. It votes again.
- On Profiles, the name box went under the "Copy of this" button. In the sidebar, "Remote hook" ran into its status.
- The "?" help and the new menus open right next to what you point at, also with Roblox's top bar.

### 1.20.3
Drawing is smoother.

**Changed**
- Drawing on the real map does much less work: only what changed is drawn again, not everything on every move of the mouse. What you're drawing follows the mouse on every frame, and drawings stay in place while the camera turns.
- When you drag a drawing on the real map, or press Move, the drawing itself goes with the mouse. Before, you only saw a dot until you let go.
- In the planner's editor, dragging towers and areas is lighter too.
- **Done** and **Stop drawing** take you back to Wspr's window, on the Planner page. Your drawings stay on the map. (When you're drawing on a guide, Done still goes back to the guide.)

### 1.20.2
**Fixed**
- A test version now stays loaded when you teleport. Before, joining a match from the lobby loaded the normal version instead.

### 1.20.1
Placing towers in the planner is easier, drawings show on the real map, and the pictures are sharper.

**Fixed**
- Drawings on the real map didn't show in the game. They're now put on the screen where the camera sees them, the same way as the guide's ring, for plans and for guides.
- Clicks for a drawing also count when the game keeps the click for itself, or when Wspr can't find the ground under the mouse.
- In the planner, a tower or icon no longer sticks to the mouse after you place it, or when you come back to the tool.

**New**
- **Sizes:** towers, icons and text have a white dot on every corner to pull. There's also a small – / + bar next to what you selected, and Small, Normal, Big and Huge on the right.
- On the real map, towers and text have – / + for their size, and you can drag a drawing to move it.

**Changed**
- After you place a tower or icon it's selected, so you can drag or resize it straight away. Hold **Shift** while you click to place more than one.
- Clicking a tower that's already there with the Tower tool selects it instead of putting another one on top.
- Sharper pictures for 67 maps. The normal picture shows first, and the sharp one goes over it when it's loaded.
- Sharper pictures for 34 towers, used when you make them big.
- Copy Report has a MAP DRAWING line, in case drawing still doesn't work for you.

### 1.20.0
Each guide can have its own notes, areas and spots on the map.

**New**
- **Notes & drawings** on the guide's card. The guide waits while you add things: **Back** and **Next** pick the step, and **Done** takes you back to where you are in the match.
  - **Note:** type anything for that step. It shows on the card when the guide gets there.
  - **Drawings:** the same toolbar as the planner's, on the real map: areas, circles, shapes, arrows, text, and towers with their picture. Give an area a label to say what it's for.
  - **On this step** or **All through the guide:** choose when each drawing shows.
  - Everything is kept in that strategy, so two starts on the same map each have their own. Share copies it with the strategy's code. A battle from the battle log is saved as a strategy when you add something to it.
- **Tower pictures on the coming spots.** The guide shows the next two towers as pictures where they go, with their wave. **Show all spots** shows every tower still to come.
- **Points**, a new way to draw an area, next to Area: click as many spots as you like, in any order, and the area stretches around all of them. Click a spot again to take it away, and press Enter to finish. It's in the planner's editor too.
- **Notes** on a saved strategy (Strategy page): write its steps' notes without being in a match, in the lobby too.

**Changed**
- The label of an area on the real map stays on the side nearest to you, so towers and the guide's marker don't cover it.
- In the planner's editor, Points is key 4, so Circle, Shape, Arrow, Text and Icon are now keys 5 to 9.

### 1.19.0
Write a plan as text, and draw on the real map in a match.

**New**
- **Write** (in the Planner's editor): type the whole strategy, one step per line.
  - Start a line with "Wave 5" or "Wave 5-8", and what follows belongs to that wave.
  - Towers you name get their picture ("3 Snipers and a Golden Ranger").
  - In a team, start a step with a player's name ("Sam: farm in the back") to give it to them.
  - Picture view shows the text beside the map, or as its own picture when it's long.
- **Start drawing** (Planner page, in a match): a toolbar opens over the game.
  - **Area:** click two opposite corners. **Shape:** click every corner, then the first one again or Enter. **Circle**, **Arrow**, **Text** and **Tower** are there too.
  - Click a drawing to name it, recolour it, move it or delete it. Undo works for all of it.
  - While you draw, your clicks don't reach the game. With **Select**, only clicks on your drawings are taken.
  - Press **Done** and the drawings stay on the map while you play. A small card beside them shows the plan's written steps and follows the wave you're on. Drag the toolbar and the card wherever you like.
  - Only you see the drawings. A friend gets them, and the text, with the plan's code.
- **In match** on a saved plan shows its drawings and its steps, when you're on its map.

**Good to know**
- Drawings on the real map and drawings on the map's picture are kept in the same plan, but one doesn't show up in the other.
- Tower marks only mark a spot. Wspr doesn't place anything.

### 1.18.0
A new page to plan strategies on the map.

**New**
- **Planner** (beta, in the lobby and in matches): pick a map and who plays (solo, or a team of 2, 3 or 4), and draw on the map's picture in a full-screen editor.
  - **Tools:** Select, Tower, Box, Circle, Shape (click its corners), Arrow, Text and Icon, on keys 1 to 8. Towers are the same pictures as everywhere in Wspr, yours first, with a search.
  - **Change anything later:** move it, resize it, recolour it, give it a label ("2-5", "wave 10"), duplicate it, bring it to the front or delete it. Undo and redo, zoom with the mouse wheel, and drag to move the map.
  - **Teams:** every player has a name and a colour. What you draw for a player gets their colour, and you can show one player's part alone.
  - **Share code** copies the plan as a code. A friend pastes it on their Planner page and gets their own copy to change. You don't see each other's changes: send a new code for that.
  - **Picture view** shows just the finished plan with its map, name and players, ready for a screenshot (Win + Shift + S). Saving it as a PNG file by itself isn't in yet.
  - Plans save by themselves in `Wspr_plans.json`, up to 100 of them.
  - 76 maps have a picture. Crossroads, Lava World, Toilet City and The Really Long Map don't have one yet: you plan those on a grid.
- **Crossroads** is in Wspr's map list.

**Changed**
- The sidebar's rows sit a little closer together in a match, to fit the new page.

### 1.17.0
Wspr no longer plays strategies by itself. Recording, the guide, the battle log and sharing stay.

**Removed**
- **Replay:** the Play button, Pause / Stop replay and the replay settings.
- **Auto and the farm:** a strategy starting by itself at the start of every match, joining for it, and the farm's stop rules.
- **The map vote.** It only voted for the maps of Auto strategies.
- "Follow the Auto-play strategy" on the Auto join page.

**Changed**
- **Equip** on a saved strategy (Strategy page, in the lobby) puts its towers in your loadout. It used to happen only as part of Play and Auto.
- **Back to lobby after the match** is in Settings, under This match.
- If a farm was running, auto join and back to lobby are switched off once, so Wspr doesn't keep joining matches nobody plays. Your saved strategies are kept.

### 1.16.26
Pictures for the new towers.

**New**
- **Hangar, Hotdog Stand and Ghost have pictures.** All 68 towers on the wiki have one now.
- **The report lists every tower the game knows that has no picture**, so a new tower or one spelled another way is easy to spot.

**Fixed**
- **A picture that didn't download is tried again** (three times, then once a minute) instead of showing only letters for the rest of the session.
- "Anti Air" finds the AA Turret's picture.

### 1.16.25
Auto-replace gives a tower its targeting back.

**New**
- **Replaced towers keep their targeting.** A tower that died and was put back started on the game's default targeting. Now it's set back to what the old one was on, half a second after it's placed, whether you or a replay had set it. If you pick another choice first, yours stays. It isn't saved in recordings, like the rest of auto-replace.

### 1.16.24
Targeting changes are recorded, replayed and guided.

**Fixed**
- **Targeting changes weren't always recorded.** With auto ability on, anything you did to a tower within 1.5 seconds of it using an ability was left out, targeting too. A tower with a low number could also be missed.
- **They have a name now.** A step says "Targeting: Last" instead of the game's own call and a number (when the game's list of names can be read, "option 2" when it can't).
- **Clicking through the choices is one step.** Going First, Last, Strongest to get to Strongest saves only Strongest.
- **The guide knows targeting.** It has its own TARGETING tag, and the step is done when you've set that tower to that choice, early or not. Using an ability or picking another choice doesn't tick it off.
- The report has a TARGETING section: the last targeting changes Wspr saw and whether each was recorded.

### 1.16.23
The guide keeps up when you play faster than it.

**Fixed**
- **Steps you do early count right away.** The guide only looked at the step on its card, so towers you placed before "Skip wave 5" weren't counted until that vote was over. Now it checks every step left, four times a second: place, upgrade and sell in any order, and the card says "+2 ahead!".
- **A vote or speed change for a later wave doesn't hold you up.** Until its wave comes, the card shows the next tower to place or upgrade, and the vote stays under Up next.
- **Towers placed out of order go to the right step.** With several of the same kind, each tower belongs to the spot it's on, so upgrade steps point at the right one.
- **Steps no longer vanish.** A tower that's missing from the game's list for a moment (an upgrade swaps its model) doesn't get its steps skipped, and an ability you used early in the match doesn't tick off the same ability many waves later.
- It keeps counting while it's paused or while you look back at a step, and a placement you skipped still counts if you do it after all.
- **Recordings keep fast moves.** Upgrading or selling a tower right after placing it could be missing from a recording. Placements the game refused aren't guide steps any more.

### 1.16.22
The XWM shows its picture.

**Fixed**
- **XWM showed only its name.** The game calls it "XWM Turret", and Wspr didn't know to drop "Turret" from a name to find its picture. Now it does.
- **A saved picture that won't load is downloaded again** (once), instead of leaving the name in its place.
- **Towers with no picture are named in the report** ("tower picture: no picture for …"), once each, so a missing one is easy to spot.

### 1.16.21
The Players page shows its players again.

**Fixed**
- **The Players page was empty.** Since 1.13.0 the Profiles page and the Players page shared one name inside Wspr, so the players' cards were drawn onto the Profiles page (under your profiles) instead of their own page. They're back on the Players page.
- The report has a PLAYERS section: each player's loadout and where it was read from.

### 1.16.20
The Players page looks harder for loadouts.

**Fixed**
- **Players' loadouts weren't shown.** The Players page only read a player's LoadoutSlot1..n. Now it also reads: your own loadout the way the rest of Wspr does, other attributes on a player that look like a loadout (Slot1, EquippedTower2, a list), loadout folders on them, and a folder in ReplicatedStorage named after them. Only names the game knows as towers count. It reads in the background and says where each loadout came from ("loadout from their loadout slots").
- When the game doesn't share someone's loadout, the card says so plainly and shows the towers they've placed instead, and the console lists what the game does show about them (once per player), so the right place can be added.

### 1.16.19
Wspr knows TDX's maps by name.

**Added**
- **TDX's map list, built in** (from the TDX wiki's Maps page): the regular maps of every difficulty, the Nightmare maps, the event maps and the removed ones, with their old names (Military HQ is Military Base, R&D, G.U.N. Facility...).
- **Map names match however they were written.** A name read in the game ("SecretForest", "Map_SecretForest") or saved with a strategy is matched to the map's real name: different spacing or punctuation, a "Map" or "TDX" around it, a difficulty after it, or a one-letter typo. The voting room finds the board for it under any of these, VIP types the real name into its search, Auto-play's map check and map-aware farming compare maps this way, and the Strategy page shows each strategy's map by its real name. New recordings save the real name.

### 1.16.18
Equipping puts the strategy's whole loadout back.

**Added**
- **Strategies keep the loadout they were played with** (up to 10 towers): new recordings, battles saved as strategies, and share codes carry it.
- **Equipping puts all of it back**, best first: every tower the strategy places (the replay needs those), then the rest of its loadout. Making room never takes out a tower that comes earlier in that order. If a loadout tower that the strategy never places can't go in (no room, not owned), the console notes it, but the message only warns about placed towers. With several Auto strategies, all their placed towers come first, then the first strategy's loadout.

Strategies saved before this version only know the towers they place: record them again, or save the battle as a strategy again, to keep the whole loadout.

### 1.16.17
Equipping finds the Equip under each card.

**Fixed**
- **It searched one tower, didn't equip it, and joined.** Wspr looked for a button that says exactly "Equip"; most likely in TDX the word sits on a card that is itself a button, so it pressed the card (opening the tower) and the rest of the search had nothing to work with. Now it finds the word Equip / Unequip wherever it is and presses the word's own button (or the word itself, where it is on screen), never the whole card.
- Every tower is tried even if one goes wrong, and the console says, for each tower, how many name labels and Equip / Unequip it saw and what it pressed ("equip: Medic: 1 name label(s), 6 Equip/Unequip on screen -> pressing Equip").
- The list gets a second to filter after typing in Search.

### 1.16.16
Teaching the inventory button works, and the bar drags from anywhere.

**Fixed**
- **"That click didn't open the inventory" when it did.** Wspr looked for the word INVENTORY on screen and gave up after the first 30,000 things on your screen (TDX's lobby has more). Now Teach also learns the window your click opened: the biggest window that wasn't on screen before the click. From then on, that window being on screen is how Wspr knows the inventory is open. Without it, it reads every screen of the game for INVENTORY, Current loadout, or a Search box with Equip / Unequip buttons. It waits 4s for the window to open.
- **The bar drags from anywhere on it** (its text too), the release is always caught, and it no longer jumps back while you drag it as it grows. A click without moving still opens the window.

If you taught the inventory button before this version, press Teach again so Wspr learns the window too.

### 1.16.15
Nothing Wspr tells you is cut off any more.

**Changed**
- **The bar grows to fit what it says,** always (not only while teaching or joining): wider first, and past 900px (or your screen's width) it wraps onto more lines and grows taller. Steps, the map vote, joining, equipping: every message shows in full.
- **Messages (the pop-ups at the top right) are as tall as their text,** and a long one stays up longer (up to 12s).
- **Teaching the inventory button says plainly what to do** on the bar: "TEACH THE INVENTORY BUTTON - Click your loadout (the tower slots on your screen) or whatever opens the inventory. Wspr saves it once the inventory opens, then you can close it (54s left)". It says when a click didn't open it, and the bar has Cancel.
- The bar shows EQUIP and what it's doing while Wspr equips towers.

### 1.16.14
Teach Wspr how to open your inventory.

**Added**
- **Inventory button** (Strategy page, Replay settings): in the lobby press Teach, then click what opens your inventory (in TDX, your loadout). Wspr folds into its bar while you do it, and saves it once the inventory shows up (a click that doesn't open it is ignored, and it waits for the next). From then on, equipping presses it to open the inventory and again to close it. Forget clears it.
- The bar shows EQUIP and the tower while Wspr equips.

**Changed**
- The optional "Learn equipping" call is gone from the page: TDX's lobby has nothing for it to learn (equipping goes through the inventory).

### 1.16.13
Equipping works in TDX's lobby.

**Fixed**
- **The missing tower wasn't equipped and it joined straight away.** TDX's lobby keeps your loadout inside the inventory, where Wspr couldn't read it, so it thought there was nothing to check. Now, when the loadout can't be read, Wspr opens the inventory and checks each of the strategy's towers there: a card that says Unequip is in already, Equip puts it in. Auto join waits until it's done. Between farm matches it doesn't open the inventory again for the same towers (12 hours).
- With a full loadout, the tower it takes out to make room is read off the inventory too: a card that says Unequip whose tower none of your strategies uses.
- **Learn equipping** no longer just says Wspr can't read your loadout: in the lobby there's no call to learn, and you don't need one, since equipping goes through the inventory.

### 1.16.12
Wspr equips the strategy's towers for you.

**Added**
- **Equip the strategy's towers** (Strategy page, Replay settings; on): before Auto or Play joins from the lobby, the strategy's missing towers go into your loadout, in the place of towers it doesn't use. With several Auto strategies, it equips what all of them need, the first one's towers first. Auto join waits until it's done, and a message says what went in and what couldn't ("Couldn't equip Medic (not in your inventory): the replay skips it"). Back in the lobby between farm matches, it checks again.
- **Through your inventory, untaught:** Wspr folds into its bar, presses the backpack button, opens the Towers tab, types the tower into Search and presses Equip under its card. With a full loadout it searches a tower none of the strategies uses, presses its Unequip, then Equip again. Afterwards it clears the search and closes the inventory. If it can't find the backpack button, it asks you to open the inventory and carries on from there.
- **Learn equipping (optional):** faster, without the window. In the lobby press Learn, then equip any tower by hand; Wspr keeps the call that carried that tower's name (with the slot, when the call names one, and the call that took a tower out first, if you did). Forget goes back to the inventory way.

### 1.16.11
Farm stop rules: the farm stops by itself.

**Added**
- **The farm counts its matches.** From pressing Auto in the lobby, every match it finishes is counted with its result, across the teleports. The Strategy page shows "Farm: 4 matches (3 won, 1 lost) in 1h 12m", and the lobby's Auto line shows "4 matches played of 10".
- **Stop after** (Strategy page, Replay settings): so many matches (5, 10, 25, 50), so many hours (1, 2, 4, 8; a match under way is played to the end first), or so many losses in a row (1, 2, 3). When one is reached, auto join goes off, Back to lobby still brings you to the lobby, and Wspr waits there. Switch Join automatically on to start a new run (the counts start from 0).
- **A map it has no strategy for:** Stay (the match runs unplayed, as before), Leave (back to the lobby to join again), or Stop (the farm stops).

**Changed**
- Back to lobby's teleport fallback and Leave share one way back to the lobby.

### 1.16.10
Map-aware farming: Auto on a strategy for each map, and the farm plays whichever map comes up.

**Added**
- **Auto on several strategies.** Press Auto on a strategy for each map you farm. The first one you pressed decides the mode auto join joins (the Strategy page marks it "AUTO (joins its mode)"); the others say "Also farming Crossroads: it plays when Crossroads comes up". Press Auto on one to take it out; taking out the last one stops the farm as before.
- **The voting room votes for any of their maps.** Wspr looks at the boards once and votes for the first of your maps that's there, so it rerolls with CHANGE MAPS only when none of them is up (far fewer rerolls, and less waiting on everyone's vote in a party). VIP chooses the first strategy's map. The bar says "none of your 3 maps is on the boards - CHANGE MAPS (2)" while it looks.
- **The match plays the strategy for its map.** Once the map loads, the Auto strategy recorded on it starts. On a map none of them is for it doesn't play (with "Auto-play only on its own map" off, the first one plays).
- **Only strategies for the joined difficulty count.** A strategy played on Hard isn't voted for or played in an Easy match (Wspr warns when you add one like that). Strategies that don't say their mode count everywhere.
- In the lobby, the Strategy page's Auto line lists every map it votes for and every tower the farm's strategies need that isn't equipped.

### 1.16.9
Play in the lobby plays a strategy from the start, and VIP only when you say so.

**Added**
- **Play on a strategy, in the lobby,** now does the whole thing once: it joins the strategy's mode the way it was played (Matchmaking, Party or Solo, and the difficulty), votes for its map in the voting room (with or without VIP, as you set it), and replays it in that match. Auto isn't switched on: the match after that is up to you. It warns about towers that aren't equipped, and asks you to teach the mode if Wspr can't join it yet. Cancel on the Auto join page calls it off.

**Fixed**
- **"I have VIP" off now means no VIP.** If you had taught OVERRIDE MAP, the map vote used it even with the switch off. Now the switch decides: off, it only votes and presses CHANGE MAPS. Teaching OVERRIDE MAP switches it on for you.

### 1.16.8
Auto off really stops the farm.

**Fixed**
- **Auto off cancels the join it was going for.** Switching auto join off used to forget the join before it could be stopped, so a match that was already being looked for still went ahead. Now Wspr stops pressing the menus, and a join it already sent is cancelled with the game's own Cancel / Leave button (it says so if it can't find one). Cancel on the Auto join page and switching Join automatically off do the same.
- **Auto stays off after you rejoin.** When Wspr loads in the lobby with no Auto strategy but auto join still on from the farm (also when Auto was turned off in an older Wspr), auto join goes off too, so nothing starts by itself. Turning Auto off is saved straight away, so a teleport right after can't bring it back.

**Changed**
- Back to lobby after the match: if RETURN TO LOBBY doesn't take 5 presses, Wspr teleports to the lobby instead (the way Settings' Go to lobby does).

### 1.16.7
Auto off stops the farm.

**Fixed**
- **Turning Auto off stops the farm,** in the lobby or in a match: auto join and Back to lobby go off with it (and a join under way is cancelled), so rejoining the lobby no longer starts another match. Before, only Auto off in the same lobby did this, and it was forgotten after a teleport. Deleting the Auto strategy does the same.

### 1.16.6
Back to the lobby when the match is over, so the farm goes round again.

**Added**
- **Back to lobby after the match** (Strategy page, Replay settings; Auto in the lobby turns it on): when the match ends, Wspr saves the battle log, stops the replay, and presses RETURN TO LOBBY 5s later, so auto join can start the next match. The bar shows OVER and a countdown. If the press doesn't take after 5 tries, it asks you to press it yourself.
- **How the end is noticed:** a lobby button is on screen and something says the match is over: Victory, Defeat or Game over, end-screen words next to the button (rewards, waves survived), a panel named like an end screen, or the base at 0. A lobby button in a menu you opened mid-match is never pressed; the console says when it saw one and left it.

**Changed**
- The battle log knows a few more result words (Match complete, Base destroyed and others).
- "Back to lobby" left the Teach page's Coming later list.

### 1.16.5
Auto in the lobby starts the whole farm.

**Added**
- **Auto on a strategy, in the lobby,** now sets everything up for it: auto join follows it (Follow the Auto-play strategy), the map vote is switched on for its map, and Join automatically starts the countdown. A message says what it will do: "Joins Party · Easy, votes for Cow Annoyance, then plays it". Pressing Auto again switches it off (and stops auto join if Auto had switched it on). If Wspr can't join that mode yet, it says so and asks you to teach it.
- **Strategies remember how they were joined:** Matchmaking, Party or Solo and the mode ("Party · Easy"), when Wspr's auto join made the join (new recordings and battles from now on, and share codes carry it). Auto join uses exactly that. Older strategies use their mode the way you picked on the Auto join page.
- **Towers that aren't equipped:** pressing Auto checks the strategy's towers against your loadout and warns "Not equipped: Medic, Accelerator. Equip them before the match, or the replay skips them." In the lobby the Strategy page's Auto line shows how it joins, the map it votes for, and NOT EQUIPPED towers, kept up to date while you change your loadout. If your loadout can't be read, nothing is checked (the console says so).

### 1.16.4
**Fixed**
- **The map vote pressed E on the board next to the map.** After finding the board with the map's name, Wspr took the first E it found in the folder that holds all the boards, which could be the neighbour's. Now it takes the E closest to the board with the name (only the room's "Vote" prompts when they say so), and the console (F9) logs which one and how far it is.

### 1.16.3
**Fixed**
- **The replay knows the voting room.** After joining a mode you go to a voting room in the match's own server, vote there, then get moved onto the map. A replay started in the room (Play or Auto-play) now waits there: "waiting for the map - still in the voting room", then "waiting for the map to load" until the map is known or a wave counts, then it starts. Before, it ran through its steps in the room, where nothing can be placed. If Wspr can't name the map, it goes anyway 3 minutes after you leave the room.
- Wspr knows you're in the room from the vote you taught (its screens are near your character) or from the game's CHANGE MAPS / OVERRIDE MAP buttons. Once you're moved onto the map, the room's screens are far away, so Wspr stops treating them as up (and the map vote only presses screens near you).
- The map vote waits up to 4 minutes in the room (was 90 seconds), for parties that take a while.

**Changed**
- **The map vote works without teaching.** In the voting room (the MAP VOTING room with 4 map boards), Wspr reads the map names drawn on the boards, finds the one for your Auto strategy's map, **walks your character up to it** (the E only works up close), presses E there, and then presses **READY**. A short glow shows the board it votes on. CHANGE MAPS, READY and OVERRIDE MAP are found by their words. It knows it's in the room from the MAP VOTING title or those buttons. Teaching (Teach, Map vote) is now only needed if a part doesn't work in your game: what you taught is tried first.
- **CHANGE MAPS until the map shows:** the game lets you press it as often as you like, so Wspr keeps pressing it (every 3 seconds) until the map is on a board, instead of stopping after 6. It only stops after 150 new sets, in case the strategy's map name never matches a board's, and says so. In a party it still stops once the counter shows the others haven't voted.
- **"I have VIP"** (Strategy page, under Vote for its map): lets the map vote use OVERRIDE MAP without teaching it: it opens it, types the map into the search box, picks it, then votes for it on the left board. Leave it off without VIP (the button may offer to buy it). Teaching OVERRIDE MAP switches VIP on too.
- "Map screen" is now called the **voting room** / **Map vote** everywhere (the Teach card is **Map vote**).

### 1.16.2
**Fixed**
- **A replay started on the map screen placed towers straight away.** Now a replay (Play, or Auto-play) waits while the map screen is up ("waiting for the map - the map screen is up") and starts once the map has loaded. Wspr knows the map screen from the buttons you taught, or from the game's CHANGE MAPS / OVERRIDE MAP buttons even if you haven't taught it.

### 1.16.1
**Fixed**
- **The bar cut off the step to do** while teaching the map screen (and long auto join steps). The bar now grows to fit its text (at least 620px, never wider than the screen, in 40px steps so the countdown doesn't make it twitch), and anything still too long ends in "...". The map screen steps are shorter too ("step 1/6: press the vote-for-new-maps button (Skip if none)").

**Changed**
- **Voting with E at a map screen:** teaching the map screen takes an E press at a map's screen as the vote (and for voting for new maps and Ready too), not only a click on a Vote button. Wspr then finds the other map screens like it, reads which map each one shows, and presses E on the right one (it holds E as long as the prompt asks). Clicking still works for anything that's a button. Teach it again to switch the vote to E.
- If the map screen never goes away (screens left standing in the world), Wspr stops looking after 90 seconds, so auto-play isn't held up.
- **CHANGE MAPS and [VIP] OVERRIDE MAP by name:** the teaching steps name them, and Wspr finds them by their words even when the counter changes (CHANGE MAPS [0/1], [1/4]) or the screen was rebuilt. CHANGE MAPS works even if you skipped it while teaching. OVERRIDE MAP is only used if you taught it (so Wspr never presses it without VIP).
- **New maps in a party:** after Wspr votes for new maps, if the counter shows the others haven't voted (like [1/4]), it stops there instead of pressing again (that would take its vote back) and says so on the bar.

### 1.16.0
Map vote: auto join, the map and auto-play now work as one farm.

**Added**
- **Map vote** (Strategy page, Replay settings: "Vote for its map"). On the map screen after joining a mode, Wspr votes for the map of the strategy set to Auto, then presses Ready (solo, that starts the match straight away). In order:
  1. The map is on one of the 4 cards: it votes for it.
  2. Otherwise, with VIP: it presses the choose-map button, types the map into the search box, picks it from the list (it lands on the left card), then votes for it.
  3. Otherwise: it votes for new maps (up to 6 times) and looks again. In a party everyone has to vote for new maps, so if the map never shows, Wspr stops and leaves the vote to the players (auto-play won't start a strategy on another map).
- The bar shows **MAP** and what it's doing, a ring flashes on each button it presses, and Wspr folds into the bar while it votes (with "Minimise while joining" on), then comes back when the map screen closes. Auto-play waits while the map screen is up, so the strategy starts on the right map.
- **Teach the map screen once** (Settings, Developer mode, Teach, **Map screen**): press Teach on the map screen after joining a mode, then follow the bar: the vote-for-new-maps button, the VIP choose button, the search box, a map in the list, Vote on a card, Ready. Skip what you don't have (without VIP, skipping the choose button skips the search box and the list too). **Forget it** clears it.
- **Follow the Auto-play strategy** (Auto join page): auto join joins the mode the Auto strategy was recorded in (Matchmaking, Party or Solo as picked above), instead of the row you picked. If that mode can't be joined yet, it joins your pick as before.

### 1.15.4
Steadier matches: who spends the cash, smoother frames, and a clean unload.

**Fixed**
- **The upgrade queue spent the replay's cash.** While a running replay waits for cash to place a tower or buy an upgrade, the upgrade queue now waits too ("waiting - the replay needs the cash first"), so the replay stays in step with its recording. Auto-replace still goes before both. A paused replay doesn't hold anything.
- **Small stutters every second.** The tower list, the tick, auto-replace and the scan all used to run on the same frame. Now each frame runs at most one of them (the others follow a frame or two later). Loops that wait for a placed or sold tower to show up no longer rebuild the tower list right after the main loop did. The slow memory search (only used when the game's tower list isn't found) runs every 12s instead of every 3s.
- **Unload left things running.** The "?" card's two input listeners are now disconnected on unload, a join that's still pressing the game's menus stops, and guide mode no longer piles up old connections each time it starts.

### 1.15.3
**Changed**
- **No shadow behind the window:** the dark drop shadow around the window is gone. The window's glass, rounded corners and thin border stay.

### 1.15.2
**Added**
- **Minimise while joining** (Auto join page, on by default): when auto join starts a join, Wspr folds into its bar so you can watch it press the game's menus. The bar gets wider and shows **JOINING**, the mode, and the step it's on ("step 3 of 5: pick PARTY"), then "looking for players" or the teleport wait. A ring flashes on each game button as Wspr presses it.
- **CANCEL on the bar** while joining (the REPLACE / ABILITY pills step aside). Cancelling, or the join giving up after 3 tries, brings the window back. If you open the window yourself during a join, a retry won't fold it again.
- **Gradient themes** on the Theme tab, in their own section: **Aurora** (teal to violet), **Sunset** (rose to deep purple), **Ocean** (blue to navy), **Synthwave** (magenta to indigo), **Emerald** (green to deep teal), **Inferno** (amber to crimson), **Twilight** (indigo to plum) and **Glacier** (ice blue to indigo). The window's glass runs corner to corner through three colours, the bar's runs side to side, and cards are a little see-through so the gradient shows. Each comes with a matching accent, and the previews show the real gradient.

**Changed**
- **Join now after a cancel** starts over (try 1 of 3), and auto join carries on from it.

### 1.15.1
**Added**
- **Events tab modes:** the Teach page's Game modes card has "The mode is on: Modes / Events". Pick Events for a past event mode, and teaching adds a step after Change mode: pick the EVENTS tab. Joining presses it too. Teaching an Events mode for Matchmaking also works out Party (and the other way round), but not the usual modes.
- **Join it with Matchmaking / Party / Solo** on the same card, so you choose how the mode you teach is joined right there.
- **Cancel while teaching:** the bar shows **SKIP STEP** and **CANCEL** while you teach auto join (in place of the REPLACE / ABILITY pills), and the Teach page's Teach button turns into **Cancel**. Cancelling keeps nothing from that try and brings the window back. The Auto join page's Cancel does the same.

**Fixed**
- **The "?" card closed right away** when the mouse moved on the "?". It now follows the mouse's hover on the "?" and the card first, and its position check counts the top bar either way.
- **REPLACE / ABILITY on the bar** glowed as a soft box behind them. Now the pill itself lights up while it's on: an accent fill, white text and dot, and a border that slowly breathes.

### 1.15.0
Teaching moves behind Developer mode.

**Added**
- **Developer mode** (Settings → Developer, at the bottom, off by default). Turning it on shows an **Open Teach** button and brings back the teach buttons around Wspr.
- **Teach page** (DEV, opened from Settings; the sidebar keeps Settings lit, and Back to Settings returns): one card per thing Wspr can learn, each with a "?" for how:
  - **Game modes** (lobby): the old Teach Wspr card, a new or event mode taught once in the game's menus.
  - **Game speed**: the speed gamepass (0.5x / 1.5x) and its vote, moved here from Strategy's Replay settings.
  - **Aimed abilities**: how many are learned (like a Medic's Uber), with a button to the Abilities page.
  - **Picked up by watching**: placing, selling, the skip vote and the wave counter, learned or not.
  - **Coming later**: ideas Wspr could learn the same way (play again, back to lobby, ready / start early, map and difficulty vote, other gamepasses, rewards), marked PLANNED.

**Changed**
- With Developer mode off, Auto join's Teach / Teach again / Forget buttons are hidden, and Ability rules show Learn only for an ability that isn't learned yet (a rule can't work without it); Relearn needs Developer mode. Everything already taught keeps working.

### 1.14.2
**Added**
- **Larger minimise** (Settings → Appearance, off by default): the minimise button gets wider (64px) with a thicker, longer dash, and a click anywhere on the window's top bar minimises it. Dragging the top bar still moves the window; only a click (no drag) minimises. A handle in the middle of the top bar lights up in your accent with "Click to minimise" when the mouse is over it.

### 1.14.1
One minimise, done better.

**Changed**
- **No extra window button:** the Mini-HUD button from 1.14.0 is gone. The minimise button you already had now folds the window into the Mini-HUD bar instead of the old pill: wave, cash, what's running, the REPLACE and ABILITY pills and the expand button.
- **Drag it anywhere:** grab any part of the bar that isn't a button. It follows your pointer with a short glide, lifts slightly while held, settles on screen when you let go, and Wspr remembers where. A click without dragging opens the window.
- **Smoother:** the window flies into the bar and back (0.36s), then fades away over it, so nothing pops; the bar grows in and its border brightens under the mouse.
- **Auto join teaching** uses the bar too: it widens and shows the step to do.
- The status card now shows only while the window is hidden (the bar has the numbers while minimised).

### 1.14.0
Mini-HUD: fold the window into a small bar for the waves.

**Added**
- **Mini-HUD button:** a new button left of minimise in the window's top right (a thin bar icon). It folds the window into a one-row glass bar (420 × 38) with a smooth morph, and the bar can be dragged anywhere (Wspr remembers where).
- **In the bar:** the wave and cash in monospace, then what's running: recording (REC and its steps), a replay (PLAY or PAUSED, step of steps), or auto join in the lobby (JOIN ON / OFF). REPLACE and ABILITY pills switch auto-replace and auto-ability on and off right there, in step with the switches in the window.
- **Expand:** the button at the bar's right end (or your show / hide key, RightShift by default) opens the full window again, where it was and at the size it was.
- While the bar shows, the status card stays away (the bar has the numbers). Settings → Centre the window also puts the bar back at the top middle.

### 1.13.6
Smoother, with a little glow, and filters for the long lists.

**Added**
- **Filter boxes:** What to join (Auto join), Choose which towers (Auto-replace) and Upgrade by tower type (Upgrade queue) have a small Filter box in their header. Typing shows only the rows that match, as you type; the × clears it. When nothing matches, the list says so.

**Changed**
- **The "?" help card** closes as soon as your mouse is off both the "?" and the card, clicked or not (a tap anywhere else closes it on touch). It fades, slides and grows in (0.2s) and fades out.
- **Switches** slide their knob and fade their colour in 0.16s (Quint, out).
- **The sidebar's selection** slides to the page you pick (Quint, out).
- **Soft glow:** Record, Join now and Import (Strategy and Profiles) have a soft accent glow behind them, switches glow while they're on, and the sidebar's Tower list and Remote hook dots glow in their colour while they're live.

### 1.13.5
Less text, faster lists. Looks only: nothing Wspr does changed.

**Changed**
- **Help moved into "?" badges:** the how-to paragraphs on Strategy, Abilities, Upgrade queue, Battle log and Auto-replace are now a small round "?" beside the section title. Hover it for a floating card with the full text, beside the "?" so your pointer doesn't cover it, always kept on screen. The card stays open while your mouse is on the "?" or on the card, and closes when it's on neither. Strategy's "?" sits beside the page title and changes between the recording and replay how-to.
- **Long option descriptions** keep their one line and get a "?" beside the title with the whole text.
- **The "Adding a tower" card** on the Upgrade queue page is gone: its text is the Queue section's "?".
- **Compact tower rows:** Choose which towers, the upgrade queue and Upgrade by tower type rows are about 25% shorter, so more towers fit without scrolling.
- **State strip:** a 3px strip at the left of each tower picture is your accent while that tower is automated (auto-replaced, upgrading by type on, the queue running) and grey while it's off.

### 1.13.4
A sharper, tactical look. Looks only: nothing Wspr does changed.

**Changed**
- **Sharper corners:** the window is 8px, cards and rows 6px, buttons, inputs and badges 4px. Round things (dots, toggles) stay round.
- **Monospace readouts:** numbers and live readouts use Roboto Mono: the status bar (wave, cash, towers, hook, keybind), the About tab's performance figures, upgrade paths and levels (P1, P2 and the level numbers in the group steppers, the tower panel and the towers table), and Auto join's 5s / 10s / 30s countdown. Headings and descriptions keep Builder Sans.
- **Auto replace counters:** the Replaced, Re-upgrades, Died and Sold tiles each have a 2px colour bar on top (Mint, your accent, Rose, Gold), a bold 22px monospace counter and a small uppercase label.

### 1.13.3
A glass look for the window. Looks only: nothing Wspr does changed.

**Changed**
- **The window is glass:** slightly see-through (0.08) over the game, with a top-to-bottom gradient (Midnight: #14151E to #0B0C10; every other theme gets its own from its colours, and switching themes repaints it).
- **Hairline borders:** a 1px white border at 0.93 on the window, the sidebar's edge and every card.
- **Hover glow:** Auto join modes, tower rows, loadout cards, ability rows, Choose which towers rows, saved strategies, battles and profiles brighten their border to 0.78 and tint it toward your accent when you hover (0.15s). Tower table rows show their border only on hover.
- **Top-edge light:** every section card has a soft 1px light along its top edge, fading out at both ends.
- The window's drop shadow fades out entirely outside the window, so it never shows through the glass as a darker band.
- All of it lives in the UI kit's glass helpers (`U.Hairline`, `U.HoverBorder`, `U.TopHighlight`) and the theme's `GlassTop` / `GlassBottom`, so themes and accents keep working.

### 1.13.2
Skip votes keep their moment in the wave. Everything else is unchanged.

**New**
- **Seconds into the wave** are saved with every step (Record and the battle log), so a skip vote is now "wave 12, 0:08 in", not just "wave 12". Battles saved before this work it out from their wave log, when each wave began (except the first wave of a battle the log joined late).
- **Skip at the same moment** (Replay settings, on by default): a replay votes to skip when that many seconds of the wave have passed, like the recording, instead of as soon as the vote opens. The status shows "skip vote in 5s (0:08 into the wave)". If the wave ends first, that vote is dropped as before. Without a saved moment (old share codes, or the wave started before Wspr loaded) it votes as soon as the vote opens.
- The battle log timeline and the strategy steps show it on skip votes ("wave 12 · 0:08 in"). Share codes keep it. Copy report shows the setting.

### 1.13.1
The replay adapts like the guide does. Everything else is unchanged.

**New**
- **Use towers I already have** (Replay settings, on by default): start a replay partway through and the towers you already have count as the strategy's first place steps of their kind, each paired with its nearest tower (it doesn't have to be the exact spot). Their place steps are passed, and upgrades they already have are passed too, so the replay picks up where you are. "Replay: using 3 towers you already have".
- **Tower limits:** when the game won't let you place a step's tower (your team already has the most of it, or you're at the tower limit), the replay skips it after 4 seconds instead of waiting the full give-up time, with that tower's upgrades, sells and abilities. More of that kind are skipped at once while the limit holds. The status shows "skipping it in 3s".
- **Towers you don't have** were already skipped (Skip towers you don't have); now you get one notice per tower instead of one per step.

### 1.13.0
Profiles. Everything else is unchanged.

**New**
- **Profiles** (new page in the sidebar, under Wspr): a named setup per strategy, like "Voidmare" or "Easy farm", that you switch to in one click.
  - **What a profile holds:** upgrade groups, ability keys and ability rules, which towers get auto-replaced and their min money, and the automation switches (auto-replace, re-upgrade, auto-ability, chaining, hotbar, upgrade queue, auto skip and its waves). Not the theme, window or keys to show/hide, and not what Wspr learned (call formats, Uber's call): those stay shared by every profile.
  - **The profile in use is just your current settings.** Change anything and it's part of that profile. Switching saves it first, then loads the other one, and every page updates straight away.
  - **New profile:** **Copy of this** starts from your current setup, **Blank** from Wspr's defaults. **Rename** renames the one in use.
  - **Share** copies a code (`WSPRP1:...`) a friend can paste under Your profiles and **Import**. Only profile settings with valid values are taken from a code.
  - **Delete** asks for a second press, and the one in use can't be deleted.
  - Manual only: a profile stays until you switch. Up to 30 profiles. Copy report shows the profile in use.
- The sidebar spacing tightens a little so the new page fits the small window size.

**Changed**
- **Upgrade by tower type lists only your equipped towers** (your loadout, plus anything you've placed), not every tower you ever set up. Levels saved for other towers are kept and come back when you equip that tower again. Until Wspr has found your loadout, everything shows as before.
- **Abilities only show equipped towers too.** An ability rule (a Medic's Uber) only shows while that tower is equipped, and the hotbar only shows keys for equipped towers. The rule and the key stay saved.
- A key bound to an ability of a tower you haven't equipped goes to the game as normal, instead of Wspr catching it.

**Guide fixes**
- **Upgrade steps show every path:** "Upgrade Oil Derrick to 3-2 (now 3-0)", never just "3". Under it: "Next: path 2, 2 levels", the path to press. Levels are written 3-2 in the guide.
- **Start the guide partway through:** the towers you already have count as the strategy's place steps of that kind (the first ones, each paired with its nearest tower, it doesn't have to be the exact spot). Every step they've already done is passed, levels included, and you get "Caught up: 5 steps passed (2 towers found)".
- **Tower limits:** when the game won't let you place a step's tower (your team already has the most of it, or you're at the tower limit), the card says "Can't place: the game's limit for this tower is reached. Skipping it in 4s." Then it skips that place step and the upgrades, sells and abilities for that tower. More place steps of that kind are skipped straight away while the limit holds. The end card counts towers skipped for the game limit.
- **Towers you didn't equip:** a place step for a tower that isn't in your loadout is skipped straight away, with that tower's upgrades, sells and abilities. When the guide starts it tells you which towers are missing ("Not equipped: Medic. Their steps will be skipped."), Up next marks them, and the end card counts them. Until Wspr has found your loadout, nothing is skipped for this.

### 1.12.0
Choose which towers auto-replace puts back. Everything else is unchanged.

**New**
- **Choose which towers** (Auto-replace page, new panel): every tower type in your loadout (and any you've placed) with a switch. Off: that type is never put back when it dies. Saved for every match. **All on / All off** at the top, and **Min money** jumps to the Loadout page where the minimum cash per type is set. Each row shows how many you have placed and what it waits for.
- **Replace this tower** (Towers page, open one of your towers): switch off auto-replace for just that one, e.g. keep one Oil Derrick replaced but not the other two. This match only, since towers get new IDs every match. The Auto-replace page shows "1 switched off this match" with a **Turn it back on** button.
- A tower switched off while it's already waiting to be placed is dropped from the waiting list. Copy report lists the towers switched off this match.

### 1.11.0
Ability rules: auto-Uber. Not tested in a match yet. Everything else is unchanged.

**New**
- **Ability rules** (Abilities page, new panel) for abilities you aim at a tower, like a Medic's Uber.
  - **Learn:** press **Learn**, then use the ability once by hand on any tower (within 60s). Wspr remembers the call the game was sent, with "this Medic" and "that tower" swapped out. It's saved, so you only learn it once.
  - **Goes on:** click the tower types it should go on. The number shows the order: **1 Phaser, 2 Refractor** means the nearest Phaser first, and a Refractor only if you have no Phaser.
  - **Switch it on** and it's used the moment it's ready, on your best target. **From wave** holds it until that wave (for a boss wave).
  - Several Medics take turns, so two never Uber the same tower. A tower that just got Uber isn't picked again for 10s.
  - If the game refuses it (out of range?), that Medic tries the next tower instead.
  - **The ability's key aims by the rule too**, rule switched on or not: press it and Uber lands on your priority tower at once, no clicking. With no picked tower free, point your mouse at any tower (yours or a teammate's) and press the key. Neither: "point at a tower and press again".
  - If the rule used it a moment before your key press, the key says "UBER just went on Refractor (rule)".
  - Auto-ability leaves an ability alone while its rule is on. Uses by a rule aren't recorded in Record or the battle log.
  - Only your own towers are targets. Tower health isn't read.

### 1.10.0
Ability keys: one key per ability, like TDS. Not tested in a match yet. Everything else is unchanged.

**New**
- **A key for every ability** (Abilities page). Press **Set key** on an ability (EDJ's Encore, a Medic's, Jet Trooper's relocate...), then press any key. In a match that key uses the ability straight away, with no tower to click first.
  - **One / All:** with several towers of that kind, **One** uses the next tower that's ready (press again for the next), and **All** uses every ready one at once.
  - **Aimed abilities** (Jet Trooper's relocate): the key starts the game's own aiming, as if you clicked its icon on the left, then you click the spot yourself.
  - Not ready? You get "Encore ready in 12s".
  - Keys work even if the game also uses that key, but never while you're typing in chat.
  - Keys are saved by tower and ability name, so they work in every match.
  - Backspace clears a key. A key already used by another ability moves to the new one. Wspr's own keys (show / hide, quit, guide) can't be taken.
- **Ability hotbar** (on by default, switch on the Abilities page): your abilities with a key, shown at the bottom of the screen. Each shows its key, a cooldown curtain with the seconds left, how many towers are ready ("2/3"), and a breathing glow when ready. Pressing squashes it with a green flash. Click a slot to use it too. Drag it by its handle and it stays there.
- Abilities you use with a key are recorded in Record and the battle log, like ones you click.

### 1.9.0
Guide mode: a strategy you play yourself, step by step. Not tested in a match yet. Replays, Auto and everything else are unchanged.

**New**
- **Guide** (Strategy page, on every saved strategy, and on every battle in the battle log). Instead of playing the strategy for you, Wspr shows what to do next and follows along. **Wspr sends nothing to the game in guide mode:** every placement, upgrade and click is yours.
  - **The guide card:** the step to do now (tower picture, a coloured PLACE / UPGRADE / SELL / ABILITY / SKIP / SPEED tag, what to do), the wave it's for, and a cash bar that fills as you earn and shines when you can afford it. Also a progress bar, the next two steps, and Back, Pause and Skip buttons. Drag it by the top. It stays where you leave it and stays on screen while the window is hidden.
  - **On-screen markers:** a glowing, pulsing ring with a ripple and a floating label on the spot to place on. The next placements show as faint numbered rings. The tower an upgrade, sell or ability is about gets an outline and a label. When the spot is off screen, an arrow at the edge points to it.
  - **It moves on by itself:** a placement when that tower shows up on the ring (or anywhere, if you put it somewhere else: the guide follows that tower), an upgrade when the tower reaches the level, a sell when it's gone, an ability when you use it, a skip vote when you vote (or the wave passes), a speed change when you change it.
  - Upgrades in a row on the same tower are one goal ("Refractor to 2 · 4").
  - A tower auto-replace puts back keeps its steps.
  - Steps for a tower you skipped are skipped too.
  - **Animations:** the card slides in, steps slide and fade, a finished step bursts confetti with a "Nice!", the border's colours go round faster when you can do the step, and the end of the strategy gets a bigger party.
  - **Skip key:** `RightBracket` (]) by default. Change it under Settings > Keyboard.
- Starting a replay closes the guide.

### 1.8.6
Abilities and tower options are recorded and replayed. Not tested in a match yet.

**New**
- **Abilities and tower options are steps now.** Record and the battle log save the abilities you click and the options you change on your towers, like an Aviator's flight path (circle or figure 8) or targeting. A replay does the same thing to the same tower at the same point.
  - They show in the step list and battle log, e.g. `Aviator (step 4): <call> Figure8`. The battle log summary counts them.
  - If an ability is still on cooldown, the replay waits for it (up to 20 seconds).
  - **Repeat abilities and tower options** (Replay settings, on by default) turns this off.
  - Wspr's own auto-ability uses aren't saved. Auto ability does them again during the replay.
  - Strategy codes carry these steps. When importing, a step is only accepted if it's aimed at one of the strategy's own towers and isn't about buying, trading, chat or moderation.
- Wspr now watches calls with option, setting, mode, pattern, flight, action, toggle or switch in their name, so tower options are noticed.

### 1.8.5
A new logo and smoother animations. Not tested in a match yet.

**New**
- **Wspr's logo** is the neon W emblem, shown in the sidebar, the minimised pill, the status card and the About page. It downloads once from GitHub (`brand/logo128.png`) like the tower pictures and fades in. If the executor can't load pictures, the old W tile stays.

**Changed**
- **Smoother animations.**
  - Buttons, window buttons, sidebar items and theme cards ease in and out on hover and click instead of snapping.
  - The window opens, minimises and comes back with a smooth ease. The old bounce wobbled when frames dropped.
  - Switching pages fills the page before it slides in, so the slide no longer jumps on heavy pages like Towers.
  - Letting go of the window off-screen eases it back into view instead of jumping.

### 1.8.4
One tower type, different paths. Not tested in a match yet.

**New**
- **Split** (Upgrades page, Upgrade by tower type). Each tower type can now have several groups, each with its own goal and **How many**. For example, Oil Derrick group 1: **4-0**, How many **1**. Group 2: **0-4**, How many **All** (all the rest).
  - Towers join groups in the order you place them. Groups with a number fill first, then **All** takes the rest. The first derrick goes top path and every later one goes bottom path.
  - A tower keeps its group for the whole match, so it's never sent to a path it can't take. If it's sold or dies, the next new one takes its place.
  - A new split can take a tower from **All** only if that tower hasn't been upgraded yet.
  - Each group has its own **First** step. "First" only waits for the towers in that group.
  - After a reload mid-match, towers that were already upgraded go back into a group whose goal they can still reach.
  - Lowering **How many** takes the last-placed towers out of that group. A tower that fits no group is left alone.
  - **Remove** deletes a group once a type has more than one.

**Fixed**
- A tower you queue by hand is yours for the match. Before, once it finished and left the queue, its type's group could take it and upgrade it further.

**Changed**
- Each group row shows how many towers are in it (e.g. "1 of 1 in it"), not every tower of that type.
- Copy report lists each group with its How many and how many towers are in it.
- Saved groups from before keep working. They count as **All**.

### 1.8.3
The party speed vote is built in.

**New**
- **Party speed now votes for you.** After asking for 0.5x or 1.5x in a party, Wspr casts your yes vote about a second later, the same way you do by hand. This also applies to a solo strategy replayed in a party.

**Changed**
- 0.5x in a party is confirmed from a real match, so the 0.5x label isn't a guess any more.
- Your own speed vote is no longer recorded as an extra speed step, because the speed step already sends it.

### 1.8.2
The game speed is built in: nothing to learn. Taken from real solo and party matches, but replay not tested in a match yet.

**New**
- **Tower Defense X's speed calls are built in.** Wspr already knows the solo call (0.5x / 1.5x, no vote) and the party call (asks everyone to vote). Speed steps in Record, the battle log and replays work without pressing **Learn**. You still need the speed gamepass.
- **Solo and party swap by themselves.** A strategy recorded alone and replayed with friends asks for a party vote. One recorded in a party and replayed alone changes the speed at once. The step shows `(solo)` or `(party vote)` when it was swapped.

**Changed**
- Speed steps from these calls read as **1.5x** / **0.5x** (or **off**) in the battle log and step list, instead of "on".
- The Learn row says the speed is built in. **Learn** is only needed if the game ever changes its speed button. A vote you taught Wspr is still sent after the speed call.

### 1.8.1
Learning the game speed. Not tested in a match yet.

**New**
- **Learn game speed** (Strategy page, Replay settings). In Tower Defense X, changing the speed takes three clicks: **>>>** (the speed gamepass), **0.5x** or **1.5x**, then a vote everyone answers. Press **Learn** in a match, do those three clicks by hand once, then press **Done** (it also stops by itself after 60 seconds).
  - While learning, Wspr looks at every call the game is sent. It leaves out ones sent over and over on their own (camera, ping...) and anything about buying, trading or towers.
  - It keeps the call that carries 0.5 or 1.5 (your choice), and the vote right after it, plus how long you took to vote.
  - The row shows what it learned, e.g. `ChangeSpeed(1.5)  then the vote  Vote(true)`. It's saved in `Wspr.json`, so it's a one-time thing.
- A speed change you record afterwards (Record, or the battle log) keeps its vote. A replay picks the same speed, waits the same moment, then votes for it.
- Strategies recorded before you learned it use the learned vote too, when the speed call matches.
- Strategy codes carry the vote. When importing, a vote is only accepted if its call has "vote" (or "speed") in its name or is the one you taught Wspr. The same safety rule as in 1.8.0 applies: never anything that sounds like buying, trading or towers.
- Speeds read as 0.5x / 1.5x everywhere (battle log, steps), including when the game sends them as text like "1.5x".
- Copy report shows what was learned.

### 1.8.0
A new look, a Theme tab, a battle log and more replay settings. Not tested in a match yet.

**New**
- **Theme tab** (in the Wspr group, above Settings): pick one of 8 colour themes, each shown as a small preview in its own colours. **Midnight** (the old look), **Graphite**, **OLED** (true black), **Abyss** (deep blue), **Forest**, **Nebula** (purple), **Ember** (dark red) and **Mocha** (warm brown). Each comes with a matching accent.
- **8 accent colours**, now with **Cyan**, **Lime** and **Gold**. Pick any accent with any theme.
- The whole window changes colour straight away, with no reload. Your theme is saved in `Wspr.json`.
- **Upgrade by tower type** (Upgrades page): set a **Goal** for a tower type, say Refractor to path 1 = 2 and path 2 = 5, and switch it on. Every Refractor of yours below that goes on the upgrade queue, and so does every new Refractor you place, including ones auto-replace puts back. Each type has its own switch, and the levels are saved for your next matches.
  - **First** (optional) sets a step every tower of the type must reach before any goes further. With First 2 · 4 and Goal 2 · 5, all your Refractors get to 2 · 4, then each goes on to 2 · 5. A Refractor placed later brings the first step back until it has caught up. The row shows how many are there ("first step: 3 of 5 at 2 · 4"). Leave First at 0 to go straight to the goal.
  - Upgrades are permanent until a tower is sold or dies, so Wspr only ever buys levels. Setting a lower Goal never downgrades anything: towers that already have it just leave the queue.
  - A tower you queued yourself keeps your own levels.
  - Removing a tower from the queue (or **Clear**) keeps it off until you change that type's levels. So does a tower the game refuses to upgrade further, for example because the path is maxed.
  - Switching a type off takes its towers off the queue.
  - Queue rows from a type say "by type". A tower from a type reaching its levels goes in the activity log rather than popping up, since there can be many. Copy report lists your types, first steps and goals.
- **Battle log** (new page, under Strategy, in matches and in the lobby): Wspr records every match by itself from the moment it loads, with no button to press.
  - What's kept: the map, the mode (when the game shows it, or what auto join joined), the date, how long it lasted, your loadout, players in the server, every wave with your cash and base health, every game speed change, every place / upgrade / sell (yours, the upgrade queue's and a replay's), skip votes, the cash and base health at the end, and whether you won or lost (from the game's victory / defeat screen).
  - **Open** shows all of that, with a timeline of everything in order.
  - **Save as strategy** turns the battle into a strategy on the Strategy page, ready to **Play**, set to **Auto** or **Share**. **Share** on a battle copies a strategy code straight away.
  - The match being played is saved every 10 seconds to `Wspr_battle_now.json`, since a match ends with a teleport and no warning. The next time Wspr loads, it's filed with the others in `Wspr_battles.json`. **Keep the last** 10, 20 or 50 battles; **Record every match** turns it off.
- **Strategies now include skip votes and game speed changes**. A replay votes to skip the same waves the recording did, and sets the game speed (1.5x...) when the recording did. Codes carry them too.
  - Only calls that are clearly about the game speed are ever replayed, never anything that sounds like buying or trading.
  - A skip vote whose wave has already passed is dropped, so a late replay never skips the wrong wave.
  - Strategy codes with skip votes or speed changes need Wspr 1.8.0 to import.
- **Replay settings** (Strategy page):
  - **Follow the waves** (moved here).
  - **Repeat skip votes** and **Repeat game speed**, each on by default. Skip votes are left to auto skip when it's on.
  - **Skip towers you don't have**: a tower missing from your loadout is skipped straight away, with its upgrades.
  - **Give up on a step after** 15s, 30s, 60s or never. Waiting for cash never counts.
  - **Pause between steps**: off, 0.5s, 1s or 2s.
  - **Auto-play only on its own map**.
- **Auto-play**: press **Auto** on a saved strategy and it starts by itself at the start of every match. Wspr waits up to 20 seconds for the map to be known and, with **Auto-play only on its own map**, doesn't play on another map. With auto join in the lobby, Wspr can join, play and record match after match.

**Changed**
- The red, yellow and green dots are now Windows-style buttons at the top right: **–** minimise, **⛶** bigger window, **×** close. **×** turns red when you hover it and needs a second click to quit.
- A strip along the top of the window holds those buttons, and you can drag the window by it.
- The accent picker moved from Settings to the Theme tab.
- Copy report shows the theme next to the accent, the replay settings, and the battle being recorded.
- Strategies show their mode next to the map, and the ones made from a battle say so.

**Fixed**
- The wave number could read wrong, e.g. wave 16 shown as 1800. When there were several numbers on screen near something called "wave", Wspr took the biggest, which could be a wave reward or a timer. Now:
  - labels named like a reward, bonus, timer, money, "waves left" and similar are ignored;
  - anything over 999 is never a wave;
  - when two numbers look alike, the one that follows the last wave wins;
  - a sudden jump (more than 2 waves up, or going back) only counts once it has stayed for 3 seconds.
- If it still reads wrong, pin the right source with **Choose source** on the Match page.

### 1.7.1
Minimum money for auto-replace. Not tested in a match yet.

**New**
- **Min money per tower type** (Loadout page): each tower card has a **Min money** box. Type an amount ("5000", "12.5k") and auto-replace waits until you have at least that much before it places or re-upgrades a tower of that type. So with 7 Combat Medics and a minimum of $10k, a dead Medic is only put back once you have $10k. Leave it empty for no minimum. It's saved in `Wspr.json`.
- While it waits, the Auto-replace page and the status card show "waiting until you have $10k (your minimum)". A tower waiting for its minimum doesn't hold up other towers, the upgrade queue or a replay.
- Copy report shows each tower type's minimum in the LOADOUT section.

### 1.7.0
Tower pictures. Tested in a test copy of a TDX match, not in a live match yet.

**New**
- **Tower pictures instead of names:** the Players page shows everyone's loadout as tower pictures. Towers that aren't on the map are dimmed, the corner shows how many are placed, and the name appears when you hover. The Loadout and Abilities pages show the pictures in place of the letter tiles.
- 65 towers have a picture so far. A tower without one keeps its name or letters as before.
- The pictures live in the `towers` folder of this repo. Wspr downloads each one the first time it's needed and keeps it in `Wspr/towers1` in your executor's workspace, so it's only downloaded once. This needs an executor with `getcustomasset`. Without it, Wspr shows the names as before.
- **Tower pictures** switch in Settings → Appearance, to go back to names.
- Copy report has a PICTURES line: on or off, whether your executor can show them, and how many downloaded.

### 1.6.1
Play Group is taught step by step. Tested in a test copy of the TDX lobby, not in the live game yet.

**Changed**
- **Teaching Play Group now goes one step at a time:** press **Teach** next to the mode and Wspr shrinks to its small bar, out of the way of the game's menus. The bar tells you what to press next:
  1. PLAY GROUP
  2. the MATCHMAKING or PARTY tab
  3. Change mode
  4. the mode
  5. Start Game

  Wspr remembers each button you press and anything the game sends for it, and saves by itself after Start Game. The Auto join page shows each step as it's taught. **Skip step** skips one (if the tab is already picked, you can also just press it again), and **Cancel** keeps what you had before. Clicks on Wspr's own window or bar never count as a step.
- **Joining presses the same buttons** through the game's own click handlers, so menus that only change things on your screen (the tab, the mode) work too. If a press doesn't make the game send its call (or your executor can't press buttons), Wspr sends the call it learned instead.
- **One teach covers the other modes and tabs:** Wspr finds the PARTY tab next to MATCHMAKING, and the Elite or Tower Battles Part 2 row next to Easy, by their text. Those are marked "worked out". When the game's calls name the mode, they're changed to match. When they don't, a worked-out join only presses buttons, so it can never send the mode you taught by mistake.
- Joins taught with 1.6.0 still work. Press **Teach again** to redo them step by step.

### 1.6.0
Auto join through Play Group, sharing what you taught, and a Back to the lobby button. Tested in a test copy of the TDX lobby, not in the live game yet.

**New**
- **Play Group is now the main way to join.** The Auto join page has a **Play** choice: **Matchmaking**, **Party** or **Solo**. Matchmaking · Easy is picked by default. The list under it shows the Play Group modes (Easy, Intermediate, Elite, Expert, Tower Battles Part 2), and you can teach any other mode by typing its name as the game shows it, for example "Halloween 2026".
- **Teaching Play Group:** press **Teach** next to the mode, then do it in the game: Play Group, the Matchmaking or Party tab, Change mode, the mode, then Start Game. Press **Done** once you've pressed Start Game, or let the teleport finish it (you have two minutes).
  - The game can need a few calls in a row (make a group, set the mode, start), so Wspr keeps every call you made, in order, with the same pauses, and sends them again the same way.
  - Left out: things the game sends all the time, mouse and chat, double clicks, leaving, and anything that buys, gifts, trades or invites.
  - If the game hands back an id (a group id), Wspr uses the new one each time instead of the old one. Your own player, name and UserId are saved as "you", so a taught join works for anyone.
  - As with Solo, teaching one difficulty works out the other three when the game sends the mode by name, and Party from Matchmaking (or the other way round) when it sends that by name too. Anything you teach by hand always wins over one that was worked out.
  - **Cancel** while teaching keeps what you had before.
- **Matchmaking waits longer:** finding 3 other players takes a while, so Wspr waits 3 minutes for the teleport before trying again (30 seconds for Party and Solo). The status shows "looking for players (try 1 of 3, next in 2:41)".
- **Share what you taught:** **Copy code** copies everything you've taught as one code (it starts with `WSPRJOIN1:`). Whoever pastes it in the box and presses **Import** can join without teaching. Every call in a code is checked first, and only game remote calls are allowed.
- **Joins built into Wspr:** codes added to Wspr itself show as "built into Wspr", so players can use auto join without teaching anything. Teaching your own replaces a built-in one, and Forget brings it back.
- **Back to the lobby** (Settings → This match): leaves the match and takes you to the TDX lobby, where Wspr starts again. Press it twice, so a stray click doesn't end your match.
- **Beta tag** on Auto join, in the sidebar and on the page title.

### 1.5.0
Lobby mode and auto join, the first part of full automation (map voting and the match loop come next). Tested in a test copy of the TDX lobby, not in the live game yet.

**New**
- **Wspr opens in the lobby** with a smaller window: Auto join, Strategy, Settings and About. Your match page is kept, so the next match still opens on the page you used last. Switch it off with **Open in the lobby** in Settings → Troubleshooting.
- **Auto join** (lobby only): Wspr starts a match for you.
  - **Teach it once:** press **Teach** next to what you want (for example "Survival · Easy"), then within a minute do it yourself in the game's menus: Play Solo → Survival → Easy. Wspr watches what the game sends and keeps the call that starts the match (it carries "Survival" and "Easy", or its remote is named like play, start or join). Mouse, camera, chat and other noise are ignored. It's saved in `Wspr.json`, so once is enough.
  - **The other difficulties are worked out for you:** when the call carries the difficulty as text, teaching Easy also gives you Intermediate, Elite and Expert, marked "worked out from Survival · Easy". If one of those doesn't work, press **Teach again** on it.
  - **Your own:** type a name under "Teach Wspr" (for example "Group · Hard") and press Teach to save any other way you start a match.
  - **Pick one and switch on Join automatically.** Wspr counts down (5, 10 or 30 seconds, your pick) and joins. **Cancel** stops the countdown and **Join now** skips it. If the game doesn't teleport within 30 seconds it tries again, and after 3 tries it stops and tells you, so it never spams the game.
  - **Forget** removes a taught one, and the difficulties worked out from it.
  - Teaching needs the remote hook (most executors have it). The page says so if yours doesn't.
- The status pill shows auto join in the lobby ("joining Survival · Easy in 7s", "teleporting...").

### 1.4.0
Auto skip and sharing strategies. Tested in a test copy of a TDX match, not in a live match yet.

**New**
- **Auto skip** (Match page, and a row on the status card): votes to skip waves for you. Pick one of three:
  - **Every wave.**
  - **Only these waves:** type a list like `1-10, 15, 30+` (`30+` means wave 30 and up) and press Save or Enter. Only those waves are skipped.
  - **Every wave except these:** the same kind of list, and those waves are never skipped. Handy for boss waves.
  - A wave is the number on your screen when the skip vote comes up. When the game shows a skip button, Wspr votes the moment it appears, once per wave. With no skip button found on screen, it votes 3 seconds into the wave, and twice more 10 seconds apart in case the vote wasn't open yet.
  - **How it votes:** press the game's skip button once yourself and Wspr learns the exact vote from it (saved in `Wspr.json`, so once is enough). Until then it tries the game's remote with "skip" in its name. "Skip vote" on the Match page says which one it uses. If you vote yourself on a wave, Wspr doesn't vote again on it.
  - "Right now" shows what it's doing ("voted to skip wave 12", "not skipping wave 15", "waiting for the skip vote") and how many votes it sent. Off by default.
- **Share strategies:** **Share** on a saved strategy copies a code (it starts with `WSPR1:`). Your friend pastes it in the box under Saved strategies and presses **Import**. Imported strategies are marked "imported", and importing one whose name you already have keeps both, numbered. Every step in a code is checked before anything is saved, so a damaged or edited code is refused with the reason ("the code is damaged (was all of it copied?)", "step 4 points at a tower that isn't there"). If your executor can't copy, the code goes in the box so you can select it and press Ctrl+C.
- **Beta tag** on the strategy recorder, in the sidebar and on the page title, until it's been through real matches.
- Copy report has an AUTO SKIP line: mode, waves, votes and which vote it uses.

### 1.3.1
Fixes Wspr not starting in a match after you join from the lobby. Tested in a test copy of a TDX match, not in a live match yet.

**Fixed**
- **Not starting after the teleport into a match:** many executors run auto-execute when you join the game but not again after a teleport, so Wspr ran in the lobby (and showed the lobby notice) but never in the match. Wspr now asks your executor to start it again after each teleport (`queue_on_teleport`). The lobby notice now says "It will start by itself when you join one." In a match it does the same, so going back to the lobby and into the next match works too. It always loads the newest version from GitHub. Executors without `queue_on_teleport` work as before. Turn it off in Settings → Troubleshooting → **Start again after a teleport**.
- **Two copies at once:** when auto-execute and the copy queued for the teleport both start Wspr in the same server, the second one now stops straight away ("already starting" in the console) instead of starting a second window. In the lobby you get one notice, not two. Running Wspr again by hand later still reloads it as before.

**New**
- **"Didn't start" notice:** if something goes wrong while Wspr is starting in a match, a notice appears after 30 seconds telling you to look in the F9 console, instead of nothing happening.
- The console now shows `[Wspr] 1.3.1 · starting` once the 5 second wait is over, so you can tell from F9 whether Wspr ran at all.

### 1.3.0
The strategy recorder: record a match, then play it back in another. Tested in a test copy of a TDX match, not in a live match yet.

**New: recording**
- **Strategy page** (new in the sidebar, under Automation): press **Record**, play the match as usual, and press **Stop** when you're done. You can type a name first; otherwise it's named after the map and the time.
  - **What's saved:** every tower you place (type, exact spot and rotation), every upgrade (which tower and which path, one step per level, so a max-upgrade of 3 levels is 3 steps) and every sell. Each step keeps the wave, your cash and the time when you did it.
  - **Towers are saved by step, not by hash.** An upgrade is saved as "upgrade the tower from step 12, path 1". Hashes change every match, steps don't, which is what lets replay work in a new match.
  - **Started mid-match?** The towers you already have become the first steps, with their current levels, so the recording is still complete.
  - **Left out:** auto-replace putting a dead tower back and re-upgrading it isn't your plan, so it isn't recorded. The tower it puts back keeps its step, so your later upgrades on it still count. Teammates' towers are ignored. Upgrades the upgrade queue buys are kept, since you queued them.
  - **Saved as it goes:** while recording, Wspr saves an "(auto-saved)" copy every 10 seconds when something changed, so a match that ends while recording isn't lost. Pressing Stop replaces that copy with the finished recording. Unloading Wspr (End) also stops and saves.
  - Recording needs the remote hook (shown as "Remote hook · armed" in the sidebar). Without it, Record says why and doesn't start.

**New: replay**
- **Play** on a saved strategy plays it back from its first step. Start it at the beginning of a match, on the map it was recorded on. If Wspr can tell the map is different, it warns you and Play needs a second click.
  - **In order, one step at a time.** Each step waits for your cash and the game's own checks (cost with discounts, tower limits, whether the spot is free), then is sent once and checked: a placement counts once its tower shows up, an upgrade once the level goes up, a sell once the tower is gone. Nothing is sent while you're short of cash.
  - **Follow the waves** (switch under Saved strategies, on by default): no step runs before the wave it was recorded in, so the replay keeps the recording's pace. Turn it off to do every step as soon as you can afford it. Towers you already had when the recording started go down right away either way.
  - **Towers that are already there are used.** If one of your towers of the right type already stands on a step's spot (you placed it, or you restarted the replay), Wspr takes it for that step instead of placing another. An upgrade step the tower already has (you bought it, or the upgrade queue did) is counted as done, so nothing is bought twice.
  - **When a step can't be done** it's skipped after a while, with a notification, and the later steps for the same tower are skipped too: a spot that stays blocked for 30 seconds, a tower limit that doesn't clear in 30 seconds, a placement the game refuses 3 times, a path the game won't take 4 times in a row (usually maxed), or a tower that died and isn't being replaced.
  - **Auto-replace goes first.** While a dead tower is being put back or re-upgraded, the replay waits. A tower auto-replace puts back keeps its step, so the replay carries on with the new one. Towers the replay places get their exact spot handed to auto-replace, and towers it sells are never put back.
  - **Pause**, **Resume** and **Stop replay** sit at the top of the page, with a progress bar and what it's waiting for ("waiting for wave 12", "needs $300 more cash"). The step list shows the last few steps done or skipped, the one it's on, and what's next.
  - The status card (while the window is hidden) shows "Replaying · step 12 of 40" and what it's waiting for. Click it to pause or resume. It shows "Recording" while you record. The sidebar dot on Strategy is red while recording, green while replaying and yellow when paused.
  - Replay places towers with the placement call Wspr learned from you (kept in `Wspr.json`), and falls back on TDX's own PlaceTower call if it hasn't seen one yet. Sells use the sell call it learned from your own sells, or the game's sell remote.
- **Saved strategies** are kept in `Wspr_strategies.json` in your executor's workspace folder, next to `Wspr.json`. Each shows its map, towers, upgrades and sells, and how far it went. **Delete** asks for a second click.
- **Copy report** has a STRATEGY section: recording and replay state, skipped steps and why, and which placement and sell calls are in use.

**Fixed**
- **Wspr's own remote calls and the hook:** whether the remote hook sees Wspr's own calls depends on the executor. Wspr now recognises its own call by its exact arguments and skips it in the hook, and records it where it sends it. Before, on executors where the hook doesn't see them, levels the upgrade queue bought were left out of the re-upgrade history. That only mattered when a dead tower's level couldn't be read.

### 1.2.0
Ability chaining and cash goals. Tested in a test copy of a TDX match, not in a live match yet.

**New**
- **Ability chaining:** when several of your towers have the same ability (say three Commanders with Call to Arms), auto-ability makes them take turns instead of firing them all at once. They're spread evenly over the cooldown, one every cooldown ÷ towers (3 Commanders on a 20s cooldown: one every ~7s), so the effect never drops. Wspr reads the full cooldown from the ability, or learns it from the countdown right after the first use. On by default. Turn it off in Abilities → **Chain the same ability**. Each chained ability shows "chained, one every Xs" on the Abilities page.
- **Cash goals** (Match page): type an amount ("5000", "12.5k") or click a tower from your loadout, which shows its cost with the game's price changes. Wspr sends a notification the moment you have enough: "You can afford Railgunner ($2,400)". It works while the window is hidden too, unless you turned off Settings → In the world → **Notifications while hidden**. Each goal shows a progress bar and how much is left, and goes away once announced. Up to 6 at a time. To have Wspr buy an upgrade by itself, use the upgrade queue.

### 1.1.0
The upgrade queue. Tested in a test copy of a TDX match, not in a live match yet.

**New**
- **Upgrade queue:** line up upgrades like "Medic to 4 · 1, then Oil Derrick to 3 · 1", and Wspr buys each level the moment you can afford it.
  - **Adding a tower:** open one of your towers on the Towers page. Under **Upgrade queue**, pick the level you want on each path with − and +, then press **Add to queue**. Open it again to change the levels (**Update**) or **Remove** it.
  - **Upgrades page** (new in the sidebar, under Automation): the queue in order, with each tower's level now, its target and what it's waiting for. **Up** / **Down** reorder it, **Remove** takes one off and **Clear** empties it. The switch at the top pauses or resumes buying. The sidebar badge shows how many towers are queued.
  - **How it buys:** top of the list first, one level at a time, path 1 before path 2. Before each level it runs the game's own checks (cash with discounts, rebuilding, ability in use), so nothing is sent until the game would take it. While you're short of cash it shows "waiting for cash ($X more)". It waits for the new level to show before buying the next, so it never buys two by accident.
  - **Auto-replace goes first:** while a dead tower is being replaced or re-upgraded, the queue waits.
  - **When it stops:** a tower that reaches its target, is sold or dies leaves the queue with a notification. If the game refuses a level 4 times in a row while its checks pass (usually a maxed path), that tower is taken off the queue.
  - The queue lasts for the match, since towers get new hashes every match. It's listed in Copy Report.

**Fixed**
- **Doubled upgrade history:** with the remote hook, each re-upgrade was recorded twice. When a tower's level couldn't be read, re-upgrading a dead tower again could then buy too many levels.

### 1.0.5
Tower Defense X only. Not tested in a live match yet.

**New**
- **Only in TDX:** Wspr checks it's in Tower Defense X (Roblox universe 3541611379, which holds both the lobby and the match place) before it starts anything. In any other game it doesn't load. It just shows a notification that it only runs in Tower Defense X, the same way it does in the lobby. Any TDX place other than the lobby loads as before, so new modes still work. The IDs are the `PLACE` line near the top of `Wspr.lua`.
- The check happens before the 5 second wait, so in the lobby or another game the notification shows straight away.

### 1.0.4
Removes the stutter every few seconds. Measured in a test copy of a late-game match. Not tested in a live match yet.

**Fixed**
- **Stutter every 10 seconds:** to find the wave, cash and your loadout, Wspr read every object in ReplicatedStorage, your player and your screen in one go (over 30,000 in a late match): the wave every 10 seconds, cash every 30 and the loadout every 45. Each read froze a frame. These lookups now skip models and parts (tower models, maps and effects, where those numbers never are), skip Wspr's own windows, and run a slice per frame in the background. Once the wave is found on your screen, Wspr only looks again once a minute, and cash every 2 minutes. The loadout only reads the game's tower folders when your loadout slots don't answer. In the test match the slowest frame went from 266 ms to 16 ms, and Wspr's total work dropped by about 60%. That test runs much slower than Roblox, so real numbers are lower.
- **Tower list while you can't see it:** the Towers table is only filled while the Towers page is on screen, not twice a second in the background.
- **Searching for the tower list:** when the game's tower list can't be found, Wspr looks less and less often (15 seconds, 30 seconds, 1 minute, then every 2 minutes), since each look reads the whole of the game's memory. It still checks for TDX's tower module every 4 seconds until the game has loaded it.

**New**
- **Performance on the About page:** how much of each frame Wspr uses, its slowest moment and how many requests it sent the game in the last minute. Requests are only placements, upgrades and abilities. The same numbers are at the top of Copy Report.

### 1.0.3
Waits for you to load in. Not tested in a live match yet.

**New**
- **5 second start:** right after you join (from auto-execute, or the moment the match loads), Wspr waits 5 seconds before it starts, so your character and the game's own scripts load first. If you run it in the middle of a match, when you've been in the server more than 30 seconds, it starts straight away.

### 1.0.2
Lobby detection. Not tested in a live match yet.

**New**
- **Lobby:** Wspr only loads in a match. Run it in the lobby (place 9503261072) and it doesn't start anything, no remote hook, no tower scan, no window. It just shows a notification that you're in the lobby for 8 seconds. Every other place, including the match place 11739766412, loads as before. The place IDs are the `PLACE` line near the top of `Wspr.lua`.

### 1.0.1
Fixes the game not loading its data when Wspr runs from auto-execute or the moment you join. Not tested in a live match yet.

**Fixed**
- **Game data not loading:** in its first seconds Wspr required six of TDX's own modules (TowerClass, GameClass, PlayerClass, ResourceManager, Enums and PlacementHandler) to read the tower list and tower costs. When Wspr ran before the game had loaded them, those modules started up inside Wspr too early, and the game was then handed that half-set-up copy, so the match never picked up its data. Wspr now only uses modules the game has already loaded, and picks them up as soon as it has. On executors that can't tell which modules are loaded, it waits until the game has been running for 30 seconds. Until then the tower list comes from the game's memory or the tower folders, as on executors without the module.

### 1.0.0
A rebuilt window and a round of fixes from a full read of the code. The engine under it (tower list, auto-replace, abilities) is the same one that was checked in live matches up to 0.7.0. The new window ran without errors in a test copy of a TDX match, but it hasn't been run in a live match yet.

**New**
- **New look:** a wider window with grouped sidebar pages and icons, cards, a smoother page switch, and Builder Sans text. The sidebar shows how many towers and players there are, and a green dot when auto-replace or abilities are on.
- **Overview page** (opens first): wave, cash, base health and your towers, both automations with their switches, the last things that happened, and whether Wspr found what it needs.
- **Towers page:** sort by hash, name, level or stats. Each row shows the tower's level and a health bar. The inspector slides in beside the list, with live stats, info, and the attributes and path folded away until you need them.
- **Notifications:** pop-ups in the top-right corner for replacements, deaths, upgrades and abilities, up to 4 at a time. They also show while the window is hidden; turn that off in Settings → In the world → **Notifications while hidden**.
- **Recent activity:** what auto-replace and abilities did this match, on the Overview page and in Copy Report.
- **Accent colour:** Iris, Ocean, Mint, Sunset or Rose (Settings → Appearance).
- **Interface size:** 90%, 100%, 110% or 125%. The window always fits your screen.
- **Minimise and zoom:** the yellow dot shrinks Wspr to a small pill with wave, cash and towers; click it to open again. The green dot makes the window bigger, and Wspr remembers which size you used.
- **Players page:** each player now shows their avatar.
- **Status card:** cleaner, with wave, cash and towers as three numbers. The Auto-replace and Abilities rows have their own small switches.
- **Settings → Reset:** **Centre the window** brings the window and status card back. **Reset all settings** (click twice) resets everything except the learned placement format.
- **Log tower remotes** switch in Settings → Troubleshooting (it only existed in `Wspr.json` before).

**Fixed**
- **Broken settings file:** a hand-edited or damaged `Wspr.json` can't stop Wspr from loading any more. Values of the wrong type are skipped and the rest are kept.
- **Window off screen:** the window and status card are kept on screen when Wspr loads, after you drag them, and when the game window changes size. Before, a window saved on a bigger screen could load where you couldn't reach it.
- **Clicks through the status card:** clicking a row on the status card could also click the game behind it.
- **Endless re-upgrade:** when the game kept refusing an upgrade that passed every check, Wspr sent it again forever. It now stops after 6 refusals. While it waits for cash it checks less and less often (up to every 10 seconds) instead of every frame.
- **Stuck loadout scan:** an error while reading your loadout could stop it from ever updating again.
- **Stuck tower-list search:** an error during **Find tower list** could leave it "searching" for a minute.
- **Clear waiting list:** a tower being placed when you cleared the list still spent your cash re-upgrading afterwards.
- **Reading itself:** when the executor puts Wspr's window in PlayerGui, Wspr could read its own labels as the wave, cash or loadout.
- **Inspector jumping:** when the tower you were looking at died, the inspector could switch to the tower next to it in the list. It now closes.
- **Key change stuck:** clicking somewhere else while Wspr was waiting for a new key left it waiting. It now cancels.
- **Old wave on the status card:** the card kept showing the last wave after a match ended.
- **Placements through RemoteEvents** were judged refused too early.
- "1 towers" and similar wording.

**Faster**
- **Remote hook:** Wspr started a new thread for every remote call in the whole game (hundreds a second in late waves) just to see if it was a tower remote. It now checks against a short cached list inside the hook and only does more work for tower remotes.
- **Settings saves:** changing several settings at once writes `Wspr.json` once instead of once per change.

### 0.7.0-alpha
Auto-replace that places every tower it should, re-upgrades to exactly the old level, and costs far less to run. Checked in a live match on wave 80.

**Fixed**
- **Replacements refused as "spot blocked":** Wspr worked out where to place a tower from the bottom of the dead tower's model, which often sat 0.2–0.5 studs under the ground, so the game refused it. It now uses the game's own ground height, and the exact spot you clicked when it saw you place it. After the fix, 8 waiting towers were placed within a second.
- **Forgotten replacements:** a refused spot no longer drops the tower from the waiting list. Before anything is sent, Wspr runs the same placement check the game does. A spot that's taken (say, you put another tower there) waits as "spot taken - waiting for it to clear" without sending anything to the game. Only a live tower of yours on that exact spot ends the entry.
- **Death animation:** a replacement now waits until the dead tower's model has finished its death animation and is gone (up to 10s) before it's placed.
- **Re-upgrade overshooting:** Wspr copied your last upgrade call, including how many levels it bought. After a max-upgrade it bought 2 levels per step, so a 1 | 1 EDJ came back as 2 | 2. It now always buys exactly one level. Upgrades bought several at a time with max are also counted level by level.
- **Re-upgrade spending blind:** before each upgrade Wspr runs the game's own checks (rebuilding, reviving, ability in use, exact cost with discounts), and shows "waiting for cash ($X more)" instead of sending requests the game would refuse. It waits for the new level to show before it sends the next one.
- **Lost targets:** a replacement keeps its old tower's target level even after an upgrade swaps its model, so if it dies again mid-re-upgrade it still climbs all the way back.

**Faster**
- **Rebuild trigger:** the tower list was rebuilt about 4 times a second, because every model added anywhere in the match (about 170 a second: enemies, shots, effects) marked it as changed. It now refreshes twice a second.
- **Folder reading:** while the game's own tower list works, Wspr no longer also reads the tower folders, which only added copies and pieces of models (90 entries for 30 towers). Each rebuild went from 5.3 ms to 1.7 ms, so about 4 times less work overall.
- **Learned folders:** Wspr learns TDX's shared tower folder once, instead of one folder per tower, which also stops the "tower folder" spam in the Console.

### 0.6.2-alpha
Auto-replace watched in a live match for 8 minutes:
- An EDJ died 4 times; each time it was queued about 2.7s after the game removed it and placed again within half a second, with no doubles.
- Towers you sold weren't replaced.
- A Shield Tower that rebuilds itself was left alone.
- Upgrades were never mistaken for deaths.

Re-upgrading a replaced tower that had upgrades hasn't been watched yet.

**Fixed**
- **Slow re-upgrade start:** re-upgrade waited an extra second after every replacement, because the placement still counted as running when the re-upgrade began.

### 0.6.1-alpha
Fixes auto-replace losing the tower hash and trying to place towers that don't exist. Checked in a live match: all your towers get their hash and nothing phantom is queued. A real death and replacement hasn't been watched yet.

**Fixed**
- **Started too early:** Wspr now waits for the game and your player before it starts. When it ran from auto-execute or right after a teleport, your player didn't exist yet, so:
  - the search for the game's tower list crashed and never ran again, leaving every tower without a hash;
  - leftover parts of tower models (like "Stationary", "Ring", "AnimatedParts") counted as your towers, and auto-replace tried to place them over and over.
- **Stuck tower-list search:** a game module that never finishes loading can no longer freeze the search for the whole session. Each call gives up after a few seconds, TDX's own tower list is tried first, and a stuck search starts over after a minute.
- **Upgrades read as deaths:** an old model left over after an upgrade, or a dying tower fading out, is no longer tracked as a live tower without its hash. A tower's hash and name are never overwritten by a rougher read.
- **Phantom replacements:** if one of your towers already stands on the spot, auto-replace doesn't treat it as a death and drops any waiting entry for that spot. It also gives up on a spot the game refuses 5 times in a row while its own checks pass.
- **Rebuilt towers:** a tower written off as gone that the game lists alive again is tracked again.

### 0.6.0-alpha
Quality-of-life update. Not tested in a live match yet.

**New**
- **Status HUD you can use:**
  - Click the Auto-replace or Abilities row to turn that feature on or off without opening the window.
  - Drag the card anywhere; Wspr remembers where you put it.
  - The waiting list shows at most 4 lines ("+3 more"), so it can't cover your screen.
- **Change your keys:** Settings → Keyboard → click the show/hide or quit key, then press the new key. Esc keeps the old one.
- **Auto-replace page:** **Retry now** tries every waiting tower straight away. **Clear waiting list** forgets them.
- **Exact cash:** cash in the status bar, the Match page and the HUD now comes from the game's own numbers, not the text on your screen.
- **Copy Report** now includes auto-replace's state (what's waiting and why, totals, placement format), which makes problems much easier to track down.

**Fixed**
- **Re-upgrade skipping a step:** re-upgrading could skip a step of your upgrade path when your cash dropped for another reason at the same moment (for example a replacement being placed). When the tower's level can be read, only a real level change counts now.
- **Replacements before upgrades:** re-upgrades now wait while a tower is being placed or is waiting for cash, so a missing tower always comes first.
- **Placing after switch-off:** a replacement that was about to be sent is no longer placed after you unload Wspr or turn auto-replace off.
- **Ability count:** abilities the game uses without replying are now counted.
- **Switches in step:** switches stay in step everywhere. Turning a feature on from the HUD flips its switch in the window too.
- **Late game setup:** if Wspr loads before the match has finished setting up, it keeps looking for the game's cash and tower-limit data instead of giving up.

### 0.5.1-alpha
Auto-replace rebuilt so it doesn't lose towers. Not tested in a live match yet.
- **One at a time:** replacements go one at a time, oldest first. Before, every waiting tower was placed at once, so when two dead towers stood next to each other, the first new tower could be counted as both and the second was forgotten.
- **Neighbours don't count:** a fresh tower placed next to a dead one, such as another tower's replacement, is no longer mistaken for that tower being upgraded. Only the tower's own ID counts, and that never changes when it's upgraded.
- **The real reason it's waiting:** Wspr now runs the same checks the game runs before you place a tower, so it shows the real reason it's waiting, such as "needs $350 more cash", "you're at the game's tower limit" or "the game's air tower limit is reached". It only sends the placement once those pass, instead of guessing "needs cash" whenever the game said no.
- **No stuck queue:** a placement the game never answers can't freeze the queue any more. After 10 seconds Wspr moves on and tries again. If the game said yes but the tower is slow to appear, Wspr waits 20 seconds before trying again, so you never get two of the same tower.
- **Towers that keep dying:** each time, it's put back and upgraded to the *original* tower's level, not just the level it had reached since being replaced.
- **When everything dies at once:** if all your towers die at the same moment, they're replaced. Wspr only treats it as the match ending when your towers disappear *without* dying.
- The status HUD shows each waiting tower with the reason, for example "to place: Commander (needs $120 more cash)".

### 0.5.0-alpha
Not tested in a live match yet.
- **Players page** (new in the sidebar): everyone in your server, you first. Each player shows:
  - their display name and @username;
  - their loadout, read from the same slots the game uses for yours;
  - how many of each tower they have on the map right now (for example "Commander ×2"). Loadout towers they haven't placed are dimmed.
  If a player's loadout can't be read, the page shows the towers they've placed instead. The sidebar badge shows how many players are in the server.

### 0.4.1-alpha
Fixes auto-replace sometimes not noticing a tower had died at all. Not tested in a live match yet.
- When a tower dies, TDX takes it off its tower list straight away but leaves the model on the map while it plays its death animation or fades out. Wspr used to forget the tower at that moment and never count it as dead. Towers that fade out slowly were the ones being missed. Wspr now keeps watching the tower until the model is gone or the game marks the tower as destroyed, then replaces it as usual.
- Wspr also reads the game's own "alive" flag on each of your towers. A tower the game shows as dead is replaced even on executors that can't see sells. It isn't mistaken for a sold tower just because you sold something else at the same moment.
- Towers that are dead but rebuilding on their own (the game's rebuild) are left alone until the game gives up on them.
- Fixed a rare case where Wspr could lose track of a tower it was watching before deciding why it disappeared.

### 0.4.0-alpha
Not tested in a live match yet.
- **Status HUD**: a small card at the top-left that appears while the Wspr window is hidden (RightShift) or minimised. It shows:
  - **Match**: wave, cash and how many towers you have.
  - **Auto-replace**: what it's doing right now ("placing Oil Derrick (needs cash)", "upgrading Commander"), or totals when idle.
  - **Abilities**: how many it has used and when the next one is ready.
  Each row has a coloured dot: green when on and idle, yellow while working, grey when off. Turn it off in Settings → In the world → Status HUD.

### 0.3.1-alpha
Fixes auto-replace sometimes replacing one tower and forgetting the rest. Not tested in a live match yet.
- A neighbouring tower near a dead tower's spot no longer makes Wspr think the dead tower was upgraded, that its spot is taken, or that the replacement worked. Only a *new* tower of yours on that spot counts.
- A replacement only counts once the game accepts the placement and the new tower actually appears, and re-upgrade now always targets that new tower (never a neighbour).
- Selling one tower no longer marks other towers that died around the same time as "sold".
- Several towers dying at once are all replaced. It only treats it as the match ending if *all* your towers are gone.
- No more time limits: a replacement keeps retrying, and a re-upgrade keeps waiting for cash, as long as it takes. They stop only if you place your own tower on that spot, the tower is gone, or you switch the option off.
- Auto-replace page: new **Waiting** row listing towers still to be replaced or upgraded and why (for example "waiting for cash").

### 0.3.0-alpha
Not tested in a live match yet.
- **Tower stats**: the Towers list has a Stats column (damage dealt, cash earned for farms, healing for healers), and the tower inspector has a live Stats section with damage, cash, healing and each ability's cooldown. Read straight from TDX's own tower data.
- **Abilities page** (new in the sidebar): one switch, **Use abilities automatically** (off by default), then every ability on your towers with its own switch and a live "ready / ready in 12s" status. Only abilities that need no aiming are fired; ones you aim yourself are listed as "needs aiming". It only fires abilities you can afford, using the game's own ability code.

### 0.2.1-alpha
- Auto-replace remembers the placement format between loads (saved in `Wspr.json`). Place one tower by hand once, ever, and from then on the Auto-replace page says "Remembered from last time" as soon as Wspr loads. Tested live: saved, reloaded, restored.

### 0.2.0-alpha
A simpler window. Tested live in TDX.
- The tower list only shows your own towers. The All / Mine switch and the Owner column are gone, and tags and glow only go on your towers.
- New pages in the sidebar, so things aren't all crammed into Settings:
  - **Loadout**: your towers and their auto-replace switches.
  - **Auto-replace**: the replace, sold-tower and re-upgrade switches, plus this session's counts.
  - **Match**: wave, cash and base health right now, and the wave source picker.
  - **Settings**: tags, glow, keys, and troubleshooting buttons.
  - **About**: version, executor and **Copy Report**.
- Removed the Blacklist page and every Hide button. The blacklist is now only an internal list in the code. Towers you hid in older versions show again.
- Removed the Console page. Wspr still prints to Roblox's own console (F9), and Copy Report still includes the log.
- The button that appears when you hover a tower row is now **View**: it opens the tower and moves the camera to it.

### 0.1.2-alpha
- Loadout is read straight from the game's own loadout slots (`LoadoutSlot1`–`LoadoutSlot6` on your player) the moment Wspr loads, before you place anything, and updates instantly if the game changes them. Tested live in TDX.
- The "N placed" count next to each loadout tower now stays current.

### 0.1.1-alpha
- New switch in Settings → Auto-replace: **Replace towers I sell** (off by default). When on, a tower you sell is placed again too. It still isn't replaced if you put another tower on that spot, or if it's turned off in your Loadout list.

### 0.1.0-alpha
Wspr's first numbered release (formerly PRISM). Earlier builds briefly called themselves 1.0.0 and 1.0.1; they are this same code.
- Placements, sells and upgrade paths are learned from the moment Wspr loads, not only after Auto-replace is switched on.
- Version number shown in Settings → About, in the Console on load and in Copy Report.
- Wave is read from the counter on your screen, with Settings → Wave to pin a source.
- Settings → Loadout: your towers, each with its own auto-replace switch.
- Old `PrismHolo.json` settings are renamed to `Wspr.json` on first load.
