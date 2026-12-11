-- Drive-By Buffs: the buff queue. Lists strangers near you who are missing one
-- of your buffs. Click the button (or press its keybind) to buff the first one;
-- spam it to work through the queue. Out of combat only: the game locks
-- click-to-cast buttons during combat.
local ADDON, ns = ...
local DBB = ns.DBB
local UI = DBB.UI

local IsSecret, SafeCall, Debug = DBB.IsSecret, DBB.SafeCall, DBB.Debug

local BINDING = "CLICK DriveByBuffsCastButton:LeftButton"
BINDING_HEADER_DRIVEBYBUFFS = "Drive-By Buffs"
_G["BINDING_NAME_" .. BINDING] = "Buff the next player in the queue"
DBB.QUEUE_BINDING = BINDING

local SCAN_EVERY = 1.5    -- seconds
local SCAN_CAP = 30       -- stop looking after this many waiting buffs
local SKIP_AFTER_FAIL = 20
local SKIP_AFTER_CAST = 8 -- give the aura time to show up

---------------------------------------------------------------------------
-- Buffs the queue can cast. ranks = { { spellID, levelLearned }, ... }
-- covers = group versions that mean they already have it.
---------------------------------------------------------------------------

local CASTER = { PRIEST = true, MAGE = true, WARLOCK = true, DRUID = true, PALADIN = true, SHAMAN = true, HUNTER = true }

DBB.QUEUE_BUFFS = {
    { key = "fort", class = "PRIEST", on = true,
      ranks = { { 1243, 1 }, { 1244, 12 }, { 1245, 24 }, { 2791, 36 }, { 10937, 48 }, { 10938, 60 } },
      covers = { 21562, 21564 } },
    { key = "spirit", class = "PRIEST", on = true,
      ranks = { { 14752, 30 }, { 14818, 40 }, { 14819, 50 }, { 27841, 60 } },
      covers = { 27681 }, forTarget = function(class) return CASTER[class] end },
    { key = "shadow", class = "PRIEST", on = false,
      ranks = { { 976, 30 }, { 10957, 42 }, { 10958, 56 } },
      covers = { 27683 } },
    { key = "ai", class = "MAGE", on = true,
      ranks = { { 1459, 1 }, { 1460, 14 }, { 1461, 28 }, { 10156, 42 }, { 10157, 56 } },
      covers = { 23028 }, forTarget = function(class) return CASTER[class] end },
    { key = "motw", class = "DRUID", on = true,
      ranks = { { 1126, 1 }, { 5232, 10 }, { 6756, 20 }, { 5234, 30 }, { 8907, 40 }, { 9884, 50 }, { 9885, 60 } },
      covers = { 21849, 21850 } },
    { key = "thorns", class = "DRUID", on = false,
      ranks = { { 467, 6 }, { 782, 14 }, { 1075, 24 }, { 8914, 34 }, { 9756, 44 }, { 9910, 54 } } },
    -- Paladins: one of your Blessings per player. The first enabled one that
    -- suits their class wins.
    { key = "kings", class = "PALADIN", on = true, blessing = true,
      ranks = { { 20217, 20 } }, covers = { 25898 } },
    { key = "wisdom", class = "PALADIN", on = true, blessing = true,
      ranks = { { 19742, 14 }, { 19850, 24 }, { 19852, 34 }, { 19853, 44 }, { 19854, 54 }, { 25290, 60 } },
      covers = { 25894, 25918 }, forTarget = function(class) return CASTER[class] end },
    { key = "might", class = "PALADIN", on = true, blessing = true,
      ranks = { { 19740, 4 }, { 19834, 12 }, { 19835, 22 }, { 19836, 32 }, { 19837, 42 }, { 19838, 52 }, { 25291, 60 } },
      covers = { 25782, 25916 }, forTarget = function(class) return not CASTER[class] end },
    { key = "salvation", class = "PALADIN", on = false, blessing = true,
      ranks = { { 1038, 26 } }, covers = { 25895 } },
    { key = "light", class = "PALADIN", on = false, blessing = true,
      ranks = { { 19977, 40 }, { 19978, 50 }, { 19979, 60 } }, covers = { 25890 } },
    { key = "breath", class = "WARLOCK", on = false,
      ranks = { { 5697, 16 } } },
}

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return SafeCall(C_Spell.GetSpellName, id) end
    return SafeCall(GetSpellInfo, id)
end

local function SpellIcon(id) return DBB.SpellIcon(id) or "Interface\\Icons\\INV_Misc_QuestionMark" end

-- Known spells and names don't change between scans; look them up once and
-- forget them when your spellbook changes.
local knownCache, nameCache = {}, {}

local function Knows(id)
    local k = knownCache[id]
    if k == nil then
        k = (IsPlayerSpell and SafeCall(IsPlayerSpell, id)) or (IsSpellKnown and SafeCall(IsSpellKnown, id)) or false
        k = k and true or false
        knownCache[id] = k
    end
    return k
