---@diagnostic disable: undefined-global
local _, addon = ...

-- Localize hot-path globals to avoid repeated global lookups
local ipairs, pairs, next, tostring = ipairs, pairs, next, tostring
local wipe = wipe
local format = string.format
local max, min = math.max, math.min
local select = select
local GetTime = GetTime
local InCombatLockdown = InCombatLockdown
local IsInInstance = IsInInstance
local C_Scenario = C_Scenario
-- NOTE: GetQuestDifficultyColor is deliberately *not* localized; see
-- GetDifficultyColorForLevel in QuestColors.lua.

-- Core addon initialization and event handling. The frame is shown only while an
-- update is pending, so its OnUpdate costs nothing while the tracker is idle.
local frame = CreateFrame("Frame")
frame:Hide()

local updateTimer = 0
local pendingUpdate = false
local lastRenderedDataVersion = -1
local lastFrameWidth, lastFrameHeight, lastFrameScale

-- Dirty section tracking + cached buckets (high-impact perf)
local dirtySections = { full = true }

-- Each bucket caches one collector's output until its section is marked dirty.
-- Listed in the order buckets are concatenated before sorting. `enabled` is the
-- settings check that gates collection (nil = always collected).
local BUCKETS = {
    { name = "quests", collector = "CollectQuests",
      enabled = function(db) return db.showQuests or db.showWorldQuests end },
    { name = "achievements", collector = "CollectAchievements",
      enabled = function(db) return db.showAchievements end },
    { name = "scenarios", collector = "CollectScenarioObjectives",
      enabled = function(db) return db.showScenarios end },
    { name = "autoQuests", collector = "CollectAutoQuests" },
    { name = "superTracked", collector = "CollectSuperTrackedQuest" },
    { name = "professions", collector = "CollectProfessionTracking",
      enabled = function(db) return db.showProfessions end },
    { name = "monthly", collector = "CollectMonthlyActivities",
      enabled = function(db) return db.showMonthlyActivities end },
    { name = "endeavors", collector = "CollectEndeavors",
      enabled = function(db) return db.showEndeavors end },
}
for _, bucket in ipairs(BUCKETS) do
    bucket.items = {}
end

-- Blizzard's scenario/delve trackers, which RenderScenario borrows.
local SCENARIO_TRACKER_NAMES = { "DelvesObjectiveTracker", "DelveObjectiveTracker", "ScenarioObjectiveTracker" }
addon.SCENARIO_TRACKER_NAMES = SCENARIO_TRACKER_NAMES

local function MarkDirty(section)
    if not section or section == "full" then
        dirtySections.full = true
    else
        dirtySections[section] = true
    end
end

local function AppendBucket(dest, source)
    for i = 1, #source do
        dest[#dest + 1] = source[i]
    end
end

-- True if any of the given frames is shown and taller than 5px.
local function AnyChildVisible(...)
    for i = 1, select("#", ...) do
        local child = select(i, ...)
        if child:IsShown() and child:GetHeight() > 5 then
            return true
        end
    end
    return false
end

function addon:IsAnyScenarioTrackerActive()
    -- In battlegrounds and arenas the game's tracker is left alone (see Battleground mode).
    if self.inPvP then
        return false
    end
    if C_Scenario and C_Scenario.IsInScenario and C_Scenario.IsInScenario() then
        return true
    end
    -- In War Within/Dragonflight, delves and some other scenarios might not return true above.
    -- Check if the actual UI modules are active.
    for _, name in ipairs(SCENARIO_TRACKER_NAMES) do
        local t = _G[name]
        -- If it exists, is shown, and has an active UI inside it
        local contents = t and t:IsShown() and t.ContentsFrame
        if contents then
            -- Height alone, or GetNumChildren > 0 alone, is unreliable.
            if max(t:GetHeight() or 0, contents:GetHeight() or 0) > 10
                or AnyChildVisible(contents:GetChildren()) then
                return true
            end
        end
    end
    return false
end

-- Print helper
local function Print(...)
    print("|cff00ff00TrackerPlus:|r", ...)
end

addon.Print = Print

function addon:AcquireTooltip(owner, anchor)
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    return GameTooltip
end

function addon:HideSharedTooltip()
    GameTooltip:Hide()
end

-------------------------------------------------------------------------------
-- Combat lockdown
--
-- A secure quest item button makes every frame above it protected: its row, the
-- section or scroll content holding that row, the scroll frame and the tracker
-- itself. In combat, moving, sizing, showing, hiding or scrolling a protected frame
-- is blocked (ADDON_ACTION_BLOCKED), so anything that does must check
-- IsCombatLocked first and leave the change to AfterCombat or RepaintAfterCombat.
-------------------------------------------------------------------------------
local afterCombat = {}

-- True when `target` can't be moved, sized, shown, hidden or scrolled right now.
function addon:IsCombatLocked(target)
    if not (target and InCombatLockdown()) then return false end
    return (target:IsProtected())
end

-- Repaints the whole tracker once combat ends. A repaint re-anchors, re-sizes and
-- re-styles every frame, which catches up whatever a combat-time update skipped.
function addon:RepaintAfterCombat()
    self._layoutDirty = true
    pendingUpdate = true
end

-- Runs func(addon) once combat ends, ahead of that repaint, for changes a repaint
-- doesn't make by itself. Keyed, so the same work requested again still runs once.
function addon:AfterCombat(key, func)
    afterCombat[key] = func
    self:RepaintAfterCombat()
end

local function RunAfterCombatQueue()
    if next(afterCombat) == nil then return end
    local queued = afterCombat
    afterCombat = {}
    -- One failing entry is reported without stopping the rest.
    local handler = geterrorhandler()
    for _, func in pairs(queued) do
        xpcall(function() func(addon) end, handler)
    end
end

-- The game's own "can't do that in combat" error, for actions the player tried.
function addon:NotifyCombatBlocked()
    UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1)
