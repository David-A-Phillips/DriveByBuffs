-- Drive-By Buffs Forever: count the buffs you give to (and get from) players
-- outside your group, and compare with other addon users nearby, in your
-- guild and on your friends list.
local ADDON, ns = ...

local DBB = {}
ns.DBB = DBB
_G.DriveByBuffs = DBB

local PREFIX = "|cff33ccffDrive-By Buffs:|r "

-- A repeat buff on the same player with the same spell only counts once
-- this fraction of the buff's duration has passed.
DBB.REPEAT_FRACTION = 0.9
local DEFAULT_DURATION = 600   -- seconds, when we can't tell how long a buff lasts
local RECENT_MAX = 50
local KEEP_DAYS = 8            -- daily buckets kept (7-day window + today)

---------------------------------------------------------------------------
-- Buff list
---------------------------------------------------------------------------

-- { spellID (any rank, used to get the localized name), English name, duration in seconds }
-- Names are what's compared, so every rank of a buff counts.
DBB.BUFFS = {
    -- Priest
    { 1243,  "Power Word: Fortitude", 1800 },
    { 14752, "Divine Spirit",         1800 },
    { 976,   "Shadow Protection",     600 },
    { 6346,  "Fear Ward",             600 },
    -- Mage
    { 1459,  "Arcane Intellect",      1800 },
    { 1008,  "Amplify Magic",         600 },
    { 604,   "Dampen Magic",          600 },
    -- Druid
    { 1126,  "Mark of the Wild",      1800 },
    { 467,   "Thorns",                600 },
    -- Paladin
    { 19740, "Blessing of Might",     300 },
    { 19742, "Blessing of Wisdom",    300 },
    { 20217, "Blessing of Kings",     300 },
    { 1038,  "Blessing of Salvation", 300 },
    { 19977, "Blessing of Light",     300 },
    { 20911, "Blessing of Sanctuary", 300 },
    -- Warlock
    { 5697,  "Unending Breath",       600 },
    { 132,   "Detect Invisibility",   600 },
    -- Shaman
    { 131,   "Water Breathing",       600 },
    { 546,   "Water Walking",         600 },
    -- Scrolls (the aura names, not the item names)
    { 8099,  "Stamina",               1800, "scroll" },
    { 8096,  "Intellect",             1800, "scroll" },
    { 8112,  "Spirit",                1800, "scroll" },
    { 8118,  "Strength",              1800, "scroll" },
    { 8115,  "Agility",               1800, "scroll" },
    { 8091,  "Armor",                 1800, "scroll" },
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local db, cdb -- account-wide settings/cache, per-character stats

local function Print(msg) print(PREFIX .. msg) end
DBB.Print = Print

local function Debug(msg) if db and db.debug then Print("|cff888888[debug]|r " .. msg) end end
DBB.Debug = Debug

local function IsSecret(v)
    return type(issecretvalue) == "function" and issecretvalue(v)
end
DBB.IsSecret = IsSecret

-- Call an API and return its first result, or nil if it errored or is secret.
local function SafeCall(fn, ...)
    if not fn then return nil end
    local ok, r = pcall(fn, ...)
    if ok and not IsSecret(r) then return r end
    return nil
end
DBB.SafeCall = SafeCall

-- Like SafeCall for yes/no APIs: true, false, or nil when it can't be read.
local function SafeBool(fn, ...)
    if not fn then return nil end
    local ok, r = pcall(fn, ...)
    if not ok or IsSecret(r) then return nil end
    return r and true or false
end

local function SpellName(spellID)
    if IsSecret(spellID) or not spellID then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, spellID)
        if ok and name then return name end
    end
    if GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, spellID)
        if ok then return name end
    end
end

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local function ShortName(name)
    if IsSecret(name) or not name then return nil end
    return (name:gsub("%-.*$", ""))
end
DBB.ShortName = ShortName

local function IsPlayerGUID(guid)
    return type(guid) == "string" and not IsSecret(guid) and guid:sub(1, 7) == "Player-"
end

-- Is this GUID in my party or raid?
local function InMyGroup(guid)
    if not guid then return false end
    if IsGUIDInGroup then
        local ok, res = pcall(IsGUIDInGroup, guid)
        if ok and not IsSecret(res) then return res and true or false end
    end
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            if SafeCall(UnitGUID, "raid" .. i) == guid then return true end
        end
    elseif IsInGroup() then
        for i = 1, GetNumSubgroupMembers() do
            if SafeCall(UnitGUID, "party" .. i) == guid then return true end
        end
    end
    return false
end
DBB.InMyGroup = InMyGroup

