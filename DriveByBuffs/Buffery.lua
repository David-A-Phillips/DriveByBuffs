-- Drive-By Buffs: the Buffery. A collection of every kind of buff you've given
-- to or gotten from a stranger, shown as a grid of icons.
local ADDON, ns = ...
local DBB = ns.DBB
local UI = DBB.UI

local ICON = 56       -- icon size
local CELL_W = 76     -- icon plus room for its name
local CELL_H = ICON + 30
local GAP = 8

-- Border colors: given only, gotten only, both
local COLOR_GIVEN = { 1, 0.82, 0 }
local COLOR_GOTTEN = { 0.25, 0.65, 1 }
local COLOR_BOTH = { 0.3, 1, 0.3 }

local FILTERS = { { "both", "Both" }, { "given", "Given" }, { "gotten", "Gotten" } }
local SORTS = {
    { "az", "A to Z" },
    { "newest", "Newest first" },
    { "most", "Most often" },
}

local function FirstTime(c)
    local g, r = c.gt, c.rt
    if g and r then return math.min(g, r) end
    return g or r or 0
end

local function Entries(stats, filter, sort)
    local list = {}
    for name, c in pairs(stats.collection or {}) do
        local g, r = c.g or 0, c.r or 0
        local ok = (filter == "both" and (g > 0 or r > 0))
            or (filter == "given" and g > 0)
            or (filter == "gotten" and r > 0)
        if ok then list[#list + 1] = { name = name, c = c } end
    end
    table.sort(list, function(a, b)
        if sort == "newest" then
            local x, y = FirstTime(a.c), FirstTime(b.c)
            if x ~= y then return x > y end
        elseif sort == "most" then
            local x, y = (a.c.g or 0) + (a.c.r or 0), (b.c.g or 0) + (b.c.r or 0)
            if x ~= y then return x > y end
        end
        return a.name < b.name
    end)
    return list
end

local function Tile(parent, label, color)
    local t = CreateFrame("Frame", nil, parent)
    t:SetSize(180, 52)
    local bg = t:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(color[1], color[2], color[3], 0.08)
    t.value = UI.Label(t, "0", "GameFontNormalHuge")
    t.value:SetPoint("TOP", 0, -7)
    t.value:SetJustifyH("CENTER")
    t.value:SetTextColor(color[1], color[2], color[3])
    t.label = UI.Label(t, label, "GameFontHighlightSmall")
    t.label:SetPoint("BOTTOM", 0, 7)
    t.label:SetJustifyH("CENTER")
    return t
end

table.insert(DBB.PAGES, { key = "buffery", title = "Buffery", build = function(parent, width)
    DBB.db.buffery = DBB.db.buffery or { filter = "both", sort = "az" }
    local st = DBB.db.buffery
    local Rebuild

    local title = UI.Label(parent, "The Buffery", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 8, -8)
    local sub = UI.Label(parent, "Every kind of buff you've given to or gotten from a stranger. Collect them all!",
        "GameFontDisableSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)

    -- Highlights
    local tiles = {
        Tile(parent, "Unique buffs given", COLOR_GIVEN),
        Tile(parent, "Unique buffs gotten", COLOR_GOTTEN),
        Tile(parent, "Collected in all", COLOR_BOTH),
    }
    local gap = (width - 16 - 3 * 180) / 2
    for i, t in ipairs(tiles) do t:SetPoint("TOPLEFT", 8 + (i - 1) * (180 + gap), -44) end

    -- Filter + sort
    local filterButtons = {}
    local prev
    for _, f in ipairs(FILTERS) do
        local b = UI.Button(parent, f[2], 80, function() st.filter = f[1]; Rebuild() end)
        b.key = f[1]
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 8, -106) end
        filterButtons[#filterButtons + 1] = b
        prev = b
    end
    local sortDD = UI.Chooser(parent, 150, function() return UI.KeyLabelOptions(SORTS) end,
        function() return st.sort end,
        function(v) st.sort = v; Rebuild() end)
    sortDD:SetPoint("TOPRIGHT", -8, -106)
    local sortLabel = UI.Label(parent, "Sort", "GameFontNormalSmall")
    sortLabel:SetPoint("RIGHT", sortDD, "LEFT", -8, 0)

    -- Legend
    local legend = UI.Label(parent, string.format("|cff%02x%02x%02xGold|r = given   |cff%02x%02x%02xBlue|r = gotten   |cff%02x%02x%02xGreen|r = both",
        COLOR_GIVEN[1] * 255, COLOR_GIVEN[2] * 255, COLOR_GIVEN[3] * 255,
        COLOR_GOTTEN[1] * 255, COLOR_GOTTEN[2] * 255, COLOR_GOTTEN[3] * 255,
        COLOR_BOTH[1] * 255, COLOR_BOTH[2] * 255, COLOR_BOTH[3] * 255), "GameFontDisableSmall")
    legend:SetPoint("TOPLEFT", 8, -134)

    -- Grid
    local scroll, content = UI.Scroll(parent)
    scroll:SetPoint("TOPLEFT", 0, -152)
    scroll:SetPoint("BOTTOMRIGHT", -24, 0)
    local gridW = width - 30
    local perRow = math.max(1, math.floor((gridW - 8 + GAP) / (CELL_W + GAP)))
    content:SetSize(gridW, 10)

    local empty = UI.Label(content, "", "GameFontDisable")
    empty:SetPoint("TOP", 0, -40)
    empty:SetWidth(gridW - 40)
    empty:SetJustifyH("CENTER")

    local cells = {}
    local function Cell(i)
        if cells[i] then return cells[i] end
        local b = CreateFrame("Frame", nil, content)
        b:SetSize(CELL_W, CELL_H)
        b.icon = UI.Icon(b, ICON)
        b.icon:SetPoint("TOP", 0, -2)
        b.border = b:CreateTexture(nil, "BACKGROUND")
        b.border:SetPoint("TOPLEFT", b.icon, "TOPLEFT", -2, 2)
        b.border:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 2, -2)
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
        b.count:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", -2, 2)
        b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.name:SetPoint("TOP", b.icon, "BOTTOM", 0, -4)
        b.name:SetWidth(CELL_W)
        b.name:SetJustifyH("CENTER")
        b.name:SetJustifyV("TOP")
        b.name:SetWordWrap(true)
        if b.name.SetMaxLines then b.name:SetMaxLines(2) end
        b:EnableMouse(true)
        b:SetScript("OnEnter", function(self)
            local e = self.entry
            if not e then return end
            local c = e.c
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local shown = false
            if c.spellId and GameTooltip.SetSpellByID then
                shown = pcall(GameTooltip.SetSpellByID, GameTooltip, c.spellId)
            end
            if not shown then GameTooltip:SetText(e.name, 1, 1, 1) end
            GameTooltip:AddLine(" ")
            if (c.g or 0) > 0 then
                GameTooltip:AddDoubleLine("Given " .. DBB.Commas(c.g) .. (c.g == 1 and " time" or " times"),
                    c.gt and ("first " .. date("%b %d, %Y", c.gt)) or "", COLOR_GIVEN[1], COLOR_GIVEN[2], COLOR_GIVEN[3], 0.7, 0.7, 0.7)
            end
            if (c.r or 0) > 0 then
                GameTooltip:AddDoubleLine("Gotten " .. DBB.Commas(c.r) .. (c.r == 1 and " time" or " times"),
                    c.rt and ("first " .. date("%b %d, %Y", c.rt)) or "", COLOR_GOTTEN[1], COLOR_GOTTEN[2], COLOR_GOTTEN[3], 0.7, 0.7, 0.7)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        cells[i] = b
        return b
    end

    Rebuild = function()
        local s = DBB.cdb
        local g, r, all = DBB.BufferyCounts(s)
        tiles[1].value:SetText(DBB.Commas(g))
        tiles[2].value:SetText(DBB.Commas(r))
        tiles[3].value:SetText(DBB.Commas(all))
        for _, b in ipairs(filterButtons) do
            if b.key == st.filter then b:LockHighlight() else b:UnlockHighlight() end
        end

        local list = Entries(s, st.filter, st.sort)
        for i, e in ipairs(list) do
            local b = Cell(i)
            b.entry = e
            local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 6 + col * (CELL_W + GAP), -6 - row * (CELL_H + GAP))
            b.name:SetText(e.name)
            b.icon:SetTexture(e.c.icon or DBB:BuffIcon(s, e.name))
            local hasG, hasR = (e.c.g or 0) > 0, (e.c.r or 0) > 0
            local color = (hasG and hasR) and COLOR_BOTH or (hasG and COLOR_GIVEN or COLOR_GOTTEN)
            b.border:SetColorTexture(color[1], color[2], color[3], 0.9)
            local n = st.filter == "given" and (e.c.g or 0) or st.filter == "gotten" and (e.c.r or 0)
                or ((e.c.g or 0) + (e.c.r or 0))
            b.count:SetText(n > 1 and (n > 999 and "999+" or n) or "")
            b:Show()
        end
        for i = #list + 1, #cells do cells[i]:Hide() end
        local rows = math.ceil(#list / perRow)
        content:SetHeight(math.max(rows * (CELL_H + GAP) + 12, 60))
        content:SetWidth(math.max(scroll:GetWidth(), 100))
        local emptyText = {
            both = "Your Buffery is empty. Buff a stranger (or get buffed) to start your collection!",
            given = "No buffs given yet. Buff a stranger to start your collection!",
            gotten = "No buffs gotten from strangers yet.",
        }
        empty:SetText(#list == 0 and emptyText[st.filter] or "")
    end
    return Rebuild
end })