end

-- Initialize addon
function addon:Initialize()
    -- Initialize database
    self:InitDatabase()

    -- Create tracker frame
    self:CreateTrackerFrame()

    -- Register events
    self:RegisterEvents()

    -- Register slash commands
    self:RegisterSlashCommands()

    -- Difficulty-colored outlines on the game's own world map quest pins
    self:InitMapPOIColors()

    -- Glow on the clicked quest in the map's quest list
    self:InitQuestLogFocus()

    -- Stripe beside quests whose shaded map area the player is standing in
    self:UpdateQuestAreaWatcher()

    -- Collapse quest zone headers we are not in (header "A" toggle)
    self:UpdateAutoMinimizeWatcher()

    -- Track nearby quests (header toggle / Settings > Tracking Panel > Quest Display)
    self:UpdateAutoTrackWatcher()

    -- After a /reload in a battleground or arena; zoning in is caught by the events.
    self:UpdateBattlegroundMode()

    -- Initial update
    self:RequestUpdate()
    self._layoutDirty = true

    -- Manage default Blizzard tracker
    if ObjectiveTrackerFrame then
        -- Hook Show to control visibility based on our enabled state
        hooksecurefunc(ObjectiveTrackerFrame, "Show", function(self)
            -- While Edit Mode is open the player needs to see and drag the
            -- real tracker, so suppression is suspended (see OnEditModeEnter).
            if addon.db.enabled and not addon._editModeActive then
                -- The game's tracker can hold protected frames too. If it can't be
                -- changed now, PLAYER_REGEN_ENABLED re-applies this.
                if not addon:IsCombatLocked(self) then
                    self:EnableMouse(false)
                end
                if not InCombatLockdown() then
                    self:SetAlpha(0)
                end
            end
        end)

        -- If any code path flips ObjectiveTracker mouse back on while TrackerPlus is enabled,
        -- immediately turn it back off to prevent click-through behavior.
        hooksecurefunc(ObjectiveTrackerFrame, "EnableMouse", function(self, enabled)
            if addon.db.enabled and enabled and not addon._editModeActive
                and not addon:IsCombatLocked(self) then
                self:EnableMouse(false)
            end
        end)

        -- Follow the tracker's strata if the game moves it after load, so its
        -- invisible children never end up layered above our window.
        hooksecurefunc(ObjectiveTrackerFrame, "SetFrameStrata", function()
            addon:MatchBlizzardTrackerStrata()
        end)
        self:MatchBlizzardTrackerStrata()

        -- Initial visibility check
        self:UpdateDefaultTrackerVisibility()
    end

    -- Edit Mode enter/exit (clients without Edit Mode simply have no EventRegistry
    -- callbacks for it, so this is a no-op there).
    if EventRegistry and EventRegistry.RegisterCallback then
        pcall(function()
            EventRegistry:RegisterCallback("EditMode.Enter", addon.OnEditModeEnter, addon)
            EventRegistry:RegisterCallback("EditMode.Exit", addon.OnEditModeExit, addon)
        end)
    end

    Print("Loaded! Type /trackerplus or /tp for options.")
end

-- Restore borrowed frames to their original parents.
--
-- Only frames carrying our _trackerPlusOriginalParent marker are touched, and
-- RenderScenario only ever marks the top-level tracker. Every write to (and
-- even broad traversal of) a Blizzard frame spreads TrackerPlus taint into it,
-- which later surfaces as errors inside Blizzard's own tracker update, so this
-- deliberately checks a few known fields instead of walking GetChildren().
local function RestoreFrame(frameToRestore)
    if not (frameToRestore and frameToRestore._trackerPlusOriginalParent) then
        return
    end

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
    frameToRestore._trackerPlusOriginalParent = nil
    frameToRestore._trackerPlusOriginalPoint1 = nil
    frameToRestore._trackerPlusOriginalRelTo = nil
    frameToRestore._trackerPlusOriginalPoint2 = nil
    frameToRestore._trackerPlusOriginalX = nil
    frameToRestore._trackerPlusOriginalY = nil
