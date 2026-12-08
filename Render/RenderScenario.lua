local addonName, addon = ...

-- Localize hot-path globals
local ipairs, pcall, tostring = ipairs, pcall, tostring
local format = string.format
local max = math.max
local hooksecurefunc = hooksecurefunc

-- Canonical borrow anchor: one point only, pinned to scenarioFrame TOPRIGHT (0, 0).
-- Repair only when dirty to minimize churn, but strip immediately if Blizzard injects
-- extra points or wrong offsets.
local function NormalizeScenarioBorrowAnchor(scenarioFrame, borrowedFrame)
    -- Runs in combat too (render ticks and the anchor guards below). The game's
    -- scenario tracker can hold protected frames, and then can't be re-anchored
    -- until combat ends; the next render after that repairs it. (The pcall around
    -- this doesn't help: a blocked call is reported, not raised as an error.)
    if addon:IsCombatLocked(borrowedFrame) then
        return
    end

    local parent = borrowedFrame:GetParent()
    local numPoints = borrowedFrame:GetNumPoints()
    local point, relativeTo, relativePoint, xOfs, yOfs = borrowedFrame:GetPoint(1)
    local isDirty =
        parent ~= scenarioFrame
        or numPoints ~= 1
        or point ~= "TOPRIGHT"
        or relativeTo ~= scenarioFrame
        or relativePoint ~= "TOPRIGHT"
        or tonumber(xOfs or 0) ~= 0
        or tonumber(yOfs or 0) ~= 0

    if not isDirty then
        return
    end

    addon:LogAt("trace", "[SCN-ANCHOR-FIX] normalize parent=%s points=%d p=%s rp=%s x=%.1f y=%.1f",
        tostring(parent), numPoints, tostring(point), tostring(relativePoint), tonumber(xOfs or 0), tonumber(yOfs or 0))

    borrowedFrame:ClearAllPoints()
    borrowedFrame:SetPoint("TOPRIGHT", scenarioFrame, "TOPRIGHT", 0, 0)
end

local function EnsureScenarioBorrowAnchor(owner, borrowedFrame)
    pcall(NormalizeScenarioBorrowAnchor, owner.scenarioFrame, borrowedFrame)
end

-- Assert visibility: Blizzard's own stage-complete/criteria fade animations can
-- leave the borrowed frame's alpha at 0, which would otherwise make this section
-- report a valid height while rendering nothing.
--
-- Only written when actually wrong. Every write to a Blizzard frame spreads
-- TrackerPlus taint into it, which later surfaces as errors inside Blizzard's own
-- tracker update (e.g. protected aura lookups in the scenario module), so don't
-- re-assert this on every render tick.
local function SetOpaque(frame)
    if frame:GetAlpha() ~= 1 then
        frame:SetAlpha(1)
    end
end

local function SetIgnoringParentAlpha(frame)
    if frame.SetIgnoreParentAlpha
        and not (frame.IsIgnoringParentAlpha and frame:IsIgnoringParentAlpha()) then
        frame:SetIgnoreParentAlpha(true)
    end
end

local function EnsureVisible(frame)
    pcall(SetOpaque, frame)
    pcall(SetIgnoringParentAlpha, frame)
end

local function InstallScenarioAnchorGuards(owner, borrowedFrame)
    if borrowedFrame._trackerPlusAnchorGuardsInstalled then
        return
    end

    borrowedFrame._trackerPlusAnchorGuardsInstalled = true

    local function shouldGuard(frame)
        return frame
            and frame == owner._activeScenarioBorrowedTracker
            and frame:GetParent() == owner.scenarioFrame
            and frame._trackerPlusAnchorLockEnabled
    end

    local function normalizeFromGuard(frame)
        if not shouldGuard(frame) then
            return
        end
        if frame._trackerPlusGuardApplying then
            return
        end

        frame._trackerPlusGuardApplying = true
        EnsureScenarioBorrowAnchor(owner, frame)
        frame._trackerPlusGuardApplying = nil
    end

    hooksecurefunc(borrowedFrame, "SetPoint", normalizeFromGuard)
    hooksecurefunc(borrowedFrame, "ClearAllPoints", normalizeFromGuard)
    -- SetAllPoints is a distinct Frame API from SetPoint/ClearAllPoints and was
    -- previously unguarded, so Blizzard layout code using it could drift the anchor
    -- undetected until the next periodic render.
    hooksecurefunc(borrowedFrame, "SetAllPoints", normalizeFromGuard)
end

local function InstallScenarioSizeObservers(owner, trackerFrame, contentsFrame)
    local function install(frame)
        if not frame or frame._trackerPlusScenarioSizeObserverInstalled then
            return
        end

        frame._trackerPlusScenarioSizeObserverInstalled = true

        local function notifyIfChanged(observedFrame)
            if not observedFrame then
                return
            end

            local activeTracker = owner._activeScenarioBorrowedTracker
            if not activeTracker or (observedFrame ~= activeTracker and observedFrame:GetParent() ~= activeTracker) then
                return
            end

            local height = observedFrame:GetHeight() or 0
            local shown = observedFrame:IsShown()
            if observedFrame._trackerPlusObservedHeight == height and observedFrame._trackerPlusObservedShown == shown then
                return
            end

            observedFrame._trackerPlusObservedHeight = height
            observedFrame._trackerPlusObservedShown = shown

            owner._lastScenarioBorrowHeight = nil
            owner._layoutDirty = true
            owner._nextScenarioRefreshAt = 0
            owner:RequestUpdate("scenarios")
        end

        frame:HookScript("OnSizeChanged", notifyIfChanged)
        frame:HookScript("OnShow", notifyIfChanged)
        frame:HookScript("OnHide", notifyIfChanged)
    end

    install(trackerFrame)
    install(contentsFrame)
end

-- Trace-log description of a frame's anchor and geometry.
local function DescribeAnchor(frame)
    local point, relativeTo, relativePoint, xOfs, yOfs = frame:GetPoint(1)
    local relName = relativeTo and (relativeTo.GetName and relativeTo:GetName() or tostring(relativeTo)) or "nil"
    local frameName = frame:GetName() or "<unnamed>"
    local top = frame:GetTop() or 0
    local bottom = frame:GetBottom() or 0
    local height = frame:GetHeight() or 0
    local shown = frame:IsShown()
    local parent = frame:GetParent()
    local parentName = parent and (parent.GetName and parent:GetName() or tostring(parent)) or "nil"
    local numPoints = frame:GetNumPoints()

    return format(
        "%s parent=%s p=%s rel=%s rp=%s x=%.1f y=%.1f top=%.1f bottom=%.1f h=%.1f shown=%s pts=%d",
        tostring(frameName),
        tostring(parentName),
        tostring(point),
        tostring(relName),
        tostring(relativePoint),
        tonumber(xOfs or 0),
        tonumber(yOfs or 0),
        tonumber(top or 0),
        tonumber(bottom or 0),
        tonumber(height or 0),
        tostring(shown),
        tonumber(numPoints or 0)
    )
end

-- Hands the borrowed scenario tracker back to the game's own tracker.
-- addon:RestoreAllHijackedFrames (Core.lua) is the real restore implementation; it
-- walks the same candidate tracker names and restores anything carrying the
-- _trackerPlusOriginal* fields RenderScenarioSection sets.
function addon:ReleaseScenarioTracker()
    local borrowed = self._activeScenarioBorrowedTracker
    if borrowed then
        borrowed._trackerPlusAnchorLockEnabled = nil
    end
    self:RestoreAllHijackedFrames()
    self._activeScenarioBorrowedTracker = nil
end

-------------------------------------------------------------------------------
-- RenderScenarioSection — borrows the Blizzard scenario/delve/dungeon tracker frame
-- Returns: scenarioYOffset (total height consumed by scenario section)
--
-- NOTE: a "manual mirror rendering" fallback used to live here for when Blizzard-frame
-- detection below fails to find a shown tracker. It was removed because it was
-- permanently dead code: its only trigger, hasManualScenarioData, requires a scenario
-- trackable without isDummy=true, and ActivityCollectors.lua's CollectScenarioObjectives unconditionally
-- sets isDummy=true on the single item it ever produces. If Blizzard-frame detection is
-- ever observed to genuinely miss an active scenario in practice, a real fallback would
-- need CollectScenarioObjectives to emit real (non-dummy) data from
-- C_Scenario.GetStepInfo/criteria APIs, and a render branch rebuilt to consume it.
-------------------------------------------------------------------------------
function addon:RenderScenarioSection()
    local scenarioTracker = nil
    local scenarioTrackerName = nil
    -- This runs on every render (and every combat refresh), so trace diagnostics
    -- only build their arguments when they will actually be logged.
    local trace = self:ShouldLog("trace")

    -- C_Scenario.IsInScenario isn't present on every client this .toc targets, and
    -- gating solely on it meant the whole section silently never rendered there.
    -- addon:IsAnyScenarioTrackerActive() already falls back to inspecting the live
    -- tracker frames, which is the same evidence the borrow below relies on.
    local inScenario = (C_Scenario and C_Scenario.IsInScenario and C_Scenario.IsInScenario()) or false
    if not inScenario then
        inScenario = self:IsAnyScenarioTrackerActive()
    end

    -- Detect active Blizzard scenario tracker (Delves, Scenarios, Dungeons). With the
    -- Scenarios setting off nothing is borrowed, and anything borrowed is handed back
    -- below, exactly as when no scenario is running. Likewise in battlegrounds and
    -- arenas, where the game's tracker is left alone (Battleground mode, Core.lua).
    local borrowScenarios = self.db.showScenarios and not self.inPvP
    for _, name in ipairs(borrowScenarios and addon.SCENARIO_TRACKER_NAMES or {}) do
        local tracker = _G[name]
        local contents = tracker and tracker.ContentsFrame
        if contents then
            local trackerShown = tracker:IsShown()
            local contentsShown = contents:IsShown()

            if trace then
                self:LogAt("trace", "[SCN-BORROW] candidate=%s shown=%s cShown=%s alpha=%.2f cAlpha=%.2f h=%.1f cH=%.1f cChildren=%d",
                    name, tostring(trackerShown), tostring(contentsShown), tracker:GetAlpha(), contents:GetAlpha(),
                    tracker:GetHeight() or 0, contents:GetHeight() or 0, contents:GetNumChildren())
            end

            if trackerShown and contentsShown then
                scenarioTracker = tracker
                scenarioTrackerName = name
                break
            end
        end
    end

    if trace then
        self:LogAt("trace", "[SCN-BORROW] selected=%s inScenario=%s scenarioCount=%d",
            tostring(scenarioTrackerName), tostring(inScenario), self.currentScenarios and #self.currentScenarios or 0)
    end

    local scenarioYOffset = 0

    ---------------------------------------------------------------------------
    -- Scenario frame borrowing (borrow full tracker frame for stable lifetime)
    ---------------------------------------------------------------------------
    if scenarioTracker and inScenario then
        local contents = scenarioTracker.ContentsFrame
        local borrowedFrame = scenarioTracker
        local trackerChanged = self._activeScenarioBorrowedTracker ~= borrowedFrame

        if trace then
            self:LogAt("trace", "[SCN-BORROW] borrowing full tracker=%s trackerShown=%s trackerH=%.1f contentsShown=%s contentsH=%.1f",
                scenarioTrackerName, tostring(scenarioTracker:IsShown()), scenarioTracker:GetHeight() or 0,
                tostring(contents:IsShown()), contents:GetHeight() or 0)
        end

        -- Borrow full tracker frame so its internal subtree remains coherent.
        do
            -- Hand back the one borrowed before; this one is borrowed below.
            if trackerChanged and self._activeScenarioBorrowedTracker then
                self:ReleaseScenarioTracker()
            end

            -- Store original parent for later restoration
            if not InCombatLockdown() and not borrowedFrame._trackerPlusOriginalParent then
                borrowedFrame._trackerPlusOriginalParent = borrowedFrame:GetParent()
                borrowedFrame._trackerPlusOriginalPoint1,
                borrowedFrame._trackerPlusOriginalRelTo,
                borrowedFrame._trackerPlusOriginalPoint2,
                borrowedFrame._trackerPlusOriginalX,
                borrowedFrame._trackerPlusOriginalY = borrowedFrame:GetPoint(1)

                if trace then
                    self:LogAt("trace", "[SCN-BORROW] stored original parent, reparenting %s to scenarioFrame",
                        borrowedFrame:GetName() or "<unnamed>")
                end
            end

            -- Reparent/anchor only when needed to avoid visible popping from
            -- repeated mutation each render tick.
            if not InCombatLockdown() and borrowedFrame:GetParent() ~= self.scenarioFrame then
                borrowedFrame:SetParent(self.scenarioFrame)
            end

            InstallScenarioAnchorGuards(self, borrowedFrame)
            borrowedFrame._trackerPlusAnchorLockEnabled = true
            InstallScenarioSizeObservers(self, borrowedFrame, contents)

            -- Keep anchor stable without forcing a full re-anchor every frame.
            EnsureScenarioBorrowAnchor(self, borrowedFrame)

            -- See EnsureVisible above.
            EnsureVisible(borrowedFrame)
            EnsureVisible(contents)

            self._activeScenarioBorrowedTracker = borrowedFrame

            -- Use the larger of tracker/contents heights so the slot doesn't collapse.
            local trackerHeight = borrowedFrame:GetHeight() or 0
            local contentsHeight = contents:GetHeight() or 0
            local widgetHeight = max(trackerHeight, contentsHeight)
            if widgetHeight > 20 then
                self._lastScenarioBorrowHeight = widgetHeight
            else
                widgetHeight = self._lastScenarioBorrowHeight or widgetHeight
            end
            if widgetHeight < 40 then widgetHeight = 40 end
            scenarioYOffset = widgetHeight + 5

            if trace then
                self:LogAt("trace", "[SCN-BORROW] active frame=%s trackerChanged=%s trackerH=%.1f contentsH=%.1f yOffset=%.1f",
                    borrowedFrame:GetName() or "<unnamed>",
                    tostring(trackerChanged), trackerHeight, contentsHeight, scenarioYOffset)
                self:LogAt("trace", "[SCN-ANCHOR] scenario=%s", DescribeAnchor(self.scenarioFrame))
                self:LogAt("trace", "[SCN-ANCHOR] tracker=%s", DescribeAnchor(borrowedFrame))
                self:LogAt("trace", "[SCN-ANCHOR] contents=%s", DescribeAnchor(contents))
            end
        end
    end

    if (not scenarioTracker or not inScenario) and self._activeScenarioBorrowedTracker then
        self:ReleaseScenarioTracker()
    end

    if not scenarioTracker and trace then
        self:LogAt("trace", "[SCN-BORROW] no-active-tracker")
    end

    -- Re-assert suppression of the default tracker, except while the game's Edit
    -- Mode is open: the player needs it visible and draggable there, and this runs
    -- every render tick so it would otherwise fight Edit Mode continuously. Like
    -- EnsureVisible, only written when actually wrong, to keep taint off the frame.
    if (not scenarioTracker or not inScenario) and ObjectiveTrackerFrame and self.db.enabled
        and not self._editModeActive and not InCombatLockdown() then
        if ObjectiveTrackerFrame:GetAlpha() ~= 0 then
            ObjectiveTrackerFrame:SetAlpha(0)
        end
        if ObjectiveTrackerFrame:IsMouseEnabled() then
            ObjectiveTrackerFrame:EnableMouse(false)
        end
    end

    return scenarioYOffset
end
