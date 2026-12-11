-- Drive-By Buffs achievements: tiered stretch goals, stored per character.
-- Every value an achievement measures only ever goes up, so the earned tier is
-- always worked out from the value; the saved data just remembers dates.
local ADDON, ns = ...
local DBB = ns.DBB

local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV" }
local MAX_LEVEL = 60

local function CountKeys(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

local function Commas(n)
    local s = tostring(n)
    while true do
        local k
        s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then break end
    end
    return s
end
DBB.Commas = Commas

DBB.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

function DBB.ClassName(class)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class])
        or (class:sub(1, 1) .. class:sub(2):lower())
end

local function ClassLevelCount(s, class)
    local n = 0
    for lvl in pairs(s.classLevels and s.classLevels[class] or {}) do
        if lvl >= 1 and lvl <= MAX_LEVEL then n = n + 1 end
    end
    return n
end

local PLAYER_COUNTS = { 1, 10, 50, 100, 500, 1000, 5000, 10000, 25000, 50000, 100000 }
local UNIQUE_COUNTS = { 5, 10, 50, 100, 500, 1000, 5000, 10000, 25000, 50000, 100000 }

-- Each achievement: key, name, icon, desc (%s = goal), tiers, value(stats), category.
DBB.ACHIEVEMENTS = {
    -- Giving
    { key = "given", category = "Giving", name = "Drive-By", icon = "Interface\\Icons\\Spell_Holy_WordFortitude",
      desc = "Give %s drive-by buffs", tiers = PLAYER_COUNTS,
      value = function(s) return s.lifetime.given or 0 end },
    { key = "unique", category = "Giving", name = "Friendly Stranger", icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing02",
      desc = "Buff %s different players", tiers = UNIQUE_COUNTS,
      value = function(s) return s.uniqueGiven or 0 end },
    { key = "sameStreak", category = "Giving", name = "Guardian Angel", icon = "Interface\\Icons\\Spell_Holy_SealOfProtection",
      desc = "Buff the same player %s days in a row", tiers = { 2, 5, 7, 30, 90, 120, 365 },
      value = function(s) return s.bestSameStreak or 0 end },
    { key = "dayStreak", category = "Giving", name = "Daily Do-Gooder", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
      desc = "Give a drive-by buff %s days in a row", tiers = { 3, 7, 14, 30, 100, 365 },
      value = function(s) return s.bestDayStreak or 0 end },
    { key = "week", category = "Giving", name = "Busy Week", icon = "Interface\\Icons\\Ability_Rogue_Sprint",
      desc = "Give %s drive-by buffs within 7 days", tiers = { 25, 100, 250, 1000, 2500, 5000 },
      value = function(s) return s.bestWeek or 0 end },
    { key = "primeTime", category = "Giving", name = "Prime Time", icon = "Interface\\Icons\\Spell_Holy_Heal",
      desc = "Buff %s different players within 60 seconds", tiers = { 2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37 },
      value = function(s) return s.bestMinute or 0 end },
    { key = "thanks", category = "Giving", name = "Beloved", icon = "Interface\\Icons\\INV_ValentinesCard02",
      desc = "Get thanked %s times for your drive-by buffs", tiers = { 1, 5, 10, 25, 50, 100, 250, 500, 1000, 5000 },
      value = function(s) return s.lifetime.thanks or 0 end },
    { key = "scrolls", category = "Giving", name = "Scroll Slinger", icon = "Interface\\Icons\\INV_Scroll_07",
      desc = "Give %s scroll buffs to strangers", tiers = { 5, 25, 100, 500, 1000, 5000 },
      value = function(s) return s.lifetime.scrollsGiven or 0 end },
    { key = "variety", category = "Giving", name = "Jack of All Buffs", icon = "Interface\\Icons\\INV_Misc_Book_09",
      desc = "Give %s different kinds of buff (see the Buffery)", tiers = { 3, 5, 8, 12, 20, 30, 50 },
      value = function(s) return (DBB.BufferyCounts(s)) end },

    -- Receiving
    { key = "received", category = "Receiving", name = "Kindness of Strangers", icon = "Interface\\Icons\\Spell_Holy_HolyBolt",
      desc = "Receive %s drive-by buffs", tiers = { 10, 50, 100, 500, 1000, 5000, 10000, 25000, 50000, 100000 },
      value = function(s) return s.lifetime.received or 0 end },
    { key = "uniqueReceived", category = "Receiving", name = "Popular", icon = "Interface\\Icons\\Spell_Holy_MindVision",
      desc = "Get buffed by %s different players", tiers = UNIQUE_COUNTS,
      value = function(s) return s.uniqueReceived or 0 end },
    { key = "varietyReceived", category = "Receiving", name = "Buff Collector", icon = "Interface\\Icons\\INV_Misc_Bag_10",
      desc = "Get %s different kinds of buff (see the Buffery)", tiers = { 3, 5, 8, 12, 20, 30, 50 },
      value = function(s) return select(2, DBB.BufferyCounts(s)) end },
}

