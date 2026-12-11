-- Drive-By Buffs main window: Highlights, Leaderboards, Achievements, About.
local ADDON, ns = ...
local DBB = ns.DBB
local UI = DBB.UI

local WIDTH, HEIGHT = 640, 560
local TITLE = "Drive-By Buffs Forever"

local win
local pages = {} -- [key] = { frame, refresh, tab }
local order = {}

local function PageList()
    -- Display order
    local wanted = { "highlights", "board", "buffery", "achievements", "about" }
    local list = {}
    for _, key in ipairs(wanted) do
        for _, p in ipairs(DBB.PAGES) do
            if p.key == key then list[#list + 1] = p end
        end
    end
    return list
end

local function SelectPage(key)
    if not pages[key] then key = "highlights" end
    DBB.db.page = key
    for i, k in ipairs(order) do
        local p = pages[k]
        p.frame:SetShown(k == key)
        if k == key then
            if PanelTemplates_SetTab then pcall(PanelTemplates_SetTab, win, i) end
            if p.refresh then p.refresh() end
        end
        if p.tab and p.tab.fallback then
            if k == key then p.tab:LockHighlight() else p.tab:UnlockHighlight() end
        end
    end
end

function DBB:RefreshWindow()
    if not win or not win:IsShown() then return end
    local p = pages[DBB.db.page]
    if p and p.refresh then p.refresh() end
end

local function MakeTab(i, title)
    local name = "DriveByBuffsWindowTab" .. i
    for _, template in ipairs({ "PanelTabButtonTemplate", "CharacterFrameTabButtonTemplate" }) do
        local ok, tab = pcall(CreateFrame, "Button", name .. template:sub(1, 4), win, template)
        if ok and tab then
            tab:SetID(i)
            tab:SetText(title)
            if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 0) end
            _G[name] = tab
            return tab
        end
    end
    local b = UI.Button(win, title, 120, nil)
    b.fallback = true
    return b
end

local function Build()
    local ok, f = pcall(CreateFrame, "Frame", "DriveByBuffsWindow", UIParent, "BasicFrameTemplateWithInset")
    if not ok then
        f = CreateFrame("Frame", "DriveByBuffsWindow", UIParent)
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.05, 0.05, 0.07, 0.95)
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT")
    end
    win = f
    f:SetSize(WIDTH, HEIGHT)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        DBB.db.window = { p, rp, x, y }
    end)
    local pos = DBB.db.window
    if pos and pos[1] then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER") end
    tinsert(UISpecialFrames, f:GetName())

    -- Title: use the template's own title text so it sits properly in the bar.
    if f.TitleText then
        f.TitleText:SetText(TITLE)
    else
        local title = UI.Label(f, TITLE, "GameFontHighlight")
        title:SetJustifyH("CENTER")
        if f.TitleBg then
            title:SetPoint("LEFT", f.TitleBg, "LEFT", 24, 0)
            title:SetPoint("RIGHT", f.TitleBg, "RIGHT", -24, 0)
        else
            title:SetPoint("TOP", 0, -6)
        end
    end

    -- Options gear, left of the close button
    local gear = CreateFrame("Button", nil, f)
    gear:SetSize(16, 16)
    gear:SetPoint("TOPRIGHT", -28, -4)
    local gt = gear:CreateTexture(nil, "ARTWORK")
    gt:SetAllPoints()
    gt:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    gear:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    gear:SetScript("OnClick", function() DBB.OpenOptions() end)
    UI.Tooltip(gear, "Options")

    -- Pages + tabs
    local list = PageList()
    local tabs = {}
    for i, p in ipairs(list) do
        local frame = CreateFrame("Frame", nil, f)
        frame:SetPoint("TOPLEFT", 14, -30)
        frame:SetPoint("BOTTOMRIGHT", -14, 12)
        frame:Hide()
        local refresh = p.build(frame, WIDTH - 28, HEIGHT - 42)
        local tab = MakeTab(i, p.title)
        tab:SetScript("OnClick", function()
            PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB or 841)
            SelectPage(p.key)
        end)
        if i == 1 then
            tab:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 8, tab.fallback and -2 or 2)
        else
            tab:SetPoint("LEFT", tabs[i - 1], "RIGHT", tab.fallback and 4 or -14, 0)
        end
        tabs[i] = tab
        pages[p.key] = { frame = frame, refresh = refresh, tab = tab }
        order[#order + 1] = p.key
    end
    f.Tabs = tabs
    f.numTabs = #tabs
    if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, f, #tabs) end

    f:SetScript("OnShow", function()
        PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_OPEN or 839)
        SelectPage(DBB.db.page or "highlights")
    end)
    f:SetScript("OnHide", function()
        PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_CLOSE or 840)
    end)
    f:Hide()
