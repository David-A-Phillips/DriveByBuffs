-- Drive-By Buffs: a one-time welcome window, a one-line chat note after each
-- update, and the "What's new" list shown on the About tab.
local ADDON, ns = ...
local DBB = ns.DBB
local UI = DBB.UI

-- Newest first. The first entry's headline is what the update note says.
DBB.CHANGES = {
    { version = "0.6.0", headline = "a buff queue, thank-yous and Explorer achievements", items = {
        "Buff queue: strangers near you missing your buffs, one click or key each",
        "Thank-yous: counts players who thank you, and can /thank strangers who buff you",
        "Explorer achievements: buff a stranger in every zone of Kalimdor and the Eastern Kingdoms",
        "Bigger Buffery icons with names, and lower memory use in busy cities",
    } },
    { version = "0.5.0", headline = "the Buffery, achievement points and popups", items = {
        "The Buffery: collect every kind of buff you give or get",
        "Achievement points on the leaderboards, and popups when you earn one",
        "Inspect a player to see their achievements",
    } },
}

local function Version()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, v = pcall(get or function() end, ADDON, "Version")
    return ok and v or DBB.CHANGES[1].version
end
DBB.AddonVersion = Version

local welcome

local function BuildWelcome()
    local ok, f = pcall(CreateFrame, "Frame", "DriveByBuffsWelcome", UIParent, "BasicFrameTemplateWithInset")
    if not ok then
        f = CreateFrame("Frame", "DriveByBuffsWelcome", UIParent)
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.05, 0.05, 0.07, 0.95)
    end
    welcome = f
    f:SetSize(460, 300)
    f:SetPoint("CENTER", 0, 80)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if f.TitleText then f.TitleText:SetText("Welcome to Drive-By Buffs") end
    if UISpecialFrames then table.insert(UISpecialFrames, "DriveByBuffsWelcome") end -- Esc closes it

    local icon = UI.Icon(f, 40)
    icon:SetPoint("TOPLEFT", 16, -36)
    icon:SetTexture("Interface\\Icons\\Spell_Holy_WordFortitude")
    local intro = UI.Label(f, "Drive-By Buffs counts the buffs you give strangers outside your group, "
        .. "and the ones they give you, with leaderboards, achievements and a collection to fill.",
        "GameFontHighlight")
    intro:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, 0)
    intro:SetWidth(380)

    local lines = {
        "|cffffd100Minimap button|r  Left-click opens Drive-By Buffs, right-click opens the options.",
        "|cffffd100/dbb|r  Opens the window. |cffffd100/dbb options|r opens the settings.",
    }
    if DBB.MyQueueBuffs and #DBB.MyQueueBuffs() > 0 then
        lines[#lines + 1] = "|cffffd100Buff queue|r  Strangers near you who are missing your buffs show up in a "
            .. "small panel. Click it, or set a key, to buff them one after another. Turn on friendly "
            .. "nameplates to find more people."
    end
    local body = UI.Label(f, table.concat(lines, "\n\n"), "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", 16, -100)
    body:SetWidth(428)
    body:SetSpacing(2)

    local close = function() f:Hide() end
    local open = UI.Button(f, "Open Drive-By Buffs", 150, function() close(); DBB:ShowWindow("highlights") end)
    open:SetPoint("BOTTOMLEFT", 16, 14)
    local setup = UI.Button(f, "Options", 110, function() close(); DBB.OpenOptions() end)
    setup:SetPoint("LEFT", open, "RIGHT", 8, 0)
    local got = UI.Button(f, "Got it", 100, close)
    got:SetPoint("BOTTOMRIGHT", -16, 14)
    f:Hide()
end

function DBB:ShowWelcome()
    if not welcome then BuildWelcome() end
    welcome:Show()
end

-- On login: the welcome once per account, then a chat line after each update.
function DBB:CheckWelcome()
    local db = DBB.db
    local v = Version()
    if not db.welcomed then
        db.welcomed = true
        db.lastVersion = v
        DBB:ShowWelcome()
        return
    end
    if db.lastVersion ~= v then
        db.lastVersion = v
        local c = DBB.CHANGES[1]
        if c and c.version == v then
            DBB.Print(string.format("Updated to %s: %s. Type |cffffff00/dbb about|r to see what's new.", v, c.headline))
        end
    end
end

-- "What's new" text for the About tab.
function DBB.WhatsNewText(n)
    local out = {}
    for i = 1, math.min(n or 2, #DBB.CHANGES) do
        local c = DBB.CHANGES[i]
        out[#out + 1] = "|cffffd100" .. c.version .. "|r"
        for _, item in ipairs(c.items) do out[#out + 1] = "- " .. item end
    end
    return table.concat(out, "\n")
end
