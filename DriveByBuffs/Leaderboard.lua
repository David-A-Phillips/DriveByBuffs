-- Drive-By Buffs: leaderboards page.
local ADDON, ns = ...
local DBB = ns.DBB
local UI = DBB.UI

local ROWS = 16
local ROW_H = 20
local COLS = { -- key, header, x, width
    { "rank",         "#",        4,   26 },
    { "name",         "Name",     32,  206 },
    { "given",        "Given",    240, 60 },
    { "weekGiven",    "7 days",   304, 52 },
    { "received",     "Received", 360, 68 },
    { "weekReceived", "7 days",   432, 52 },
    { "points",       "Points",   490, 60 },
}
local SHOWN_KEY = { weekGiven = "weekGivenNow", weekReceived = "weekReceivedNow" }

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local function Plural(n, word) return n .. " " .. word .. (n == 1 and "" or "s") end

local function Ago(t)
    if not t or t == 0 then return "a while ago" end
    local s = time() - t
    if s < 60 then return "just now" end
    if s < 3600 then return Plural(math.floor(s / 60), "minute") .. " ago" end
    if s < 86400 then return Plural(math.floor(s / 3600), "hour") .. " ago" end
    return Plural(math.floor(s / 86400), "day") .. " ago"
end

local DOT_ONLINE = "Interface\\COMMON\\Indicator-Green"
local DOT_OFFLINE = "Interface\\COMMON\\Indicator-Red"

local function StatusText(rec)
    if DBB.IsProbablyOnline(rec) then return "|cff33ff33Most likely online|r" end
    return "|cffff5555Last seen " .. Ago(DBB.LastOnline(rec)) .. "|r"
end

