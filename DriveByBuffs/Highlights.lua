-- Drive-By Buffs: personal highlights page (the landing page).
local ADDON, ns = ...
local DBB = ns.DBB
local UI = DBB.UI

local BUFF_ROWS = 4
local GIVER_ROWS = 4
local RECENT_ROWS = 5
local NEXT_ROWS = 3
local ROW_H = 20
local TILE_W = 112

local GOLD = { 1, 0.82, 0 }
local BLUE = { 0.25, 0.65, 1 }

local function Hex(c) return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

local function Ago(t)
    local s = time() - (t or 0)
    if s < 60 then return "now" end
    if s < 3600 then return math.floor(s / 60) .. "m ago" end
    if s < 86400 then return math.floor(s / 3600) .. "h ago" end
    return math.floor(s / 86400) .. "d ago"
end

local function Tile(parent, label)
    local t = CreateFrame("Frame", nil, parent)
    t:SetSize(TILE_W, 56)
    local bg = t:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.05)
    t.value = UI.Label(t, "0", "GameFontNormalHuge")
    t.value:SetPoint("TOP", 0, -8)
    t.value:SetJustifyH("CENTER")
    t.label = UI.Label(t, label, "GameFontHighlightSmall")
    t.label:SetPoint("BOTTOM", 0, 8)
    t.label:SetJustifyH("CENTER")
    return t
end

-- Section header with a divider line under it.
local function Header(parent, text, width)
    local h = UI.Label(parent, text, "GameFontNormal")
    local line = UI.Divider(parent, width)
    line:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -3)
    return h
end

-- A list of buffs with icon, name, lifetime and 7-day counts.
local function BuffList(parent, title, width)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(width, 22 + BUFF_ROWS * ROW_H + 14)
    local h = Header(box, title, width)
    h:SetPoint("TOPLEFT", 0, 0)
    local c1 = UI.Label(box, "Lifetime", "GameFontDisableSmall")
    c1:SetPoint("TOPRIGHT", -50, -2)
    local c2 = UI.Label(box, "7 days", "GameFontDisableSmall")
    c2:SetPoint("TOPRIGHT", -2, -2)
    box.rows = {}
    for i = 1, BUFF_ROWS do
        local r = CreateFrame("Frame", nil, box)
        r:SetSize(width, ROW_H)
        r:SetPoint("TOPLEFT", 0, -22 - (i - 1) * ROW_H)
        r.icon = UI.Icon(r, 16)
        r.icon:SetPoint("LEFT", 0, 0)
        r.name = UI.Label(r, "", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.name:SetWidth(width - 120)
        r.name:SetWordWrap(false)
        r.life = UI.Label(r, "", "GameFontHighlightSmall")
        r.life:SetPoint("RIGHT", -50, 0)
        r.life:SetJustifyH("RIGHT")
        r.week = UI.Label(r, "", "GameFontHighlightSmall")
        r.week:SetPoint("RIGHT", -2, 0)
        r.week:SetJustifyH("RIGHT")
        box.rows[i] = r
    end
    box.empty = UI.Label(box, "", "GameFontDisableSmall")
    box.empty:SetPoint("TOPLEFT", 0, -26)
    box.more = UI.Label(box, "", "GameFontDisableSmall")
    box.more:SetPoint("TOPLEFT", 0, -22 - BUFF_ROWS * ROW_H)

    function box:Update(rows, emptyText)
        for i, r in ipairs(self.rows) do
            local d = rows[i]
            if d then
                r.icon:SetTexture(d[4])
                r.name:SetText(d[1])
                r.life:SetText(DBB.Commas(d[2]))
                r.week:SetText(d[3] > 0 and DBB.Commas(d[3]) or "|cff666666-|r")
                r:Show()
            else
                r:Hide()
            end
        end
        self.empty:SetText(#rows == 0 and emptyText or "")
        self.more:SetText(#rows > BUFF_ROWS and string.format("+ %d more (see the Buffery)", #rows - BUFF_ROWS) or "")
    end
    return box
end

-- Bar chart of given/received for the last 7 days.
local function WeekChart(parent, width)
    local box = CreateFrame("Frame", nil, parent)
    local chartH = 84
    box:SetSize(width, 22 + chartH + 16)
    local h = Header(box, "Last 7 days", width)
    h:SetPoint("TOPLEFT", 0, 0)
    local legend = UI.Label(box, Hex(GOLD) .. "Given|r   " .. Hex(BLUE) .. "Received|r", "GameFontDisableSmall")
    legend:SetPoint("TOPRIGHT", -2, -2)
    local groupW = width / 7
    local barW = math.min(14, (groupW - 8) / 2)
    box.groups = {}
    for i = 1, 7 do
        local g = {}
        local cx = (i - 0.5) * groupW
        g.given = box:CreateTexture(nil, "ARTWORK")
        g.given:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)
        g.given:SetWidth(barW)
        g.given:SetPoint("BOTTOMRIGHT", box, "BOTTOMLEFT", cx - 1, 16)
        g.recv = box:CreateTexture(nil, "ARTWORK")
        g.recv:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], 0.9)
        g.recv:SetWidth(barW)
        g.recv:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", cx + 1, 16)
        g.gNum = UI.Label(box, "", "GameFontHighlightSmall")
        g.gNum:SetPoint("BOTTOM", g.given, "TOP", 0, 2)
        g.rNum = UI.Label(box, "", "GameFontHighlightSmall")
        g.rNum:SetPoint("BOTTOM", g.recv, "TOP", 0, 2)
        g.day = UI.Label(box, "", "GameFontDisableSmall")
        g.day:SetPoint("BOTTOM", box, "BOTTOMLEFT", cx, 2)
        g.day:SetJustifyH("CENTER")
        box.groups[i] = g
    end
    local base = box:CreateTexture(nil, "BORDER")
    base:SetColorTexture(1, 1, 1, 0.15)
    base:SetHeight(1)
    base:SetPoint("BOTTOMLEFT", 0, 15)
    base:SetPoint("BOTTOMRIGHT", 0, 15)

    function box:Update(stats)
        local dg, dr = DBB.WeekDays(stats) -- today first
        local max = 1
        for i = 1, 7 do max = math.max(max, dg[i], dr[i]) end
        local barMax = chartH - 18
        local now = time()
        for i = 1, 7 do
            local back = 7 - i -- days ago; oldest on the left
            local g, r = dg[back + 1], dr[back + 1]
            local grp = self.groups[i]
            grp.given:SetHeight(math.max(1, g / max * barMax))
            grp.recv:SetHeight(math.max(1, r / max * barMax))
            grp.given:SetAlpha(g > 0 and 1 or 0.25)
            grp.recv:SetAlpha(r > 0 and 1 or 0.25)
            grp.gNum:SetText(g > 0 and g or "")
            grp.rNum:SetText(r > 0 and r or "")
            grp.day:SetText(back == 0 and "Today" or date("%a", now - back * 86400))
        end
    end
    return box
