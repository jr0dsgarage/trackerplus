---@diagnostic disable: undefined-global
local _, addon = ...

-- The tracker's title bar: title, FollowTheArrow/lock/settings buttons and minimize/maximize.

------------------------------------------------------------------------------
-- FollowTheArrow availability
--
-- The header's arrow toggle only makes sense when that addon is actually there,
-- so it stays hidden otherwise rather than offering a control that does nothing.
------------------------------------------------------------------------------

local FTA_ADDON_NAME = "FollowTheArrow"

function addon:IsFollowTheArrowAvailable()
    -- Deliberately keyed on "loaded" rather than merely installed: a disabled
    -- addon shouldn't get a toggle either.
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if isLoaded then
        local ok, loaded = pcall(isLoaded, FTA_ADDON_NAME)
        if ok and loaded then
            return true
        end
    end

    -- Fallback in case it ships under a different folder name: the globals
    -- FollowTheArrow exposes once it has loaded.
    return (FollowTheArrowAPI ~= nil) or (FTACharDB ~= nil)
end

function addon:UpdateFTAToggleVisibility()
    local btn = self.trackerFrame.ftaToggleBtn
    if self.db.minimized or not self:IsFollowTheArrowAvailable() then
        btn:Hide()
        return
    end

    btn:Show()
    btn.UpdateColor()
end

local function HideTooltip()
    addon:HideSharedTooltip()
end

-- A 16x16 header button anchored `offsetX` from the header's right edge.
-- tooltipText(button) returns the tooltip title, plus an optional body line.
local function CreateChromeButton(trackerFrame, offsetX, tooltipText)
    local btn = CreateFrame("Button", nil, trackerFrame)
    btn:SetSize(16, 16)
    btn:SetPoint("RIGHT", trackerFrame.headerBg, "RIGHT", offsetX, 0)
    btn:SetScript("OnEnter", function(self)
        local title, body = tooltipText(self)
        local tooltip = addon:AcquireTooltip(self, "ANCHOR_RIGHT")
        tooltip:SetText(title)
        if body then
            tooltip:AddLine(body, 1, 1, 1, true)
        end
        tooltip:Show()
    end)
    btn:SetScript("OnLeave", HideTooltip)
    return btn
end

-- Re-shows the tooltip after a click changed what it says.
local function RefreshTooltip(btn)
    if btn:IsMouseOver() then
        btn:GetScript("OnEnter")(btn)
    end
end