table.insert(DBB.PAGES, { key = "board", title = "Leaderboards", build = function(parent, width)
    local function St() return DBB.db.board end
    local rows, tabs, headers = {}, {}, {}
    local data, scrollOffset = {}, 0
    local Rebuild

    -- Board tabs
    local prev
    for _, t in ipairs(DBB.TABS) do
        local b = UI.Button(parent, t[2], t[1] == "all" and 120 or 96, function()
            St().tab = t[1]; scrollOffset = 0; Rebuild()
        end)
        b.key = t[1]
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 4, -6) end
        tabs[#tabs + 1] = b
        prev = b
    end

    -- Sort + class
    local sortLabel = UI.Label(parent, "Sort", "GameFontNormalSmall")
    sortLabel:SetPoint("TOPLEFT", 6, -42)
    local sortDD, sortRefresh = UI.Chooser(parent, 170, function() return UI.KeyLabelOptions(DBB.SORTS) end,
        function() return St().sort end,
        function(v) St().sort = v; Rebuild() end)
    sortDD:SetPoint("LEFT", sortLabel, "RIGHT", 8, 0)

    local classLabel = UI.Label(parent, "Class", "GameFontNormalSmall")
    classLabel:SetPoint("LEFT", sortDD, "RIGHT", 18, 0)
    local function classOptions()
        local opts = { { "All classes", "ALL" } }
        for _, c in ipairs(CLASSES) do
            local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]) or c
            opts[#opts + 1] = { DBB.ClassColored(name, c), c }
        end
        return opts
    end
    local classDD = UI.Chooser(parent, 150, classOptions,
        function() return St().class end,
        function(v) St().class = v; scrollOffset = 0; Rebuild() end)
    classDD:SetPoint("LEFT", classLabel, "RIGHT", 8, 0)

    -- Column headers (click to sort)
    for _, c in ipairs(COLS) do
        local hb = CreateFrame("Button", nil, parent)
        hb:SetPoint("TOPLEFT", c[3], -72)
        hb:SetSize(c[4], 18)
        hb.text = UI.Label(hb, c[2], "GameFontNormalSmall")
        hb.text:SetAllPoints()
        hb.key = c[1]
        if c[1] ~= "rank" and c[1] ~= "name" then
            hb.text:SetJustifyH("RIGHT")
            hb:SetScript("OnClick", function() St().sort = c[1]; Rebuild(); sortRefresh() end)
        end
        headers[#headers + 1] = hb
    end
    local line = UI.Divider(parent, width - 8)
    line:SetPoint("TOPLEFT", 4, -90)

    local function UpdateRows()
        local st = St()
        local me = UnitGUID("player")
        scrollOffset = math.max(0, math.min(scrollOffset, #data - ROWS))
        for i = 1, ROWS do
            local row = rows[i]
            local idx = i + scrollOffset
            local rec = data[idx]
            row.rec = rec
            if rec then
                row.cells.rank:SetText(idx)
                local name = DBB.ClassColored(rec.name or "?", rec.class)
                row.cells.name:SetText(rec.guid == me and (name .. " |cff888888(you)|r") or name)
                if rec.guid == me then
                    row.dot:Hide()
                else
                    row.dot.tex:SetTexture(DBB.IsProbablyOnline(rec) and DOT_ONLINE or DOT_OFFLINE)
                    local w = math.min(row.cells.name:GetStringWidth() or 0, COLS[2][4] - 16)
                    row.dot:ClearAllPoints()
                    row.dot:SetPoint("LEFT", row.cells.name, "LEFT", w + 4, 0)
                    row.dot:Show()
                end
                for _, key in ipairs({ "given", "weekGiven", "received", "weekReceived", "points" }) do
                    local cell = row.cells[key]
                    cell:SetText(DBB.Commas(rec[SHOWN_KEY[key] or key] or 0))
                    if key == st.sort then cell:SetTextColor(1, 0.82, 0) else cell:SetTextColor(1, 1, 1) end
                end
                row.mine:SetShown(rec.guid == me)
                row:Show()
            else
                row:Hide()
            end
        end
    end

    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, parent)
        row:SetSize(width - 8, ROW_H)
        row:SetPoint("TOPLEFT", 4, -94 - (i - 1) * ROW_H)
        local stripe = row:CreateTexture(nil, "BACKGROUND")
        stripe:SetAllPoints()
        stripe:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0)
        -- Online dot: green = heard from or seen in the last 10 minutes, red otherwise
        row.dot = CreateFrame("Frame", nil, row)
        row.dot:SetSize(12, 12)
        row.dot.tex = row.dot:CreateTexture(nil, "OVERLAY")
        row.dot.tex:SetAllPoints()
        row.dot:EnableMouse(true)
        row.dot:SetScript("OnEnter", function(self)
            local r = self:GetParent().rec
            if not r then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(StatusText(r))
            GameTooltip:Show()
        end)
        row.dot:SetScript("OnLeave", GameTooltip_Hide)
        row.mine = row:CreateTexture(nil, "BORDER")
        row.mine:SetAllPoints()
        row.mine:SetColorTexture(0.2, 0.6, 1, 0.15)
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        row.cells = {}
        for _, c in ipairs(COLS) do
            local fs = UI.Label(row, "", "GameFontHighlightSmall")
            fs:SetPoint("LEFT", c[3] - 4, 0)
            fs:SetWidth(c[4])
            if c[1] ~= "rank" and c[1] ~= "name" then fs:SetJustifyH("RIGHT") end
            fs:SetWordWrap(false)
            row.cells[c[1]] = fs
        end
        row:SetScript("OnEnter", function(self)
            local r = self.rec
            if not r then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(DBB.ClassColored(r.name or "?", r.class))
            if r.level and r.level > 0 then GameTooltip:AddLine("Level " .. r.level, 1, 1, 1) end
            if r.guild then GameTooltip:AddLine("<" .. r.guild .. ">", 0.25, 1, 0.25) end
            GameTooltip:AddDoubleLine("Given (lifetime / 7 days)",
                DBB.Commas(r.given or 0) .. " / " .. DBB.Commas(r.weekGivenNow or 0))
            GameTooltip:AddDoubleLine("Received (lifetime / 7 days)",
                DBB.Commas(r.received or 0) .. " / " .. DBB.Commas(r.weekReceivedNow or 0))
            GameTooltip:AddDoubleLine("Achievement points", DBB.Commas(r.points or 0))
            if not r.me then
                GameTooltip:AddLine(StatusText(r))
                GameTooltip:AddLine("Right-click to whisper or invite.", 0.6, 0.6, 0.6)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        UI.EnableNameMenu(row, function(self)
            local r = self.rec
            if r and not r.me then return r.name, r.sender or r.name, r.class end
        end)
        rows[i] = row
    end

    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel", function(_, delta)
        scrollOffset = scrollOffset - delta * 3
        UpdateRows()
    end)

    local emptyText = UI.Label(parent, "", "GameFontDisable")
    emptyText:SetPoint("TOPLEFT", 20, -130)
    emptyText:SetWidth(width - 40)
    emptyText:SetJustifyH("CENTER")

    local footer = UI.Label(parent, "", "GameFontDisableSmall")
    footer:SetPoint("BOTTOMLEFT", 6, 6)
    footer:SetWidth(width - 12)

    Rebuild = function()
        local st = St()
        data = DBB:BoardRows(st.tab, st.sort, st.class)
        for _, t in ipairs(tabs) do
            if t.key == st.tab then t:LockHighlight() else t:UnlockHighlight() end
        end
        for _, hd in ipairs(headers) do
            if hd.key == st.sort then hd.text:SetTextColor(1, 0.82, 0) else hd.text:SetTextColor(0.7, 0.7, 0.7) end
        end
        local hints = {
            nearby = "Nobody else here yet. Other Drive-By Buffs users in your zone show up within a few minutes.",
            guild = IsInGuild() and "No guildmates with Drive-By Buffs have checked in yet." or "You're not in a guild.",
            friends = "No friends with Drive-By Buffs have checked in yet.",
            all = "Nobody else seen yet.",
        }
        emptyText:SetText(#data <= 1 and hints[st.tab] or "")
        footer:SetText(string.format("%d %s on this board.  Scroll for more.  Right-click a name to whisper.",
            #data, #data == 1 and "player" or "players"))
        UpdateRows()
    end
    return Rebuild
end })