end

function DBB:ShowWindow(key)
    if not win then Build() end
    DBB.db.page = key or DBB.db.page or "highlights"
    if win:IsShown() then SelectPage(DBB.db.page) else win:Show() end
end

-- /dbb and the minimap button: open on the Highlights page.
function DBB:ToggleWindow(key)
    if not win then Build() end
    if win:IsShown() then
        win:Hide()
    else
        DBB.db.page = key or "highlights"
        win:Show()
    end
end

-- Throttled refresh when data changes.
local pending = false
function DBB.OnBoardChanged()
    if pending or not win or not win:IsShown() then return end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        DBB:RefreshWindow()
    end)
end

---------------------------------------------------------------------------
-- About page
---------------------------------------------------------------------------

table.insert(DBB.PAGES, { key = "about", title = "About", build = function(parent, width)
    local title = UI.Label(parent, "Drive-By Buffs Forever", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 8, -10)
    local tagline = UI.Label(parent, "For the buffs you give strangers just because.", "GameFontHighlight")
    tagline:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)

    local body = UI.Label(parent, table.concat({
        "|cffffd100What's a drive-by buff?|r",
        "You're running past someone, they're not in your group, and you throw them a Fortitude, "
            .. "an Arcane Intellect, a Mark of the Wild, a Blessing, or even a scroll. No reason. That's a drive-by. "
            .. "Routine party and raid buffing never counts: this tracks kindness to strangers, not buff duty.",
        "",
        "|cffffd100Keeping it fair|r",
        "A buff has to land fresh; topping one up doesn't count. Buffing the same player with the same buff "
            .. "only counts again after 90% of its duration. Buffs you receive follow the same rules, whether "
            .. "or not the other player has the addon.",
        "",
        "|cffffd100Getting around|r",
        "The buff queue lines up strangers missing your buffs: click it or press its key. Other addon users "
            .. "nearby, in your guild and on your friends list fill the leaderboards. Right-click a name to "
            .. "whisper or invite, hover a player to see your history together, and type /dbb help for commands.",
    }, "\n"), "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", tagline, "BOTTOMLEFT", 0, -16)
    body:SetWidth(width - 24)
    body:SetSpacing(2)

    local newHeader = UI.Label(parent, "What's new", "GameFontNormal")
    newHeader:SetPoint("TOPLEFT", body, "BOTTOMLEFT", 0, -18)
    local news = UI.Label(parent, DBB.WhatsNewText and DBB.WhatsNewText(2) or "", "GameFontHighlightSmall")
    news:SetPoint("TOPLEFT", newHeader, "BOTTOMLEFT", 0, -6)
    news:SetWidth(width - 24)
    news:SetSpacing(2)

    local opts = UI.Button(parent, "Options", 100, function() DBB.OpenOptions() end)
    opts:SetPoint("BOTTOMLEFT", 8, 8)
    local version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)
    local v = version and version(ADDON, "Version") or ""
    local ver = UI.Label(parent, "Version " .. tostring(v), "GameFontDisableSmall")
    ver:SetPoint("BOTTOMRIGHT", -8, 12)
    return nil
end })