-- Builds the header chrome on the tracker frame. Called once from CreateTrackerFrame.
function addon:CreateTrackerHeader(trackerFrame)
    -- Main Header Background (Behind Title/Settings)
    trackerFrame.headerBg = trackerFrame:CreateTexture(nil, "BACKGROUND")
    trackerFrame.headerBg:SetPoint("TOPLEFT", 0, -addon.HEADER_TOP_INSET)
    trackerFrame.headerBg:SetPoint("TOPRIGHT", 0, -addon.HEADER_TOP_INSET)
    trackerFrame.headerBg:SetHeight(addon.HEADER_BG_H)

    -- Title Header (Left aligned)
    trackerFrame.title = trackerFrame:CreateFontString(nil, "OVERLAY")
    trackerFrame.title:SetPoint("LEFT", trackerFrame.headerBg, "LEFT", 8, 0)
    trackerFrame.title:SetFont(self.db.headerFontFace, self.db.headerFontSize, self.db.headerFontOutline)
    trackerFrame.title:SetTextColor(
        self.db.headerColor.r,
        self.db.headerColor.g,
        self.db.headerColor.b,
        self.db.headerColor.a
    )
    trackerFrame.title:SetText("Tracker Plus")

    -- Chrome buttons, right to left from the minimize button: settings (-34),
    -- lock (-54), auto-minimize (-74), auto-track (-94), track completed quests (-114),
    -- Follow the Arrow (-134). Follow the Arrow is leftmost, so hiding it leaves no gap.

    -- FTA Toggle Button (arrow icon). Gold when enabled, grey when disabled.
    local ftaBtn = CreateChromeButton(trackerFrame, -134, function()
        return addon.db.includeFTAQuests and "Disable Follow the Arrow" or "Enable Follow the Arrow"
    end)
    trackerFrame.ftaToggleBtn = ftaBtn
    local ftaArrowTex = ftaBtn:CreateTexture(nil, "ARTWORK")
    ftaArrowTex:SetAllPoints()
    ftaArrowTex:SetTexture("Interface\\Minimap\\MinimapArrow")
    ftaBtn.UpdateColor = function()
        if addon.db.includeFTAQuests then
            ftaArrowTex:SetVertexColor(1, 0.82, 0, 1)
        else
            ftaArrowTex:SetVertexColor(0.5, 0.5, 0.5, 1)
        end
    end
    -- Hidden unless FollowTheArrow is actually loaded.
    self:UpdateFTAToggleVisibility()
    ftaBtn:SetScript("OnClick", function()
        addon.db.includeFTAQuests = not addon.db.includeFTAQuests
        ftaBtn.UpdateColor()
        addon:RequestUpdate()
    end)

    -- Track Completed Quests Toggle Button: the check mark the game's own tracker puts
    -- next to a finished objective. Full color when on, greyed out when off.
    local completedBtn = CreateChromeButton(trackerFrame, -114, function()
        return addon.db.trackCompletedQuests and "Track Completed Quests: On" or "Track Completed Quests: Off",
            "Tracks every quest that's ready to turn in, and lists them under Ready to Turn In. Ones you tracked yourself stay in Quests too, and with auto-track on, so do ones in your zone or nearby; ones tracked only by this or by auto fill are listed only there. With auto-track's auto fill on, completed quests get the tracking slots first and your closest other quests fill the rest. Turning it off untracks only the quests it added."
    end)
    trackerFrame.completedBtn = completedBtn
    local completedTex = completedBtn:CreateTexture(nil, "ARTWORK")
    completedTex:SetAllPoints()
    local CHECK_ATLAS = "ui-questtracker-tracker-check"
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(CHECK_ATLAS) then
        completedTex:SetAtlas(CHECK_ATLAS, false)
    else
        completedTex:SetTexture("Interface\\Buttons\\UI-CheckBox-Check") -- clients without the atlas
    end
    completedBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    completedBtn.UpdateColor = function()
        if addon.db.trackCompletedQuests then
            completedTex:SetDesaturated(false)
            completedTex:SetVertexColor(1, 1, 1, 1)
        else
            completedTex:SetDesaturated(true)
            completedTex:SetVertexColor(0.5, 0.5, 0.5, 1)
        end
    end
    completedBtn.UpdateColor()
    completedBtn:SetScript("OnClick", function(self)
        addon:SetTrackCompleted(not addon.db.trackCompletedQuests)
        RefreshTooltip(self)
    end)

    -- Auto-track Toggle Button (crosshair). Full color when on, greyed out when off.
    local autoTrackBtn = CreateChromeButton(trackerFrame, -94, function()
        return addon.db.autoTrackNearby and "Auto-track Nearby Quests: On" or "Auto-track Nearby Quests: Off",
            "Tracks the quests whose map pins are in your current zone, and any quest area you're standing in. Turning it off untracks only the quests it added; quests you tracked yourself stay."
    end)
    trackerFrame.autoTrackBtn = autoTrackBtn
    local autoTrackTex = autoTrackBtn:CreateTexture(nil, "ARTWORK")
    autoTrackTex:SetAllPoints()
    autoTrackTex:SetTexture("Interface\\Cursor\\Crosshairs")
    autoTrackBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    autoTrackBtn.UpdateColor = function()
        if addon.db.autoTrackNearby then
            autoTrackTex:SetDesaturated(false)
            autoTrackTex:SetVertexColor(1, 1, 1, 1)
        else
            autoTrackTex:SetDesaturated(true)
            autoTrackTex:SetVertexColor(0.5, 0.5, 0.5, 1)
        end
    end
    autoTrackBtn.UpdateColor()
    autoTrackBtn:SetScript("OnClick", function(self)
        addon:SetAutoTrack(not addon.db.autoTrackNearby)
        RefreshTooltip(self)
    end)

    -- Auto-minimize Toggle Button ("A"). Gold when on, grey when off -- including
    -- when a manual header toggle switched it off.
    local autoMinBtn = CreateChromeButton(trackerFrame, -74, function()
        return addon.db.autoMinimizeHeaders and "Auto-minimize Zones: On" or "Auto-minimize Zones: Off",
            "Keeps only your current zone and any quest area you're standing in expanded. Toggling a zone header by hand turns this off."
    end)
    trackerFrame.autoMinBtn = autoMinBtn
    local autoMinText = autoMinBtn:CreateFontString(nil, "ARTWORK")
    autoMinText:SetPoint("CENTER", 0, 0)
    autoMinText:SetFont(self.db.headerFontFace, 14, "OUTLINE")
    autoMinText:SetText("A")
    autoMinBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    autoMinBtn.UpdateColor = function()
        if addon.db.autoMinimizeHeaders then
            autoMinText:SetTextColor(1, 0.82, 0, 1)
        else
            autoMinText:SetTextColor(0.5, 0.5, 0.5, 1)
        end
    end
    autoMinBtn.UpdateColor()
    autoMinBtn:SetScript("OnClick", function(self)
        addon:SetAutoMinimize(not addon.db.autoMinimizeHeaders)
        RefreshTooltip(self)
    end)

    -- Lock Toggle Button (padlock icon). Its tint is applied by UpdateTrackerLock
    -- so it also follows /tp lock, /tp unlock and the Lock Panel checkbox.
    local lockBtn = CreateChromeButton(trackerFrame, -54, function()
        return addon.db.locked and "Unlock Panel" or "Lock Panel"
    end)
    trackerFrame.lockBtn = lockBtn
    local lockTex = lockBtn:CreateTexture(nil, "ARTWORK")
    lockTex:SetAllPoints()
    lockTex:SetTexture("Interface\\PetBattles\\PetBattle-LockIcon")
    lockBtn._lockTex = lockTex
    lockBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    lockBtn:SetScript("OnClick", function(self)
        addon:SetSetting("locked", not addon.db.locked)
        addon:UpdateTrackerLock()
        RefreshTooltip(self)
    end)

    -- Settings Button (Gear icon)
    local settingsBtn = CreateChromeButton(trackerFrame, -34, function()
        return "Open Settings"
    end)
    trackerFrame.settingsBtn = settingsBtn
    settingsBtn:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
    settingsBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    settingsBtn:SetScript("OnClick", function()
        addon.OpenSettings()
    end)

    -- Minimize/Maximize Button. Minimized, it's all that's left of the tracker (see
    -- "Minimized tracker" in TrackerFrame.lua). Its art and anchor are set by
    -- UpdateMinMaxChrome, below.
    trackerFrame.minMaxBtn = CreateFrame("Button", nil, trackerFrame)
    trackerFrame.minMaxBtn:SetSize(addon.MIN_MAX_BUTTON_SIZE, addon.MIN_MAX_BUTTON_SIZE)
    trackerFrame.minMaxBtn:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight")

    -- Keep the header chrome above everything the tracker renders. Pooled rows and
    -- their children climb well past the default child level -- the Active Quest
    -- row's quest-item icon is raised 25px up into this header strip at row level
    -- +10 and escapes its row via SetClipsChildren(false) -- which left it sitting
    -- on top of the gear and swallowing its clicks.
    local chromeLevel = trackerFrame:GetFrameLevel() + 50
    trackerFrame.ftaToggleBtn:SetFrameLevel(chromeLevel)
    trackerFrame.completedBtn:SetFrameLevel(chromeLevel)
    trackerFrame.autoMinBtn:SetFrameLevel(chromeLevel)
    trackerFrame.autoTrackBtn:SetFrameLevel(chromeLevel)
    trackerFrame.lockBtn:SetFrameLevel(chromeLevel)
    trackerFrame.settingsBtn:SetFrameLevel(chromeLevel)
    trackerFrame.minMaxBtn:SetFrameLevel(chromeLevel)

    trackerFrame.minMaxBtn:SetScript("OnClick", function()
        -- Minimizing resizes the tracker and hides its sections, which combat blocks
        -- while it's protected (see IsCombatLocked in Core.lua).
        if addon:IsCombatLocked(trackerFrame) then
            addon:NotifyCombatBlocked()
            return
        end
        addon:SetMinimized(not addon.db.minimized)
    end)

    -- Match the saved state. RestorePosition has already sized and placed the frame
    -- for it, minimized or not.
    self:UpdateMinMaxChrome()