-- Class mastery: buff a player of every level of a class.
for _, class in ipairs(DBB.CLASSES) do
    table.insert(DBB.ACHIEVEMENTS, {
        key = "mastery_" .. class, category = "Class Mastery", class = class,
        name = DBB.ClassName(class) .. " Mastery",
        desc = "Buff a " .. DBB.ClassName(class) .. " of every level from 1 to %s", tiers = { MAX_LEVEL },
        value = function(s) return ClassLevelCount(s, class) end,
    })
end
table.insert(DBB.ACHIEVEMENTS, {
    key = "classMastery", category = "Class Mastery", name = "Class Mastery",
    icon = "Interface\\Icons\\INV_Misc_Book_11",
    desc = "Earn every class mastery (%s classes)", tiers = { #DBB.CLASSES },
    value = function(s)
        local n = 0
        for _, class in ipairs(DBB.CLASSES) do
            if ClassLevelCount(s, class) >= MAX_LEVEL then n = n + 1 end
        end
        return n
    end,
})

-- Explorer: buff a stranger in every zone of a continent. Zones are matched by
-- map ID, or by name in case this client numbers its maps differently.
DBB.ZONES = {
    kalimdor = { name = "Kalimdor", zones = {
        { 1440, "Ashenvale" }, { 1447, "Azshara" }, { 1439, "Darkshore" }, { 1457, "Darnassus" },
        { 1443, "Desolace" }, { 1411, "Durotar" }, { 1445, "Dustwallow Marsh" }, { 1448, "Felwood" },
        { 1444, "Feralas" }, { 1450, "Moonglade" }, { 1412, "Mulgore" }, { 1454, "Orgrimmar" },
        { 1451, "Silithus" }, { 1442, "Stonetalon Mountains" }, { 1446, "Tanaris" }, { 1438, "Teldrassil" },
        { 1413, "The Barrens" }, { 1441, "Thousand Needles" }, { 1456, "Thunder Bluff" },
        { 1449, "Un'Goro Crater" }, { 1452, "Winterspring" },
    } },
    eastern = { name = "the Eastern Kingdoms", zones = {
        { 1416, "Alterac Mountains" }, { 1417, "Arathi Highlands" }, { 1418, "Badlands" },
        { 1419, "Blasted Lands" }, { 1428, "Burning Steppes" }, { 1430, "Deadwind Pass" },
        { 1426, "Dun Morogh" }, { 1431, "Duskwood" }, { 1423, "Eastern Plaguelands" },
        { 1429, "Elwynn Forest" }, { 1424, "Hillsbrad Foothills" }, { 1455, "Ironforge" },
        { 1432, "Loch Modan" }, { 1433, "Redridge Mountains" }, { 1427, "Searing Gorge" },
        { 1421, "Silverpine Forest" }, { 1453, "Stormwind City" }, { 1434, "Stranglethorn Vale" },
        { 1435, "Swamp of Sorrows" }, { 1425, "The Hinterlands" }, { 1420, "Tirisfal Glades" },
        { 1458, "Undercity" }, { 1422, "Western Plaguelands" }, { 1436, "Westfall" }, { 1437, "Wetlands" },
    } },
}

local function ZoneDisplayName(z)
    if C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, z[1])
        if ok and type(info) == "table" and type(info.name) == "string" and not DBB.IsSecret(info.name) then
            return info.name
        end
    end
    return z[2]