end

local function CachedName(id)
    local n = nameCache[id]
    if not n then
        n = SpellName(id)
        if n then nameCache[id] = n end -- retry later if the client hadn't loaded it
    end
    return n
end

function DBB.QueueBuffName(b) return CachedName(b.ranks[1][1]) or b.key end
function DBB.QueueBuffIcon(b) return SpellIcon(b.ranks[1][1]) end
function DBB.QueueBuffKnown(b) return Knows(b.ranks[1][1]) end

function DBB.QueueBuffEnabled(b)
    local v = DBB.db.queue.buffs[b.key]
    if v == nil then return b.on end
    return v
end

-- Buffs for my class, in list order.
local myBuffs
function DBB.MyQueueBuffs()
    if myBuffs then return myBuffs end
    local _, class = UnitClass("player")
    local out = {}
    for _, b in ipairs(DBB.QUEUE_BUFFS) do
        if b.class == class then out[#out + 1] = b end
    end
    if class then myBuffs = out end
    return out
end

local function ForgetSpells() wipe(knownCache) end

-- Highest rank I know that a player of this level can take. A rank learned at
-- level L lands on players of level L - 10 or higher ("target is too low level").
local function PickRank(b, level)
    if not level or level <= 0 then level = 60 end -- "??": much higher than me
    for i = #b.ranks, 1, -1 do
        local id, learned = b.ranks[i][1], b.ranks[i][2]
        if learned - 10 <= level and Knows(id) then return id, i end
    end
end

-- Highest rank I know at all.
local function TopKnownRank(b)
    for i = #b.ranks, 1, -1 do
        if Knows(b.ranks[i][1]) then return i end
    end
end

---------------------------------------------------------------------------
-- Scanning
---------------------------------------------------------------------------

local queue = {}        -- { { guid, name, class, unit, buff, spellId, rank, cast, icon }, ... }
local NOBODY = {}       -- shared empty queue while hidden
local skip = {}         -- [guid .. "|" .. key] = time() until which to skip
local pending           -- the entry being cast
local holder, button, preview

-- Not "mouseover": it's gone by the time you move the mouse to the button.
local SCAN_UNITS = { "target", "softfriend", "focus" }
local NAMEPLATES = {}
for i = 1, 40 do NAMEPLATES[i] = "nameplate" .. i end

-- Fallback for clients without name lookups: names of helpful auras on a
-- unit, and which ones are mine. Reuses two tables to keep garbage down.
local auraNames, auraMine = {}, {}
local function UnitBuffs(unit)
    wipe(auraNames); wipe(auraMine)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
            if not ok or not a then break end
            if IsSecret(a.name) then return nil end -- can't tell right now
            auraNames[a.name] = true
            if not IsSecret(a.sourceUnit) and a.sourceUnit == "player" then auraMine[a.name] = true end
        end
    elseif UnitAura then
        for i = 1, 40 do
            local ok, n, _, _, _, _, _, source = pcall(UnitAura, unit, i, "HELPFUL")
            if not ok or not n then break end
            if IsSecret(n) then return nil end
            auraNames[n] = true
            if source == "player" then auraMine[n] = true end
        end
    end
    return auraNames, auraMine
end

-- Look up one aura by name instead of reading all of them, when the client can.
local function ByName() return C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName end

-- Does the unit have this aura? true / false, or nil when it can't tell.
local function HasAura(unit, name, mineOnly, list)
    local fn = ByName()
    if fn then
        local ok, a = pcall(fn, unit, name, mineOnly and "HELPFUL|PLAYER" or "HELPFUL")
        if not ok then return nil end
        return a ~= nil
    end
    return (mineOnly and list.mine or list.names)[name] == true
end

-- Already has this buff or a group version of it? (can't tell = yes)
local function HasAny(unit, b, list)
    if HasAura(unit, DBB.QueueBuffName(b), false, list) ~= false then return true end
    for _, id in ipairs(b.covers or {}) do
        local n = CachedName(id)
        if n and HasAura(unit, n, false, list) ~= false then return true end
    end
    return false
end

-- Paladins: is one of my Blessings already on them?
local function HasMyBlessing(unit, list)
    for _, other in ipairs(DBB.MyQueueBuffs()) do
        if other.blessing and Knows(other.ranks[1][1]) and HasAura(unit, DBB.QueueBuffName(other), true, list) then
            return true
        end
    end
    return false
end

local function InRange(spell, unit)
    local r
    if C_Spell and C_Spell.IsSpellInRange then
        r = SafeCall(C_Spell.IsSpellInRange, spell, unit)
    elseif IsSpellInRange then
        r = SafeCall(IsSpellInRange, spell, unit)
    end
    if r == nil then return true end -- unknown: let the cast decide
    return r == true or r == 1
end

-- Current and max mana, trying each API the client might have.
-- Returns cur, max, how (for /dbb queue), or nil when none can be read.
local MANA_TRIES = {
    { "UnitPower(player, 0)", function() return UnitPower("player", 0), UnitPowerMax("player", 0) end },
    { "UnitPower(player)", function() return UnitPower("player"), UnitPowerMax("player") end },
    { "UnitMana(player)", function() return UnitMana("player"), UnitManaMax("player") end },
}
local function ManaNow()
    for _, t in ipairs(MANA_TRIES) do
        local ok, cur, max = pcall(t[2])
        if ok and type(cur) == "number" and type(max) == "number" and not IsSecret(cur) and not IsSecret(max)
            and max > 0 then
            return cur, max, t[1]
        end
    end
end
DBB.QueueManaNow = ManaNow

-- Mana cost of a spell rank, or nil if unknown.
local function ManaCost(id)
    local fn = (C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost
    local costs = SafeCall(fn, id)
    if type(costs) ~= "table" then return nil end
    for _, c in ipairs(costs) do
        local isMana = (not IsSecret(c.type) and c.type == 0) or (not IsSecret(c.name) and c.name == "MANA")
        local cost = not IsSecret(c.cost) and c.cost or (not IsSecret(c.minCost) and c.minCost) or nil
        if isMana and type(cost) == "number" then return cost end
    end
end
DBB.QueueManaCost = ManaCost

-- The game's own "can't afford it" flag, when cost can't be read.
local function NoManaFor(id)
    local fn = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
    if not fn then return false end
    local ok, usable, noMana = pcall(fn, id)
    return ok and not IsSecret(noMana) and noMana == true
end

-- Optional mana reserve: would this cast leave me below it?
local function BreaksReserve(id)
    if NoManaFor(id) then return true end -- can't cast it at all
    local q = DBB.db.queue
    if not q.reserveMana then return false end
    local cur, max = ManaNow()
    local cost = ManaCost(id)
    if not cur or not cost then return false end
    return (cur - cost) / max * 100 < (q.reservePct or 25)
end
DBB.QueueBreaksReserve = BreaksReserve

local function RecentlyGiven(guid, buffName)
    local prev = DBB.cdb and DBB.cdb.lastGiven[guid .. "|" .. buffName]
    if not prev then return false end
    local dur = prev[2] or 1800
    return time() - prev[1] < dur * DBB.REPEAT_FRACTION
end

local function Eligible(unit, guid)
    if not SafeCall(UnitIsPlayer, unit) then return false end
    if SafeCall(UnitIsUnit, unit, "player") then return false end
    if not SafeCall(UnitCanAssist, "player", unit) then return false end
    if SafeCall(UnitIsDeadOrGhost, unit) then return false end
    if SafeCall(UnitIsConnected, unit) == false then return false end
    if DBB.InMyGroup(guid) then return false end
    local q = DBB.db.queue
    if q.skipPvP and SafeCall(UnitIsPVP, unit) and not SafeCall(UnitIsPVP, "player") then return false end
    if q.skipAFK and SafeCall(UnitIsAFK, unit) then return false end
    return true
end

-- Queue entries are reused between scans (one per player and buff) so a busy
-- city doesn't churn out garbage every second and a half.
local pool, poolSize = {}, 0
local function Entry(guid, b)
    local key = guid .. "|" .. b.key
    local e = pool[key]
    if not e then
        if poolSize > 300 then wipe(pool); poolSize = 0 end
        e = { guid = guid, buff = b }
        pool[key] = e
        poolSize = poolSize + 1
    end
    return e
end

-- Entries for one unit (a priest may owe Fortitude and Divine Spirit).
-- Cheap checks first; names and AFK are only read for players who need a buff.
local function EntriesFor(unit, out, seen)
    local guid = SafeCall(UnitGUID, unit)
    if not guid or seen[guid] then return end
    seen[guid] = true
    if not Eligible(unit, guid) then return end
    local list
    if not ByName() then
        local names, mine = UnitBuffs(unit)
        if not names then return end
        list = { names = names, mine = mine }
    end
    local okC, _, class = pcall(UnitClass, unit)
    if not okC or IsSecret(class) then class = nil end
    local level = SafeCall(UnitLevel, unit)
    local now = time()
    local blessingDone, display, afk, favor = false, nil, nil, nil
    for _, b in ipairs(DBB.MyQueueBuffs()) do
        if DBB.QueueBuffEnabled(b) and not (b.blessing and blessingDone)
            and (not b.forTarget or b.forTarget(class)) and Knows(b.ranks[1][1]) then
            local buffName = DBB.QueueBuffName(b)
            if b.blessing and HasMyBlessing(unit, list) then
                blessingDone = true -- only one of my Blessings fits on a player
            elseif (skip[guid .. "|" .. b.key] or 0) <= now and not RecentlyGiven(guid, buffName)
                and not HasAny(unit, b, list) then
                local id, rank = PickRank(b, level)
                if id and not BreaksReserve(id) and InRange(buffName, unit) then
                    if not display then
                        display = DBB.UnitNames and (DBB.UnitNames(unit)) or SafeCall(UnitName, unit) or "?"
                        afk = SafeCall(UnitIsAFK, unit) and true or nil
                        favor = DBB.BuffedMeRecently(guid) or nil
                    end
                    -- Plain name casts your top rank; name a rank only when it must be lower.
                    local lower = rank < (TopKnownRank(b) or rank)
                    local e = Entry(guid, b)
                    e.name, e.class, e.unit, e.level = display, class, unit, level
                    e.buffName, e.spellId, e.rank, e.afk, e.favor = buffName, id, rank, afk, favor
                    e.cast = lower and (buffName .. "(Rank " .. rank .. ")") or buffName
                    e.icon = SpellIcon(id)
                    out[#out + 1] = e
                    if b.blessing then blessingDone = true end
                end
            end
        end
    end
end

local scanOut, scanSeen, scanAlt = {}, {}, {}
local function Scan()
    -- Two lists swapped each scan: the one on screen stays intact while the next fills.
    scanOut, scanAlt = scanAlt, scanOut
    local out, seen = scanOut, scanSeen
    wipe(out); wipe(seen)
    for _, u in ipairs(SCAN_UNITS) do EntriesFor(u, out, seen) end
    for i = 1, 40 do
        if #out >= SCAN_CAP then out.capped = true; break end
        local u = NAMEPLATES[i]
        if SafeCall(UnitExists, u) then EntriesFor(u, out, seen) end
    end
    -- Players who just buffed you go first (return the favor); AFK players last.
    local q = DBB.db.queue
    for i, e in ipairs(out) do
        e.order = i
        e.rankKey = (e.afk and 2 or 0) - ((q.returnFavor and e.favor) and 1 or 0)
    end
    table.sort(out, function(a, b)
        if a.rankKey ~= b.rankKey then return a.rankKey < b.rankKey end
        return a.order < b.order
    end)
    return out
end

-- Did this player give me a drive-by buff in the last 30 minutes?
function DBB.BuffedMeRecently(guid)
    local g = DBB.cdb and DBB.cdb.givers[guid]
    return g and g.t and time() - g.t < 1800 or false
end
DBB.ScanQueue = Scan

---------------------------------------------------------------------------
-- When to hide
---------------------------------------------------------------------------

local function ManaPercent()
    local cur, max = ManaNow()
    if not cur then return 100 end
    return cur / max * 100
end

-- Food and drink auras share these names across ranks.
local EAT_DRINK = { ["Food"] = true, ["Drink"] = true, ["Refreshment"] = true, ["Food & Drink"] = true }
local function IsEatingOrDrinking()
    local names = UnitBuffs("player")
    if not names then return false end
    for n in pairs(names) do
        if EAT_DRINK[n] then return true end
    end
    return false
end

-- Returns a reason to hide, or nil.
local function HideReason()
    local q = DBB.db.queue
    if not q.enabled then return "off" end
    if #DBB.MyQueueBuffs() == 0 then return "no buffs for this class" end
    if InCombatLockdown() then return "combat" end
    if SafeCall(UnitIsDeadOrGhost, "player") then return "dead" end
    if UnitOnTaxi and SafeCall(UnitOnTaxi, "player") then return "flying" end
    if q.hideMounted and IsMounted and SafeCall(IsMounted) then return "mounted" end
    if q.hideLowMana and ManaPercent() < (q.minMana or 20) then return "low mana" end
    if q.hideEating and IsEatingOrDrinking() then return "eating or drinking" end
end
DBB.QueueHideReason = HideReason

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------

local function KeyText()
    local key = GetBindingKey and GetBindingKey(BINDING)
    if key and GetBindingText then key = GetBindingText(key, "KEY_") end
    return key
end
DBB.QueueKeyText = KeyText

local PAD, BTN_H, ROW_H, MORE_H = 4, 40, 17, 14
local MAX_ROWS = 10
local FADE_SPEED = 3 -- alpha per second

local function GrowsUp() return DBB.db.queue.grow ~= "down" end

-- Saved as screen edges so the panel can grow up or down from a fixed spot.
local function SavePosition()
    local l, b, t = holder:GetLeft(), holder:GetBottom(), holder:GetTop()
    if l and b and t then DBB.db.queue.pos = { left = l, bottom = b, top = t } end
end

local function PlaceHolder()
    holder:ClearAllPoints()
    local pos = DBB.db.queue.pos
    if type(pos) ~= "table" or not pos.left then
        if GrowsUp() then
            holder:SetPoint("BOTTOM", UIParent, "CENTER", 0, -260)
        else
            holder:SetPoint("TOP", UIParent, "CENTER", 0, -180)
        end
    elseif GrowsUp() then
        holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", pos.left, pos.bottom)
    else
        holder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.left, pos.top)
    end
end

local function StartDrag()
    if InCombatLockdown() or DBB.db.queue.locked then return end
    holder:StartMoving()
end

local function StopDrag()
    holder:StopMovingOrSizing()
    SavePosition()
    PlaceHolder()
end

local function Draggable(f)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", StartDrag)
    f:SetScript("OnDragStop", StopDrag)
end

local function Build()
    if holder then return end
    local ok, h = pcall(CreateFrame, "Frame", "DriveByBuffsQueue", UIParent, "BackdropTemplate")
    if not ok then h = CreateFrame("Frame", "DriveByBuffsQueue", UIParent) end
    holder = h
    h:SetSize(240, 70)
    h:SetFrameStrata("MEDIUM")
    h:SetClampedToScreen(true)
    h:SetMovable(true)
    h:EnableMouse(true)
    Draggable(h)
    if h.SetBackdrop then
        h:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        h:SetBackdropColor(0.05, 0.05, 0.07, 0.9)
        h:SetBackdropBorderColor(0.2, 0.6, 1, 0.9)
    end

    -- Fade a bit when the mouse isn't over it
    h:SetScript("OnUpdate", function(self, dt)
        local q = DBB.db.queue
        local want = 1
        if q.fade and not preview and not self:IsMouseOver() then want = q.fadeAlpha or 0.5 end
        local a = self:GetAlpha() or 1
        if math.abs(a - want) > 0.01 then
            local step = FADE_SPEED * dt
            self:SetAlpha(a < want and math.min(want, a + step) or math.max(want, a - step))
        end
    end)

    -- The click-to-cast button (secure: the game only lets it change out of combat)
    button = CreateFrame("Button", "DriveByBuffsCastButton", h, "SecureActionButtonTemplate")
    button:SetHeight(BTN_H)
    -- Both: the game acts on whichever one matches "cast on key down".
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("type", "macro")
    Draggable(button)
    local hl = button:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(36, 36)
    button.icon:SetPoint("LEFT", 2, 0)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    -- Keybind on the icon, like an action button's hotkey
    button.hotkey = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
    button.hotkey:SetPoint("TOPRIGHT", button.icon, "TOPRIGHT", -1, -2)
    button.hotkey:SetJustifyH("RIGHT")
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Drive-By Buffs queue")
        local key = KeyText()
        GameTooltip:AddLine("Click" .. (key and (" or press " .. key) or "") .. " to buff this player.", 1, 1, 1, true)
        if not DBB.db.queue.locked then GameTooltip:AddLine("Drag to move. Lock it in options.", 0.7, 0.7, 0.7, true) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
    button.name = UI.Label(button, "", "GameFontNormal")
    button.name:SetPoint("TOPLEFT", button.icon, "TOPRIGHT", 8, -2)
    button.name:SetPoint("RIGHT", -4, 0)
    button.name:SetWordWrap(false)
    button.buff = UI.Label(button, "", "GameFontHighlightSmall")
    button.buff:SetPoint("TOPLEFT", button.name, "BOTTOMLEFT", 0, -3)
    button.buff:SetPoint("RIGHT", -4, 0)
    button.buff:SetWordWrap(false)

    -- Point the button at the first player right before each click, using a
    -- fresh unit token. Skip the click while the global cooldown runs so spam
    -- clicking doesn't skip anyone.
    button:SetScript("PreClick", function(self, mouse, down)
        if InCombatLockdown() then return end
        local edge = down and "down" or "up"
        local function off(why)
            self:SetAttribute("type", nil)
            Debug("queue click (" .. edge .. "): nothing cast, " .. why)
        end
        -- First player still in sight; drop anyone who walked off.
        local e, unit
        while queue[1] do
            unit = DBB.FindUnit(queue[1].guid)
            if unit then e = queue[1]; break end
            Debug("queue: " .. tostring(queue[1].name) .. " is no longer visible, skipping")
            table.remove(queue, 1)
        end
        if not e then pending = nil; return off("nobody left in sight") end
        local onCD = false
        if C_Spell and C_Spell.GetSpellCooldown then
            local cd = SafeCall(C_Spell.GetSpellCooldown, e.spellId)
            onCD = type(cd) == "table" and not IsSecret(cd.startTime) and (cd.startTime or 0) > 0 and (cd.duration or 0) > 0
        elseif GetSpellCooldown then
            local okCD, start, dur = pcall(GetSpellCooldown, e.spellId)
            onCD = okCD and not IsSecret(start) and start and start > 0 and dur and dur > 0
        end
        if onCD then return off("spell on cooldown") end
        -- Forever ignores nameplate units when an addon casts, so target the
        -- player by name, cast, and put your old target back. Clearing first
        -- means a failed /targetexact can't land the buff on someone else.
        -- Plain name for your top rank, "Spell(Rank N)" when they need a lower one.
        local macro
        if unit == "target" then
            macro = "/cast [@target,help,nodead] " .. e.cast
        else
            local hadTarget = SafeCall(UnitExists, "target")
            local first = SafeCall(UnitName, unit)
            local lines = { "/cleartarget", "/targetexact " .. e.name }
            if first and first ~= e.name then lines[#lines + 1] = "/targetexact [noexists] " .. first end
            macro = table.concat({
                table.concat(lines, "\n"),
                "/cast [@target,help,nodead] " .. e.cast,
                hadTarget and "/targetlasttarget" or "/cleartarget",
            }, "\n")
        end
        self:SetAttribute("type", "macro")
        self:SetAttribute("macrotext", macro)
        pending = e
        pending.at = GetTime()
        Debug("queue click (" .. edge .. "): " .. e.cast .. " on " .. tostring(e.name)
            .. (unit == "target" and " (your target)" or " (by name)"))
    end)

    -- Small button in the corner that opens the Drive-By Buffs window
    local open = CreateFrame("Button", nil, h)
    open:SetSize(16, 16)
    open:SetPoint("TOPRIGHT", -5, -5)
    open:SetFrameLevel((button:GetFrameLevel() or 1) + 5)
    open.icon = open:CreateTexture(nil, "ARTWORK")
    open.icon:SetAllPoints()
    open.icon:SetTexture("Interface\\Icons\\Spell_Holy_WordFortitude")
    open.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local ohl = open:CreateTexture(nil, "HIGHLIGHT")
    ohl:SetAllPoints()
    ohl:SetColorTexture(1, 1, 1, 0.25)
    open:SetScript("OnClick", function() DBB:ToggleWindow() end)
    open:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Open Drive-By Buffs")
        GameTooltip:Show()
    end)
    open:SetScript("OnLeave", GameTooltip_Hide)
    h.open = open

    -- Players waiting after the first one
    h.rows = {}
    for i = 1, MAX_ROWS do
        local r = CreateFrame("Frame", nil, h)
        r:SetSize(232, ROW_H)
        r:EnableMouse(true)
        Draggable(r)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(14, 14)
        r.icon:SetPoint("LEFT", 2, 0)
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.text = UI.Label(r, "", "GameFontHighlightSmall")
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
        r.text:SetWidth(200)
        r.text:SetWordWrap(false)
        r:Hide()
        h.rows[i] = r
    end
    h.more = UI.Label(h, "", "GameFontDisableSmall")

    PlaceHolder()
    h:Hide()
end

-- Stack the pieces. Growing up keeps the button at the bottom and adds rows
-- above it; growing down keeps it at the top.
local function Layout(rows, hasMore)
    local up = GrowsUp()
    local height = PAD + BTN_H + rows * ROW_H + (hasMore and MORE_H or 0) + PAD + 2
    holder:SetHeight(height)
    button:ClearAllPoints()
    holder.more:ClearAllPoints()
    if up then
        button:SetPoint("BOTTOMLEFT", PAD, PAD)
        button:SetPoint("BOTTOMRIGHT", -PAD, PAD)
        local y = PAD + BTN_H
        for i = 1, rows do
            local r = holder.rows[i]
            r:ClearAllPoints()
            r:SetPoint("BOTTOMLEFT", PAD + 2, y + (i - 1) * ROW_H)
        end
        holder.more:SetPoint("BOTTOMLEFT", PAD + 4, y + rows * ROW_H + 1)
    else
        local y = PAD
        button:SetPoint("TOPLEFT", PAD, -y)
        button:SetPoint("TOPRIGHT", -PAD, -y)
        y = y + BTN_H
        for i = 1, rows do
            local r = holder.rows[i]
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", PAD + 2, -(y + (i - 1) * ROW_H))
        end
        holder.more:SetPoint("TOPLEFT", PAD + 4, -(y + rows * ROW_H + 1))
    end
end

function DBB.QueueTags(e)
    local t = ""
    if e.favor and DBB.db.queue.returnFavor then t = t .. " |cff33ff99buffed you!|r" end
    if e.afk then t = t .. " |cff888888AFK|r" end
    return t
end

local function Render()
    if not holder or InCombatLockdown() then return end
    local key = KeyText()
    -- Short form for the icon: SHIFT-F -> S-F
    local short = key and key:gsub("[Ss][Hh][Ii][Ff][Tt]%-", "S-"):gsub("[Cc][Tt][Rr][Ll]%-", "C-")
        :gsub("[Aa][Ll][Tt]%-", "A-"):gsub("Mouse Button ", "M"):gsub("Num Pad ", "N")
    button.hotkey:SetText(short or "")
    local maxRows = math.max(0, math.min(MAX_ROWS, DBB.db.queue.maxRows or 4))
    if preview then
        button.icon:SetTexture("Interface\\Icons\\Spell_Holy_WordFortitude")
        button.name:SetText("Drag me where you like")
        button.buff:SetText("|cff888888Players missing your buffs show up here|r")
        for i, r in ipairs(holder.rows) do
            if i <= maxRows then
                r.icon:SetTexture("Interface\\Icons\\Spell_Holy_WordFortitude")
                r.text:SetText("|cff888888Next player " .. i .. "|r")
                r:Show()
            else
                r:Hide()
            end
        end
        holder.more:SetText("")
        Layout(maxRows, false)
        holder:Show()
        return
    end
    local e = queue[1]
    if not e or HideReason() then holder:Hide(); return end
    button.icon:SetTexture(e.icon)
    local lvl = e.level and e.level > 0 and (" |cff888888" .. e.level .. "|r") or ""
    button.name:SetText(DBB.ClassColored(e.name, e.class) .. lvl .. DBB.QueueTags(e))
    local rankNote = e.cast ~= e.buffName and ("  |cff888888rank " .. e.rank .. "|r") or ""
    button.buff:SetText(e.buffName .. rankNote .. (key and "" or "  |cff888888click to cast|r"))

    local shown = math.min(maxRows, #queue - 1)
    for i, r in ipairs(holder.rows) do
        local n = i <= shown and queue[i + 1]
        if n then
            r.icon:SetTexture(n.icon)
            r.text:SetText(DBB.ClassColored(n.name, n.class) .. DBB.QueueTags(n) .. "  |cff888888" .. n.buffName .. "|r")
            r:Show()
        else
            r:Hide()
        end
    end

    -- Anything that didn't fit: one summary line
    local listed = { [e.guid] = true }
    for i = 2, shown + 1 do listed[queue[i].guid] = true end
    local players, seen, buffs = 0, {}, 0
    for i = shown + 2, #queue do
        local n = queue[i]
        buffs = buffs + 1
        if not listed[n.guid] and not seen[n.guid] then seen[n.guid] = true; players = players + 1 end
    end
    local line
    if queue.capped then
        -- We stop counting at SCAN_CAP, so the real number is unknown: just say it's a lot.
        line = (shown > 0 and "+ " or "") .. "|cffffd100A LOT|r more players nearby need a buff"
    elseif players > 0 then
        line = string.format("%s|cffffd100%d|r more %s nearby %s a buff", shown > 0 and "+ " or "", players,
            players == 1 and "player" or "players", players == 1 and "needs" or "need")
    elseif buffs > 0 then
        line = string.format("+ |cffffd100%d|r more %s", buffs, buffs == 1 and "buff" or "buffs")
    end
    holder.more:SetText(line or "")
    Layout(shown, line ~= nil)
    holder:Show()
end

local function Update()
    if InCombatLockdown() then return end
    if not holder then Build() end
    if preview then Render(); return end
    if HideReason() then queue = NOBODY; Render(); return end
    queue = Scan()
    Render()
end
DBB.UpdateQueue = Update

-- Options: show a placeholder so the panel can be dragged while nobody needs a buff.
function DBB:ToggleQueuePreview()
    if InCombatLockdown() then return end
    if not holder then Build() end
    preview = not preview
    Update()
    return preview
end

-- Options: growth direction changed; keep the panel where it is.
function DBB:QueueLayoutChanged()
    if InCombatLockdown() or not holder then return end
    PlaceHolder()
    Render()
end

function DBB:ResetQueuePosition()
    if InCombatLockdown() then return end
    DBB.db.queue.pos = nil
    if holder then PlaceHolder() end
end

---------------------------------------------------------------------------
-- Keybind (also under Key Bindings > AddOns)
---------------------------------------------------------------------------

function DBB.SetQueueKey(key)
    if InCombatLockdown() or not SetBinding then return false end
    for _, old in ipairs({ GetBindingKey(BINDING) }) do SetBinding(old) end
    if key then SetBinding(key, BINDING) end
    if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
    Render()
    return true
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local function Chain(event, fn)
    local prev = DBB.handlers[event]
    DBB.handlers[event] = function(...)
        if prev then prev(...) end
        fn(...)
    end
end

local function MatchesPending(spellID)
    if not pending or IsSecret(spellID) or not spellID then return false end
    if spellID == pending.spellId then return true end
    local n = SpellName(spellID)
    return n ~= nil and n == pending.buffName
end

-- /dbb queue: what the queue sees right now, for bug reports.
function DBB:QueueReport()
    local P = DBB.Print
    local mine = DBB.MyQueueBuffs()
    if #mine == 0 then P("Buff queue: your class has no buffs for it."); return end
    local why = HideReason()
    P("Buff queue: " .. (why and ("hidden (" .. why .. ")") or "active")
        .. ", keybind " .. (KeyText() or "none") .. ", button " .. (button and "built" or "missing"))
    local cur, max, how = ManaNow()
    if cur then
        P(string.format("  mana %d / %d (%d%%) via %s; hide below %s%%, reserve %s", cur, max, cur / max * 100, how,
            DBB.db.queue.hideLowMana and DBB.db.queue.minMana or "off",
            DBB.db.queue.reserveMana and (DBB.db.queue.reservePct .. "%") or "off"))
    else
        local ok, raw = pcall(UnitPower, "player", 0)
        P("  mana: can't read it (UnitPower gave " .. (not ok and "an error" or IsSecret(raw) and "a hidden value" or tostring(raw)) .. ")")
    end
    for _, b in ipairs(mine) do
        local rank = TopKnownRank(b)
        if rank then
            P(string.format("    %s rank %d costs %s mana", DBB.QueueBuffName(b), rank, tostring(ManaCost(b.ranks[rank][1]))))
        end
        P(string.format("  %s: %s, %s", DBB.QueueBuffName(b), DBB.QueueBuffEnabled(b) and "on" or "off",
            rank and ("up to rank " .. rank) or "not learned"))
    end
    local list = Scan()
    P(string.format("  %d waiting", #list))
    for i = 1, math.min(5, #list) do
        local e = list[i]
        P(string.format("  %d. %s @%s: %s", i, tostring(e.name), tostring(DBB.FindUnit(e.guid)), e.cast))
    end
end

function DBB:SetupQueue()
    if #DBB.MyQueueBuffs() == 0 then return end
    Build()
    DBB.SafeRegister("PLAYER_REGEN_DISABLED")
    DBB.SafeRegister("PLAYER_TARGET_CHANGED")
    DBB.SafeRegister("UPDATE_BINDINGS")

    -- Entering combat: hide now, while the game still allows it.
    Chain("PLAYER_REGEN_DISABLED", function()
        preview = false
        if holder then holder:Hide() end
    end)
    Chain("PLAYER_REGEN_ENABLED", function() C_Timer.After(0.3, Update) end)
    Chain("PLAYER_TARGET_CHANGED", Update)
    DBB.SafeRegister("SPELLS_CHANGED")
    Chain("SPELLS_CHANGED", ForgetSpells)
    Chain("UPDATE_BINDINGS", Render)
    Chain("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
        if unit ~= "player" or not MatchesPending(spellID) then return end
        skip[pending.guid .. "|" .. pending.buff.key] = time() + SKIP_AFTER_CAST
        Debug("queue: cast " .. pending.cast .. " on " .. tostring(pending.name))
        pending = nil
        Update()
    end)
    local function failed(unit, _, spellID)
        if unit ~= "player" or not MatchesPending(spellID) then return end
        -- Out of range, line of sight, too low level... move on for a bit.
        skip[pending.guid .. "|" .. pending.buff.key] = time() + SKIP_AFTER_FAIL
        Debug("queue: couldn't buff " .. tostring(pending.name) .. ", skipping for " .. SKIP_AFTER_FAIL .. "s")
        pending = nil
        Update()
    end
    Chain("UNIT_SPELLCAST_FAILED", failed)
    -- Debug: the game's own reason when a click doesn't cast.
    DBB.SafeRegister("UI_ERROR_MESSAGE")
    DBB.SafeRegister("ADDON_ACTION_BLOCKED")
    DBB.SafeRegister("ADDON_ACTION_FORBIDDEN")
    Chain("UI_ERROR_MESSAGE", function(_, msg)
        if pending and GetTime() - (pending.at or 0) < 1.5 then
            Debug("queue: game said \"" .. tostring(msg) .. "\" casting on " .. tostring(pending.name))
        end
    end)
    local function blocked(addon, fn)
        if addon == ADDON then DBB.Print("Buff queue was blocked by the game (" .. tostring(fn) .. "). Please report this.") end
    end
    Chain("ADDON_ACTION_BLOCKED", blocked)
    Chain("ADDON_ACTION_FORBIDDEN", blocked)
    button:SetScript("PostClick", function(self, mouse, down)
        if pending and GetTime() - (pending.at or 0) < 0.1 then
            Debug("queue: button ran (" .. (down and "down" or "up") .. "): "
                .. tostring(self:GetAttribute("macrotext")):gsub("\n", " | "))
        end
    end)
    Chain("UNIT_SPELLCAST_INTERRUPTED", failed)

    C_Timer.NewTicker(SCAN_EVERY, Update)
    Update()
end