end

-- Shows the tracker's chrome for db.minimized: minimized, nothing but the maximize
-- button, centred in the box; otherwise everything, with the button back in the title
-- bar. The frame's own size and position are SetMinimized's (TrackerFrame.lua).
function addon:UpdateMinMaxChrome()
    local trackerFrame = self.trackerFrame
    local btn = trackerFrame.minMaxBtn
    local minimized = self.db.minimized

    local atlas = minimized and "UI-QuestTrackerButton-Secondary-Expand" or "UI-QuestTrackerButton-Secondary-Collapse"
    btn:SetNormalAtlas(atlas)
    btn:SetPushedAtlas(atlas)
    btn:ClearAllPoints()

    if minimized then
        trackerFrame.settingsBtn:Hide()
        trackerFrame.lockBtn:Hide()
        trackerFrame.autoMinBtn:Hide()
        trackerFrame.autoTrackBtn:Hide()
        trackerFrame.completedBtn:Hide()
        trackerFrame.ftaToggleBtn:Hide()
        trackerFrame.title:Hide()
        trackerFrame.headerBg:Hide()
        trackerFrame.bg:Hide()
        if trackerFrame.border then trackerFrame.border:Hide() end
        trackerFrame.resizeBR:Hide()
        trackerFrame.resizeBL:Hide()
        self.scrollFrame:Hide()
        self.scrollShadowTop:Hide()
        self.scrollShadowBottom:Hide()
        self.scenarioFrame:Hide()
        self.activeQuestFrame:Hide()
        self.ftaFrame:Hide()
        self.campaignFrame:Hide()
        self.completedQuestFrame:Hide()
        self.bonusFrame:Hide()
        self.worldQuestFrame:Hide()
        self.questTimerFrame:Hide()

        btn:SetPoint("CENTER", trackerFrame, "CENTER", 0, 0)
        return
    end

    trackerFrame.settingsBtn:Show()
    trackerFrame.lockBtn:Show()
    trackerFrame.autoMinBtn:Show()
    trackerFrame.autoTrackBtn:Show()
    trackerFrame.completedBtn:Show()
    -- Stays hidden when FollowTheArrow isn't loaded.
    self:UpdateFTAToggleVisibility()
    trackerFrame.title:Show()
    trackerFrame.headerBg:Show()
    trackerFrame.bg:Show()
    if trackerFrame.border then trackerFrame.border:Show() end
    self.scrollFrame:Show()
    self.scrollShadowTop:Show()
    self.scrollShadowBottom:Show()
    -- Sections come back with their last content straight away; the repaint
    -- SetMinimized requests then brings each up to date.
    self.scenarioFrame:Show()
    if self.activeQuestFrame:GetHeight() > 1 then self.activeQuestFrame:Show() end
    if self.ftaFrame:GetHeight() > 1 then self.ftaFrame:Show() end
    if self.campaignFrame:GetHeight() > 1 then self.campaignFrame:Show() end
    if self.completedQuestFrame:GetHeight() > 1 then self.completedQuestFrame:Show() end
    if self.bonusFrame:GetNumChildren() > 0 then self.bonusFrame:Show() end
    if self.worldQuestFrame:GetNumChildren() > 0 then self.worldQuestFrame:Show() end

    -- Always right-aligned, in the same chrome row as the settings, lock,
    -- auto-minimize, auto-track, track completed quests and Follow the Arrow
    -- buttons (anchored RIGHT at -34 to -134, 20 apart). Not
    -- db.headerIconPosition: that places the expand/collapse icons
    -- on headers inside the list, not the tracker window's own chrome.
    btn:SetPoint("RIGHT", trackerFrame.headerBg, "RIGHT", -self.MIN_MAX_BUTTON_INSET, 0)

    -- The lock state decides whether the resize grips show.
    self:UpdateTrackerLock()
end
