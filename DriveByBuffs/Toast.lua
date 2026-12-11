-- Drive-By Buffs: "Achievement earned" popup. Fades in near the top of the
-- screen, holds, fades out. Several in a row queue up. Click to open the
-- Achievements tab.
local ADDON, ns = ...
local DBB = ns.DBB
local UI = DBB.UI

local HOLD = 5
local FADE_IN, FADE_OUT = 0.3, 0.8
local queue = {}
local toast

local function Build()
    local ok, f = pcall(CreateFrame, "Button", "DriveByBuffsToast", UIParent, "BackdropTemplate")
    if not ok then f = CreateFrame("Button", "DriveByBuffsToast", UIParent) end
    toast = f
    f:SetSize(340, 78)
    f:SetPoint("TOP", UIParent, "TOP", 0, -140)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        f:SetBackdropColor(0.06, 0.05, 0.02, 0.95)
        f:SetBackdropBorderColor(1, 0.82, 0, 1)
    else
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.06, 0.05, 0.02, 0.95)
    end

    -- Soft gold glow across the top
    local glow = f:CreateTexture(nil, "ARTWORK")
    glow:SetPoint("TOPLEFT", 4, -4)
    glow:SetPoint("TOPRIGHT", -4, -4)
    glow:SetHeight(30)
    glow:SetColorTexture(1, 0.82, 0, 0.12)
    if glow.SetGradient and CreateColor then
        pcall(glow.SetGradient, glow, "VERTICAL", CreateColor(1, 0.82, 0, 0), CreateColor(1, 0.82, 0, 0.18))
    end

    f.iconBorder = f:CreateTexture(nil, "ARTWORK")
    f.iconBorder:SetSize(50, 50)
    f.iconBorder:SetPoint("LEFT", 12, 0)
    f.iconBorder:SetColorTexture(1, 0.82, 0, 0.9)
    f.icon = f:CreateTexture(nil, "OVERLAY")
    f.icon:SetSize(46, 46)
    f.icon:SetPoint("CENTER", f.iconBorder, "CENTER")

    f.header = UI.Label(f, "", "GameFontNormalSmall")
    f.header:SetPoint("TOPLEFT", f.iconBorder, "TOPRIGHT", 12, 0)
    f.name = UI.Label(f, "", "GameFontHighlightLarge")
    f.name:SetPoint("TOPLEFT", f.header, "BOTTOMLEFT", 0, -3)
    f.name:SetWidth(250)
    f.name:SetWordWrap(false)
    f.desc = UI.Label(f, "", "GameFontHighlightSmall")
    f.desc:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -3)
    f.desc:SetWidth(250)
    f.desc:SetWordWrap(false)

    f.points = CreateFrame("Frame", nil, f)
    f.points:SetSize(30, 30)
    f.points:SetPoint("TOPRIGHT", -10, -8)
    local shield = f.points:CreateTexture(nil, "ARTWORK")
    shield:SetAllPoints()
    shield:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    shield:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.pointsText = f.points:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    f.pointsText:SetPoint("CENTER", 0, 0)

    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:SetScript("OnClick", function(self, button)
        if button == "LeftButton" and self.key then DBB:FocusAchievement(self.key) end
        self.elapsed = HOLD + FADE_IN -- dismiss
    end)
    f:SetScript("OnEnter", function(self) self.hovered = true end)
    f:SetScript("OnLeave", function(self) self.hovered = false end)

    f:SetScript("OnUpdate", function(self, dt)
        self.elapsed = (self.elapsed or 0) + dt
        local t = self.elapsed
        if self.hovered and t > FADE_IN and t < FADE_IN + HOLD then return end -- hold while hovered
        if t < FADE_IN then
            self:SetAlpha(t / FADE_IN)
        elseif t < FADE_IN + HOLD then
            self:SetAlpha(1)
        elseif t < FADE_IN + HOLD + FADE_OUT then
            self:SetAlpha(1 - (t - FADE_IN - HOLD) / FADE_OUT)
        else
            self:Hide()
            DBB:NextToast()
        end
    end)
    f:Hide()
end

function DBB:NextToast()
    local item = table.remove(queue, 1)
    if not item then return end
    if not toast then Build() end
    local a, tier = item.a, item.tier
    local tex, coords = DBB.AchievementIcon(a)
    toast.icon:SetTexture(tex)
    if coords then toast.icon:SetTexCoord(unpack(coords)) else toast.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
    toast.header:SetText(a.secret and "Secret Achievement Earned!" or "Achievement Earned!")
    toast.name:SetText(DBB.TierName(a, tier))
    toast.desc:SetText(DBB.TierDesc(a, tier))
    toast.pointsText:SetText("+1")
    toast.key = a.key
    toast.elapsed = 0
    toast.hovered = false
    toast:SetAlpha(0)
    toast:Show()
end

-- Queue a popup for an achievement tier.
function DBB:ShowAchievementToast(a, tier)
    if DBB.db and DBB.db.showToasts == false then return end
    table.insert(queue, { a = a, tier = tier })
    if not toast or not toast:IsShown() then DBB:NextToast() end
end
