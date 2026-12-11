-- Drive-By Buffs minimap button: left-click opens the window, right-click the
-- options, drag to move it around the minimap.
local ADDON, ns = ...
local DBB = ns.DBB

local ICON = "Interface\\Icons\\Spell_Holy_WordFortitude"
local button

local function Place()
    local angle = math.rad(DBB.db.minimapAngle or 200)
    local radius = (Minimap:GetWidth() / 2) + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function OnDragUpdate()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    DBB.db.minimapAngle = math.deg(math.atan2(cy - my, cx - mx)) % 360
    Place()
end

function DBB:CreateMinimapButton()
    if button or not Minimap then return end
    button = CreateFrame("Button", "DriveByBuffsMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    button.icon = icon
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    button:SetScript("OnClick", function(_, which)
        if which == "RightButton" then DBB.OpenOptions() else DBB:ToggleWindow() end
    end)
    button:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        self:SetScript("OnUpdate", OnDragUpdate)
    end)
    button:SetScript("OnDragStop", function(self)
        self:UnlockHighlight()
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Drive-By Buffs Forever", 1, 1, 1)
        local wg = DBB.WeekTotals(DBB.cdb)
        GameTooltip:AddDoubleLine("Given (lifetime / 7 days)",
            DBB.Commas(DBB.cdb.lifetime.given) .. " / " .. DBB.Commas(wg), 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Left-click: open", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("Right-click: options", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("Drag: move", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)

    Place()
    DBB:UpdateMinimapButton()
end

function DBB:UpdateMinimapButton()
    if not button then return end
    button:SetShown(DBB.db.showMinimap)
end