end

local function ZoneDone(s, z)
    local ids, names = s.zones or {}, s.zoneNames or {}
    return ids[z[1]] or names[z[2]] or names[ZoneDisplayName(z)] or false
end

function DBB.ZoneCount(s, continent)
    local n = 0
    for _, z in ipairs(DBB.ZONES[continent].zones) do
        if ZoneDone(s, z) then n = n + 1 end
    end
    return n
end

-- Zones of a continent you haven't buffed anyone in yet.
function DBB.MissingZones(continent, stats)
    stats = stats or DBB.cdb
    local out = {}
    for _, z in ipairs(DBB.ZONES[continent].zones) do
        if not ZoneDone(stats, z) then out[#out + 1] = ZoneDisplayName(z) end
    end
    table.sort(out)
    return table.concat(out, ", ")
end

for _, key in ipairs({ "kalimdor", "eastern" }) do
    local c = DBB.ZONES[key]
    table.insert(DBB.ACHIEVEMENTS, {
        key = "zones_" .. key, category = "Explorer", continent = key,
        name = key == "kalimdor" and "Kalimdor Drive-Thru" or "Eastern Kingdoms Drive-Thru",
        icon = key == "kalimdor" and "Interface\\Icons\\INV_Misc_Map_01" or "Interface\\Icons\\INV_Misc_Map02",
        desc = "Buff a stranger in all %s zones of " .. c.name, tiers = { #c.zones },
        value = function(s) return DBB.ZoneCount(s, key) end,
    })
end
table.insert(DBB.ACHIEVEMENTS, {
    key = "worldWide", category = "Explorer", name = "World Wide Buff",
    icon = "Interface\\Icons\\INV_Misc_Spyglass_02",
    desc = "Earn both Drive-Thru achievements", tiers = { 2 },
    value = function(s)
        local n = 0
        for _, key in ipairs({ "kalimdor", "eastern" }) do
            if DBB.ZoneCount(s, key) >= #DBB.ZONES[key].zones then n = n + 1 end
        end
        return n
    end,
})

-- Secret: hidden until earned.
table.insert(DBB.ACHIEVEMENTS, {
    key = "creator", category = "Secret", secret = true, name = "Met the Maker",
    icon = "Interface\\Icons\\Spell_Fire_Fire",
    desc = "Buff Bobby Flays, the creator of Drive-By Buffs", tiers = { 1 },
    value = function(s) return s.buffedCreator and 1 or 0 end,
})

DBB.ACHIEVEMENT_CATEGORIES = { "Giving", "Receiving", "Class Mastery", "Explorer", "Secret" }

-- Short codes for sharing achievements with other players (inspect).
local CODES = {
    given = "gv", unique = "un", sameStreak = "ss", dayStreak = "ds", week = "wk", scrolls = "sc",
    variety = "va", received = "rc", uniqueReceived = "ur", varietyReceived = "vr",
    classMastery = "cm", creator = "cr", primeTime = "pt", thanks = "ty",
    zones_kalimdor = "zk", zones_eastern = "ze", worldWide = "zw",
}
DBB.ACHIEVEMENT_BY_CODE = {}
for i, class in ipairs(DBB.CLASSES) do CODES["mastery_" .. class] = "m" .. i end
for _, a in ipairs(DBB.ACHIEVEMENTS) do
    a.code = CODES[a.key] or a.key
    DBB.ACHIEVEMENT_BY_CODE[a.code] = a
end

function DBB.TierName(a, tier)
    if tier < 1 or #a.tiers == 1 then return a.name end
    return a.name .. " " .. (ROMAN[tier] or tostring(tier))
end

function DBB.TierDesc(a, tier)
    local goal = a.tiers[math.min(math.max(tier, 1), #a.tiers)]
    return string.format(a.desc, Commas(goal))
end

local function EarnedTier(a, v)
    local tier = 0
    while a.tiers[tier + 1] and v >= a.tiers[tier + 1] do tier = tier + 1 end
    return tier
end

-- Progress for an achievement: earned tier, value, next goal (nil when complete).
function DBB:AchievementProgress(a, stats)
    stats = stats or DBB.cdb
    local v = a.value(stats)
    local earned = EarnedTier(a, v)
    return earned, v, a.tiers[earned + 1]
end

-- When a tier was earned (time) or nil.
function DBB:TierDate(a, tier, stats)
    stats = stats or DBB.cdb
    local rec = stats.achievements[a.key]
    if not rec then return nil end
    if rec.dates and rec.dates[tier] then return rec.dates[tier] end
    if rec.tier == tier then return rec.t end
end

-- Total tiers earned (shown to other players).
function DBB:AchievementTiers(stats)
    stats = stats or DBB.cdb
    local n = 0
    for _, a in ipairs(DBB.ACHIEVEMENTS) do n = n + (DBB:AchievementProgress(a, stats)) end
    return n
end

-- Levels of a class you haven't buffed yet, as compact ranges ("1-4, 7, 9-60").
function DBB.MissingLevels(class, stats)
    stats = stats or DBB.cdb
    local have = stats.classLevels and stats.classLevels[class] or {}
    local out, start = {}, nil
    for lvl = 1, MAX_LEVEL + 1 do
        local missing = lvl <= MAX_LEVEL and not have[lvl]
        if missing and not start then start = lvl end
        if not missing and start then
            out[#out + 1] = (start == lvl - 1) and tostring(start) or (start .. "-" .. (lvl - 1))
            start = nil
        end
    end
    return table.concat(out, ", ")
end

local function IconOf(a)
    if a.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[a.class] then
        return "Interface\\TargetingFrame\\UI-Classes-Circles", CLASS_ICON_TCOORDS[a.class]
    end
    return a.icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end
DBB.AchievementIcon = IconOf

-- Award newly reached tiers (dated). announce = print them to chat.
function DBB:CheckAchievements(announce)
    local stats = DBB.cdb
    if not stats then return end
    local any = false
    local now = time()
    for _, a in ipairs(DBB.ACHIEVEMENTS) do
        local tier = EarnedTier(a, a.value(stats))
        local rec = stats.achievements[a.key]
        if rec and rec.t and not rec.dates then rec.dates = { [rec.tier] = rec.t } end -- older saves
        local had = rec and rec.tier or 0
        if tier > had then
            rec = rec or {}
            rec.dates = rec.dates or {}
            for t = had + 1, tier do rec.dates[t] = rec.dates[t] or now end
            rec.tier, rec.t = tier, now
            stats.achievements[a.key] = rec
            any = true
            if announce then
                if DBB.ShowAchievementToast then DBB:ShowAchievementToast(a, tier) end
                local icon = a.class and "" or ("|T" .. (a.icon or "") .. ":16|t ")
                DBB.Print(string.format("|cffffd100%s earned:|r %s%s  -  %s",
                    a.secret and "Secret achievement" or "Achievement", icon, DBB.TierName(a, tier), DBB.TierDesc(a, tier)))
                if PlaySound and SOUNDKIT and SOUNDKIT.UI_PERSONAL_ACHIEVEMENT_EARNED then
                    PlaySound(SOUNDKIT.UI_PERSONAL_ACHIEVEMENT_EARNED)
                elseif PlaySound and SOUNDKIT and SOUNDKIT.LEVELUP then
                    PlaySound(SOUNDKIT.LEVELUP)
                end
            end
        end
    end
    if any and DBB.OnStatsChanged then DBB.OnStatsChanged() end
end

---------------------------------------------------------------------------
-- Achievements page
---------------------------------------------------------------------------

local ROW_H = 58
local focusRow -- set when the page is built

-- Open the Achievements tab scrolled to one achievement (popup / Up next click).
function DBB:FocusAchievement(key)
    DBB:ShowWindow("achievements")
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function() if focusRow then focusRow(key) end end)
    elseif focusRow then
        focusRow(key)
    end
end
local HEADER_H = 26
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t"
local OPEN = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t"

local function ShowTooltip(owner, a)
    local earned, v, nextGoal = DBB:AchievementProgress(a)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(a.name, 1, 0.82, 0)
    -- Earned tiers, with dates
    for t = 1, earned do
        local when = DBB:TierDate(a, t)
        GameTooltip:AddDoubleLine(CHECK .. " " .. DBB.TierName(a, t) .. "  |cffaaaaaa" .. DBB.TierDesc(a, t) .. "|r",
            when and date("%b %d, %Y", when) or "", 1, 1, 1, 0.6, 0.8, 1)
    end
    -- The next tier only; later ones stay hidden until earned
    if nextGoal then
        GameTooltip:AddDoubleLine(OPEN .. " " .. DBB.TierName(a, earned + 1) .. "  |cffaaaaaa" .. DBB.TierDesc(a, earned + 1) .. "|r",
            Commas(v) .. " / " .. Commas(nextGoal), 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
        if a.tiers[earned + 2] then
            GameTooltip:AddLine("More tiers unlock as you go.", 0.5, 0.5, 0.5)
        end
    end
    if a.class and nextGoal then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Levels still to buff: " .. DBB.MissingLevels(a.class), 0.8, 0.8, 0.8, true)
    end
    if a.continent and nextGoal then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Zones still to go: " .. DBB.MissingZones(a.continent), 0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
end

table.insert(DBB.PAGES, { key = "achievements", title = "Achievements", build = function(parent, width)
    local UI = DBB.UI
    local summary = UI.Label(parent, "", "GameFontNormalLarge")
    summary:SetPoint("TOPLEFT", 8, -8)
    local note = UI.Label(parent, "Stretch goals for this character. Hover one to see the tiers you've earned and what's next.",
        "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -3)

    local scroll, content = UI.Scroll(parent)
    scroll:SetPoint("TOPLEFT", 0, -44)
    scroll:SetPoint("BOTTOMRIGHT", -24, 0)
    local cw = width - 30
    content:SetSize(cw, 100)

    local headers = {}
    for _, cat in ipairs(DBB.ACHIEVEMENT_CATEGORIES) do
        local h = UI.Label(content, cat, "GameFontNormal")
        headers[cat] = h
    end

    local rows = {}
    for i, a in ipairs(DBB.ACHIEVEMENTS) do
        local r = CreateFrame("Frame", nil, content)
        r:SetSize(cw - 8, ROW_H - 4)
        local bg = r:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(1, 1, 1, 0.04)
        r.icon = UI.Icon(r, 40)
        r.icon:SetPoint("LEFT", 8, 0)
        local tex, coords = IconOf(a)
        r.icon:SetTexture(tex)
        if coords then r.icon:SetTexCoord(unpack(coords)) end
        r.title = UI.Label(r, "", "GameFontNormal")
        r.title:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -2)
        r.desc = UI.Label(r, "", "GameFontHighlightSmall")
        r.desc:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -4)
        -- Keep text clear of the progress bar (200 wide on the right); long goals wrap.
        local textW = (cw - 8) - 58 - 220
        r.title:SetWidth(textW)
        r.title:SetWordWrap(false)
        r.desc:SetWidth(textW)
        r.desc:SetWordWrap(true)
        if r.desc.SetMaxLines then r.desc:SetMaxLines(2) end
        r.when = UI.Label(r, "", "GameFontDisableSmall")
        r.when:SetPoint("TOPRIGHT", -10, -8)
        r.when:SetJustifyH("RIGHT")

        local bar = CreateFrame("StatusBar", nil, r)
        bar:SetSize(200, 12)
        bar:SetPoint("BOTTOMRIGHT", -10, 10)
        bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        local barBg = bar:CreateTexture(nil, "BACKGROUND")
        barBg:SetAllPoints()
        barBg:SetColorTexture(0, 0, 0, 0.5)
        bar.text = UI.Label(bar, "", "GameFontHighlightSmall")
        bar.text:SetPoint("CENTER")
        bar.text:SetJustifyH("CENTER")
        r.bar = bar

        -- Gold glow used when a popup or "Up next" sends you here
        r.glow = r:CreateTexture(nil, "BORDER")
        r.glow:SetAllPoints()
        r.glow:SetColorTexture(1, 0.82, 0, 0.25)
        r.glow:Hide()

        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self) ShowTooltip(self, a) end)
        r:SetScript("OnLeave", GameTooltip_Hide)
        r.a = a
        rows[i] = r
    end

    -- Scroll to one achievement and make it glow for a few seconds.
    focusRow = function(key)
        for _, r in ipairs(rows) do
            if r.a.key == key and r:IsShown() and r.y then
                local maxScroll = math.max(0, content:GetHeight() - scroll:GetHeight())
                scroll:SetVerticalScroll(math.min(maxScroll, math.max(0, r.y - 40)))
                r.glow:Show()
                r.glow:SetAlpha(1)
                local left = 3
                r:SetScript("OnUpdate", function(self, dt)
                    left = left - dt
                    self.glow:SetAlpha(math.max(0, math.min(1, left)))
                    if left <= 0 then self.glow:Hide(); self:SetScript("OnUpdate", nil) end
                end)
                return
            end
        end
    end

    return function()
        local s = DBB.cdb
        local total = DBB:AchievementTiers()
        summary:SetText(string.format("%d achievement %s", total, total == 1 and "point" or "points"))
        -- Lay out by category; the secret one only appears once earned.
        local y = 0
        for _, cat in ipairs(DBB.ACHIEVEMENT_CATEGORIES) do
            local shown = {}
            for _, r in ipairs(rows) do
                if r.a.category == cat then
                    local earned = DBB:AchievementProgress(r.a)
                    if r.a.secret and earned == 0 then r:Hide() else shown[#shown + 1] = r end
                end
            end
            local h = headers[cat]
            if #shown > 0 then
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", 4, -y - 6)
                h:Show()
                y = y + HEADER_H
                for _, r in ipairs(shown) do
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", 4, -y)
                    r.y = y
                    r:Show()
                    y = y + ROW_H
                end
            else
                h:Hide()
            end
        end
        content:SetHeight(math.max(y, 10))
        content:SetWidth(math.max(scroll:GetWidth(), 100))

        for _, r in ipairs(rows) do
            local a = r.a
            local earned, v, nextGoal = DBB:AchievementProgress(a)
            r.icon:SetDesaturated(earned == 0)
            r.icon:SetAlpha(earned == 0 and 0.6 or 1)
            if earned > 0 then
                r.title:SetText(DBB.TierName(a, earned))
                r.title:SetTextColor(1, 0.82, 0)
                local when = DBB:TierDate(a, earned, s)
                r.when:SetText(when and ("Earned " .. date("%b %d, %Y", when)) or "")
            else
                r.title:SetText(a.name)
                r.title:SetTextColor(0.6, 0.6, 0.6)
                r.when:SetText("")
            end
            if nextGoal then
                r.desc:SetText((earned > 0 and "Next: " or "") .. string.format(a.desc, Commas(nextGoal)))
                r.bar:SetMinMaxValues(0, nextGoal)
                r.bar:SetValue(math.min(v, nextGoal))
                r.bar.text:SetText(Commas(v) .. " / " .. Commas(nextGoal))
                r.bar:SetStatusBarColor(0.2, 0.7, 1)
            else
                r.desc:SetText(DBB.TierDesc(a, earned))
                r.bar:SetMinMaxValues(0, 1)
                r.bar:SetValue(1)
                r.bar.text:SetText("Complete!")
                r.bar:SetStatusBarColor(1, 0.82, 0)
            end
        end
    end
end })