end

local function RestoreTracker(tracker)
    RestoreFrame(tracker)
    local contents = tracker.ContentsFrame
    if contents then
        RestoreFrame(contents)
        RestoreFrame(contents.WidgetContainer)
    end
end

function addon:RestoreAllHijackedFrames()
    if InCombatLockdown() then return end
    for _, name in ipairs(SCENARIO_TRACKER_NAMES) do
        local tracker = _G[name]
        if tracker then
            pcall(RestoreTracker, tracker)
        end
    end
end

-- Edit Mode integration
--
-- The game's Edit Mode is how the player positions and sizes its own tracker, and
-- TrackerPlus mirrors that geometry while "Match Game Tracker" is on. That only
-- works if the real tracker is visible and draggable while Edit Mode is open, so
-- suppression is suspended for the duration and re-applied on exit.
function addon:OnEditModeEnter()
    self._editModeActive = true

    -- Let the player see/grab the real tracker again.
    if ObjectiveTrackerFrame and not InCombatLockdown() then
        pcall(function()
            ObjectiveTrackerFrame:SetAlpha(1)
            ObjectiveTrackerFrame:EnableMouse(true)
            ObjectiveTrackerFrame:Show()
        end)
    end

    -- Our own frame sits exactly on top of it while matching, which would cover it
    -- and swallow the drag, so stand aside until Edit Mode closes.
    if self.db.matchBlizzardTracker then
        self._hideForEditMode = true
        self:SetTrackerVisible(false)
    end
end

function addon:OnEditModeExit()
    self._editModeActive = nil
    self._hideForEditMode = nil

    -- Re-hide the default tracker, then adopt whatever geometry was just set.
    self:UpdateDefaultTrackerVisibility()
    self:SyncWithBlizzardTracker()

    self:RequestUpdate("full")
end

-- Update default tracker visibility based on enabled state
function addon:UpdateDefaultTrackerVisibility()
    if not ObjectiveTrackerFrame then return end

    -- Edit Mode owns the tracker's visibility while it is open.
    if self._editModeActive then return end

    self:LogAt("trace", "UpdateDefaultTrackerVisibility called. enabled=%s", tostring(self.db.enabled))

    if self.db.enabled then
        -- Left for PLAYER_REGEN_ENABLED, which runs this again, if combat blocks it.
        if not self:IsCombatLocked(ObjectiveTrackerFrame) then
            ObjectiveTrackerFrame:EnableMouse(false)
        end
        if not InCombatLockdown() then
            ObjectiveTrackerFrame:SetAlpha(0)
            self:LogAt("trace", "ObjectiveTrackerFrame hidden")
        end
    elseif not InCombatLockdown() then
        -- Restore default Blizzard tracker visibility
        ObjectiveTrackerFrame:SetAlpha(1)
        ObjectiveTrackerFrame:EnableMouse(true)
        ObjectiveTrackerFrame:Show()
        self:LogAt("trace", "ObjectiveTrackerFrame restored")
    end
end

-------------------------------------------------------------------------------
-- Battleground mode
--
-- Battlegrounds and arenas make auras secret. Secure code can still read them, but
-- tainted code gets an error. The game's tracker keeps running behind ours, and its
-- scenario module reads a player aura on every update (ShouldShowMawBuffs). Its code
-- can run as TrackerPlus: reacting to a watch or super-track change made from our
-- buttons or by auto-track, or while its scenario frame is borrowed. Values written
-- then taint its later updates for the rest of the session, so in PvP its updates
-- failed, Edit Mode's too.
--
-- So while TrackerPlus stands in for it in PvP, the game's tracker has no modules,
-- and its update ends before any aura is read. They go back when the player leaves,
-- or when TrackerPlus is turned off. Only the tracker panel keeps working. These
-- extras pause while addon.inPvP is set:
--   * nameplate highlights (Nameplates/NameplatesCore.lua)
--   * map pin rings and the quest area marker (Map/)
--   * auto-track passes (Data/AutoTrackQuests.lua) and Follow the Arrow's
--     super-tracking (Render/RenderFollowTheArrow.lua)
--   * borrowing the game's scenario tracker and quest popups (Render/)
--   * the quest log on a quest click: the map opens as M opens it (UI/TrackerUtils.lua)
-------------------------------------------------------------------------------
local detachedModules = {}

local function IsInPvPInstance()
    local inInstance, instanceType = IsInInstance()
    return (inInstance and (instanceType == "pvp" or instanceType == "arena")) and true or false
end