-- Find a unit token for a GUID or name, so we can read its auras.
local LOOKUP_UNITS = { "target", "mouseover", "focus", "softfriend", "targettarget" }
-- Names in WoW: Forever carry a surname: events can say "Vallano Oathstone"
-- while UnitName() says "Vallano". Treat those as the same player.
local function NameMatches(a, b)
    a, b = ShortName(a), ShortName(b)
    if not a or not b or a == "" or b == "" then return false end
    if a == b then return true end
    return a:sub(1, #b + 1) == b .. " " or b:sub(1, #a + 1) == a .. " "
end
DBB.NameMatches = NameMatches

local function UnitMatches(u, guid, name)
    local ok, ug = pcall(UnitGUID, u)
    if not ok or IsSecret(ug) or not ug then return false end
    if guid then return ug == guid end
    if not name then return false end
    local ok2, un = pcall(UnitName, u)
    if ok2 and not IsSecret(un) and un and NameMatches(un, name) then return true end
    if GetUnitName then
        local ok3, full = pcall(GetUnitName, u, true)
        if ok3 and not IsSecret(full) and full and NameMatches(full, name) then return true end
    end
    return false
end

local function FindUnit(guid, name)
    for _, u in ipairs(LOOKUP_UNITS) do
        if UnitMatches(u, guid, name) then return u end
    end
    for i = 1, 40 do
        local u = "nameplate" .. i
        if UnitMatches(u, guid, name) then return u end
    end
end
DBB.FindUnit = FindUnit

-- Look for a helpful aura on a unit by name and/or spell ID. Returns the aura data table or nil.
local function FindAura(unit, auraName, spellID)
    if not unit or (not auraName and not spellID) then return nil end
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
            if not ok or not a then break end
            if (auraName and not IsSecret(a.name) and a.name == auraName)
                or (spellID and not IsSecret(a.spellId) and a.spellId == spellID) then
                return a
            end
        end
        return nil
    end
    if UnitAura then
        for i = 1, 40 do
            local n, _, _, _, duration, expirationTime, source, _, _, id = UnitAura(unit, i, "HELPFUL")
            if not n then break end
            if (auraName and n == auraName) or (spellID and id == spellID) then
                return { name = n, duration = duration, expirationTime = expirationTime, sourceUnit = source }
            end
        end
    end
end
DBB.FindAura = FindAura

local function Today(t)
    return date("%Y-%m-%d", t or time())
end

local function ClassOfGUID(guid)
    if not guid or not GetPlayerInfoByGUID then return nil end
    local ok, _, classFile, _, _, _, name = pcall(GetPlayerInfoByGUID, guid)
    if ok and not IsSecret(classFile) then return classFile, (not IsSecret(name)) and name or nil end
end
DBB.ClassOfGUID = ClassOfGUID

---------------------------------------------------------------------------
-- Buff names (localized at login)
---------------------------------------------------------------------------

local trackedByName = {} -- localized or English name -> default duration

local scrollNames = {}   -- [name] = true for scroll buffs
local buffSpellIDs = {}  -- [name] = spell ID from the built-in list (for icons)

function DBB:RebuildNames()
    wipe(trackedByName)
    for _, b in ipairs(DBB.BUFFS) do
        local localized = SpellName(b[1])
        for _, n in ipairs({ b[2], localized }) do
            trackedByName[n] = b[3]
            buffSpellIDs[n] = b[1]
            if b[4] == "scroll" then scrollNames[n] = true end
        end
    end
    if db then
        for name, dur in pairs(db.extraBuffs) do trackedByName[name] = dur end
    end
end

-- Does this buff count? Returns true plus a best-guess duration.
function DBB:IsTracked(auraName, knownDuration)
    if IsSecret(auraName) or not auraName then return false end
    local listed = trackedByName[auraName]
    if not listed and db and db.extraBuffs then
        for name, dur in pairs(db.extraBuffs) do
            if name:lower() == auraName:lower() then listed = dur end
        end
    end
    if listed then
        if not IsSecret(knownDuration) and type(knownDuration) == "number" and knownDuration > 0 then
            return true, knownDuration
        end
        return true, listed
    end
    return false
end

---------------------------------------------------------------------------
-- Stats
---------------------------------------------------------------------------

-- Class buffs, for undoing ones another player cast that were counted as yours.
local CLASS_BUFFS = {
    PALADIN = { "^Blessing of ", "^Greater Blessing of ", " Aura$" },
    PRIEST = { "^Power Word: Fortitude$", "^Prayer of ", "^Divine Spirit$", "^Shadow Protection$", "^Fear Ward$" },
    MAGE = { "^Arcane Intellect$", "^Arcane Brilliance$", "^Amplify Magic$", "^Dampen Magic$" },
    DRUID = { "^Mark of the Wild$", "^Gift of the Wild$", "^Thorns$" },
    WARLOCK = { "^Unending Breath$", "^Detect .*Invisibility$" },
    SHAMAN = { "^Water Breathing$", "^Water Walking$", " Totem$" },
}
local function OtherClassBuff(name, myClass)
    for class, pats in pairs(CLASS_BUFFS) do
        if class ~= myClass then
            for _, p in ipairs(pats) do if name:find(p) then return true end end
        end
    end
    return false
end

-- v0.6.0 fix: undo "given" buffs that only another class can cast.
local function UndoForeignGiven(stats, myClass)
    if stats.fixedForeign or not myClass then return end
    stats.fixedForeign = true
    for name, c in pairs(stats.collection or {}) do
        if (c.g or 0) > 0 and OtherClassBuff(name, myClass) then
            local k = stats.buffsGiven and stats.buffsGiven[name] or 0
            if k > 0 then
                stats.lifetime.given = math.max(0, stats.lifetime.given - k)
                stats.buffsGiven[name] = nil
                for _, d in pairs(stats.days or {}) do
                    local n = d.gb and d.gb[name]
                    if n then d.given = math.max(0, (d.given or 0) - n); d.gb[name] = nil end
                end
            end
            c.g, c.gt = 0, nil
            if (c.r or 0) == 0 then stats.collection[name] = nil end
        end
    end
    for i = #(stats.recent or {}), 1, -1 do
        local e = stats.recent[i]
        if e.dir == "given" and e.buff and OtherClassBuff(e.buff, myClass) then table.remove(stats.recent, i) end
    end
end
DBB.UndoForeignGiven = UndoForeignGiven

local function NewStats()
    return {
        lifetime = { given = 0, received = 0, givenToUsers = 0, receivedFromUsers = 0, scrollsGiven = 0,
                     thanks = 0, thanksGiven = 0 },
        thankers = {},      -- [guid or name] = thank-yous from them
        zones = {},         -- [uiMapID] = true where you've given a drive-by
        zoneNames = {},     -- [zone name] = true (same, by name)
        days = {},          -- ["2026-12-10"] = { given = n, received = n, gb = { [buff] = n }, rb = { [buff] = n } }
        buffsGiven = {},    -- [buff] = lifetime count
        buffsReceived = {}, -- [buff] = lifetime count
        buffIcons = {},     -- [buff] = icon file ID / path
        buffSpells = {},    -- [buff] = spell ID (for icons and names on other clients)
        targets = {},       -- [guid] = { d = day number last buffed, s = days-in-a-row streak }
        uniqueGiven = 0,
        receivedFrom = {},  -- [guid] = true, players who have buffed you
        uniqueReceived = 0,
        classLevels = {},   -- [CLASS] = { [level] = true }, levels of each class you've buffed
        buffedCreator = false,
        bestMinute = 0,     -- most different players buffed within 60 seconds
        minuteWindow = {},  -- { { t, key }, ... } recent drive-bys for that window
        collection = {},    -- the Buffery: [buff] = { icon, spellId, g = times given, r = times gotten, gt, rt = first dates }
        bestSameStreak = 0, bestSameName = nil,
        dayStreak = { d = 0, s = 0 }, bestDayStreak = 0,
        bestWeek = 0,
        givers = {},        -- [guid] = { n = name, c = class, w = whisper name, k = count, b = { [buff] = n }, t = time }
        achievements = {},  -- [series] = { tier = n, t = time }
        lastGiven = {},     -- [targetGUID .. "|" .. buff] = { time, duration }
        lastReceived = {},  -- [sourceGUID .. "|" .. buff] = { time, duration }
        recent = {},        -- newest first: { t, dir, name, class, buff, user, counted, why }
        blocked = 0,
    }
end
DBB.NewStats = NewStats

-- Local calendar day as a number, so "yesterday" is just n - 1.
local function DayNumber(t)
    local d = date("*t", t or time())
    return math.floor(time({ year = d.year, month = d.month, day = d.day, hour = 12 }) / 86400)
end
DBB.DayNumber = DayNumber

local MAX_GIVERS = 300
DBB.CREATOR = "bobby flays" -- lower case, surname included

local function Prune(stats)
    local cutoff = Today(time() - KEEP_DAYS * 86400)
    for day in pairs(stats.days) do
        if day < cutoff then stats.days[day] = nil end
    end
    local now = time()
    for _, tbl in ipairs({ stats.lastGiven, stats.lastReceived }) do
        for k, entry in pairs(tbl) do
            -- entry = { t, duration }
            if type(entry) ~= "table" or now - entry[1] > (entry[2] or DEFAULT_DURATION) then tbl[k] = nil end
        end
    end
    -- Keep the givers list bounded: drop the smallest counts.
    local list = {}
    for guid, g in pairs(stats.givers) do list[#list + 1] = { guid, g.k or 0, g.t or 0 } end
    if #list > MAX_GIVERS then
        table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[3] > b[3] end)
        for i = MAX_GIVERS + 1, #list do stats.givers[list[i][1]] = nil end
    end
end

-- Sum of the last 7 days (today included).
function DBB.WeekTotals(stats)
    local given, received = 0, 0
    local now = time()
    for i = 0, 6 do
        local d = stats.days[Today(now - i * 86400)]
        if d then
            given = given + (d.given or 0)
            received = received + (d.received or 0)
        end
    end
    return given, received
end

-- Per-day counts for the last 7 days, today first: { given... }, { received... }
function DBB.WeekDays(stats)
    local g, r = {}, {}
    local now = time()
    for i = 0, 6 do
        local d = stats.days[Today(now - i * 86400)]
        g[i + 1] = d and d.given or 0
        r[i + 1] = d and d.received or 0
    end
    return g, r
end

-- Lifetime and 7-day counts per buff, sorted by lifetime count.
-- dir: "given" or "received". Returns { { buff, lifetime, week, icon }, ... }
function DBB.BuffBreakdown(stats, dir)
    local life = dir == "given" and stats.buffsGiven or stats.buffsReceived
    local key = dir == "given" and "gb" or "rb"
    local week = {}
    local now = time()
    for i = 0, 6 do
        local d = stats.days[Today(now - i * 86400)]
        if d and d[key] then
            for buff, n in pairs(d[key]) do week[buff] = (week[buff] or 0) + n end
        end
    end
    local rows = {}
    for buff, n in pairs(life) do
        rows[#rows + 1] = { buff, n, week[buff] or 0, DBB:BuffIcon(stats, buff) }
    end
    table.sort(rows, function(a, b)
        if a[2] ~= b[2] then return a[2] > b[2] end
        return a[1] < b[1]
    end)
    return rows
end

-- Players who buff you the most: { { name, class, whisper, count, topBuff, topBuffCount, guid }, ... }
function DBB.TopGivers(stats, n)
    local rows = {}
    for guid, g in pairs(stats.givers) do
        local top, topN = nil, 0
        for buff, c in pairs(g.b or {}) do
            if c > topN or (c == topN and top and buff < top) then top, topN = buff, c end
        end
        rows[#rows + 1] = { g.n or "?", g.c, g.w, g.k or 0, top, topN, guid }
    end
    table.sort(rows, function(a, b)
        if a[4] ~= b[4] then return a[4] > b[4] end
        return a[1] < b[1]
    end)
    while #rows > (n or 5) do table.remove(rows) end
    return rows
end

function DBB:IsScroll(buff) return scrollNames[buff] or false end

local QUESTION_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local function SpellIcon(spellID)
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, tex = pcall(C_Spell.GetSpellTexture, spellID)
        if ok and tex then return tex end
    end
    if GetSpellTexture then
        local ok, tex = pcall(GetSpellTexture, spellID)
        if ok and tex then return tex end
    end
end
DBB.SpellIcon = SpellIcon

function DBB:BuffIcon(stats, buff)
    return (stats and stats.buffIcons[buff])
        or SpellIcon(stats and stats.buffSpells[buff])
        or SpellIcon(buffSpellIDs[buff])
        or QUESTION_ICON
end

-- Core counting rule shared by real events and the test buttons.
-- dir: "given" or "received". Returns counted (bool), reason (string).
-- opts: class, isUser, icon, spellId, whisper (whisperable name), fullName
function DBB:Credit(stats, dir, otherGUID, otherName, buff, duration, opts)
    opts = opts or {}
    local now = time()
    local key = (otherGUID or otherName or "?") .. "|" .. buff
    local last = dir == "given" and stats.lastGiven or stats.lastReceived
    local class = opts.class or ClassOfGUID(otherGUID)
    local isUser = opts.isUser
    if isUser == nil then isUser = DBB:IsKnownUser(otherGUID) end
    local display = opts.fullName or ShortName(otherName) or "?"

    local prev = last[key]
    local counted, why = true, nil
    if prev and now - prev[1] < (prev[2] or duration) * DBB.REPEAT_FRACTION then
        counted = false
        local wait = math.ceil((prev[2] or duration) * DBB.REPEAT_FRACTION - (now - prev[1]))
        why = string.format("repeat within 90%% of duration (counts again in %s)", DBB.FormatDuration(wait))
    end

    table.insert(stats.recent, 1, {
        t = now, dir = dir, name = display, class = class,
        buff = buff, user = isUser and true or nil, counted = counted, why = why,
    })
    while #stats.recent > RECENT_MAX do table.remove(stats.recent) end

    if not counted then
        stats.blocked = (stats.blocked or 0) + 1
        return false, why
    end

    last[key] = { now, duration }
    if not IsSecret(opts.icon) and opts.icon then stats.buffIcons[buff] = opts.icon end
    if not IsSecret(opts.spellId) and opts.spellId then stats.buffSpells[buff] = opts.spellId end

    local day = Today(now)
    local d = stats.days[day] or { given = 0, received = 0 }
    stats.days[day] = d
    d[dir] = (d[dir] or 0) + 1
    local bk = dir == "given" and "gb" or "rb"
    d[bk] = d[bk] or {}
    d[bk][buff] = (d[bk][buff] or 0) + 1

    stats.lifetime[dir] = (stats.lifetime[dir] or 0) + 1
    if isUser then
        local k = dir == "given" and "givenToUsers" or "receivedFromUsers"
        stats.lifetime[k] = (stats.lifetime[k] or 0) + 1
    end

    local today = DayNumber(now)
    if dir == "given" then
        stats.buffsGiven[buff] = (stats.buffsGiven[buff] or 0) + 1
        if DBB:IsScroll(buff) then stats.lifetime.scrollsGiven = (stats.lifetime.scrollsGiven or 0) + 1 end
        -- Every level of every class (class mastery achievements)
        local lvl = opts.level
        if class and type(lvl) == "number" and lvl >= 1 and lvl <= 60 then
            stats.classLevels[class] = stats.classLevels[class] or {}
            stats.classLevels[class][lvl] = true
        end
        -- Different players within any 60-second window (Prime Time)
        local win = stats.minuteWindow
        win[#win + 1] = { now, otherGUID or otherName or "?" }
        local kept, distinct, n = {}, {}, 0
        for _, e in ipairs(win) do
            if now - e[1] < 60 then
                kept[#kept + 1] = e
                if not distinct[e[2]] then distinct[e[2]] = true; n = n + 1 end
            end
        end
        stats.minuteWindow = kept
        if n > (stats.bestMinute or 0) then stats.bestMinute = n end
        -- Secret: buffing the addon's creator
        local norm = (display or ""):gsub("%-", " "):lower()
        if norm == DBB.CREATOR then stats.buffedCreator = true end
        -- Different players, and days in a row on the same player
        local tkey = otherGUID or otherName or "?"
        local t = stats.targets[tkey]
        if not t then
            stats.uniqueGiven = (stats.uniqueGiven or 0) + 1
            t = { d = today, s = 1, k = 0 }
            stats.targets[tkey] = t
        elseif t.d == today - 1 then
            t.d, t.s = today, (t.s or 1) + 1
        elseif t.d ~= today then
            t.d, t.s = today, 1
        end
        t.k = (t.k or 0) + 1
        if (t.s or 1) > (stats.bestSameStreak or 0) then
            stats.bestSameStreak = t.s
            stats.bestSameName = display
        end
        -- Days in a row with at least one drive-by
        local ds = stats.dayStreak
        if ds.d == today - 1 then
            ds.d, ds.s = today, ds.s + 1
        elseif ds.d ~= today then
            ds.d, ds.s = today, 1
        end
        if ds.s > (stats.bestDayStreak or 0) then stats.bestDayStreak = ds.s end
        local wg = DBB.WeekTotals(stats)
        if wg > (stats.bestWeek or 0) then stats.bestWeek = wg end
    else
        stats.buffsReceived[buff] = (stats.buffsReceived[buff] or 0) + 1
        local gkey = otherGUID or otherName or "?"
        if not stats.receivedFrom[gkey] then
            stats.receivedFrom[gkey] = true
            stats.uniqueReceived = (stats.uniqueReceived or 0) + 1
        end
        local g = stats.givers[gkey] or { k = 0, b = {} }
        stats.givers[gkey] = g
        g.n = display
        g.c = class or g.c
        g.w = opts.whisper or g.w or otherName
        g.k = g.k + 1
        g.b[buff] = (g.b[buff] or 0) + 1
        g.t = now
    end
    Prune(stats)
    return true
end

local function FormatDuration(s)
    s = math.max(0, math.floor(s))
    if s >= 3600 then return string.format("%dh %dm", s / 3600, (s % 3600) / 60) end
    if s >= 60 then return string.format("%dm %ds", s / 60, s % 60) end
    return s .. "s"
end
DBB.FormatDuration = FormatDuration

local function ClassColored(name, class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c and c.colorStr then return "|c" .. c.colorStr .. name .. "|r" end
    if c and c.r then return string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, name) end
    return name
end
DBB.ClassColored = ClassColored

---------------------------------------------------------------------------
-- The Buffery: every kind of buff you've given to or gotten from a stranger,
-- on the counting list or not. Purely a collection; it doesn't affect counts.
---------------------------------------------------------------------------

local recentCollect = {} -- [dir|guid|name] = GetTime(), so one landing isn't collected twice

-- Returns true when this buff is new to the collection (for that direction).
function DBB:CollectBuff(stats, dir, name, icon, spellId, otherKey)
    if IsSecret(name) or not name or name == "" then return false end
    local dk = dir .. "|" .. tostring(otherKey) .. "|" .. name
    if recentCollect[dk] and GetTime() - recentCollect[dk] < 3 then return false end
    recentCollect[dk] = GetTime()
    local now = time()
    local c = stats.collection[name]
    if not c then
        c = { g = 0, r = 0 }
        stats.collection[name] = c
    end
    if not IsSecret(icon) and icon then c.icon = icon end
    if not IsSecret(spellId) and spellId then c.spellId = spellId end
    local isNew
    if dir == "given" then
        isNew = (c.g or 0) == 0
        c.g = (c.g or 0) + 1
        c.gt = c.gt or now
    else
        isNew = (c.r or 0) == 0
        c.r = (c.r or 0) + 1
        c.rt = c.rt or now
    end
    return isNew
end

-- Collect from a live event, with an optional "new entry" chat line.
local function Collect(dir, name, icon, spellId, otherKey)
    if not cdb then return end
    local isNew = DBB:CollectBuff(cdb, dir, name, icon, spellId, otherKey)
    if isNew then
        if db and db.announceBuffery then
            local tex = (not IsSecret(icon) and icon) or DBB:BuffIcon(cdb, name)
            Print(string.format("New in your Buffery: |T%s:16|t %s (%s)", tostring(tex), name,
                dir == "given" and "given" or "gotten"))
        end
        if DBB.CheckAchievements then DBB:CheckAchievements(true) end
        if DBB.OnStatsChanged then DBB.OnStatsChanged() end
    end
end
DBB.Collect = Collect

-- Older saves: start the Buffery from the buffs already counted.
local function SeedCollection(stats)
    if next(stats.collection) then return end
    for buff, n in pairs(stats.buffsGiven or {}) do
        local c = stats.collection[buff] or { g = 0, r = 0 }
        c.g = n
        c.icon = c.icon or stats.buffIcons[buff]
        c.spellId = c.spellId or stats.buffSpells[buff]
        stats.collection[buff] = c
    end
    for buff, n in pairs(stats.buffsReceived or {}) do
        local c = stats.collection[buff] or { g = 0, r = 0 }
        c.r = n
        c.icon = c.icon or stats.buffIcons[buff]
        c.spellId = c.spellId or stats.buffSpells[buff]
        stats.collection[buff] = c
    end
end

-- Unique buffs collected: given, gotten, all.
function DBB.BufferyCounts(stats)
    local g, r, all = 0, 0, 0
    for _, c in pairs(stats.collection or {}) do
        local hasG, hasR = (c.g or 0) > 0, (c.r or 0) > 0
        if hasG then g = g + 1 end
        if hasR then r = r + 1 end
        if hasG or hasR then all = all + 1 end
    end
    return g, r, all
end

---------------------------------------------------------------------------
-- Names. WoW: Forever characters have a surname ("Vallano Oathstone"),
-- but UnitName() only returns the first name. Full names are learned from
-- cast targets and addon messages; whispers use the game's own name format.
---------------------------------------------------------------------------

local fullNames = {} -- [guid] = "First Last"

function DBB:LearnFullName(guid, name)
    if IsSecret(guid) or IsSecret(name) or not guid or not name then return end
    name = name:gsub("%-", " ")
    if name:find(" ") then
        fullNames[guid] = name
        if guid == UnitGUID("player") and cdb then cdb.myFullName = name end
    end
end

-- Display name and whisper name for a unit.
function DBB.UnitNames(unit)
    local okG, guid = pcall(UnitGUID, unit)
    if not okG or IsSecret(guid) then guid = nil end
    local ok, name, extra = pcall(UnitName, unit)
    if not ok or IsSecret(name) then return nil, nil end
    local whisper = name
    if GetUnitName then
        local ok2, n = pcall(GetUnitName, unit, true)
        if ok2 and not IsSecret(n) and n then whisper = n end
    end
    local display = guid and fullNames[guid]
    if not display and guid and guid == UnitGUID("player") and cdb then display = cdb.myFullName end
    if not display then
        if not IsSecret(extra) and extra and extra ~= "" then
            display = name .. " " .. extra
        elseif whisper and whisper ~= name then
            display = (whisper:gsub("%-", " "))
        else
            display = name
        end
    end
    return display, whisper
end

function DBB:MyFullName()
    return (cdb and cdb.myFullName) or (DBB.UnitNames("player")) or UnitName("player")
end

-- Optional emote at the player after each counted drive-by. Off by default.
DBB.EMOTES = {
    { "Random", "RANDOM" },
    { "Wave", "WAVE" }, { "Cheer", "CHEER" }, { "Bow", "BOW" }, { "Salute", "SALUTE" },
    { "Wink", "WINK" }, { "Kiss", "KISS" }, { "Thank", "THANK" }, { "Hello", "HELLO" },
    { "Applaud", "APPLAUD" }, { "Flex", "FLEX" }, { "Hug", "HUG" }, { "Grin", "GRIN" },
    { "Smile", "SMILE" }, { "Dance", "DANCE" }, { "Love", "LOVE" }, { "Blush", "BLUSH" },
    { "Curtsey", "CURTSEY" }, { "Praise", "PRAISE" }, { "Congratulate", "CONGRATULATE" },
    { "Giggle", "GIGGLE" }, { "Roar", "ROAR" }, { "Chicken", "CHICKEN" },
}

-- After each emote, wait a random 30-60 seconds before the next one (anyone).
local nextEmoteAt = 0

function DBB:MaybeEmote(unit, name)
    if not db.emoteOnBuff then return end
    if GetTime() < nextEmoteAt then return end
    local target = unit or name
    if IsSecret(target) or not target or target == "" then return end
    nextEmoteAt = GetTime() + 30 + math.random() * 30
    local token = db.emoteToken or "WAVE"
    if token == "RANDOM" then token = DBB.EMOTES[math.random(2, #DBB.EMOTES)][2] end
    if DoEmote then pcall(DoEmote, token, target) end
    Debug("emote " .. token .. " at " .. tostring(name or unit))
end

-- Real event -> per-character stats.
-- extra: { unit = token, icon = texture, spellId = id }
function DBB:Record(dir, otherGUID, otherName, buff, duration, source, extra)
    if not db then return end
    extra = extra or {}
    -- Guard against the same buff being reported twice in a row.
    local last = dir == "given" and cdb.lastGiven or cdb.lastReceived
    local prev = last[(otherGUID or otherName or "?") .. "|" .. buff]
    if prev and time() - prev[1] <= 3 then return end
    local display, whisper, level
    if extra.unit then
        display, whisper = DBB.UnitNames(extra.unit)
        level = SafeCall(UnitLevel, extra.unit)
    end
    local counted, why = DBB:Credit(cdb, dir, otherGUID, otherName, buff, duration, {
        icon = extra.icon, spellId = extra.spellId, fullName = display, whisper = whisper, level = level,
    })
    local who = ClassColored(display or ShortName(otherName) or "someone", ClassOfGUID(otherGUID))
    Debug(string.format("%s %s %s via %s: %s", dir, buff, who, source, counted and "counted" or ("not counted, " .. why)))
    if counted then
        if dir == "given" then
            DBB:MaybeEmote(extra.unit, display or otherName)
            DBB:NoteZone(cdb)
        end
        if DBB.OnDriveBy then DBB:OnDriveBy(dir, otherGUID, display or otherName, whisper or otherName, extra.unit) end
        if DBB.CheckAchievements then DBB:CheckAchievements(true) end
        if DBB.OnStatsChanged then DBB.OnStatsChanged() end
        if DBB.ShareSoon then DBB:ShareSoon() end
    end
end

-- Remember the zone of a counted drive-by, for the Explorer achievements.
function DBB:NoteZone(stats)
    stats.zones = stats.zones or {}
    stats.zoneNames = stats.zoneNames or {}
    local id = C_Map and C_Map.GetBestMapForUnit and SafeCall(C_Map.GetBestMapForUnit, "player")
    if id then stats.zones[id] = true end
    local name = GetRealZoneText and SafeCall(GetRealZoneText)
    if name and name ~= "" then stats.zoneNames[name] = true end
end

function DBB:MyRecord()
    local wg, wr = DBB.WeekTotals(cdb)
    local dg, dr = DBB.WeekDays(cdb)
    local _, class = UnitClass("player")
    return {
        guid = UnitGUID("player"), name = DBB:MyFullName(), class = class,
        level = UnitLevel("player"), guild = GetGuildInfo("player"),
        given = cdb.lifetime.given, weekGiven = wg,
        received = cdb.lifetime.received, weekReceived = wr,
        dg = dg, dr = dr,
        points = DBB.AchievementTiers and DBB:AchievementTiers() or 0,
        map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or 0,
        seen = time(), me = true,
    }
end

---------------------------------------------------------------------------
-- Detection
---------------------------------------------------------------------------

DBB.status = { auraEvents = false, castEvents = false }

-- WoW: Forever protects the combat log, so "given" is detected from your own
-- casts: note the target when the cast is sent (and whether they already had
-- the buff), then look for the buff on them once the cast succeeds.
local pendingCasts = {} -- [castGUID] = { target, guid, spell, spellID, had, t }
local castHad = {}      -- shared with the aura watcher: [guid .. "|" .. spellID] = GetTime()
local CHECK_DELAYS = { 0.3, 1.0, 2.0 } -- the aura can take a moment to show up

local function CheckLanded(p, attempt)
    local u = FindUnit(p.guid, p.target)
    if u and SafeBool(UnitIsUnit, u, "player") == false and SafeBool(UnitIsPlayer, u) then
        local guid = SafeCall(UnitGUID, u)
        if not IsPlayerGUID(guid) then return end
        local aura = FindAura(u, p.spell, p.spellID)
        if aura then
            local name = (not IsSecret(aura.name) and aura.name) or p.spell
            if p.had then
                Debug(name .. " on " .. tostring(p.target) .. ": they already had it, not counted")
                return
            end
            local src = aura.sourceUnit
            if not IsSecret(src) and src and SafeBool(UnitIsUnit, src, "player") == false then
                Debug(name .. " on " .. tostring(p.target) .. " is someone else's, not counted")
                return
            end
            if InMyGroup(guid) then return end
            Collect("given", name, aura.icon, aura.spellId, guid)
            local tracked, dur = DBB:IsTracked(name, aura.duration)
            if not tracked then
                Debug(name .. " isn't on the buff list, not counted")
                return
            end
            DBB:Record("given", guid, SafeCall(UnitName, u), name, dur, "cast check",
                { unit = u, icon = aura.icon, spellId = aura.spellId })
            return
        end
    end
    local nextDelay = CHECK_DELAYS[attempt + 1]
    if nextDelay then
        C_Timer.After(nextDelay - CHECK_DELAYS[attempt], function() CheckLanded(p, attempt + 1) end)
    elseif db and db.debug then
        Debug((p.spell or "?") .. " on " .. tostring(p.target) .. ": couldn't see the buff land "
            .. (u and "" or "(target not targeted, moused over or on a nameplate)"))
    end
end

local function OnCastSent(unit, target, castGUID, spellID)
    if IsSecret(unit) or unit ~= "player" or IsSecret(target) or IsSecret(spellID) or IsSecret(castGUID) then return end
    if not target or target == "" or not castGUID then return end
    local tunit = FindUnit(nil, target)
    if tunit and SafeBool(UnitIsUnit, tunit, "player") then
        DBB:LearnFullName(UnitGUID("player"), target)
        return
    end
    if target == UnitName("player") or (cdb and cdb.myFullName == target) then return end
    local spell = SpellName(spellID)
    if tunit then DBB:LearnFullName(SafeCall(UnitGUID, tunit), target) end
    if tunit and not SafeBool(UnitIsPlayer, tunit) then return end
    local p = {
        target = target, spell = spell, spellID = spellID, t = GetTime(),
        guid = tunit and SafeCall(UnitGUID, tunit) or nil,
        had = tunit and FindAura(tunit, spell, spellID) and true or false,
    }
    if p.had then
        Debug(tostring(spell) .. ": " .. target .. " already has it")
        if p.guid then castHad[p.guid .. "|" .. spellID] = GetTime() end
    end
    Debug(string.format("cast %s on %s (seen as: %s)", tostring(spell), target, tunit or "not visible"))
    pendingCasts[castGUID] = p
end

local function OnCastSucceeded(unit, castGUID)
    if IsSecret(unit) or unit ~= "player" or IsSecret(castGUID) or not castGUID then return end
    local p = pendingCasts[castGUID]
    pendingCasts[castGUID] = nil
    if not p then return end
    C_Timer.After(CHECK_DELAYS[1], function() CheckLanded(p, 1) end)
end

local function OnCastEnded(unit, castGUID)
    if not IsSecret(castGUID) and castGUID then pendingCasts[castGUID] = nil end
end

-- Aura tracking ------------------------------------------------------------
-- In combat (and maybe elsewhere) the game hides aura details from addons as
-- "secret values": even testing one raises an error. Every field is checked
-- before use. When an update can't be read, the affected auras are re-scanned
-- once the data is readable again and compared with what we saw before, so
-- buffs that landed mid-fight still count.

-- Copy the aura fields we use. Returns nil if a field we need is secret.
local function ReadAura(a)
    if type(a) ~= "table" or IsSecret(a) then return nil end
    local id, name, src, helpful = a.auraInstanceID, a.name, a.sourceUnit, a.isHelpful
    if IsSecret(id) or IsSecret(name) or IsSecret(src) or IsSecret(helpful) then return nil end
    if not id or not name then return nil end
    local fromPlayer, dur, spellId, icon = a.isFromPlayerOrPlayerPet, a.duration, a.spellId, a.icon
    return {
        id = id, name = name, src = src, helpful = helpful,
        fromPlayer = not IsSecret(fromPlayer) and fromPlayer or nil,
        duration = not IsSecret(dur) and dur or nil,
        spellId = not IsSecret(spellId) and spellId or nil,
        icon = not IsSecret(icon) and icon or nil,
    }
end

-- All helpful auras on a unit: { [auraInstanceID] = aura copy }, or nil if any are secret.
local function ScanAuras(unit)
    local map = {}
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return map end
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
        if not ok then return nil end
        if not a then break end
        local r = ReadAura(a)
        if not r then return nil end
        map[r.id] = r
    end
    return map
end

-- Unpack a UNIT_AURA update. Returns full, added, removed, secret.
local function ReadUpdate(info)
    if type(info) ~= "table" or IsSecret(info) then return true end
    local full = info.isFullUpdate
    if IsSecret(full) then return nil, nil, nil, true end
    if full then return true end
    local added, removed = {}, {}
    local rawAdded, rawRemoved = info.addedAuras, info.removedAuraInstanceIDs
    if IsSecret(rawAdded) or IsSecret(rawRemoved) then return nil, nil, nil, true end
    for _, a in ipairs(rawAdded or {}) do
        local r = ReadAura(a)
        if not r then return nil, nil, nil, true end
        added[#added + 1] = r
    end
    for _, id in ipairs(rawRemoved or {}) do
        if IsSecret(id) then return nil, nil, nil, true end
        removed[#removed + 1] = id
    end
    return false, added, removed, false
end

-- Apply an update to a known aura map. Returns the auras that are truly new:
-- a "new" aura whose name was removed in the same update is a rank swap.
local function ApplyUpdate(map, added, removed)
    local removedNames = {}
    for _, id in ipairs(removed) do
        if map[id] then
            removedNames[map[id].name] = true
            map[id] = nil
        end
    end
    local fresh = {}
    for _, r in ipairs(added) do
        if not map[r.id] then
            map[r.id] = r
            if not removedNames[r.name] then fresh[#fresh + 1] = r end
        end
    end
    return fresh
end

-- Auras in a new scan that weren't there before (and whose name wasn't either).
local function Diff(old, new)
    local oldNames = {}
    for _, r in pairs(old) do oldNames[r.name] = true end
    local fresh = {}
    for id, r in pairs(new) do
        if not old[id] and not oldNames[r.name] then fresh[#fresh + 1] = r end
    end
    return fresh
end

-- isFromPlayerOrPlayerPet means "cast by any player", not "cast by you", so it
-- can't decide this on its own: a stranger's Blessing would count as yours.
local function IsMine(r)
    if r.src then
        if r.src == "player" then return true end
        return SafeBool(UnitIsUnit, r.src, "player") == true
    end
    -- No caster unit: only yours if it's a spell you actually know.
    return r.fromPlayer == true and r.spellId ~= nil and IsPlayerSpell ~= nil
        and SafeBool(IsPlayerSpell, r.spellId) == true
end

-- Buffs on you ---------------------------------------------------------------

local myAuras        -- [auraInstanceID] = aura copy, nil until first readable scan
local myDirty = false

local function CreditReceived(r, how)
    local src = r.src
    if r.helpful == false or not src then return end
    if SafeBool(UnitIsUnit, src, "player") ~= false then return end
    if not SafeBool(UnitIsPlayer, src) then return end
    local srcGUID = SafeCall(UnitGUID, src)
    if not IsPlayerGUID(srcGUID) or InMyGroup(srcGUID) then return end
    Collect("received", r.name, r.icon, r.spellId, srcGUID)
    local tracked, dur = DBB:IsTracked(r.name, r.duration)
    if tracked then
        DBB:Record("received", srcGUID, SafeCall(UnitName, src), r.name, dur, how,
            { unit = src, icon = r.icon, spellId = r.spellId })
    end
end

local function ReconcileMe()
    local now = ScanAuras("player")
    if not now then return false end
    if myAuras then
        for _, r in ipairs(Diff(myAuras, now)) do CreditReceived(r, "aura (after combat)") end
    end
    myAuras, myDirty = now, false
    return true
end

local function ScanMyAuras()
    local m = ScanAuras("player")
    if m then myAuras = m else myDirty = true end
end

local function OnUnitAura(unit, info)
    if unit ~= "player" then return end
    local full, added, removed, secret = ReadUpdate(info)
    if secret then myDirty = true; return end
    if myDirty or not myAuras then
        if not ReconcileMe() then myDirty = true end
        return
    end
    if full then ScanMyAuras(); return end
    for _, r in ipairs(ApplyUpdate(myAuras, added, removed)) do CreditReceived(r, "aura") end
end

-- Buffs on other players (target, mouseover, focus, nameplates) ---------------

local unitAuras = {}   -- [guid] = { [auraInstanceID] = aura copy }
local unitAuraCount = 0
local othersDirty = false
local recentHad = castHad -- [guid .. "|" .. spellID] = GetTime(), from cast snapshots

local function CreditGiven(unit, guid, r, how)
    if r.helpful == false or not IsMine(r) then return end
    local who = tostring(SafeCall(UnitName, unit) or "?")
    local had = r.spellId and recentHad[guid .. "|" .. r.spellId] and GetTime() - recentHad[guid .. "|" .. r.spellId] < 5
    if had then
        Debug(r.name .. " on " .. who .. ": they already had it, not counted")
    elseif InMyGroup(guid) then
        Debug(r.name .. " on " .. who .. ": in your group, not counted")
    else
        Collect("given", r.name, r.icon, r.spellId, guid)
        local tracked, dur = DBB:IsTracked(r.name, r.duration)
        if tracked then
            DBB:Record("given", guid, SafeCall(UnitName, unit), r.name, dur, how,
                { unit = unit, icon = r.icon, spellId = r.spellId })
        else
            Debug(r.name .. " isn't on the buff list, not counted")
        end
    end
end

local function RememberMap(guid, map)
    if not unitAuras[guid] then
        unitAuraCount = unitAuraCount + 1
        if unitAuraCount > 300 then wipe(unitAuras); unitAuraCount = 1 end
    end
    unitAuras[guid] = map
end

-- A visible player whose auras we can read, or nil.
local function PlayerUnitGUID(unit)
    local guid = SafeCall(UnitGUID, unit)
    if not IsPlayerGUID(guid) or guid == UnitGUID("player") then return nil end
    if not SafeBool(UnitIsPlayer, unit) then return nil end
    return guid
end

-- Does this update add an aura from me? true also when it can't tell (hidden
-- values), so those still go through the careful path.
local function HasMineAdded(info)
    if type(info) ~= "table" or IsSecret(info) then return true end
    local full = info.isFullUpdate
    if IsSecret(full) then return true end
    if full then return false end
    local added = info.addedAuras
    if IsSecret(added) then return true end
    if not added then return false end
    for _, a in ipairs(added) do
        if type(a) ~= "table" or IsSecret(a) then return true end
        local src = a.sourceUnit
        if IsSecret(src) then return true end
        if src == "player" then return true end
    end
    return false
end

local function OnOtherUnitAura(unit, info)
    local guid = SafeCall(UnitGUID, unit)
    if not guid then othersDirty = true; return end -- GUID itself hidden
    guid = PlayerUnitGUID(unit)
    if not guid then return end
    local known = db and db.players[guid]
    if known then known.sighted = time() end -- seen in the world: they're online
    -- Busy places fire these constantly. Only track players we already follow,
    -- players you're looking at, or updates that carry one of your buffs.
    if not unitAuras[guid] and unit:find("^nameplate") and not HasMineAdded(info) then return end
    local full, added, removed, secret = ReadUpdate(info)
    if secret then othersDirty = true; return end

    local map = unitAuras[guid]
    if full or not map then
        local scan = ScanAuras(unit)
        if not scan then othersDirty = true; return end
        if full and map and othersDirty then
            -- Readable again after hidden updates: count what's new since.
            for _, r in ipairs(Diff(map, scan)) do CreditGiven(unit, guid, r, "aura (after combat)") end
        end
        RememberMap(guid, scan)
        -- A full update (e.g. you just targeted them) isn't a buff landing.
        if full or map then return end
        -- First time seeing them mid-update: the scan already holds the new auras.
        map = scan
        for _, r in ipairs(added) do map[r.id] = nil end
    end
    for _, r in ipairs(ApplyUpdate(map, added, removed)) do
        CreditGiven(unit, guid, r, "aura (" .. unit .. ")")
    end
end

local RECHECK_UNITS = { "target", "mouseover", "focus", "softfriend" }

-- After hidden updates: re-scan everyone we can see and count new buffs.
local function ReconcileOthers()
    local units = {}
    for _, u in ipairs(RECHECK_UNITS) do units[#units + 1] = u end
    for i = 1, 40 do units[#units + 1] = "nameplate" .. i end
    local seen, allReadable = {}, true
    for _, u in ipairs(units) do
        local guid = PlayerUnitGUID(u)
        if guid and not seen[guid] then
            seen[guid] = true
            local scan = ScanAuras(u)
            if not scan then
                allReadable = false
            else
                local old = unitAuras[guid]
                if old then
                    for _, r in ipairs(Diff(old, scan)) do CreditGiven(u, guid, r, "aura (after combat)") end
                end
                RememberMap(guid, scan)
            end
        elseif not guid and SafeCall(UnitGUID, u) == nil and UnitExists and SafeBool(UnitExists, u) then
            allReadable = false -- exists but GUID still hidden
        end
    end
    if allReadable then othersDirty = false end
end

local function Reconcile()
    if myDirty then ReconcileMe() end
    if othersDirty then ReconcileOthers() end
    Debug("re-checked buffs after hidden updates" .. ((myDirty or othersDirty) and " (some still hidden)" or ""))
end
DBB.ReconcileAuras = Reconcile

-- Retry every few seconds while something is waiting to be re-checked.
C_Timer.NewTicker(3, function()
    if (myDirty or othersDirty) and not (InCombatLockdown and InCombatLockdown()) then Reconcile() end
end)

local function OnAnyUnitAura(unit, info)
    if type(unit) ~= "string" or IsSecret(unit) then return end
    if unit == "player" then return OnUnitAura(unit, info) end
    -- Group members never count, and their tokens duplicate target/nameplate events.
    if unit:find("^party") or unit:find("^raid") then return end
    return OnOtherUnitAura(unit, info)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local frame = CreateFrame("Frame")
local handlers = {}
DBB.handlers = handlers
DBB.frame = frame

local function SafeRegister(event, unit)
    local ok
    if unit and frame.RegisterUnitEvent then
        ok = pcall(frame.RegisterUnitEvent, frame, event, unit)
    else
        ok = pcall(frame.RegisterEvent, frame, event)
    end
    return ok
end
DBB.SafeRegister = SafeRegister

local DEFAULTS = {
    debug = false,
    emoteOnBuff = false,
    emoteToken = "WAVE",
    announceBuffery = false,
    showToasts = true,
    showMinimap = true,
    minimapAngle = 200,
    showTooltip = true,
    showInspect = true,
    extraBuffs = {},
    players = {},  -- leaderboard cache: [guid] = record
    window = {},
    board = { tab = "all", sort = "given", class = "ALL" },
    page = "highlights",
    -- Buff queue: strangers nearby missing your buffs, click (or keybind) to cast
    queue = {
        enabled = true,
        hideMounted = true,
        hideLowMana = true,
        minMana = 20,       -- percent
        reserveMana = false, -- skip casts that would leave you below reservePct
        reservePct = 25,
        skipPvP = true,     -- don't flag yourself by buffing PvP-flagged players
        buffs = {},         -- [key] = true/false; unset = the buff's default
        maxRows = 4,        -- players listed under the next one (0 = none)
        grow = "up",        -- "up" or "down"
        locked = false,
        fade = true,        -- fade when the mouse isn't over it
        fadeAlpha = 0.5,
        returnFavor = true, -- players who just buffed you go first
        hideEating = true,
        skipAFK = true,     -- off: AFK players go to the end of the queue
    },
    autoThank = false,      -- /thank strangers who buff you
}

function handlers.ADDON_LOADED(name)
    if name ~= ADDON then return end
    DriveByBuffsDB = DriveByBuffsDB or {}
    db = DriveByBuffsDB
    CopyDefaults(DEFAULTS, db)
    -- v2: leaderboard tabs reordered; open on Everyone seen
    if (db.version or 1) < 2 then
        db.board.tab = "all"
        db.version = 2
    end
    -- v3: Buffery chat messages are off by default
    if db.version < 3 then
        db.announceBuffery = false
        db.version = 3
    end
    DriveByBuffsCharDB = DriveByBuffsCharDB or {}
    cdb = DriveByBuffsCharDB
    CopyDefaults(NewStats(), cdb)
    SeedCollection(cdb)
    do
        local ok, _, myClass = pcall(UnitClass, "player")
        if ok then UndoForeignGiven(cdb, myClass) end
    end
    cdb.whispered, cdb.emoted = nil, nil
    Prune(cdb)
    DBB.db, DBB.cdb = db, cdb
    DBB:RebuildNames()
    if DBB.BuildOptions then DBB.BuildOptions() end
end

function handlers.PLAYER_LOGIN()
    DBB:RebuildNames()
    ScanMyAuras()
    -- Never register COMBAT_LOG_EVENT_UNFILTERED: it's protected on this client,
    -- and even a pcall'd attempt raises ADDON_ACTION_FORBIDDEN.
    DBB.status.castEvents = SafeRegister("UNIT_SPELLCAST_SENT", "player")
        and SafeRegister("UNIT_SPELLCAST_SUCCEEDED", "player")
    SafeRegister("UNIT_SPELLCAST_FAILED", "player")
    SafeRegister("UNIT_SPELLCAST_INTERRUPTED", "player")
    -- All units: "player" for buffs you get, everyone else for buffs you give.
    DBB.status.auraEvents = SafeRegister("UNIT_AURA") and C_UnitAuras ~= nil
        and C_UnitAuras.GetAuraDataByIndex ~= nil
    Debug("cast events: " .. tostring(DBB.status.castEvents) .. ", aura events: " .. tostring(DBB.status.auraEvents))
    if DBB.CommStart then DBB:CommStart() end
    SafeRegister("PLAYER_REGEN_ENABLED")
    if DBB.CreateMinimapButton then DBB:CreateMinimapButton() end
    if DBB.SetupInspect then DBB:SetupInspect() end
    if DBB.SetupQueue then DBB:SetupQueue() end
    if DBB.SetupThanks then DBB:SetupThanks() end
    if DBB.CheckWelcome then C_Timer.After(3, function() DBB:CheckWelcome() end) end
    if DBB.CheckAchievements then C_Timer.After(5, function() DBB:CheckAchievements(true) end) end
end

handlers.UNIT_SPELLCAST_SENT = OnCastSent
handlers.UNIT_SPELLCAST_SUCCEEDED = OnCastSucceeded
handlers.UNIT_SPELLCAST_FAILED = OnCastEnded
handlers.UNIT_SPELLCAST_INTERRUPTED = OnCastEnded
handlers.UNIT_AURA = OnAnyUnitAura
handlers.PLAYER_REGEN_ENABLED = function() C_Timer.After(0.5, Reconcile) end

frame:SetScript("OnEvent", function(_, event, ...)
    local h = handlers[event]
    if h then
        local ok, err = pcall(h, ...)
        if not ok then Debug("error in " .. event .. ": " .. tostring(err)) end
    end
end)

SafeRegister("ADDON_LOADED")
SafeRegister("PLAYER_LOGIN")

-- Housekeeping: drop stale snapshots.
C_Timer.NewTicker(30, function()
    local now = GetTime()
    for k, p in pairs(pendingCasts) do if now - p.t > 30 then pendingCasts[k] = nil end end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local HELP = {
    "|cffffff00/dbb|r - open Drive-By Buffs (your highlights)",
    "|cffffff00/dbb board|r, |cffffff00/dbb buffery|r, |cffffff00/dbb achievements|r, |cffffff00/dbb about|r - open a tab",
    "|cffffff00/dbb options|r - open the options",
    "|cffffff00/dbb stats|r - your numbers on this character",
    "|cffffff00/dbb recent|r - your last 10 drive-bys, counted or not",
    "|cffffff00/dbb addbuff|r <aura name> [minutes] - count another buff",
    "|cffffff00/dbb removebuff|r <aura name> - stop counting an added buff",
    "|cffffff00/dbb minimap|r - show or hide the minimap button",
    "|cffffff00/dbb debug|r - print buff detection details to chat",
    "|cffffff00/dbb names|r - show how names are read (for bug reports)",
    "|cffffff00/dbb queue|r - show what the buff queue sees and why it might be hidden",
    "|cffffff00/dbb welcome|r - show the welcome window again",
}

function DBB.StatsText()
    local wg, wr = DBB.WeekTotals(cdb)
    local l = cdb.lifetime
    return string.format("Given: %d lifetime, %d last 7 days (%d to addon users).  "
        .. "Received: %d lifetime, %d last 7 days (%d from addon users).  Blocked repeats: %d.",
        l.given, wg, l.givenToUsers or 0, l.received, wr, l.receivedFromUsers or 0, cdb.blocked or 0)
end

-- Prints every way the game reports a unit's name (to check surname handling).
local function NameReport(unit)
    if not UnitExists(unit) then return Print(unit .. ": none") end
    local n, r = UnitName(unit)
    local parts = { unit .. ":", "UnitName = " .. tostring(n) .. " / " .. tostring(r) }
    if GetUnitName then parts[#parts + 1] = "GetUnitName(true) = " .. tostring(GetUnitName(unit, true)) end
    if UnitFullName then
        local fn, fr = UnitFullName(unit)
        parts[#parts + 1] = "UnitFullName = " .. tostring(fn) .. " / " .. tostring(fr)
    end
    local display, whisper = DBB.UnitNames(unit)
    parts[#parts + 1] = "-> shown as \"" .. tostring(display) .. "\", whisper to \"" .. tostring(whisper) .. "\""
    Print(table.concat(parts, "  "))
end

SLASH_DRIVEBYBUFFS1 = "/dbb"
SLASH_DRIVEBYBUFFS2 = "/drivebybuffs"
SlashCmdList.DRIVEBYBUFFS = function(msg)
    msg = strtrim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()

    if cmd == "" then
        if DBB.ToggleWindow then DBB:ToggleWindow() end
    elseif cmd == "board" or cmd == "lb" or cmd == "leaderboard" then
        if DBB.ShowWindow then DBB:ShowWindow("board") end
    elseif cmd == "buffery" then
        if DBB.ShowWindow then DBB:ShowWindow("buffery") end
    elseif cmd == "achievements" or cmd == "ach" then
        if DBB.ShowWindow then DBB:ShowWindow("achievements") end
    elseif cmd == "about" then
        if DBB.ShowWindow then DBB:ShowWindow("about") end
    elseif cmd == "options" or cmd == "config" or cmd == "opt" then
        if DBB.OpenOptions then DBB.OpenOptions() end
    elseif cmd == "stats" then
        Print(DBB.StatsText())
    elseif cmd == "recent" then
        if #cdb.recent == 0 then Print("Nothing yet. Go buff a stranger!") end
        for i = 1, math.min(10, #cdb.recent) do
            local r = cdb.recent[i]
            Print(string.format("%s %s %s %s %s%s", date("%H:%M", r.t),
                r.dir == "given" and "gave" or "got", r.buff,
                r.dir == "given" and "to" or "from", ClassColored(r.name, r.class),
                r.counted and "" or (" |cffff5555(not counted: " .. (r.why or "?") .. ")|r")))
        end
    elseif cmd == "addbuff" and rest ~= "" then
        local name, mins = rest:match("^(.-)%s+(%d+)$")
        name = name or rest
        db.extraBuffs[name] = (tonumber(mins) or DEFAULT_DURATION / 60) * 60
        DBB:RebuildNames()
        Print("Now counting: " .. name)
    elseif cmd == "removebuff" and rest ~= "" then
        for k in pairs(db.extraBuffs) do
            if k:lower() == rest:lower() then db.extraBuffs[k] = nil end
        end
        DBB:RebuildNames()
        Print("Stopped counting: " .. rest)
    elseif cmd == "minimap" then
        db.showMinimap = not db.showMinimap
        if DBB.UpdateMinimapButton then DBB:UpdateMinimapButton() end
        Print(db.showMinimap and "Minimap button shown." or "Minimap button hidden. /dbb minimap brings it back.")
    elseif cmd == "welcome" then
        if DBB.ShowWelcome then DBB:ShowWelcome() end
    elseif cmd == "queue" then
        if DBB.QueueReport then DBB:QueueReport() end
    elseif cmd == "names" then
        NameReport("player")
        NameReport("target")
        Print("Learned full name for you: " .. tostring(cdb.myFullName))
    elseif cmd == "share" then
        if DBB.Broadcast then DBB:Broadcast(true) end
    elseif cmd == "debug" then
        db.debug = not db.debug
        Print("Debug " .. (db.debug and "on: buff events and messages will print to chat." or "off."))
        if db.debug then
            Print(string.format("Cast events: %s, aura events: %s, channel joined: %s",
                tostring(DBB.status.castEvents), tostring(DBB.status.auraEvents),
                tostring(DBB.IsChannelReady and DBB:IsChannelReady())))
        end
    else
        for _, line in ipairs(HELP) do Print(line) end
    end
    if DBB.OnStatsChanged then DBB.OnStatsChanged() end
end

function DriveByBuffs_OnCompartmentClick(_, button)
    if button == "RightButton" then
        if DBB.OpenOptions then DBB.OpenOptions() end
    elseif DBB.ToggleWindow then
        DBB:ToggleWindow()
    end
end
