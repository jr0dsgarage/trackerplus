# TrackerPlus - Development Instructions

## Project Overview
TrackerPlus is an advanced quest and objective tracker replacement for World of Warcraft. The `.toc` declares Interface versions `120007, 120100, 16001` (the addon is currently installed/developed under `_forever_`, not exclusively Retail). It compiles quests, achievements, scenarios, and monthly activities into a unified, customizable, scrollable UI.

## Architecture

### File Structure & Load Order (per TOC)

Entry points (`Core.lua`, `Database.lua`, `Settings.lua`, `DebugFrame.lua`) are at the top level; the rest is grouped by job: `Data/` (collecting and interpreting game data), `Render/` (drawing tracker sections), `UI/` (the tracker window itself), `Map/` (world-map integration) and `Nameplates/`.

```
Database.lua                            – Saved variables, defaults, deep-copy utilities
Nameplates/NameplatesDatabase.lua       – Nameplates settings (TrackerPlusDB.nameplates), defaults
DebugFrame.lua                          – In-game debug log window (/tpdebug toggles logging; window opens from Settings)
Core.lua                                – Initialization, event handling, update loop, CollectTrackables (dirty-section cache), slash commands
SettingsWidgets.lua                     – Settings-panel controls; shared by the garage addons, kept identical across them
Data/QuestCollectors.lua                – Quest collectors: GetQuestData, CollectQuests, CollectAutoQuests, CollectSuperTrackedQuest
Data/ActivityCollectors.lua             – Achievement, scenario, profession, monthly-activity and endeavor collectors
Data/QuestColors.lua                    – Quest title colors: difficulty coloring and the super-track override (shared with map pins)
Data/TrackableSort.lua                  – Sort order of trackables within groups
UI/TrackerUtils.lua                     – Button pooling, trackable grouping, header toggle, click handling, color picker
UI/SpokenPlayButton.lua                 – Spoken Quests integration: Play buttons on quest rows and the Active Quest header (no-op without Spoken)
UI/PanelMedia.lua                       – Panel border/background textures: the game's own plus LibSharedMedia's
UI/AutoMinimizeHeaders.lua              – Auto-minimize ("A" button): collapses quest zone headers except the current zone/quest area
Map/MapPOIColor.lua                     – Difficulty-coloured circles on Blizzard's world map quest pins (hooks only; draws no UI of its own)
Map/QuestAreaHighlight.lua              – Marks the tracker row of a quest whose shaded map area the player is standing in
Render/RendererUtils.lua                – Shared renderer utilities (debug overlays only — see note below)
Data/ObjectiveParser.lua                – Objective text/progress parsing, quest-item resolution
Render/RenderItem.lua                   – Single quest/achievement row rendering
Render/RenderAutoQuests.lua             – Auto-quest popup stealing from Blizzard frames (Blizzard hijack)
Render/RenderScenario.lua               – Scenario/delve/dungeon section (Blizzard hijack only; no manual fallback)
Render/RenderActiveQuest.lua            – Super-tracked "Active Quest" section
Render/RenderFollowTheArrow.lua         – Follow-the-Arrow guide section (between Active Quest and Campaign)
Render/RenderCampaign.lua               – Campaign quest section (pinned, below Active Quest/FTA)
Render/RenderBonusObjectives.lua        – Bonus objectives section (manual render only; does not hijack a Blizzard frame)
Render/RenderWorldQuests.lua            – World quests section (manual render only; does not hijack a Blizzard frame)
Render/RenderHeaders.lua                – Normal trackable list (major/minor headers + quest items)
Render/RenderQuestTimers.lua            – "Quest Timer: MM:SS" rows, pinned directly above the quest list
Render/TrackerRenderer.lua              – Orchestrator: categorises trackables, delegates to sections
UI/TrackerFrame.lua                     – Main UI window, scrolling, drag/resize, layout anchors
UI/TrackerHeader.lua                    – Title bar: title, FollowTheArrow/lock/settings buttons, minimize/maximize
UI/GameTrackerSync.lua                  – "Match Game Tracker": follows the game's own tracker position/size (incl. Edit Mode)
Nameplates/NameplatesClassification.lua – Quest log + nameplate tooltip analysis, caching
Nameplates/NameplatesHighlights.lua     – Highlight rendering on nameplate health bars
Nameplates/NameplatesDebug.lua          – Nameplates debug window (/tp nameplates debug)
Nameplates/NameplatesCore.lua           – Nameplates events, update debounce, /tp nameplates commands
Nameplates/NameplatesSettings.lua       – Nameplates settings subpage (registered by Settings.lua)
Settings.lua                            – Configuration UI (custom scrollable options panel)
```

