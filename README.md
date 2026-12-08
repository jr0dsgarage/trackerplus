# TrackerPlus

A replacement for World of Warcraft's objective tracker. Quests are colored by difficulty, the world map's quest pins match those colors, the quest whose area you're standing in is marked, and enemies your quests need are highlighted on their nameplates.

Works on Retail and on WoW Forever. Features that Forever doesn't have (campaigns, world quests, achievements and so on) are switched off there and left out of the settings.

![TrackerPlus in game](docs/screenshots/hero.png)

## Contents

- [Getting started](#getting-started)
- [The tracker](#the-tracker)
  - [Sections](#sections)
  - [Quest rows](#quest-rows)
  - [Quest colors](#quest-colors)
  - [Quest area marker](#quest-area-marker)
  - [Zone headers and auto-minimize](#zone-headers-and-auto-minimize)
  - [Auto-track nearby quests](#auto-track-nearby-quests)
  - [Track completed quests](#track-completed-quests)
  - [Ready to Turn In](#ready-to-turn-in)
  - [Clicking](#clicking)
  - [Title bar](#title-bar)
  - [Position and size](#position-and-size)
  - [In battlegrounds and arenas](#in-battlegrounds-and-arenas)
- [World map pins](#world-map-pins)
- [Nameplate highlights](#nameplate-highlights)
- [Settings](#settings)
- [Slash commands](#slash-commands)
- [Optional addons](#optional-addons)
- [Installation](#installation)
- [For developers](#for-developers)

## Getting started

1. Install the addon (see [Installation](#installation)) and log in.
2. TrackerPlus takes the place of the game's own tracker, at the same spot and size.
3. Type `/tp` to open the settings, or click the gear on the tracker's title bar.

## The tracker

### Sections

Each kind of content gets its own section, top to bottom. The sections above the quest list stay pinned at the top, Bonus Objectives and World Quests stay pinned at the bottom, and the list in between scrolls.

| Section | Version(s) | What's in it |
| --- | --- | --- |
| **Scenario** | Retail | The current scenario, delve or dungeon objectives. |
| **Active Quest** | Retail, Forever | The quest you're focused on (super-tracked). |
| **Follow the Arrow** | Retail | The current step of a [FollowTheArrow](#optional-addons) guide. Off by default. |
| **Campaign** | Retail | Campaign quests. |
| **Quest popups** | Retail | Auto-accept and auto-complete quest popups. Click one to accept or turn in. |
| **Quest Timers** | Retail, Forever | Countdowns for timed quests, just above the quest list. Click one to make it your Active quest. |
| **Ready to Turn In** | Retail, Forever | Tracked quests that are ready to turn in, above Quests or below it (see [Ready to Turn In](#ready-to-turn-in)). |
| **Quests** | Retail, Forever | All other tracked quests, grouped under zone headers. |
| **Achievements** | Retail | Tracked achievements and their criteria. |
| **Professions** | Retail, Forever | Tracked recipes and their reagents. |
| **Monthly Activities** | Retail | Tracked Trading Post / Traveler's Log activities. |
| **Endeavors** | Retail | Tracked housing endeavors. |
| **Bonus Objectives** | Retail | Area bonus objectives you're working on. |
| **World Quests** | Retail | Tracked and in-progress world quests. |

Each type can be turned off under **Settings → Tracking Panel**. A campaign quest that is also your Active quest can be shown in both sections (**Campaign in Active Quest** on the main settings page).

<!-- SCREENSHOT: docs/screenshots/sections.png
     A tall tracker showing as many sections as possible at once (Scenario, Active Quest, Campaign, World Quests, Quests, Achievements, Professions).
![Tracker sections](docs/screenshots/sections.png)
-->

<!-- SCREENSHOT: docs/screenshots/quest-popup.png
     An auto-accept or auto-complete popup sitting at the top of the tracker.
![Quest popup](docs/screenshots/quest-popup.png)
-->

![Quest timer](docs/screenshots/quest-timer.png)


### Quest rows

Each quest row has:

- The game's own **map pin button** on the left. Click it to focus that quest, or to stop focusing it.
- The **quest level** before the name, e.g. `[28+]` for a group quest (**Show Quest Level**).
- A **party count** after the name, e.g. `(+2)` when two party members are also on the quest. The tooltip lists their names in class colors (**Show Party Members on Quest**).
- **Objectives** underneath, turning green when done and red when failed, with **progress bars** for percentage objectives.
- A **quest item button** when the quest has a usable item. Click it to use the item, the same as on the game's tracker.
- A **Find a Group** button on world quests and bonus objectives that have one.
- A **Play button** when [Spoken](#optional-addons) has a voice for the quest: click it to hear the quest read aloud, click again to stop. It goes at the right end of the title line, or under the map pin button (**Settings → Tracking Panel → Spoken**).
- A **tooltip** on hover with the quest's level, zone and objectives (**Show Tooltips**).

An optional **row background** can be drawn behind each row (**Settings → Appearance → Row Styling**).

![Quest rows](docs/screenshots/quest-row.png)
![Quest icon](docs/screenshots/quest-icon.png)
![Quest tooltip](docs/screenshots/quest-tooltip.png)

### Quest colors

- **By difficulty.** Quest names are colored gray, green, yellow, orange or red the same way the quest log colors them. The game decides how hard each quest is for you, so scaling quests get the right color. Turn **Color by Difficulty** off to use one flat quest color instead.
- **Focused quest.** Keeps its difficulty color. The glow on its map pin button is what marks it as the quest you're focused on.
- **Other content.** Achievements, professions, monthly activities, endeavors, scenarios and bonus objectives each have their own color, set under **Settings → Appearance → Colors**.

### Quest area marker

While you're inside the shaded area the map draws for a quest, that quest's row is marked. Pick a style and a color under **Settings → Appearance → Quest Area Highlight**:

- Stripe (Left) or Stripe (Right)
- Bracket
- Outline
- Background Tint
- Gradient Fade (Left) or Gradient Fade (Right)
- Friend Card (Battle.net) or Friend Card (Selected)

![Quest area marker styles](docs/screenshots/quest-area-styles.png)

### Zone headers and auto-minimize

Quests are grouped under zone headers, and every section has its own header. Click a header to collapse or expand it. Shift-click a section header to collapse or expand all of its zone groups at once.

**Auto-minimize** (the **A** button on the title bar) keeps only your current zone, and any zone whose quest area you're standing in, expanded. Everything else collapses, and opens again when you get there. Collapsing or expanding a zone header yourself turns auto-minimize off. Auto-minimize only applies to the Quests section; it leaves [Ready to Turn In](#ready-to-turn-in) alone.

The expand/collapse icon's style and side, and the header background, are set under **Settings → Appearance → Header Styling**.

### Auto-track nearby quests

**Auto-track** (the **crosshair** button on the title bar, or **Settings → Tracking Panel → Quest Display → Auto-tracking**) tracks the quests around you. It picks quests whose shaded map area you're standing in first, then quests whose map pin is in your current zone, and untracks them again when you leave. The pin is on a quest's objectives, or on the NPC you hand it in to once it's ready, so a quest from another zone that you turn in here is picked up too. Which zone a quest is listed under in the quest log doesn't matter, except in a dungeon or raid: there it tracks every quest listed under that dungeon or raid in your quest log, since most have no map to place quests on.

Turn on **Auto fill the quest log** as well to use whatever tracking slots are left over for your closest other quests, so the tracker always holds as many quests as the game allows (25). With [Track completed quests](#track-completed-quests) on, completed quests get the slots first and auto fill takes what's left.

- Quests you track yourself are never untracked by it.
- While auto-track is on, each quest row has a **padlock** beside its title. Yellow means the quest is yours and auto-track leaves it alone. A quest only turns yellow when you click its padlock or track it yourself from the quest log or map (including quests you tracked yourself before turning auto-track on). Grey means auto-track manages it and will untrack it when you leave; that includes every quest the game tracks for you, such as the quests you accept, whenever the game gets round to tracking them. Click a grey padlock to keep that quest tracked; click a yellow one to hand the quest to auto-track.
- If you untrack a quest, auto-track leaves it alone until you leave the area or zone. Track it again yourself and it's yours.
- Turning auto-track off untracks only the quests it added. Everything you tracked yourself stays, and so do quests the game tracked for you.
- Auto-track works alongside auto-minimize: turn both on to have nearby quests tracked and every other zone's header collapsed.

![Header styles](docs/screenshots/header-styles.png)

### Track completed quests

**Track completed quests** (the **check mark** button on the title bar, or **Settings → Tracking Panel → Quest Display → Completed Quests**) tracks every quest that's ready to turn in, and lists them in a [Ready to Turn In](#ready-to-turn-in) section, so you can see everything you have to hand in. It works on its own or together with auto-track.

- Completed quests come first. When the game's 25 tracking slots run short, completed quests get them first, then auto-track's nearby quests, then auto fill's closest other quests.
- A quest it tracked is untracked again if it stops being ready to turn in, for example when you sell or destroy a quest item.
- If you untrack a completed quest, it's left alone until you change zone. Turn the button off and on again to bring every completed quest back straight away.
- Quests you track yourself are never untracked by it. With auto-track off, it leaves every other tracked quest alone.
- Turning it off untracks only the quests it added. With auto-track on, auto-track keeps any of them it would track anyway.

### Ready to Turn In

While [track completed quests](#track-completed-quests) is on, every tracked quest that's ready to turn in is listed in a **Ready to Turn In** section above Quests, so that section shows everything you can hand in. Turn track completed quests off and the section goes away.

- A completed quest you tracked yourself stays in Quests as well.
- With auto-track on, so does a completed quest that's filed under your current zone in the quest log (wherever you hand it in), or one auto-track counts as nearby (you're in its quest area, or you hand it in in this zone).
- Any other completed quest, tracked only by track completed quests or by auto-track's auto fill, is listed only in Ready to Turn In. With auto-track on, locking a quest's padlock makes it yours, so it's listed in Quests too.

Two settings just under **Track completed quests** change the section. They're greyed out while it's off:

- **Group Completed Quests** (on by default) groups them under the zone where you turn each one in, taken from its map pin: a quest from Moonglade that you hand in at Silithus is under Silithus. A quest with no map pin goes under its quest log zone, as in Quests. Turn it off to list them straight under the Ready to Turn In header, in your sort order.
- **Place the Ready to Turn In quests Below Quest List** (off by default) puts the section just below Quests instead of above it.
- Its zone headers collapse separately from the ones in Quests, and auto-minimize leaves them alone.
- A failed quest isn't listed there. On Retail, completed campaign quests are only in the Campaign section.

### Clicking

| On a… | Click | Shift-click | Right-click |
| --- | --- | --- | --- |
| Quest | Open the quest log on its details, as the default tracker does (in a battleground or arena, only the map opens) | Link it in chat | Menu: Focus Quest, Stop Tracking, Show in Quest Log, Share Quest (in a group), Link to Chat, Copy Wowhead Link, Abandon Quest. Shift-right-click stops tracking it without the menu. |
| Quest popup | Accept or turn in the quest | — | — |
| Quest timer | Make it your Active quest | — | — |
| World quest / bonus objective | — | Link it in chat | — |
| Achievement | Open it in the Achievements window | Link it in chat | Menu: Link to Chat, Stop Tracking |
| Recipe | Open it in your profession window | Link it in chat | Menu: Link to Chat, Copy Wowhead Link, Stop Tracking. Shift-right-click stops tracking it without the menu. |
| Monthly activity | Open the Traveler's Log | Link it in chat | Menu: Link to Chat, Stop Tracking |
| Endeavor | Open it in the housing window | Link it in chat | Menu: Link to Chat, Stop Tracking |

**Copy Wowhead Link** shows the Wowhead page address for a quest or a recipe, already selected, for you to copy with Ctrl+C (Cmd+C on a Mac) and paste into your browser. Addons can't open a browser themselves. A recipe links to the item it makes, or to the recipe's own spell page if it makes no item, as enchants don't. The link goes to the database for the game you're playing: `wowhead.com/forever/` in Forever and `wowhead.com/` in Retail.

The mouse wheel scrolls the tracker; there's no visible scrollbar.

![Quest right-click menu](docs/screenshots/quest-menu.png)

### Title bar

From right to left, the title bar buttons are:

| Button | Does |
| --- | --- |
| **Minimize** | Shrinks the tracker to a single button in the same spot. Click it again to bring the tracker back. It stays minimized, in the same spot, after a reload or relog. While the frame is unlocked you can drag the button, and the tracker opens from wherever you leave it. |
| **Settings** (gear) | Opens the settings. |
| **Lock** (padlock) | Locks or unlocks the frame. |
| **A** | Turns [auto-minimize](#zone-headers-and-auto-minimize) on (gold) or off (gray). |
| **Crosshair** | Turns [auto-track nearby quests](#auto-track-nearby-quests) on (color) or off (gray). |
| **Check mark** | Turns [track completed quests](#track-completed-quests) on (color) or off (gray). |
| **Arrow** | Turns the [Follow the Arrow](#optional-addons) section on (gold) or off (gray). Only shown when FollowTheArrow is loaded. |

![Title bar](docs/screenshots/title-bar.png)

### Position and size

On first load TrackerPlus sits exactly where the game's own tracker is, at the same size, and follows any changes you make to that tracker in Edit Mode (**Match Game Tracker**). While Edit Mode is open, TrackerPlus steps aside so you can grab the game's tracker.

To place it yourself, unlock the frame, drag the title bar to move it and drag a bottom corner to resize it. Match Game Tracker turns itself off the moment you do; check it again to snap back. **Anchor** picks which point of the tracker stays put as it grows and shrinks.

Turn on **Auto Fit Tracker Height** and the tracker is only as tall as what it's showing, so there's no empty space under the last entry. The Height slider becomes **Max Height**: the tracker never grows past it, and the list scrolls once it's full. While it's on, dragging a bottom corner changes only the width. It works with Match Game Tracker too, with the game's tracker setting the Max Height.

The tracker can also be hidden in instances, in combat, or while nothing is tracked.

### In battlegrounds and arenas

In a battleground or arena, only the tracker panel runs. Your quests are still listed and kept up to date, but these pause until you leave:

- Nameplate highlights
- Map pin rings and the quest area marker
- Auto-track nearby quests and track completed quests (your tracked quests stay as they are)
- Follow the Arrow's super-tracking
- The Scenarios section and quest popups
- Opening the quest log from a quest click: the map opens the way M opens it

The game's own tracker is switched off there as well, and comes back when you leave or turn TrackerPlus off. It keeps running behind TrackerPlus, and in battlegrounds it caused "Auras cannot be accessed when secret while tainted by 'TrackerPlus'" errors.

## World map pins

The game's own quest pins on the world map get a ring in the same color as that quest's name in the tracker, so the map and the tracker always agree. Choose a soft **Glow** or a solid **Circle**, and set its thickness and, for the glow, its opacity. These are under **Settings → Map Pins**.

![World map pins](docs/screenshots/map-pins.png)

![Glow and Circle pin styles](docs/screenshots/map-pin-styles.png)

## Nameplate highlights

Enemy nameplates are highlighted when that enemy is something your quests need. The game's own unit tooltip decides what counts, so the highlights match what the game considers a quest target.

| Highlight | Version(s) | Used for | Default color |
| --- | --- | --- | --- |
| **Current Target** | Retail, Forever | Your target, when it's also a quest target | Green |
| **Active Quest Target** | Retail, Forever | Targets for your Active (focused) quest. Takes priority over the quest highlights below. | Blue |
| **Quest Objective Target** | Retail, Forever | Enemies you need to kill for a quest | Yellow |
| **Quest Item Target** | Retail, Forever | Enemies that drop an item you need for a quest, even when killing them isn't an objective | Cyan |
| **World Quest Objective Target** | Retail | Targets for active world quests | Blue |
| **Bonus Objective Target** | Retail | Targets for area bonus objectives | Pink |

When you target an enemy that isn't a quest target, the game's normal target border is shown instead.

Each highlight can be turned on or off on its own and has its own style, color, thickness and offset. The styles are **Rounded** (the default), **Blizzard** (the game's own target border), **Outline** and **Glow**.

There are also options to hide the game's target border on the health bar or on the level badge, or to redraw it 1px lower so it sits evenly around the health bar.

The settings page has a **preview nameplate**. Click the magnifying glass next to a highlight to see it on the preview before you go out into the world.

<!-- SCREENSHOT: docs/screenshots/nameplates-world.png
     A group of enemies in the world with quest objective, quest item and current target highlights visible at once.
![Nameplate highlights in the world](docs/screenshots/nameplates-world.png)
-->

![Nameplate highlight styles](docs/screenshots/nameplate-styles.png)

![Nameplates settings](docs/screenshots/nameplate-settings.png)

## Settings

Type `/tp`, click the gear on the title bar, or open **Game Menu → Options → AddOns → TrackerPlus**. The settings are split into pages:

| Page | What's on it |
| --- | --- |
| **TrackerPlus** | Turn the tracker on or off, lock it, show tooltips; hide it in instances, in combat or when empty; Campaign in Active Quest and Follow the Arrow; reset all settings. |
| **Tracking Panel** | Show quest level, show party members on quest, color by difficulty, sort order; auto-track nearby quests and auto fill; track completed quests, and whether their Ready to Turn In section is grouped by zone and goes above or below Quests; which content types to show, and (with Spoken loaded) the Play buttons. Sort order can be by difficulty (easiest or hardest first), by proximity, or alphabetical. |
| **Nameplates** | Everything under [Nameplate highlights](#nameplate-highlights). |
| **Appearance** | Match Game Tracker, auto fit tracker height, anchor, width, height (or max height) and scale; background and border textures and colors, and a textured background's opacity; header icon and background; row background; quest area marker; progress bar border and texture; fonts and sizes for headers, quest names and objectives; colors for text and each content type. |
| **Layout** | Indents and spacing. |
| **Map Pins** | Everything under [World map pins](#world-map-pins). |
| **Debug** | Logging and layout overlays, for troubleshooting. |

Background, border, progress bar and font lists include anything other addons have registered with LibSharedMedia.

<!-- SCREENSHOT: docs/screenshots/settings-main.png
     The main TrackerPlus settings page.
![Main settings page](docs/screenshots/settings-main.png)
-->

<!-- SCREENSHOT: docs/screenshots/settings-appearance.png
     The Appearance settings page.
![Appearance settings](docs/screenshots/settings-appearance.png)
-->

## Slash commands

| Command | Does |
| --- | --- |
| `/tp` or `/trackerplus` | Open settings |
| `/tp toggle` | Turn the tracker on or off |
| `/tp show` / `/tp hide` | Show or hide the tracker, keeping the game's own tracker hidden |
| `/tp lock` / `/tp unlock` | Lock or unlock the frame |
| `/tp reset` | Reset all settings to their defaults (asks first, then reloads the UI) |
| `/tp nameplates` | Open the Nameplates settings page |
| `/tp nameplates toggle` | Turn nameplate highlights on or off |
| `/tp nameplates debug` | Show or hide the nameplate debug window |

## Optional addons

- **[FollowTheArrow](https://www.curseforge.com/wow/addons/followthearrow)**: when it's loaded, TrackerPlus can show the current guide step in its own section, between Active Quest and Campaign. Turn it on with the arrow button on the title bar or on the main settings page.
- **Spoken** (Spoken Quests): when it's loaded, quest rows get Spoken's Play button, at the right end of the title line or on the left under the map pin, and the Active Quest section can get one beside its title. Both are set on the Tracking Panel settings page; buttons only appear on quests a Spoken voice pack covers.
- **Auctionator**: its crafting search button is moved into the Professions section.
- **Titan Panel** (or any other LibDataBroker display): TrackerPlus adds a button you can put on the bar. In Titan Panel, right-click the bar and pick it from **Interface → TrackerPlus**. Click the button to show or hide the tracker; Shift-Click opens the settings. Hiding the tracker this way doesn't bring back the game's own tracker, and the tracker stays hidden after a reload until you show it again.
- **LibSharedMedia** (bundled with many addons): its textures and fonts show up in the Appearance lists.

<!-- SCREENSHOT: docs/screenshots/follow-the-arrow.png
     The Follow the Arrow section showing a guide step.
![Follow the Arrow section](docs/screenshots/follow-the-arrow.png)
-->

## Installation

1. Open a terminal in your AddOns folder: `...\World of Warcraft\_retail_\Interface\AddOns`, or `_forever_` in place of `_retail_` for WoW Forever.
2. Run `git clone https://github.com/jr0dsgarage/trackerplus.git TrackerPlus`. The folder has to be named `TrackerPlus`, to match the addon's `.toc` file.
3. Launch the game, or type `/reload` if it's already running.

Settings are saved per account in `TrackerPlusDB`.

## For developers

| Folder / file | What it does |
| --- | --- |
| `Database.lua` | Default settings and Retail/Forever restrictions |
| `Core.lua` | Events, the update loop, Edit Mode handling and slash commands |
| `Data/` | Collects quests, achievements and other trackables; parses objectives, picks quest colors and sorts trackables |
| `Render/` | Draws each tracker section; `TrackerRenderer.lua` lays them out |
| `UI/` | The tracker frame, title bar, button pools, click handling, auto-minimize, panel textures, Match Game Tracker and the Titan Panel / LibDataBroker button |
| `Map/` | World map pin colors and the quest area marker |
| `Nameplates/` | Nameplate highlights, their settings page and debug window |
| `Settings.lua`, `SettingsWidgets.lua` | The settings pages and their controls |
| `DebugFrame.lua` | The debug log window |

### Adding screenshots

Screenshot slots are HTML comments in this file, each starting with `SCREENSHOT:` and naming a path under `docs/screenshots/` plus what to capture. To fill one, save the image at that path and remove the comment markers around its `![...]` line.

## Credits

Created by **jr0dsgarage**. All rights reserved; for personal use only.