end

-- The achievements you're closest to finishing.
local function UpNext(stats, n)
    local list = {}
    for _, a in ipairs(DBB.ACHIEVEMENTS) do
        if not a.secret then
            local earned, v, nextGoal = DBB:AchievementProgress(a, stats)
            if nextGoal then
                local prevGoal = a.tiers[earned] or 0
                local frac = (v - prevGoal) / math.max(1, nextGoal - prevGoal)
                list[#list + 1] = { a = a, tier = earned + 1, v = v, goal = nextGoal, frac = frac }
            end
        end
    end
    table.sort(list, function(x, y)
        if x.frac ~= y.frac then return x.frac > y.frac end
        return (x.goal - x.v) < (y.goal - y.v)
    end)
    while #list > n do table.remove(list) end
    return list
end

table.insert(DBB.PAGES, { key = "highlights", title = "Highlights", build = function(parent, width)
    -- Character portrait next to the name
    local portrait = parent:CreateTexture(nil, "ARTWORK")
    portrait:SetSize(38, 38)
    portrait:SetPoint("TOPLEFT", 8, -2)

    local who = UI.Label(parent, "", "GameFontNormalLarge")
    who:SetPoint("TOPLEFT", portrait, "TOPRIGHT", 10, -2)
    local sub = UI.Label(parent, "", "GameFontDisableSmall")
    sub:SetPoint("TOPLEFT", who, "BOTTOMLEFT", 0, -3)

    -- Big numbers
    local tiles = {
        Tile(parent, "Given, lifetime"), Tile(parent, "Given, 7 days"),
        Tile(parent, "Received, lifetime"), Tile(parent, "Received, 7 days"),
        Tile(parent, "Achievement points"),
    }
    local gap = (width - 16 - #tiles * TILE_W) / (#tiles - 1)
    for i, t in ipairs(tiles) do
        t:SetPoint("TOPLEFT", 8 + (i - 1) * (TILE_W + gap), -46)
    end

    local extras = UI.Label(parent, "", "GameFontHighlightSmall")
    extras:SetPoint("TOPLEFT", 8, -110)
    extras:SetWidth(width - 16)

    local colW = math.floor((width - 16 - 24) / 2)
    local leftX, rightX = 8, 8 + colW + 24

    -- Left column: buffs given, buffs gotten, recent drive-bys
    local givenList = BuffList(parent, "Buffs you give", colW)
    givenList:SetPoint("TOPLEFT", leftX, -136)
    local gotList = BuffList(parent, "Buffs you get", colW)
    gotList:SetPoint("TOPLEFT", givenList, "BOTTOMLEFT", 0, -8)

    local recentY = -136 - 2 * (givenList:GetHeight() + 8)
    local rh = Header(parent, "Recent drive-bys", colW)
    rh:SetPoint("TOPLEFT", leftX, recentY)
    local recent = {}
    for i = 1, RECENT_ROWS do
        local r = CreateFrame("Frame", nil, parent)
        r:SetSize(colW, ROW_H)
        r:SetPoint("TOPLEFT", leftX, recentY - 22 - (i - 1) * ROW_H)
        r.icon = UI.Icon(r, 16)
        r.icon:SetPoint("LEFT", 0, 0)
        r.text = UI.Label(r, "", "GameFontHighlightSmall")
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.text:SetWidth(colW - 70)
        r.text:SetWordWrap(false)
        r.when = UI.Label(r, "", "GameFontDisableSmall")
        r.when:SetPoint("RIGHT", -2, 0)
        r.when:SetJustifyH("RIGHT")
        recent[i] = r
    end
    local recentEmpty = UI.Label(parent, "Nothing yet. Go buff a stranger!", "GameFontDisableSmall")
    recentEmpty:SetPoint("TOPLEFT", leftX, recentY - 26)

    -- Right column: week chart, up next, top givers
    local chart = WeekChart(parent, colW)
    chart:SetPoint("TOPLEFT", rightX, -136)

    local nextY = -136 - chart:GetHeight() - 10
    local nh = Header(parent, "Up next", colW)
    nh:SetPoint("TOPLEFT", rightX, nextY)
    local nextRows = {}
    for i = 1, NEXT_ROWS do
        local r = CreateFrame("Button", nil, parent)
        r:SetSize(colW, 30)
        r:SetPoint("TOPLEFT", rightX, nextY - 22 - (i - 1) * 32)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.06)
        r.icon = UI.Icon(r, 26)
        r.icon:SetPoint("LEFT", 0, 0)
        r.name = UI.Label(r, "", "GameFontHighlightSmall")
        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 0)
        r.name:SetWidth(colW - 40)
        r.name:SetWordWrap(false)
        local bar = CreateFrame("StatusBar", nil, r)
        bar:SetSize(colW - 40, 10)
        bar:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, 0)
        bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        bar:SetStatusBarColor(0.2, 0.7, 1)
        local bbg = bar:CreateTexture(nil, "BACKGROUND")
        bbg:SetAllPoints()
        bbg:SetColorTexture(0, 0, 0, 0.5)
        bar.text = UI.Label(bar, "", "GameFontHighlightSmall")
        bar.text:SetPoint("CENTER")
        bar.text:SetJustifyH("CENTER")
        r.bar = bar
        r:SetScript("OnClick", function(self)
            if self.a and DBB.FocusAchievement then DBB:FocusAchievement(self.a.key) end
        end)
        r:SetScript("OnEnter", function(self)
            if not self.a then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(DBB.TierName(self.a, self.tier), 1, 0.82, 0)
            GameTooltip:AddLine(DBB.TierDesc(self.a, self.tier), 1, 1, 1, true)
            GameTooltip:AddLine("Click to see it in Achievements.", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", GameTooltip_Hide)
        nextRows[i] = r
    end

    local giversY = nextY - 22 - NEXT_ROWS * 32 - 8
    local gh = Header(parent, "Players who buff you the most", colW)
    gh:SetPoint("TOPLEFT", rightX, giversY)
    local givers = {}
    for i = 1, GIVER_ROWS do
        local r = CreateFrame("Button", nil, parent)
        r:SetSize(colW, ROW_H)
        r:SetPoint("TOPLEFT", rightX, giversY - 22 - (i - 1) * ROW_H)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        r.rank = UI.Label(r, "", "GameFontDisableSmall")
        r.rank:SetPoint("LEFT", 0, 0)
        r.rank:SetWidth(14)
        r.name = UI.Label(r, "", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 16, 0)
        r.name:SetWidth(colW - 110)
        r.name:SetWordWrap(false)
        r.icon = UI.Icon(r, 16)
        r.icon:SetPoint("RIGHT", -56, 0)
        r.count = UI.Label(r, "", "GameFontHighlightSmall")
        r.count:SetPoint("RIGHT", -2, 0)
        r.count:SetJustifyH("RIGHT")
        UI.EnableNameMenu(r, function(self)
            local d = self.data
            if d then return d[1], d[3], d[2] end
        end)
        r:SetScript("OnEnter", function(self)
            local d = self.data
            if not d then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(DBB.ClassColored(d[1], d[2]))
            GameTooltip:AddLine(string.format("Buffed you %d %s", d[4], d[4] == 1 and "time" or "times"), 1, 1, 1)
            if d[5] then GameTooltip:AddLine("Favorite: " .. d[5] .. " x" .. d[6], 0.8, 0.8, 0.8) end
            GameTooltip:AddLine("Right-click to whisper or invite.", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", GameTooltip_Hide)
        givers[i] = r
    end
    local giversEmpty = UI.Label(parent, "Nobody yet. Strangers who buff you show up here.", "GameFontDisableSmall")
    giversEmpty:SetPoint("TOPLEFT", rightX, giversY - 26)

    return function()
        local s = DBB.cdb
        local me = DBB:MyRecord()
        if SetPortraitTexture then pcall(SetPortraitTexture, portrait, "player") end
        who:SetText(DBB.ClassColored(me.name or UnitName("player"), me.class))
        local guild = GetGuildInfo("player")
        sub:SetText(string.format("Level %d%s", UnitLevel("player"), guild and ("  -  <" .. guild .. ">") or ""))

        local wg, wr = DBB.WeekTotals(s)
        local vals = { s.lifetime.given, wg, s.lifetime.received, wr, DBB:AchievementTiers() }
        for i, t in ipairs(tiles) do t.value:SetText(DBB.Commas(vals[i] or 0)) end

        local today = DBB.DayNumber()
        local streak = (s.dayStreak and s.dayStreak.d >= today - 1) and s.dayStreak.s or 0
        local bg, br = DBB.BufferyCounts(s)
        local parts = {
            string.format("|cffffd100%s|r players buffed", DBB.Commas(s.uniqueGiven or 0)),
            string.format("|cffffd100%d|r %s in a row (best %d)", streak, streak == 1 and "day" or "days", s.bestDayStreak or 0),
            string.format("Buffery: |cffffd100%d|r given, |cffffd100%d|r gotten", bg, br),
            string.format("|cffffd100%s|r %s", DBB.Commas(s.lifetime.thanks or 0), (s.lifetime.thanks or 0) == 1 and "thank-you" or "thank-yous"),
        }
        extras:SetText(table.concat(parts, "   |cff666666-|r   "))

        givenList:Update(DBB.BuffBreakdown(s, "given"), "None yet. Go buff a stranger!")
        gotList:Update(DBB.BuffBreakdown(s, "received"), "None yet.")
        chart:Update(s)

        -- Recent drive-bys (repeats shown greyed)
        for i, r in ipairs(recent) do
            local e = s.recent[i]
            if e then
                r.icon:SetTexture(DBB:BuffIcon(s, e.buff))
                local who2 = DBB.ClassColored(e.name or "?", e.class)
                local text = e.dir == "given" and string.format("%s on %s", e.buff, who2)
                    or string.format("%s from %s", e.buff, who2)
                if not e.counted then text = "|cff888888" .. text .. " (repeat)|r" end
                r.text:SetText(text)
                r.icon:SetDesaturated(not e.counted)
                r.when:SetText(Ago(e.t))
                r:Show()
            else
                r:Hide()
            end
        end
        recentEmpty:SetShown(#s.recent == 0)

        -- Up next
        local nx = UpNext(s, NEXT_ROWS)
        for i, r in ipairs(nextRows) do
            local e = nx[i]
            r.a, r.tier = e and e.a, e and e.tier
            if e then
                local tex, coords = DBB.AchievementIcon(e.a)
                r.icon:SetTexture(tex)
                if coords then r.icon:SetTexCoord(unpack(coords)) else r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
                r.name:SetText(DBB.TierName(e.a, e.tier) .. "  |cff888888" .. DBB.TierDesc(e.a, e.tier) .. "|r")
                r.bar:SetMinMaxValues(0, e.goal)
                r.bar:SetValue(math.min(e.v, e.goal))
                r.bar.text:SetText(DBB.Commas(e.v) .. " / " .. DBB.Commas(e.goal))
                r:Show()
            else
                r:Hide()
            end
        end

        -- Top givers
        local top = DBB.TopGivers(s, GIVER_ROWS)
        for i, r in ipairs(givers) do
            local d = top[i]
            r.data = d
            if d then
                r.rank:SetText(i)
                r.name:SetText(DBB.ClassColored(d[1], d[2]))
                if d[5] then r.icon:SetTexture(DBB:BuffIcon(s, d[5])); r.icon:Show() else r.icon:Hide() end
                r.count:SetText(DBB.Commas(d[4]) .. (d[4] == 1 and " buff" or " buffs"))
                r:Show()
            else
                r:Hide()
            end
        end
        giversEmpty:SetShown(#top == 0)
    end
end })