### Core Components
- **Core.lua**: Central hub. Handles addon initialization (`addon:Initialize`), event registration (`RegisterEvents`), and the main update loop (`RequestUpdate`). Uses a debounce pattern for updates (`db.updateInterval`, default `0.15`s in `Database.lua`; adaptive — faster during active objective churn, slower when idle/minimized/hidden).
- **TrackerFrame.lua**: Manages the main UI window. Implements custom scrolling logic (no visible scrollbars), button pooling, drag/resize, and layout anchoring (`UpdateLayoutAnchors`, `UpdateTrackerAppearance`). Also **Auto Fit Tracker Height** (`db.autoFitHeight`): `GetTrackerFrameHeight` returns `db.frameHeight`, or with auto fit on the height that shows everything without scrolling, capped at `db.frameHeight` (labelled Max Height in Settings while auto fit is on). That fitted height is added up from the section and content heights in the same order `UpdateLayoutAnchors` stacks them, so a change to that stacking must be mirrored in `MeasureFittedHeight`. Every place that sets the tracker's height goes through `GetTrackerFrameHeight`, and anything that changes a section's or the list's height outside a full render (the combat layout pass, quest timers) calls `UpdateAutoFitHeight` afterwards. With auto fit on, a corner drag changes only the width (`HoldHeightWhileSizing` holds the height through resize bounds). **Minimize** (`addon:SetMinimized`, `db.minimized`): the tracker shrinks to a 34x34 box holding only the maximize button, centred where the minimize button is on the full-size tracker. `db.framePosition` is always the full-size tracker's position, never the box's (while minimized it holds the tracker's top-right corner, `TOPRIGHT` on the screen's `BOTTOMLEFT`). `RestorePosition` and `SyncWithBlizzardTracker` work the box out from that every time they place it (`addon:PlaceMinimizedBox`), so it comes back in the same spot after a relog and can't drift. Dragging the box moves `framePosition` with it. `UpdateMinMaxChrome` (TrackerHeader.lua) only shows and hides the chrome. Older saves (box spot in `framePosition`, tracker in `savedPoint`) are converted by `MigrateSettings` in Database.lua.
- **TrackerUtils.lua**: Button pool management (`ResetButtonPool`, `GetOrCreateButton`, `GetOrCreateSecureButton`, `FinalizeButtonPool`), trackable grouping (`OrganizeTrackables`), header collapse/expand (`ToggleHeader`), click handling (`OnTrackableClick`).
- **Database.lua**: Manages saved variables (TrackerPlusDB) with deep copy utilities and safe defaults.
- **Settings.lua**: Implements the configuration UI using a custom scrollable options panel.
- **DebugFrame.lua**: Provides an in-game logging window for development (toggle with `/tpdebug`).
- **MapPOIColor.lua**: Draws a circle around Blizzard's own world map quest pins (`QuestPinTemplate`) in the colour that quest's title has in the tracker, gated on `db.colorMapPOIsByDifficulty`, with `db.mapPOIOutlineStyle` (`"glow"` default/`"circle"`), `db.mapPOIOutlineThickness` (1–10px) and `db.mapPOIGlowOpacity` (glow only, a 0–1 fraction spent as up to `GLOW_MAX_PASSES` stacked draws — the glow art fades by design and never reaches full alpha in one pass, so the pass count is how 1.0 gets to "solid"; keep that detail behind the setting). The circle is a solid disc (`common-mask-circle`, falling back to `CircleMaskScalable`) drawn *behind* the pin and oversized by the thickness on each side — the pin's own banner occludes the middle, and the exposed margin is the ring. Nothing can punch a hole in a texture, so do not "simplify" this into a single ring texture unless one with adjustable thickness exists. The glow style must keep its `SetDesaturated(true)`: `UI-QuestPoi-OuterGlow` is painted gold (the game recolours it by swapping atlases per quest classification, never by tinting), and since `SetVertexColor` multiplies, tinting it undesaturated turns green quests muddy and grey ones gold. The disc is first inset by `COIN_INSET`, the transparent margin baked into the POI banner atlases, which no API reports and which is therefore an empirically calibrated constant — without it the ring comes out that margin *wider* than asked for at every setting. It owns no frames of its own: it hooks `WorldMapFrame:RegisterPin` (the last call in `AcquirePin`, so it sees every pin the map hands out) and, per pin, `UpdateButtonStyle` (called by `QuestDataProviderMixin:AddQuest` *after* the pin's quest is set, and again on every restyle). Outline textures and hook bookkeeping live in weak-keyed module tables, **not** as fields written onto the pooled Blizzard pins. Colour comes from `addon:GetQuestTitleColorByQuestID` (`QuestColors.lua`), which rebuilds the `C_QuestLog.GetInfo` table `GetQuestColor` expects. **Quest title colour is decided in exactly one place** (`GetQuestColor`), and the super-tracked quest gets **no** colour override: it keeps its difficulty/status colour, and the POI button's selection glow is what marks it as selected. Do not reintroduce a super-track gold override, in `QuestColors.lua` or inline in the row renderer. Difficulty colours come from `C_PlayerInfo.GetContentDifficultyQuestForPlayer` (via `GetRelativeDifficultyColor` in `QuestColors.lua`), mapped to `QuestDifficultyColors` by `Enum.RelativeContentDifficulty` **member name**, never by hardcoded number. Do not "simplify" this back to `GetQuestDifficultyColor(level)`: on this client that function has no reachable green band at all — its green check goes through `GetQuestGreenRange`, which returns nil here, so it returns gold for roughly −4 to +2 levels and drops straight to grey. It is also level-based and so cannot rate a scaling quest. The level-based path survives only as `GetDifficultyColorForLevel`, a fallback for clients that lack the newer API; it looks `GetQuestDifficultyColor` up **as a global on every call** — do not "optimise" it into a file-local at the top of `QuestColors.lua`, which is what silently disabled difficulty colouring entirely (the global isn't guaranteed to exist when the file loads, and the captured nil made the guarding branch fall through to the flat quest colour for the whole session). `GetQuestColor` also has **no** "quest is complete" branch by design: titles and pins show the level difference right up to turn-in, and `db.completeColor` green belongs to finished *objective lines* only. Completion is conveyed by the POI turn-in icon, not by recolouring the title.

