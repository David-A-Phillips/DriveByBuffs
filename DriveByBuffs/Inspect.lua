-- Drive-By Buffs: numbers on player tooltips, and a highlights panel next to
-- the inspect window for other addon users.
local ADDON, ns = ...
local DBB = ns.DBB
local UI = DBB.UI

local IsSecret = DBB.IsSecret

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------

-- "You buffed them 5 times, they buffed you twice" for any player, addon or not.
local function Times(n) return n == 1 and "once" or n == 2 and "twice" or (DBB.Commas(n) .. " times") end

function DBB.BetweenUsText(guid)
    local t = DBB.cdb.targets[guid]
    local g = DBB.cdb.givers[guid]
    local mine = t and (t.k or 1) or 0
    local theirs = g and g.k or 0
    if mine == 0 and theirs == 0 then return nil end
    local parts = {}
    if mine > 0 then parts[#parts + 1] = "you buffed them " .. Times(mine) end
    if theirs > 0 then parts[#parts + 1] = "they buffed you " .. Times(theirs) end
    local text = table.concat(parts, ", ")
    return text:sub(1, 1):upper() .. text:sub(2)
end

local function AddTooltipLine(tooltip)
    if not DBB.db or not DBB.db.showTooltip or tooltip ~= GameTooltip then return end
    local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
    if not ok or IsSecret(unit) or not unit then return end
    local okG, guid = pcall(UnitGUID, unit)
    if not okG or IsSecret(guid) or not guid or not guid:find("^Player%-") then return end
    local added = false
    if guid == UnitGUID("player") then
        tooltip:AddLine(string.format("|cff33ccffDrive-By Buffs:|r %s given (%s this week), %s received",
            DBB.Commas(DBB.cdb.lifetime.given), DBB.Commas((DBB.WeekTotals(DBB.cdb))),
            DBB.Commas(DBB.cdb.lifetime.received)), 1, 1, 1)
        added = true
    else
        local rec = DBB.db.players[guid]
        if rec then
            DBB:BoardRows("all", "given") -- refreshes rolled 7-day numbers
            tooltip:AddLine(string.format("|cff33ccffDrive-By Buffs:|r %s given (%s this week), %s received",
                DBB.Commas(rec.given or 0), DBB.Commas(rec.weekGivenNow or 0), DBB.Commas(rec.received or 0)), 1, 1, 1)
            added = true
        end
        local between = DBB.BetweenUsText(guid)
        if between then
            tooltip:AddLine((added and "" or "|cff33ccffDrive-By Buffs:|r ") .. between, 0.8, 0.8, 0.8)
            added = true
        end
    end
    if added then tooltip:Show() end
end

---------------------------------------------------------------------------
-- Inspect panel
---------------------------------------------------------------------------

local panel, button, inspectGUID

local ACH_ICON, ACH_GAP, ACH_PER_ROW, ACH_MAX = 28, 4, 6, 30
local SIDE_TABS = 44 -- room for the inspect window's side tabs

local function PlacePanel()
    panel:ClearAllPoints()
    local pos = DBB.db.inspectPos
    if pos and pos[1] then
        panel:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        panel:SetPoint("TOPLEFT", InspectFrame, "TOPRIGHT", SIDE_TABS, -12)
    end
end

local function BuildPanel()
    if panel or not InspectFrame then return end
    local ok, p = pcall(CreateFrame, "Frame", "DriveByBuffsInspectPanel", InspectFrame, "BasicFrameTemplateWithInset")
    if not ok then
        p = CreateFrame("Frame", "DriveByBuffsInspectPanel", InspectFrame)
        local bg = p:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.05, 0.05, 0.07, 0.95)
        local close = CreateFrame("Button", nil, p, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT")
    end
    panel = p
    p:SetSize(230, 300)
    p:SetFrameStrata("HIGH")
    p:SetToplevel(true)
    p:SetClampedToScreen(true)
    p:EnableMouse(true)
    p:SetMovable(true)
    p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", p.StartMoving)
    p:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local pt, _, rp, x, y = self:GetPoint()
        DBB.db.inspectPos = { pt, rp, x, y }
    end)
    if p.TitleText then p.TitleText:SetText("Drive-By Buffs") end
    PlacePanel()

    p.name = UI.Label(p, "", "GameFontNormal")
    p.name:SetPoint("TOPLEFT", 12, -32)
    p.name:SetWidth(206)
    p.name:SetWordWrap(false)
    p.body = UI.Label(p, "", "GameFontHighlightSmall")
    p.body:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -8)
    p.body:SetWidth(206)
    p.body:SetSpacing(3)

    -- Empty state
    p.emptyIcon = UI.Icon(p, 36)
    p.emptyIcon:SetTexture("Interface\\Icons\\Spell_Holy_WordFortitude")
    p.emptyIcon:SetDesaturated(true)
    p.emptyText = UI.Label(p, "", "GameFontHighlightSmall")
    p.emptyText:SetPoint("TOPLEFT", p.emptyIcon, "TOPRIGHT", 10, 0)
    p.emptyText:SetWidth(160)

    p.topHeader = UI.Label(p, "Favorite buffs to give", "GameFontNormalSmall")
    p.top = {}
    for i = 1, 5 do
        local icon = UI.Icon(p, 16)
        local fs = UI.Label(p, "", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        fs:SetWidth(180)
        fs:SetWordWrap(false)
        p.top[i] = { icon = icon, text = fs }
    end

    p.achHeader = UI.Label(p, "Achievements", "GameFontNormalSmall")
    p.ach = {}
    for i = 1, ACH_MAX do
        local b = CreateFrame("Frame", nil, p)
        b:SetSize(ACH_ICON, ACH_ICON)
        b.icon = UI.Icon(b, ACH_ICON)
        b.icon:SetAllPoints()
        b.tier = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        b.tier:SetPoint("BOTTOMRIGHT", -1, 1)
        b:EnableMouse(true)
        b:SetScript("OnEnter", function(self)
            if not self.a then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(DBB.TierName(self.a, self.t), 1, 0.82, 0)
            GameTooltip:AddLine(DBB.TierDesc(self.a, self.t), 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        p.ach[i] = b
    end
    p:Hide()
end

-- "Drive-By Buffs" button under the inspect window, like other addons' Stats buttons.
local function BuildButton()
    if button or not InspectFrame then return end
    button = UI.Button(InspectFrame, "Drive-By Buffs", 120, function()
        BuildPanel()
        if panel:IsShown() then panel:Hide() else panel:Show(); DBB.UpdateInspectPanel() end
    end)
    button:SetPoint("TOPLEFT", InspectFrame, "BOTTOMLEFT", 8, -2)
    button:SetFrameStrata("HIGH")
    button:Hide()
end

local function HideAll(content)
    panel.emptyIcon:Hide(); panel.emptyText:SetText("")
    panel.topHeader:Hide(); panel.achHeader:Hide()
    for _, t in ipairs(panel.top) do t.icon:Hide(); t.text:SetText("") end
    for _, b in ipairs(panel.ach) do b:Hide() end
end

function DBB.UpdateInspectPanel()
    local rec = inspectGUID and DBB.db.players[inspectGUID]
    -- The button only shows for players with the addon.
    if button then button:SetShown(rec ~= nil) end
    if not panel then return end
    if not rec then panel:Hide(); return end
    if not panel:IsShown() then return end
    HideAll()

    DBB:BoardRows("all", "given")
    panel.name:SetText(DBB.ClassColored(rec.name or "?", rec.class))
    local h, ach = rec.h, rec.ach
    local between = DBB.BetweenUsText(inspectGUID)
    local y

    if (rec.given or 0) == 0 and (rec.received or 0) == 0 then
        -- Has the addon, hasn't done anything yet
        panel.body:SetText(between and ("|cffaaaaaa" .. between .. ".|r") or "")
        local by = 32 + 20 + (between and 20 or 0) + 6
        panel.emptyIcon:ClearAllPoints()
        panel.emptyIcon:SetPoint("TOPLEFT", 12, -by)
        panel.emptyIcon:Show()
        panel.emptyText:SetText("No drive-bys yet.\n|cffaaaaaaBuff them and they might return the favor!|r")
        panel:SetHeight(by + 60)
        return
    end

    local lines = {
        string.format("Given: |cffffd100%s|r  (%s this week)", DBB.Commas(rec.given or 0), DBB.Commas(rec.weekGivenNow or 0)),
        string.format("Received: |cffffd100%s|r  (%s this week)", DBB.Commas(rec.received or 0), DBB.Commas(rec.weekReceivedNow or 0)),
        string.format("Achievement points: |cffffd100%s|r", DBB.Commas(rec.points or (h and h.tiers) or 0)),
    }
    if h then
        lines[#lines + 1] = string.format("Different players buffed: |cffffd100%s|r", DBB.Commas(h.unique))
        lines[#lines + 1] = string.format("Best daily streak: |cffffd100%d|r %s", h.dayStreak, h.dayStreak == 1 and "day" or "days")
    end
    if ach then
        lines[#lines + 1] = string.format("Buffery: |cffffd100%s|r given, |cffffd100%s|r gotten", DBB.Commas(ach.g), DBB.Commas(ach.r))
    end
    if between then lines[#lines + 1] = "|cffaaaaaa" .. between .. "|r" end
    if not h then lines[#lines + 1] = "|cff888888Asking for their highlights...|r" end
    panel.body:SetText(table.concat(lines, "\n"))
    y = 32 + 20 + #lines * 15 + 10

    local top = h and h.top or {}
    if #top > 0 then
        panel.topHeader:ClearAllPoints()
        panel.topHeader:SetPoint("TOPLEFT", 12, -y)
        panel.topHeader:Show()
        y = y + 18
    end
    for i, t in ipairs(panel.top) do
        local d = top[i]
        if d then
            t.icon:ClearAllPoints()
            t.icon:SetPoint("TOPLEFT", 12, -y)
            t.icon:SetTexture(DBB.SpellIcon(d[1]) or "Interface\\Icons\\INV_Misc_QuestionMark")
            t.icon:Show()
            local okN, n = pcall(C_Spell and C_Spell.GetSpellName or GetSpellInfo, d[1])
            t.text:SetText(string.format("%s |cff888888x%s|r", okN and n or "?", DBB.Commas(d[2])))
            y = y + 18
        end
    end

    -- Their earned achievements as an icon grid (hover for the tier)
    local list = {}
    for code, tier in pairs(ach and ach.earned or {}) do
        local a = DBB.ACHIEVEMENT_BY_CODE[code]
        if a and tier > 0 then list[#list + 1] = { a = a, t = math.min(tier, #a.tiers) } end
    end
    table.sort(list, function(x, z) return x.a.code < z.a.code end)
    if ach then
        y = y + 8
        panel.achHeader:ClearAllPoints()
        panel.achHeader:SetPoint("TOPLEFT", 12, -y)
        panel.achHeader:SetText(#list > 0 and "Achievements" or "Achievements  |cff888888none yet|r")
        panel.achHeader:Show()
        y = y + 18
    end
    for i, b in ipairs(panel.ach) do
        local e = list[i]
        if e then
            b.a, b.t = e.a, e.t
            local tex, coords = DBB.AchievementIcon(e.a)
            b.icon:SetTexture(tex)
            if coords then b.icon:SetTexCoord(unpack(coords)) else b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
            b.tier:SetText(#e.a.tiers > 1 and e.t or "")
            local col, row = (i - 1) % ACH_PER_ROW, math.floor((i - 1) / ACH_PER_ROW)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 12 + col * (ACH_ICON + ACH_GAP), -(y + row * (ACH_ICON + ACH_GAP)))
            b:Show()
        end
    end
    if #list > 0 then y = y + math.ceil(math.min(#list, ACH_MAX) / ACH_PER_ROW) * (ACH_ICON + ACH_GAP) end
    panel:SetHeight(y + 12)
end

function DBB.OnInspectData(guid)
    if guid == inspectGUID then DBB.UpdateInspectPanel() end
end

local function OnInspectReady(guid, retried)
    if not DBB.db.showInspect or IsSecret(guid) or not guid then return end
    if not InspectFrame or not InspectFrame:IsShown() then
        -- The inspect window can open just after the data arrives.
        if not retried then C_Timer.After(0.3, function() OnInspectReady(guid, true) end) end
        return
    end
    if not guid:find("^Player%-") or guid == UnitGUID("player") then return end
    BuildPanel()
    BuildButton()
    if not panel then return end
    if guid ~= inspectGUID then panel:Hide() end -- new player: start closed
    inspectGUID = guid
    local rec = DBB.db.players[guid]
    -- Ask them directly for fresh numbers; the button appears if they answer.
    local whisper = rec and rec.sender
    if not whisper then
        local unit = InspectFrame.unit or DBB.FindUnit(guid)
        if unit then
            local _, w = DBB.UnitNames(unit)
            whisper = w
        end
    end
    if whisper then DBB:RequestInspect(whisper) end
    DBB.UpdateInspectPanel()
end

function DBB:SetupInspect()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, AddTooltipLine)
    elseif GameTooltip:HasScript("OnTooltipSetUnit") then
        GameTooltip:HookScript("OnTooltipSetUnit", AddTooltipLine)
    end
    DBB.SafeRegister("INSPECT_READY")
    DBB.handlers.INSPECT_READY = OnInspectReady
end
