-- Drive-By Buffs: sharing numbers with other addon users over hidden addon
-- messages (a custom chat channel for "nearby", guild, and friend whispers).
local ADDON, ns = ...
local DBB = ns.DBB

local MSG_PREFIX = "DriveByBuffs"   -- addon message prefix (16 chars max)
DBB.CHANNEL = "DriveByBuffs"        -- hidden custom chat channel
local SEP = "^"
local BROADCAST_EVERY = 300         -- seconds between regular status messages
local SEND_GAP = 1.0                -- seconds between queued sends (stay under the throttle)
local KEEP_SECONDS = 30 * 86400     -- forget players not heard from in 30 days
local MAX_PLAYERS = 2000
DBB.NEARBY_SECONDS = 20 * 60        -- "nearby" if heard on the channel in the last 20 minutes

-- Messages
--   S1  status:      S1^guid^class^level^guild^given^weekGiven^received^weekReceived^map^name^dg^dr^points
--                    dg/dr = given/received per day for the last 7 days, today first ("3.0.1.0.0.2.0")
--                    points = achievement points (one per tier earned)
--   Q1  "I just logged in, who's around?"   -> others answer with S1
--   I1  inspect request (whisper)           -> answer with S1 + H1 + A1 by whisper
--   A1  achievements: A1^guid^bufferyGiven^bufferyGotten^code:tier,code:tier,...
--   H1  highlights:  H1^guid^unique^bestSameStreak^bestDayStreak^achievementTiers^spellId:count,spellId:count,...

local Debug = DBB.Debug

DBB.friends = {} -- [short name] = true
local queue = {}
local sending = false
local lastBroadcast, lastReply = 0, 0
local lastInspectReply = {} -- [sender] = GetTime()
local channelReady = false

function DBB:IsKnownUser(guid)
    return guid and DBB.db and DBB.db.players[guid] ~= nil or false
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

local function RawSend(text, chatType, target)
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
        return pcall(C_ChatInfo.SendAddonMessage, MSG_PREFIX, text, chatType, target)
    elseif SendAddonMessage then
        return pcall(SendAddonMessage, MSG_PREFIX, text, chatType, target)
    end
end

local function Pump()
    local item = table.remove(queue, 1)
    if not item then sending = false; return end
    -- Channel numbers can change; look it up at send time.
    if item[2] == "CHANNEL" then
        local id = GetChannelName(DBB.CHANNEL)
        if id and id > 0 then RawSend(item[1], "CHANNEL", id) end
    else
        RawSend(item[1], item[2], item[3])
    end
    C_Timer.After(SEND_GAP, Pump)
end

