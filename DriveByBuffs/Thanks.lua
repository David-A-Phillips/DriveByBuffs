-- Drive-By Buffs: thank-yous. Counts players who thank you (a /thank emote, or
-- "ty", "thx", "thanks" in say or a whisper) within 5 minutes of your buff, and
-- can /thank strangers who buff you. Party and raid buffs never count, the same
-- as everywhere else in the addon.
local ADDON, ns = ...
local DBB = ns.DBB

local IsSecret, SafeCall, Debug = DBB.IsSecret, DBB.SafeCall, DBB.Debug

local THANK_WINDOW = 300     -- seconds after your buff that a thank-you counts
local AUTO_THANK_EVERY = 300 -- per player
local AUTO_THANK_GAP = 8     -- between any two auto-thanks

local recent = {} -- { { t, guid, name, whisper, thanked }, ... } players I just buffed
local lastThanked, nextThankAt = {}, 0

-- Words that read as thanks in chat.
local THANK_WORDS = { "thank", "thanks", "thx", "thnx", "ty", "tyvm", "tysm", "tyty", "thankyou", "thanku" }

local function SaysThanks(msg)
    if IsSecret(msg) or type(msg) ~= "string" then return false end
    local m = " " .. msg:lower():gsub("[^%a]", " ") .. " "
    for _, w in ipairs(THANK_WORDS) do
        if m:find(" " .. w .. " ", 1, true) then return true end
    end
    return m:find("thank", 1, true) ~= nil
end
DBB.SaysThanks = SaysThanks

-- Chat sender names can be "First-Last" or "First"; match either way.
local function SameName(sender, entry)
    if IsSecret(sender) or not sender then return false end
    local s = sender:gsub("%-", " ")
    return DBB.NameMatches(s, entry.name) or (entry.whisper and DBB.NameMatches(s, (entry.whisper:gsub("%-", " "))))
end

local function CreditThanks(sender, how)
    local now = time()
    for i = #recent, 1, -1 do
        local e = recent[i]
        if now - e.t > THANK_WINDOW then
            table.remove(recent, i)
        elseif not e.thanked and SameName(sender, e) then
            e.thanked = true
            local s = DBB.cdb
            s.lifetime.thanks = (s.lifetime.thanks or 0) + 1
            local key = e.guid or e.name
            s.thankers[key] = (s.thankers[key] or 0) + 1
            Debug("thank-you from " .. tostring(e.name) .. " (" .. how .. ")")
            if DBB.CheckAchievements then DBB:CheckAchievements(true) end
            if DBB.OnStatsChanged then DBB.OnStatsChanged() end
            return true
        end
    end
    return false
end
DBB.CreditThanks = CreditThanks

local function AutoThank(unit, name, guid)
    if not DBB.db.autoThank or not DoEmote then return end
    local key = guid or name
    if not key then return end
    local now = GetTime()
    if now < nextThankAt or (lastThanked[key] and now - lastThanked[key] < AUTO_THANK_EVERY) then return end
    local target = unit
    if not target or IsSecret(target) or not SafeCall(UnitExists, target) then target = name end
    if not target then return end
    lastThanked[key] = now
    nextThankAt = now + AUTO_THANK_GAP
    pcall(DoEmote, "THANK", target)
    local s = DBB.cdb
    s.lifetime.thanksGiven = (s.lifetime.thanksGiven or 0) + 1
    Debug("auto-thanked " .. tostring(name))
end

-- Called by Record for every counted drive-by (strangers only).
function DBB:OnDriveBy(dir, guid, name, whisper, unit)
    if dir == "given" then
        recent[#recent + 1] = { t = time(), guid = guid, name = name, whisper = whisper }
        while #recent > 40 do table.remove(recent, 1) end
    else
        AutoThank(unit, name, guid)
    end
end

function DBB:SetupThanks()
    local function on(event, fn)
        if DBB.SafeRegister(event) then
            local prev = DBB.handlers[event]
            DBB.handlers[event] = function(...)
                if prev then prev(...) end
                fn(...)
            end
        end
    end
    -- "/thank" at you: "Gronn thanks you."
    on("CHAT_MSG_TEXT_EMOTE", function(msg, sender)
        if IsSecret(msg) or type(msg) ~= "string" then return end
        local m = msg:lower()
        if m:find("thank", 1, true) and m:find("you", 1, true) then CreditThanks(sender, "emote") end
    end)
    for _, ev in ipairs({ "CHAT_MSG_EMOTE", "CHAT_MSG_SAY", "CHAT_MSG_WHISPER", "CHAT_MSG_YELL" }) do
        on(ev, function(msg, sender)
            if SaysThanks(msg) then CreditThanks(sender, ev:sub(10):lower()) end
        end)
    end
end