-- Takes the modules off the game's tracker, or puts them back. Safe to repeat: a
-- second detach also catches modules the game added back meanwhile.
local function SetGameTrackerModulesDetached(detach)
    local tracker = ObjectiveTrackerFrame
    if not (tracker and type(tracker.modules) == "table"
        and tracker.AddModule and tracker.RemoveModule) then
        return
    end

    if detach then
        -- Copied first: RemoveModule edits the list.
        local modules = {}
        for i, module in ipairs(tracker.modules) do
            modules[i] = module
        end
        for _, module in ipairs(modules) do
            tracker:RemoveModule(module)
            if not tContains(detachedModules, module) then
                detachedModules[#detachedModules + 1] = module
            end
        end
    elseif #detachedModules > 0 then
        -- The tracker puts them back in its own order on its next update.
        for _, module in ipairs(detachedModules) do
            tracker:AddModule(module)
        end
        wipe(detachedModules)
        addon:LogAt("info", "Game tracker modules restored")
    end
end

-- Called on zoning, at login and when TrackerPlus is turned on or off.
function addon:UpdateBattlegroundMode()
    local inPvP = IsInPvPInstance()
    local changed = inPvP ~= (self.inPvP or false)
    self.inPvP = inPvP

    -- Putting a module back re-anchors its frame, which combat can block, so changes
    -- to the game's tracker wait for combat to end, both ways.
    if InCombatLockdown() then
        self:AfterCombat("battlegroundMode", self.UpdateBattlegroundMode)
    else
        if inPvP then
            -- Hand back what was borrowed from it first.
            self:ReleaseScenarioTracker()
            self:ReleaseAutoQuestPopups()
        end
        SetGameTrackerModulesDetached(inPvP and self.db.enabled)
    end

    if not changed then return end

    self:LogAt("info", "Battleground mode %s", inPvP and "on" or "off")
    self:UpdateQuestAreaWatcher()
    self:RefreshMapPOIOutlines()
    if self.Nameplates and self.Nameplates.RequestUpdate then
        self.Nameplates:RequestUpdate()
    end
    self:RequestUpdate("full")
end

-- Registers an event that may not exist on every supported client.
local function RegisterOptionalEvent(event)
    pcall(frame.RegisterEvent, frame, event)
end

-- Event registration
function addon:RegisterEvents()
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")

    -- Quest events
    frame:RegisterEvent("QUEST_ACCEPTED")
    frame:RegisterEvent("QUEST_REMOVED")
    frame:RegisterEvent("QUEST_WATCH_LIST_CHANGED")
    frame:RegisterEvent("QUEST_LOG_UPDATE")
    frame:RegisterEvent("QUEST_TURNED_IN")
    frame:RegisterEvent("UNIT_QUEST_LOG_CHANGED")
    frame:RegisterEvent("SUPER_TRACKING_CHANGED")
    frame:RegisterEvent("QUEST_AUTOCOMPLETE")
    -- Party joins/leaves change the "(+N)" party counts on quest titles.
    frame:RegisterEvent("GROUP_ROSTER_UPDATE")

    -- World quest events
    frame:RegisterEvent("QUEST_WATCH_UPDATE")
    frame:RegisterEvent("WORLD_QUEST_COMPLETED_BY_SPELL")

    -- Bonus objective / Task quest events
    RegisterOptionalEvent("QUEST_POI_UPDATE")
    RegisterOptionalEvent("TASK_PROGRESS_UPDATE")
    RegisterOptionalEvent("QUEST_PROGRESS_UPDATE")
    RegisterOptionalEvent("QUEST_LOG_CRITERIA_UPDATE")

    -- Achievement events
    frame:RegisterEvent("TRACKED_ACHIEVEMENT_LIST_CHANGED")
    frame:RegisterEvent("ACHIEVEMENT_EARNED")
    frame:RegisterEvent("CRITERIA_UPDATE")

    -- Scenario/Dungeon events
    frame:RegisterEvent("SCENARIO_UPDATE")
    frame:RegisterEvent("SCENARIO_CRITERIA_UPDATE")
    frame:RegisterEvent("PLAYER_DIFFICULTY_CHANGED")

    -- Zone change events
    frame:RegisterEvent("ZONE_CHANGED")
    frame:RegisterEvent("ZONE_CHANGED_INDOORS")
    frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")

    -- Combat events
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")

    -- Profession events
    frame:RegisterEvent("SKILL_LINES_CHANGED")
    frame:RegisterEvent("TRADE_SKILL_SHOW")
    frame:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
    frame:RegisterEvent("TRACKED_RECIPE_UPDATE")
    RegisterOptionalEvent("ITEM_COUNT_CHANGED")
    RegisterOptionalEvent("BAG_UPDATE_DELAYED")
    RegisterOptionalEvent("CURRENCY_DISPLAY_UPDATE")
    RegisterOptionalEvent("BANKFRAME_OPENED")
    RegisterOptionalEvent("PLAYERBANKSLOTS_CHANGED")
    RegisterOptionalEvent("BANK_TABS_CHANGED")
    RegisterOptionalEvent("BANK_TAB_SETTINGS_UPDATED")

    -- Monthly Activities (Trading Post)
    if C_PerksProgram then
        RegisterOptionalEvent("PERKS_PROGRAM_DATA_REFRESH")
    end

    -- Endeavors (Housing)
    if C_NeighborhoodInitiative then
        RegisterOptionalEvent("INITIATIVE_TASKS_TRACKED_UPDATED")
        RegisterOptionalEvent("INITIATIVE_TASKS_TRACKED_LIST_CHANGED")
    end

    -- General Content Tracking (Modern API)
    RegisterOptionalEvent("CONTENT_TRACKING_UPDATE")
    RegisterOptionalEvent("TRACKABLE_INFO_UPDATE")

    -- Edit Mode: the game's tracker can be moved/resized there, and we mirror it
    -- until the player positions TrackerPlus themselves. The event does not exist
    -- on clients without Edit Mode.
    RegisterOptionalEvent("EDIT_MODE_LAYOUTS_UPDATED")

    frame:SetScript("OnEvent", function(_, event, ...)
        addon:OnEvent(event, ...)
    end)

    frame:SetScript("OnUpdate", function(_, elapsed)
        addon:OnUpdate(elapsed)
    end)
end

-- Event handler
function addon:OnEvent(event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        self:UpdateBattlegroundMode()
        self:RestorePosition()
        self:UpdateDefaultTrackerVisibility()
        self:RequestUpdate("full")

        -- The game's tracker may not have its final Edit Mode geometry yet at this
        -- point, so take one more reading shortly after login/zone-in.
        C_Timer.After(1, function()
            addon:SyncWithBlizzardTracker()
        end)
    elseif event == "EDIT_MODE_LAYOUTS_UPDATED" then
        -- The player moved/resized the game's tracker in Edit Mode; follow it
        -- unless they've already positioned TrackerPlus themselves.
        self:SyncWithBlizzardTracker()
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Entering combat. This fires just before the lockdown starts, so the tracker
        -- can still be hidden even while it holds secure quest item buttons, and a
        -- drag or resize in progress can still be ended (it couldn't be once locked).
        self:FinishTrackerDrag()
        if self.db.hideInCombat then
            self:SetTrackerVisible(false)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- Re-assert suppression now that combat restrictions are lifted.
        self:UpdateDefaultTrackerVisibility()

        -- Apply the changes combat blocked (see AfterCombat).
        RunAfterCombatQueue()

        -- Catch up on whatever combat deferred. This is also what brings back a
        -- tracker Hide in Combat hid: UpdateTracker decides whether it should show at
        -- all (disabled, empty, in an instance) rather than it being shown blindly.
        if pendingUpdate or self.db.hideInCombat then
            pendingUpdate = false
            self:RequestUpdate()
        end
    else
        if event == "ZONE_CHANGED_NEW_AREA" then
            self:UpdateBattlegroundMode()
        end

        -- Route events to minimal dirty sections
        if event == "QUEST_ACCEPTED"
            or event == "QUEST_REMOVED"
            or event == "QUEST_WATCH_LIST_CHANGED"
            or event == "QUEST_LOG_UPDATE"
            or event == "QUEST_TURNED_IN"
            or event == "UNIT_QUEST_LOG_CHANGED"
            or event == "SUPER_TRACKING_CHANGED"
            or event == "QUEST_AUTOCOMPLETE"
            or event == "GROUP_ROSTER_UPDATE"
            or event == "QUEST_WATCH_UPDATE"
            or event == "WORLD_QUEST_COMPLETED_BY_SPELL"
            or event == "QUEST_POI_UPDATE"
            or event == "TASK_PROGRESS_UPDATE"
            or event == "QUEST_PROGRESS_UPDATE"
            or event == "QUEST_LOG_CRITERIA_UPDATE"
            or event == "ZONE_CHANGED"
            or event == "ZONE_CHANGED_INDOORS"
            or event == "ZONE_CHANGED_NEW_AREA" then
            self:RequestUpdate("quests")
            self:RequestUpdate("autoQuests")
            self:RequestUpdate("superTracked")
            self:RequestUpdate("scenarios")
        elseif event == "TRACKED_ACHIEVEMENT_LIST_CHANGED"
            or event == "ACHIEVEMENT_EARNED"
            or event == "CRITERIA_UPDATE" then
            self:RequestUpdate("achievements")
        elseif event == "SCENARIO_UPDATE"
            or event == "SCENARIO_CRITERIA_UPDATE"
            or event == "PLAYER_DIFFICULTY_CHANGED" then
            self:RequestUpdate("scenarios")
        elseif event == "SKILL_LINES_CHANGED"
            or event == "TRADE_SKILL_SHOW"
            or event == "TRADE_SKILL_LIST_UPDATE"
            or event == "TRACKED_RECIPE_UPDATE"
            or event == "GET_ITEM_INFO_RECEIVED"
            or event == "ITEM_COUNT_CHANGED"
            or event == "BAG_UPDATE_DELAYED"
            or event == "CURRENCY_DISPLAY_UPDATE"
            or event == "BANKFRAME_OPENED"
            or event == "PLAYERBANKSLOTS_CHANGED"
            or event == "BANK_TABS_CHANGED"
            or event == "BANK_TAB_SETTINGS_UPDATED" then
            self:RequestUpdate("professions")
        elseif event == "PERKS_PROGRAM_DATA_REFRESH" then
            self:RequestUpdate("monthly")
        elseif event == "INITIATIVE_TASKS_TRACKED_UPDATED"
            or event == "INITIATIVE_TASKS_TRACKED_LIST_CHANGED" then
            -- The game has now said which endeavors are tracked, so an empty list
            -- means none rather than "not loaded yet" (see CollectEndeavors).
            self._endeavorListKnown = true
            self:RequestUpdate("endeavors")
        else
            -- Includes CONTENT_TRACKING_UPDATE / TRACKABLE_INFO_UPDATE, which can
            -- affect multiple sections.
            self:RequestUpdate("full")
        end
    end
end

-- Update timer with debounce
function addon:OnUpdate(elapsed)
    updateTimer = updateTimer + elapsed
    local db = self.db
    local updateInterval = db.updateInterval

    -- Adaptive cadence: fast during active objective churn, slower when idle/minimized/hidden
    if db.minimized then
        updateInterval = max(updateInterval, 0.25)
    elseif self._updateBurstUntil and GetTime() < self._updateBurstUntil then
        updateInterval = min(updateInterval, 0.05)
    else
        updateInterval = max(updateInterval, 0.15)
    end

    if self.trackerFrame and not self.trackerFrame:IsShown() then
        updateInterval = max(updateInterval, 0.25)
    end

    if updateTimer >= updateInterval then
        updateTimer = 0
        frame:Hide()
        self:UpdateTracker()
    end
end

-- Request a tracker update (debounced)
function addon:RequestUpdate(section)
    if section then
        MarkDirty(section)
    elseif next(dirtySections) == nil then
        MarkDirty("full")
    end
    frame:Show()

    if section == "quests"
        or section == "autoQuests"
        or section == "superTracked"
        or section == "scenarios"
        or section == "achievements" then
        self._updateBurstUntil = GetTime() + 1.0
    end
end

-- Repaints this frame instead of after the update debounce, for direct clicks
-- (header collapse/expand) where the debounce reads as lag. Sections already
-- pending are collected now; everything else reuses its cached bucket, rather
-- than the full re-collect a bare RequestUpdate() would mark.
function addon:RepaintNow()
    self._layoutDirty = true
    updateTimer = 0
    frame:Hide()
    self:UpdateTracker()
end

-- Main update function
function addon:UpdateTracker()
    if not self.trackerFrame then
        return
    end

    local db = self.db

    -- Disabled: stay hidden, and hand back everything borrowed from the game's
    -- tracker so it shows complete. Borrowed frames can only move out of combat.
    if not db.enabled then
        if InCombatLockdown() then
            pendingUpdate = true
        else
            self:ReleaseScenarioTracker()
            self:ReleaseAutoQuestPopups()
        end
        self:SetTrackerVisible(false)
        return
    end

    -- Hidden (SetTrackerShown): nothing is collected or drawn until it's shown again,
    -- which repaints. Dirty sections pile up meanwhile, so that repaint is current.
    if db.hidden then
        self:SetTrackerVisible(false)
        return
    end

    -- In combat, run a minimal layout-only refresh to avoid protected UI mutations.
    if InCombatLockdown() then
        pendingUpdate = true
        self:UpdateCombatFrameVisibility()
        self:RefreshObjectivesInCombat()
        return
    end

    -- Check if we should hide
    if db.hideInInstance and IsInInstance() then
        self:SetTrackerVisible(false)
        return
    end

    -- Track layout changes independently from data changes
    if db.frameWidth ~= lastFrameWidth or db.frameHeight ~= lastFrameHeight or db.frameScale ~= lastFrameScale then
        lastFrameWidth, lastFrameHeight, lastFrameScale = db.frameWidth, db.frameHeight, db.frameScale
        self._layoutDirty = true
    end

    -- Collect all trackables (dirty-section aware)
    local trackables = self:CollectTrackables()

    -- Paint when data/layout changed, and always refresh while in scenarios.
    -- Scenario/Delve visuals are hijacked from Blizzard frames and may change without
    -- mutating our collected dataVersion, so skipping paint can leave stale/empty UI.
    local forceDisplayRefresh = false
    if db.showScenarios and self:IsAnyScenarioTrackerActive() then
        local now = GetTime()
        if self._nextScenarioRefreshAt == nil or now >= self._nextScenarioRefreshAt then
            forceDisplayRefresh = true
            self._nextScenarioRefreshAt = now + 0.2
        end
    else
        self._nextScenarioRefreshAt = nil
    end

    -- Paint only when data/layout changed (or forced refresh)
    local dataVersion = self._dataVersion or 0
    if forceDisplayRefresh or self._layoutDirty or dataVersion ~= lastRenderedDataVersion then
        local ok, err = xpcall(function()
            self:UpdateTrackerDisplay(trackables)
        end, function(message)
            return format("%s\n%s", tostring(message), tostring(debugstack()))
        end)

        if ok then
            lastRenderedDataVersion = dataVersion
            self._layoutDirty = false
        else
            self:LogAt("error", "Render error: %s", tostring(err))

            local now = GetTime()
            if not self._lastRenderErrorPrintAt or (now - self._lastRenderErrorPrintAt) > 5 then
                self._lastRenderErrorPrintAt = now
                Print("Render error captured. Use /tpdebug to inspect details.")
            end
        end
    end

    -- Unlocked, the tracker always shows so it can be dragged into place, with a hint
    -- in the title while it's empty. Locked, Hide When Empty can hide it.
    local isEmpty = #trackables == 0
    self._trackerEmpty = isEmpty
    local title = self.trackerFrame.title
    if title then
        title:SetText((isEmpty and not db.locked) and "Tracker Plus (Empty - Drag to Move)" or "Tracker Plus")
    end
    self:SetTrackerVisible(not (self:IsHideWhenEmptyActive() and isEmpty))
end

-- Hide When Empty applies only while locked, and never while auto-track is on: in a
-- zone with nothing nearby the tracker would vanish, taking the auto-track button
-- with it. The saved setting is left alone, so it comes back when auto-track is off.
function addon:IsHideWhenEmptyActive()
    local db = self.db
    return db.locked and db.fadeWhenEmpty and not db.autoTrackNearby
end

-- Combat-safe refresh: update top-level frame visibility/size and layout only.
function addon:UpdateCombatFrameVisibility()
    if not self.trackerFrame then return end

    local scenarioYOffset = 0
    local ok, result = pcall(self.RenderScenarioSection, self)
    if ok then
        scenarioYOffset = tonumber(result) or 0
    end
    self:FinishPinnedSection(self.scenarioFrame, scenarioYOffset, 1)

    self:UpdateLayoutAnchors()
    self:UpdateAutoFitHeight()
    self:UpdateScrollShadows()
end

-- Combat-safe objective refresh: collect fresh data and write it into the rows that
-- are already drawn (see RefreshTrackableTextInPlace in RenderItem.lua). Rows are
-- never added, removed, reordered or resized here; the full render that runs once
-- combat ends (pendingUpdate) handles that, and it repaints because collecting here
-- bumps _dataVersion past lastRenderedDataVersion.
function addon:RefreshObjectivesInCombat()
    if not self.trackerFrame or not self.trackerFrame:IsShown() then return end

    local ok, err = pcall(function()
        local trackables = self:CollectTrackables()
        local dataVersion = self._dataVersion or 0
        if dataVersion == self._combatRefreshVersion then return end
        self._combatRefreshVersion = dataVersion

        local byKey = {}
        for _, item in ipairs(trackables) do
            byKey[tostring(item.type) .. ":" .. tostring(item.id)] = item
        end

        self:ForEachActiveButton(function(button)
            local old = button._scriptMode == "trackable" and button.trackableData
            if not old then return end
            local item = byKey[tostring(old.type) .. ":" .. tostring(old.id)]
            if item and item ~= old then
                self:RefreshTrackableTextInPlace(button, item)
            end
        end)
    end)

    if not ok then
        self:LogAt("error", "Combat objective refresh failed: %s", tostring(err))
    end
end

-- Collect all trackables (quests, achievements, etc.)
function addon:CollectTrackables()
    local full = dirtySections.full
    local trackables = {}
    local db = self.db
    -- A full refresh always repaints (settings changes rely on it). A section refresh
    -- that was empty and is still empty changed nothing; bag/currency/item-info
    -- events re-collect professions constantly, usually with no recipe tracked.
    local changed = full or false

    for _, bucket in ipairs(BUCKETS) do
        if full or dirtySections[bucket.name] then
            local items = bucket.items
            local hadItems = #items > 0
            wipe(items)
            if not bucket.enabled or bucket.enabled(db) then
                self[bucket.collector](self, items)
            end
            if hadItems or #items > 0 then
                changed = true
            end
        end
        AppendBucket(trackables, bucket.items)
    end

    -- Sort trackables
    self:SortTrackables(trackables)

    if changed then
        self._dataVersion = (self._dataVersion or 0) + 1
    end

    -- Done applying this dirty batch
    wipe(dirtySections)

    return trackables
end

-- Set tracker visibility
function addon:SetTrackerVisible(visible)
    local trackerFrame = self.trackerFrame
    if not trackerFrame then return end

    -- While Edit Mode is open and we're mirroring the game's tracker, stay
    -- hidden regardless of what the regular update loop asks for.
    visible = (visible and not self._hideForEditMode) and true or false
    if trackerFrame:IsShown() == visible then return end

    -- The secure quest item buttons make the tracker protected while it holds any,
    -- so in combat it can't be shown or hidden; the update after combat applies it.
    if self:IsCombatLocked(trackerFrame) then
        pendingUpdate = true
        return
    end
    trackerFrame:SetShown(visible)
end

-- Applies db.enabled: TrackerPlus or the game's own tracker, never both.
function addon:ApplyEnabledState()
    if not self.db.enabled then
        self:SetTrackerVisible(false)
    end
    self:UpdateDefaultTrackerVisibility()
    -- In a battleground or arena, the game's tracker gets its modules back while
    -- TrackerPlus is off, and loses them again when it's turned back on.
    self:UpdateBattlegroundMode()
    -- While disabled, UpdateTracker hands back what it borrowed from the game's
    -- tracker; once re-enabled, it repaints everything and shows the tracker again.
    self:RefreshDisplay()
end

-- True when TrackerPlus is on and not hidden. It may still not be on screen (empty,
-- in an instance, in combat with Hide in Combat): UpdateTracker decides that.
function addon:IsTrackerShown()
    return self.db.enabled and not self.db.hidden
end

-- Why a shown tracker (IsTrackerShown) is off screen right now, finishing "Hidden
-- while ..." in the launcher tooltip, or nil when nothing is holding it back. Keep
-- in step with the checks in UpdateTracker, SetTrackerVisible and PLAYER_REGEN_DISABLED.
function addon:GetAutoHideReason()
    local db = self.db
    if self._hideForEditMode then
        return "Edit Mode is open"
    elseif db.hideInInstance and IsInInstance() then
        return "in instances"
    elseif db.hideInCombat and InCombatLockdown() then
        return "in combat"
    elseif self:IsHideWhenEmptyActive() and self._trackerEmpty then
        return "nothing is tracked"
    end
end

-- Shows or hides the tracker (the launcher button, /tp show and /tp hide). Unlike
-- /tp toggle, hiding leaves the game's own tracker suppressed. Showing while
-- TrackerPlus is turned off turns it back on, since that's the only way to see it.
function addon:SetTrackerShown(shown)
    if not self.trackerFrame then return end

    self:SetSetting("hidden", not shown)
    if shown and not self.db.enabled then
        self:SetSetting("enabled", true)
        self:ApplyEnabledState()
    elseif shown then
        self:RefreshDisplay()
    else
        self:SetTrackerVisible(false)
    end

    -- Combat holds back showing (UpdateTracker only repaints once it ends), and hiding
    -- too while the tracker holds secure quest item buttons.
    if InCombatLockdown() and (shown or self:IsCombatLocked(self.trackerFrame)) then
        Print(shown and "Tracker will show after combat." or "Tracker will hide after combat.")
    end
end

function addon:ToggleTrackerShown()
    self:SetTrackerShown(not self:IsTrackerShown())
end

-- Slash commands
function addon:RegisterSlashCommands()
    SLASH_TRACKERPLUS1 = "/trackerplus"
    SLASH_TRACKERPLUS2 = "/tp"

    SlashCmdList["TRACKERPLUS"] = function(msg)
        msg = msg:lower():trim()

        if msg == "" or msg == "config" or msg == "settings" or msg == "options" then
            addon.OpenSettings()
        elseif msg == "toggle" then
            addon:SetSetting("enabled", not addon.db.enabled)
            addon:ApplyEnabledState()
            Print(addon.db.enabled and "Enabled" or "Disabled")
        elseif msg == "show" or msg == "hide" then
            addon:SetTrackerShown(msg == "show")
        elseif msg == "lock" then
            addon:SetSetting("locked", true)
            addon:UpdateTrackerLock()
            Print("Tracker locked")
        elseif msg == "unlock" then
            addon:SetSetting("locked", false)
            addon:UpdateTrackerLock()
            Print("Tracker unlocked")
        elseif msg == "reset" then
            -- The same confirmation as the Settings button. Accepting reloads the UI,
            -- the only way every frame, watcher and setting widget picks up the defaults.
            StaticPopup_Show("TRACKERPLUS_RESET_CONFIRM")
        elseif msg == "nameplates" or msg:find("^nameplates ") then
            addon.Nameplates:HandleCommand(msg:sub(#"nameplates" + 2))
        else
            Print("Commands:")
            Print("  /tp - Open settings")
            Print("  /tp toggle - Toggle tracker on/off")
            Print("  /tp show/hide - Show or hide the tracker")
            Print("  /tp lock/unlock - Lock/unlock frame position")
            Print("  /tp reset - Reset all settings")
            Print("  /tp nameplates - Nameplate highlight options (/tp nameplates help)")
        end
    end
end

-- Bootstrap
-- RegisterEvents (run from Initialize) replaces this OnEvent script with addon:OnEvent.
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    -- Initialize with a slight delay to ensure other things are ready
    C_Timer.After(1, function()
         addon:Initialize()
    end)
end)