local function Send(text, chatType, target)
    -- Replace an older message of the same kind already waiting for the same destination.
    for _, q in ipairs(queue) do
        if q[2] == chatType and q[3] == target and q[1]:sub(1, 2) == text:sub(1, 2) then
            q[1] = text
            return
        end
    end
    queue[#queue + 1] = { text, chatType, target }
    if not sending then
        sending = true
        Pump()
    end
end

local function Clean(s)
    s = tostring(s or "")
    return (s:gsub("[%^|]", ""))
end

local function StatusMessage()
    local r = DBB:MyRecord()
    local msg = table.concat({ "S1", r.guid, r.class or "", r.level or 0, Clean(r.guild),
        r.given, r.weekGiven, r.received, r.weekReceived, r.map or 0, Clean(r.name),
        table.concat(r.dg, "."), table.concat(r.dr, "."), r.points or 0 }, SEP)
    if #msg > 250 then -- very long guild + name: drop the guild
        msg = table.concat({ "S1", r.guid, r.class or "", r.level or 0, "",
            r.given, r.weekGiven, r.received, r.weekReceived, r.map or 0, Clean(r.name),
            table.concat(r.dg, "."), table.concat(r.dr, "."), r.points or 0 }, SEP)
    end
    return msg
end

local function HighlightsMessage()
    local c = DBB.cdb
    local top = {}
    for _, row in ipairs(DBB.BuffBreakdown(c, "given")) do
        local id = c.buffSpells[row[1]]
        if id then top[#top + 1] = id .. ":" .. row[2] end
        if #top >= 5 then break end
    end
    return table.concat({ "H1", UnitGUID("player"), c.uniqueGiven or 0, c.bestSameStreak or 0,
        c.bestDayStreak or 0, DBB.AchievementTiers and DBB:AchievementTiers() or 0, table.concat(top, ",") }, SEP)
end

local function AchievementsMessage()
    local c = DBB.cdb
    local g, r = DBB.BufferyCounts(c)
    local list = {}
    for _, a in ipairs(DBB.ACHIEVEMENTS) do
        local tier = DBB:AchievementProgress(a, c)
        if tier > 0 then list[#list + 1] = a.code .. ":" .. tier end
    end
    return table.concat({ "A1", UnitGUID("player"), g, r, table.concat(list, ",") }, SEP)
end

local function RefreshFriends()
    wipe(DBB.friends)
    local online = {}
    if C_FriendList and C_FriendList.GetNumFriends then
        for i = 1, C_FriendList.GetNumFriends() or 0 do
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info and info.name then
                DBB.friends[DBB.ShortName(info.name)] = true
                if info.connected then online[#online + 1] = info.name end
            end
        end
    end
    return online
end

-- Send our numbers to the hidden channel, guild and online friends.
function DBB:Broadcast(force)
    local db = DBB.db
    if not db then return end
    if not force and GetTime() - lastBroadcast < 30 then return end
    lastBroadcast = GetTime()
    local msg = StatusMessage()
    if channelReady then Send(msg, "CHANNEL") end
    if IsInGuild() then Send(msg, "GUILD") end
    for _, name in ipairs(RefreshFriends()) do Send(msg, "WHISPER", name) end
    Debug("broadcast: " .. msg)
end

local function RequestAll()
    if channelReady then Send("Q1", "CHANNEL") end
    if IsInGuild() then Send("Q1", "GUILD") end
end

-- Ask one player (by whisper) for their numbers and highlights.
function DBB:RequestInspect(whisperName)
    if not whisperName or whisperName == "" then return end
    Send("I1", "WHISPER", whisperName)
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------

local function ParseDays(s)
    if not s or s == "" then return nil end
    local out = {}
    for n in s:gmatch("[^%.]+") do out[#out + 1] = tonumber(n) or 0 end
    return #out > 0 and out or nil
end

local function Store(fields, sender, via)
    local guid = fields[2]
    if not guid or guid:sub(1, 7) ~= "Player-" then return end
    if guid == UnitGUID("player") then
        -- Our own message echoed back: the sender name shows our full name.
        DBB:LearnFullName(guid, sender)
        return
    end
    local players = DBB.db.players
    local rec = players[guid] or {}
    players[guid] = rec
    rec.guid = guid
    rec.class = fields[3] ~= "" and fields[3] or rec.class
    rec.level = tonumber(fields[4]) or rec.level
    rec.guild = fields[5] ~= "" and fields[5] or nil
    rec.given = tonumber(fields[6]) or 0
    rec.weekGiven = tonumber(fields[7]) or 0
    rec.received = tonumber(fields[8]) or 0
    rec.weekReceived = tonumber(fields[9]) or 0
    rec.map = tonumber(fields[10]) or 0
    rec.name = (fields[11] and fields[11] ~= "") and fields[11] or DBB.ShortName(sender)
    rec.dg, rec.dr = ParseDays(fields[12]), ParseDays(fields[13])
    rec.points = tonumber(fields[14]) or rec.points or 0
    rec.day = DBB.DayNumber()
    rec.sender = sender -- the name format chat uses, so whispers work
    rec.seen = time()
    if via == "CHANNEL" then rec.channelSeen = rec.seen end
    if via == "WHISPER" then rec.friend = true end
    DBB:LearnFullName(guid, rec.name)
    if DBB.OnBoardChanged then DBB.OnBoardChanged() end
end

local function StoreHighlights(fields)
    local guid = fields[2]
    local rec = guid and DBB.db.players[guid]
    if not rec then return end
    local top = {}
    for pair in (fields[7] or ""):gmatch("[^,]+") do
        local id, n = pair:match("^(%d+):(%d+)$")
        if id then top[#top + 1] = { tonumber(id), tonumber(n) } end
    end
    rec.h = {
        unique = tonumber(fields[3]) or 0, sameStreak = tonumber(fields[4]) or 0,
        dayStreak = tonumber(fields[5]) or 0, tiers = tonumber(fields[6]) or 0,
        top = top, t = time(),
    }
    if DBB.OnInspectData then DBB.OnInspectData(guid) end
end

function DBB:OnAddonMessage(prefix, text, chatType, sender)
    if prefix ~= MSG_PREFIX or not text or DBB.IsSecret(text) or DBB.IsSecret(sender) then return end
    local fields = { strsplit(SEP, text) }
    local kind = fields[1]
    if kind == "S1" then
        Store(fields, sender, chatType)
        Debug("status from " .. tostring(sender) .. " via " .. tostring(chatType))
    elseif kind == "H1" then
        StoreHighlights(fields)
    elseif kind == "A1" then
        local rec = fields[2] and DBB.db.players[fields[2]]
        if rec then
            local earned = {}
            for pair in (fields[5] or ""):gmatch("[^,]+") do
                local code, tier = pair:match("^([%w_]+):(%d+)$")
                if code then earned[code] = tonumber(tier) end
            end
            rec.ach = { g = tonumber(fields[3]) or 0, r = tonumber(fields[4]) or 0, earned = earned, t = time() }
            if DBB.OnInspectData then DBB.OnInspectData(fields[2]) end
        end
    elseif kind == "Q1" then
        if DBB.ShortName(sender) == UnitName("player") then return end
        -- Someone just logged in. Answer once a minute at most, after a random
        -- delay so a busy channel doesn't all reply at the same moment.
        if GetTime() - lastReply < 60 then return end
        lastReply = GetTime()
        local where = chatType == "CHANNEL" and "CHANNEL" or "GUILD"
        C_Timer.After(2 + math.random() * 10, function() Send(StatusMessage(), where) end)
    elseif kind == "I1" and chatType == "WHISPER" then
        if GetTime() - (lastInspectReply[sender] or 0) < 10 then return end
        lastInspectReply[sender] = GetTime()
        Send(StatusMessage(), "WHISPER", sender)
        Send(HighlightsMessage(), "WHISPER", sender)
        Send(AchievementsMessage(), "WHISPER", sender)
    end
end

---------------------------------------------------------------------------
-- Leaderboard data
---------------------------------------------------------------------------

DBB.TABS = {
    { "all",     "Everyone seen" },
    { "friends", "Friends" },
    { "guild",   "Guild" },
    { "nearby",  "Nearby" },
}

DBB.ONLINE_SECONDS = 10 * 60 -- heard from or seen in the last 10 minutes = probably online

-- Last time we heard from a player or saw them in the world.
function DBB.LastOnline(rec)
    return math.max(rec.seen or 0, rec.sighted or 0)
end

function DBB.IsProbablyOnline(rec)
    return time() - DBB.LastOnline(rec) < DBB.ONLINE_SECONDS
end
DBB.SORTS = {
    { "given",        "Given (lifetime)" },
    { "weekGiven",    "Given (7 days)" },
    { "received",     "Received (lifetime)" },
    { "weekReceived", "Received (7 days)" },
    { "points",       "Achievement points" },
}

-- 7-day total from per-day counts, rolled forward by the days since we heard it.
local function RollWeek(days, elapsed, fallback)
    if not days then return elapsed == 0 and (fallback or 0) or 0 end
    local sum = 0
    for i = 1, 7 - elapsed do sum = sum + (days[i] or 0) end
    return sum
end

-- Records for a tab, filtered by class and sorted. Always includes you.
function DBB:BoardRows(tab, sortKey, class)
    local rows = {}
    local me = DBB:MyRecord()
    local myGuild = GetGuildInfo("player")
    local now, today = time(), DBB.DayNumber()
    rows[1] = me
    for _, rec in pairs(DBB.db.players) do
        local elapsed = math.max(0, today - (rec.day or today))
        rec.weekGivenNow = RollWeek(rec.dg, elapsed, rec.weekGiven)
        rec.weekReceivedNow = RollWeek(rec.dr, elapsed, rec.weekReceived)
        local ok
        if tab == "nearby" then
            ok = rec.channelSeen and now - rec.channelSeen < DBB.NEARBY_SECONDS and rec.map == me.map
        elseif tab == "guild" then
            ok = myGuild and rec.guild == myGuild
        elseif tab == "friends" then
            ok = DBB.friends[DBB.ShortName(rec.sender or rec.name)] or DBB.friends[DBB.ShortName(rec.name)] or false
        else
            ok = true
        end
        if ok then rows[#rows + 1] = rec end
    end
    me.weekGivenNow, me.weekReceivedNow = me.weekGiven, me.weekReceived
    if class and class ~= "ALL" then
        for i = #rows, 1, -1 do
            if rows[i].class ~= class then table.remove(rows, i) end
        end
    end
    local key = sortKey
    if key == "weekGiven" then key = "weekGivenNow" elseif key == "weekReceived" then key = "weekReceivedNow" end
    table.sort(rows, function(a, b)
        local x, y = a[key] or 0, b[key] or 0
        if x ~= y then return x > y end
        return (a.name or "") < (b.name or "")
    end)
    return rows
end

local function PrunePlayers()
    local players = DBB.db.players
    local now, list = time(), {}
    for guid, rec in pairs(players) do
        if not rec.seen or now - rec.seen > KEEP_SECONDS then
            players[guid] = nil
        else
            list[#list + 1] = rec
        end
    end
    if #list > MAX_PLAYERS then
        table.sort(list, function(a, b) return a.seen > b.seen end)
        for i = MAX_PLAYERS + 1, #list do players[list[i].guid] = nil end
    end
end

---------------------------------------------------------------------------
-- Channel + startup
---------------------------------------------------------------------------

local function HideChannelFromChat()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local cf = _G["ChatFrame" .. i]
        if cf then
            if ChatFrame_RemoveChannel then
                pcall(ChatFrame_RemoveChannel, cf, DBB.CHANNEL)
            elseif cf.RemoveChannel then
                pcall(cf.RemoveChannel, cf, DBB.CHANNEL)
            end
        end
    end
end

function DBB:JoinChannel()
    local id = GetChannelName(DBB.CHANNEL)
    if not id or id == 0 then
        if JoinTemporaryChannel then
            pcall(JoinTemporaryChannel, DBB.CHANNEL)
        elseif JoinChannelByName then
            pcall(JoinChannelByName, DBB.CHANNEL)
        end
    end
    C_Timer.After(2, function()
        local cid = GetChannelName(DBB.CHANNEL)
        channelReady = cid and cid > 0 or false
        HideChannelFromChat()
        Debug("channel " .. DBB.CHANNEL .. (channelReady and (" joined as /" .. cid) or " NOT joined"))
        if channelReady then
            RequestAll()
            DBB:Broadcast()
        end
    end)
end

function DBB:IsChannelReady() return channelReady end

function DBB:CommStart()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(MSG_PREFIX)
    elseif RegisterAddonMessagePrefix then
        RegisterAddonMessagePrefix(MSG_PREFIX)
    end
    DBB.SafeRegister("CHAT_MSG_ADDON")
    DBB.SafeRegister("ZONE_CHANGED_NEW_AREA")
    DBB.SafeRegister("FRIENDLIST_UPDATE")
    DBB.SafeRegister("CHANNEL_UI_UPDATE")
    PrunePlayers()
    RefreshFriends()
    -- Join after the default channels so we don't take General's or Trade's number.
    C_Timer.After(10, function()
        DBB:JoinChannel()
        if IsInGuild() then Send("Q1", "GUILD") end
        C_Timer.After(15, function() DBB:Broadcast() end)
    end)
    C_Timer.NewTicker(BROADCAST_EVERY, function() DBB:Broadcast() end)
end

-- Share soon after something changes, but not more than every 30 seconds.
local changePending = false
function DBB:ShareSoon()
    if changePending then return end
    changePending = true
    C_Timer.After(20, function()
        changePending = false
        DBB:Broadcast()
    end)
end

local h = DBB.handlers
function h.CHAT_MSG_ADDON(prefix, text, chatType, sender)
    DBB:OnAddonMessage(prefix, text, chatType, sender)
end
function h.ZONE_CHANGED_NEW_AREA()
    DBB:ShareSoon()
    if DBB.OnBoardChanged then DBB.OnBoardChanged() end
end
function h.FRIENDLIST_UPDATE()
    RefreshFriends()
end
function h.CHANNEL_UI_UPDATE()
    HideChannelFromChat()
end