### Renderer Architecture
The rendering pipeline is split into an orchestrator and specialised section files:

- **TrackerRenderer.lua** (orchestrator): `UpdateTrackerDisplay(trackables)` categorises incoming trackables into temporary arrays (scenarios, auto-quests, super-tracked, campaign, bonus, world quests, remaining) plus a `questItemDataByID` map, and delegates to section renderers. Also contains `ShowTrackableTooltip`.
- **RendererUtils.lua**: Exposes `addon.DebugLayout(owner, fmt, ...)`, `addon:UpdateSectionDebugBoxes()`, and the pinned-section helpers `addon:AcquireSectionHeader(parent, title, color, textRightInset)` (the styled 30px title header used by Active Quest, Follow the Arrow, Campaign, Bonus Objective and World Quests; it also clears the pooled button's click/hover scripts, so a section title never acts on whatever row last used the button) and `addon:FinishPinnedSection(frame, height, emptyHeight)` (size + show unless minimized, or hide when empty). There is **no** shared hijack helper API (`EnsureHijackedParent`/`RestoreHijackedParent`/`EnsureFrameVisible`/`ResetAnchorState`/`GetScenarioTrackerSource` do not exist anywhere in the codebase) — each hijacking section file implements its own bespoke borrow/restore/anchor-guard logic. See "Blizzard Frame Hijacking" below.
- **ObjectiveParser.lua**: Exposes `addon.ParseObjectiveDisplay(item, obj, objIndex)` (with internal caching, keyed in part on text *lengths* to catch stage-transition text changes without embedding the protected string itself) and `addon.ResolveTrackableItemData(item)`.
- **RenderItem.lua**: Exposes `addon:RenderTrackableItem(parent, item, yOffset, indent)` → returns `height`. Renders a single quest/achievement row with POI button, item button, group finder icon, objectives, and progress bars. Secure item-button attribute/geometry mutation is skipped entirely while `InCombatLockdown()` is true. Also exposes `addon:RefreshTrackableTextInPlace(button, item)`, the combat-time path (driven by `Core.lua`'s `RefreshObjectivesInCombat`): it rewrites objective/prefix text, colors and progress-bar values on an already-drawn row without showing, hiding, moving or resizing any frame, and skips objectives whose shape changed.
- **Section Files**: Each section file exposes a single method on `addon` and returns its Y offset (with the exception noted below):
  - `addon:RenderAutoQuestSection(autoQuests)` – auto-quest popups (Blizzard hijack)
  - `addon:RenderScenarioSection()` → `scenarioYOffset` – uses `self.currentScenarios`; Blizzard hijack only, no manual-render fallback
  - `addon:RenderActiveQuestSection(superTrackedItems)` → `aqYOffset`
  - `addon:RenderFollowTheArrowSection()` – does not return/use a yOffset; `TrackerFrame.lua`'s `UpdateLayoutAnchors` reads `self.ftaFrame`'s height/shown state directly instead
  - `addon:RenderCampaignSection(campaignItems)` → `campaignYOffset`
  - `addon:RenderBonusSection(bonusObjectives)` → `bonusYOffset` (manual render; no Blizzard hijack)
  - `addon:RenderWorldQuestSection(worldQuestItems)` → `wqYOffset` (manual render; no Blizzard hijack)
  - `addon:RenderNormalTrackables(trackables, contentFrame)` → `renderedNormalItems, renderedHeaders, yOffset`

### Cross-File Function Exposure Pattern
- **`addon.FunctionName`** (plain function on the table): Used for stateless utilities that don't need `self`. Called as `addon.FunctionName(...)` or via local aliases like `local DebugLayout = function(...) return addon.DebugLayout(...) end`.
- **`addon:MethodName`** (method with implicit `self`): Used for functions that access addon state (`self.db`, `self.trackerFrame`, etc.). Called as `self:MethodName(...)`.
- Local aliases are defined at the top of each file for hot-path functions to avoid repeated table lookups.

### Data Flow
1. **Event Trigger**: WoW fires events (e.g., QUEST_LOG_UPDATE, ZONE_CHANGED).
2. **Aggregation**: Core.lua's `CollectTrackables` calls specific collectors (in `QuestCollectors.lua` and `ActivityCollectors.lua`):
   - `CollectQuests()` (Standard & World Quests)
   - `CollectAchievements()`
   - `CollectScenarioObjectives()` (Dungeons/Delves/Scenarios)
   - `CollectMonthlyActivities()` (Traveler's Log)
   - `CollectEndeavors()` (Player Housing/Profs)
   - `CollectAutoQuests()` (Popups)
3. **Processing**: Items are sorted (`SortTrackables`) and grouped (`OrganizeTrackables`).
4. **Rendering**: `TrackerRenderer.lua` orchestrates: categorises trackables → delegates to section renderers → finalises layout via `FinalizeButtonPool`, `UpdateTrackerAppearance`, `UpdateSectionDebugBoxes`.

### Blizzard Frame Hijacking
Only two sections actually reparent a Blizzard native tracker frame into a TrackerPlus container: **Scenario** (`RenderScenario.lua`, borrows `ScenarioObjectiveTracker`/`DelvesObjectiveTracker`/`DelveObjectiveTracker`) and **Auto-Quest Popups** (`RenderAutoQuests.lua`, borrows the popup frames). Bonus Objectives and World Quests are pure from-scratch manual renderers and never touch a Blizzard tracker frame. There is no shared hijack-helper API — each of the two hijacking files implements its own borrow/restore/anchor-guard logic, and exposes one function that hands everything back: `addon:ReleaseScenarioTracker()` (`RenderScenario.lua`, which calls the real restore, `addon:RestoreAllHijackedFrames` in `Core.lua`) and `addon:ReleaseAutoQuestPopups()` (`RenderAutoQuests.lua`). While TrackerPlus is disabled, `UpdateTracker` calls both on every update, so the game's own tracker is handed back complete.

## Developer Workflow

### Debugging
- **Debug Logging Toggle**: `/tpdebug [on|off]` toggles `db.debugEnabled` (accepts `on|1|true`/`off|0|false`, or flips if no argument). It does **not** open the debug window.
- **Debug Window**: Opened via Settings → Debug → "Open Debug Window" (`addon:ShowDebug()`), not via `/tpdebug`.
- **Logging**: Use `addon:Log("Message", ...)` (info level) or `addon:LogAt(level, fmt, ...)` to write to the debug window's buffer.
- **Console**: `addon.Print(...)` writes to the standard chat frame.
- **Layout Debugging**: `addon.DebugLayout(owner, fmt, ...)` logs layout diagnostics (gated on `db.debugEnabled` **and** `db.layoutDebug`). `addon:UpdateSectionDebugBoxes()` renders visual overlays (gated on `db.debugSectionBoxes`).

### Testing
- **Reloading**: Logic changes require a UI reload (`/reload`).
- **Slash Commands** (`/trackerplus` and `/tp` are equivalent):
  - `/tp`, `/tp config`, `/tp settings`, or `/tp options`: Opens settings.
  - `/tp toggle`: Toggles visibility.
  - `/tp lock` / `/tp unlock`: Locks/unlocks the frame position.
  - `/tp reset`: Opens the same confirmation dialog as the Settings-panel reset button; accepting resets the database and reloads the UI (the only way every frame, watcher and settings widget picks up the defaults).
  - `/tpdebug [on|off]`: Toggles debug logging (see above).

## Coding Conventions

### Namespace
Start every file with:
```lua
local addonName, addon = ...
```
- `addon` is the shared service container.
- Do not check for `addon` existence; it is guaranteed by the TOC loader.

### Adding New Renderer Sections
1. Create a new `Render<SectionName>.lua` file.
2. Define a single method: `function addon:Render<SectionName>Section(...) ... return yOffset end`.
3. Use local aliases for any `addon.*` utility functions at the top of the file.
4. Add the file to `TrackerPlus.toc` **before** `TrackerRenderer.lua`.
5. Call the new method from `TrackerRenderer.lua`'s `UpdateTrackerDisplay`.

### UI Patterns
- **No XML**: All frames are created in Lua using `CreateFrame`.
- **Button Pooling**: Reuse metadata frames. See `ResetButtonPool`, `GetOrCreateButton`, `GetOrCreateSecureButton`, `FinalizeButtonPool` in `TrackerUtils.lua`.
- **ScrollFrame**: Custom implementation where `contentFrame` is moved. No standard scrollbars.
- **Signature Caching**: Many UI elements use `_signature` string keys to skip redundant SetFont/SetPoint/SetAtlas calls when recycled frames already match.

### Event Handling
- Register events in `Core.lua`.
- Trigger updates via `addon:RequestUpdate()` to ensure coalescing.

## Integration & APIs
- **Target Interface**: `## Interface: 120007, 120100, 16001` per `TrackerPlus.toc` — this build targets both current Retail-family interface versions and WoW Forever's (16xxx); the addon is currently developed/installed under `_forever_`. `addon.IsForever` / `addon.IsRetail` (`Database.lua`) tell them apart, and `RETAIL_ONLY_SETTINGS` lists the settings forced off (and left out of the Settings panel) on Forever.
- **Key APIs**:
  - `C_QuestLog`: GetInfo, GetQuestObjectives, IsComplete.
  - `C_Scenario`: GetInfo, GetStepInfo, IsInScenario.
  - `C_SuperTrack`: GetSuperTrackedQuestID.
  - `C_TaskQuest`: GetTrackedQuestIDs (world quests).
  - `GetTrackedAchievements`: Achievement IDs.
  - `POIButtonUtil`: For quest POI icons.
- **Libraries**: LibSharedMedia-3.0 (LSM) for status bar textures in progress bars.
- **Dependencies**: None beyond optional LSM.

## Blizzard Frame Borrowing (Hijacking) Pattern
Two sections of TrackerPlus "borrow" Blizzard's native tracker frames — the scenario/delve/dungeon tracker (`ScenarioObjectiveTracker` / `DelvesObjectiveTracker` / `DelveObjectiveTracker`, in `RenderScenario.lua`) and auto-quest popups (in `RenderAutoQuests.lua`) — and reparent them into TrackerPlus containers instead of rendering from scratch. `BonusObjectiveTracker` and `WorldQuestTrackerButton` are **not** hijacked; Bonus Objectives and World Quests render manually from collected data. This pattern is efficient but introduces complexity around ownership and anchor stability.

### Borrowing Lifecycle
1. **Detection**: Search for active Blizzard tracker frame(s) that match criteria (shown, has content, etc.).
2. **Original State Capture**: Before reparenting, store the frame's original parent and anchor points:
   ```lua
   borrowedFrame._trackerPlusOriginalParent = borrowedFrame:GetParent()
   borrowedFrame._trackerPlusOriginalPoint1,
   borrowedFrame._trackerPlusOriginalRelTo,
   borrowedFrame._trackerPlusOriginalPoint2,
   borrowedFrame._trackerPlusOriginalX,
   borrowedFrame._trackerPlusOriginalY = borrowedFrame:GetPoint(1)
   ```
3. **Reparent**: Move frame under TrackerPlus parent (only outside combat):
   ```lua
   if not InCombatLockdown() then
       borrowedFrame:SetParent(self.containerFrame)
   end
   ```
4. **Anchor**: Apply our own anchor (see "Borrowed Blizzard Frame Anchor Stability" below).
5. **Restoration** (on teardown or tracker swap): Restore original parent and anchor:
   ```lua
   if frameToRestore._trackerPlusOriginalParent then
       frameToRestore:SetParent(frameToRestore._trackerPlusOriginalParent)
       frameToRestore:ClearAllPoints()
       if frameToRestore._trackerPlusOriginalPoint1 then
           frameToRestore:SetPoint(
               frameToRestore._trackerPlusOriginalPoint1,
               frameToRestore._trackerPlusOriginalRelTo,
               frameToRestore._trackerPlusOriginalPoint2,
               frameToRestore._trackerPlusOriginalX or 0,
               frameToRestore._trackerPlusOriginalY or 0
           )
       end
       -- Clear metadata
       frameToRestore._trackerPlusOriginal* = nil
   end
   ```
   `RenderScenario.lua` performs this restoration through `addon:ReleaseScenarioTracker()`, which clears the anchor lock and calls `self:RestoreAllHijackedFrames()` (`Core.lua`); that walks the same candidate tracker names and restores anything carrying these `_trackerPlusOriginal*` fields — **not** a per-file `RestoreBorrowedFrames` method (no such method exists; a prior version called it anyway, so the borrowed frame was silently never returned — fixed). `RenderAutoQuests.lua` restores its own borrowed popups inline via `RestoreStaleBorrowedPopups`, which only clears a popup's tracking entry once the restore has actually happened (a popup that is currently protected, or that we're in combat during, stays tracked so a later call retries instead of the frame being silently forgotten while still reparented).

### Key Files
- [TrackerPlus.toc](../TrackerPlus.toc): Manifest and load order.
- [Core.lua](../Core.lua): Event handling, update loop, CollectTrackables.
- [QuestCollectors.lua](../Data/QuestCollectors.lua) / [ActivityCollectors.lua](../Data/ActivityCollectors.lua): Data collection.
- [TrackerRenderer.lua](../Render/TrackerRenderer.lua): Render orchestrator.
- [TrackerFrame.lua](../UI/TrackerFrame.lua): UI window, scrolling, layout.
- [TrackerUtils.lua](../UI/TrackerUtils.lua): Button pooling, grouping, click handling.

## Nameplates Module
Highlights enemy nameplates that are quest targets. Everything lives on `addon.Nameplates` (`TrackerPlus.Nameplates`). All of its code is in `Nameplates/`, in files prefixed `Nameplates`. It has its own event frame and settings table `Nameplates.db` (`TrackerPlusDB.nameplates`). Reuse TrackerPlus helpers (`addon.Print`, `addon.DeepCopy`, `addon:OpenColorPicker`, `addon:AcquireTooltip`, `addon.OpenSettings(pageID)`) rather than adding local copies.

**Update pipeline:** WoW event → `Nameplates:RequestUpdate()` (0.05s debounce) → `UpdateHighlight()` → `CollectHighlights()` classifies each visible nameplate (`NameplatesClassification.lua`) → `syncBars` applies styles (`NameplatesHighlights.lua`). Quest-data events also call `ResetCaches()`, which rebuilds only the cheap quest-log part of the quest cache; the world-quest map scan (many `C_TaskQuest`/`C_Map` queries across the continent's zones) is rebuilt only on `ResetCaches(true)` (quest accepted/removed/turned in), a change of the player's map, or the 5s TTL. Don't route `QUEST_LOG_UPDATE` to `ResetCaches(true)`: it fires on every objective tick. Inside instances the game hides a quest mob's identity, tooltip text, quest title IDs and `UnitIsRelatedToQuest`; only the tooltip's line *types* stay readable. So objective mobs still highlight there (as plain quest objectives), but the Active Quest style can't apply: nothing says which quest the mob belongs to. Inferring it (e.g. "the Active quest is the only one on this map") was considered and deliberately not done.

**Classification:** there is no API for "this mob is a quest objective", so `NameplatesClassification.lua` reads the unit's tooltip (`C_TooltipInfo.GetUnit`) for `x/y` and `%` progress lines, matches quests via `C_QuestLog.UnitIsRelatedToQuest` then tooltip quest names, and treats a shown `SoftTargetFrame.Icon` as a quest item. String operations go through `safe*` pcall wrappers because tooltip text can be a secret value on 12.x. Classification results are cached per plate; `CollectHighlights` must reassign every per-pass field it writes onto them. Highlight style tables are cached per highlight type (`buildStyle` in `NameplatesHighlights.lua`), refreshed from settings when handed out, and shared by every bar using that type, so treat a style as read-only (the settings preview builds its own copy before dimming it).

**Health bar resolution (12.x):** `plate.UnitFrame.HealthBarsContainer.healthBar` (alias `plate.UnitFrame.healthBar`). Two field reads, so it isn't cached; unit frames are pooled and move between plates, so never cache a bar on the plate.

**Replacing Blizzard's selected border:** the health bar owns `selectedBorder` (atlas `UI-HUD-Nameplates-Selected`), toggled by Blizzard's `UpdateSelectionBorder()` on target/focus change. Each bar gets `hooksecurefunc(bar, "UpdateSelectionBorder", ...)` so we react right after Blizzard, with no flash. When we style a bar we hide `selectedBorder`; when we stop, we re-show it based on target/focus. We only ever hide Blizzard's texture, never recolor it, and never call `UpdateSelectionBorder()` from addon code (it would run Blizzard's unit checks tainted). The current-target style only applies to a targeted plate that also has a quest style; the game draws its own target highlight otherwise.

**Styles** (`*Style` per highlight type: currentTarget, questObjective, questItem, worldQuest, bonusObjective, each with `*Enabled`, `*Color`, `*Thickness` (outline only), `*Offset`): `blizzard` (our copy of the selected-border atlas anchored to Blizzard's), `outline` (`NamePlateFullBorderTemplate`, with a local fallback mixin), `glow` (`ButtonGreenGlow-NineSlice-*`, additive), `rounded` (the CooldownManager selected atlas, desaturated if no neutral variant exists). `Nameplates:RenderBarHighlight(bar, style)` draws on any status bar (live plates and the settings preview); nil hides.

**Per-bar parts:** each bar lazily creates its parts once (`bar.tpnp_highlight`) and shows/hides them per update; no global pool. `Nameplates.hookedBars` tracks hooked bars; `Nameplates.barsByUnit` maps plate tokens to quest-styled bars so `NAME_PLATE_UNIT_REMOVED` clears a style before the unit frame is reused.

## Regression Guardrails (Do Not Reintroduce)

### Active Quest item icon parity
- Active Quest rows (`type == "supertrack"`) must resolve quest-item icons using the same data path as normal quest rows.
- In `TrackerRenderer.lua` orchestrator, keep/maintain fallback propagation from matching quest ID item data when `supertrack` lacks `item.link` or `item.texture` (the `questItemDataByID` lookup).
- `RenderTrackableItem` (in `RenderItem.lua`) must always attempt icon resolution in this order: cached texture → `GetItemIcon(link)` → `GetItemInfoInstant(link)` iconID → fallback question-mark icon.

### World Quests header lifecycle
- The floating/dangling `World Quests` text must never remain after a world quest ends.
- In `QuestCollectors.lua` `CollectQuests`, treat quests under the quest-log `WORLD_QUESTS` header as world-quest entries even if `C_QuestLog.IsWorldQuest` is transiently false.
- Completed/ended world quests should be excluded from collection immediately so the grouped header cannot linger.
- `RenderWorldQuests.lua` hides its section when no world quests are collected. Like Bonus Objectives, it never borrows a Blizzard frame, so there is nothing to restore.

### Borrowed Blizzard Frame Anchor Stability (Critical)
**Problem**: When borrowing a Blizzard frame (e.g., ScenarioObjectiveTracker) into a TrackerPlus parent, Blizzard's internal update code **continuously injects secondary anchor points** each frame. If we only enforce our primary anchor conditionally, the frame drifts/jumps as competing anchors fight for control.

**Solution Pattern** (implemented in `RenderScenario.lua` and `RenderAutoQuests.lua` — the only two hijacking sections; `RenderBonusObjectives.lua`/`RenderWorldQuests.lua` never hijack a frame and so have no need for this pattern):
1. **Reactive hooks**: `hooksecurefunc` the borrowed frame's `SetPoint`, `ClearAllPoints`, **and `SetAllPoints`** (a distinct Frame API — easy to forget) so any Blizzard-triggered anchor mutation is caught and normalized immediately, regardless of render cadence.
   ```lua
   function EnsureFrameBorrowAnchor(owner, borrowedFrame)
       if not (owner and owner.parentFrame and borrowedFrame) then return end
       pcall(function()
           borrowedFrame:ClearAllPoints()
           borrowedFrame:SetPoint("TARGETPOINT", owner.parentFrame, "TARGETPOINT", xOffs, yOffs)
       end)
   end
   ```
2. **Multi-point detection**: Check `GetNumPoints()` on every call. If > 1, strip immediately.
3. **Protected calls**: `pcall()` does not stop a blocked call: the game reports `ADDON_ACTION_BLOCKED` instead of raising a Lua error. Skip the anchor operation when `addon:IsCombatLocked(frame)` is true (see "Combat lockdown on protected frames" below).
4. **Periodic call is dirty-gated, and that's fine**: the periodic per-render call to the normalize function (as opposed to the reactive hooks above) *does* early-return when nothing is dirty — this is a deliberate optimization, not a bug, because the hooks in point 1 already catch Blizzard's own anchor injections as they happen. Do not remove the dirty-gate as a "fix"; do make sure all three of `SetPoint`/`ClearAllPoints`/`SetAllPoints` are hooked.

**Why this works**: the reactive hooks suppress Blizzard's secondary anchor additions at the moment they happen, so the periodic call only needs to catch cases the hooks didn't (e.g. first borrow).

**Prevention**: If adding a new section that hijacks Blizzard frames, always implement aggressive anchor normalization for that frame. Test by watching the frame visually for popping/jumping, and log multi-point detections to verify the fix is triggering.

### Secure item-button pool aliasing (Critical)
- The secure-button pool (`secureButtons[]` in `TrackerUtils.lua`) is indexed by a flat per-render counter that only advances for rows with resolved item data. A row widget's `button.itemButton` reference must be set to `nil` (not just hidden) whenever that row has no item this render — leaving a stale non-nil reference lets it alias a secure button a *different* row legitimately claims later in the same or a later pass, hiding that other row's active item button out from under it.
- All secure item-button geometry/attribute mutation (`ClearAllPoints`/`SetPoint`/`SetSize`/`SetFrameLevel`/`SetAttribute`) in `RenderItem.lua` must be skipped entirely while `InCombatLockdown()` is true — an actionable `SecureActionButtonTemplate` button cannot have these safely mutated mid-combat. Leave existing state as-is; the next out-of-combat render catches up.

### Combat lockdown on protected frames (Critical)
- A secure quest item button makes every frame above it protected: its row, the pinned section or scroll content holding the row, `scrollFrame` and `trackerFrame`. In combat, `Show`/`Hide`/`SetPoint`/`ClearAllPoints`/`SetSize`/`SetScale`/`SetFrameStrata`/`EnableMouse`/`StartMoving`/`StartSizing`/`SetVerticalScroll` on any of them is blocked and reported as `ADDON_ACTION_BLOCKED`. Wheel-scrolling the list in combat once triggered exactly this.
- Any code that can run in combat (wheel, drag/resize, header buttons, settings effects, event and timer handlers, `UpdateCombatFrameVisibility`'s layout pass, and anchor hooks on borrowed Blizzard frames) checks `addon:IsCombatLocked(frame)` (`Core.lua`) before such a call. When it returns true, skip the call and either:
  - call `addon:RepaintAfterCombat()` when the post-combat repaint redoes the change (it re-anchors, re-sizes and re-styles everything), or
  - call `addon:AfterCombat(key, func)` for work a repaint doesn't do, such as the lock state, strata, position restore and Blizzard tracker sync.
- Player actions that can't wait (drag, resize, minimize) are refused with `addon:NotifyCombatBlocked()`. A drag or resize still running when combat starts is ended on `PLAYER_REGEN_DISABLED` (`addon:FinishTrackerDrag()`), before the lockdown begins.
- Scrolling stays unavailable in combat while the scroll content holds an item button. Supporting it would mean replacing the `ScrollFrame` with a secure-handler-driven clip frame.

### Scenario hijack restore correctness (Critical)
- `RenderScenario.lua`'s restore call sites go through `addon:ReleaseScenarioTracker()`, which invokes `self:RestoreAllHijackedFrames()` (the real implementation, in `Core.lua`) — never a `self.RestoreBorrowedFrames`-named method, which does not exist anywhere in the codebase. A prior version silently no-op'd here, permanently orphaning the borrowed Blizzard scenario tracker frame.
- The borrowed scenario tracker's alpha must be asserted (`SetAlpha(1)` + `SetIgnoreParentAlpha(true)`, on both the tracker and its `ContentsFrame`) every render, not just anchored — Blizzard's own stage-complete/criteria fade animations can otherwise leave it invisible while the section still reports a valid height.
- The Scenarios setting (`showScenarios`) gates both the collector bucket in `Core.lua` and the borrow in `RenderScenarioSection`. With it off, nothing is borrowed and anything already borrowed is handed back. (A `showDungeonObjectives` key used to OR into the bucket check with no UI behind it, which made the Scenarios checkbox do nothing; it has been removed.)

### Repaint vs. recollect
- A change that only affects the paint (header/section collapse, minimize, Follow the Arrow steps, styles) must call `addon:RefreshDisplay()`, which marks the layout dirty. A bare `addon:RequestUpdate()` only escalates to a full collect when nothing else is pending: if another section is already dirty and re-collects without changing anything, the paint is skipped and the click looks lost.
- A change to what gets collected uses `addon:RequestUpdate("full")` (`Recollect` in `Settings.lua`).
- `addon:ApplyEnabledState()` (`Core.lua`) is the one place that applies `db.enabled`; the Settings checkbox and `/tp toggle` both go through it. `UpdateTracker` itself keeps a disabled tracker hidden, so nothing else should show it unconditionally (the unlocked-frame and Hide in Combat paths both used to).

### Rendering ownership notes
- Pinned section rendering lives in dedicated section files (`RenderActiveQuest.lua`, `RenderBonusObjectives.lua`, `RenderWorldQuests.lua`), **not** in `TrackerFrame.lua`.
- The orchestrator (`TrackerRenderer.lua`) owns the render lifecycle: reset pool → categorise → delegate sections → update layout anchors → render normal trackables → finalise pool.
- Any header-style or pooled-button changes must preserve hide/cleanup behavior for recycled buttons across section show/hide transitions. Generic child cleanup (objective lines, progress bars, POI/item/group buttons, styled backdrop) lives in one place, `GetOrCreateButton`; renderers only reset what they themselves add. A header's `expandBtn` is shared between zone headers and the Campaign header, so each binds its own scripts whenever `expandBtn._expandMode` names the other.
- Trace logging in per-render code must not build its arguments unless it will log: check `addon:ShouldLog("trace")` (plus `db.layoutDebug` for `DebugLayout`) before calls whose arguments do frame queries, `tostring` or `format`.
- Each section file is self-contained: it manages its own frame height, show/hide state, and Blizzard frame hijacking lifecycle.
