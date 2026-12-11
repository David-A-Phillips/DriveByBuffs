-- Drive-By Buffs options (Esc > Options > AddOns > Drive-By Buffs Forever, or /dbb options)
local ADDON, ns = ...
local DBB = ns.DBB
local UI = DBB.UI
local Label, Button = UI.Label, UI.Button

local panel, category
local refreshers = {}

local function Refresh()
    if not panel then return end
    for _, fn in ipairs(refreshers) do fn() end
end

DBB.OnStatsChanged = function()
    if panel and panel:IsShown() then Refresh() end
    if DBB.OnBoardChanged then DBB.OnBoardChanged() end
end

local function Checkbox(parent, text, tooltip, getter, setter)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    local label = Label(cb, text)
    label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    cb:SetScript("OnClick", function(self)
        setter(self:GetChecked() and true or false)
        PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        Refresh()
    end)
    if tooltip then UI.Tooltip(cb, text, tooltip) end
    refreshers[#refreshers + 1] = function() cb:SetChecked(getter()) end
    return cb
end

local function StatsLines(s)
    local wg, wr = DBB.WeekTotals(s)
    local l = s.lifetime
    return string.format(
        "Given:  |cffffd100%s|r lifetime,  |cffffd100%s|r last 7 days,  %s to addon users\n"
        .. "Received:  |cffffd100%s|r lifetime,  |cffffd100%s|r last 7 days,  %s from addon users\n"
        .. "Thank-yous:  |cffffd100%s|r received,  %s given\n"
        .. "Repeats not counted (90%% rule):  %s",
        DBB.Commas(l.given), DBB.Commas(wg), DBB.Commas(l.givenToUsers or 0),
        DBB.Commas(l.received), DBB.Commas(wr), DBB.Commas(l.receivedFromUsers or 0),
        DBB.Commas(l.thanks or 0), DBB.Commas(l.thanksGiven or 0), DBB.Commas(s.blocked or 0))
end

local function RecentLines(s, n)
    local out = {}
    for i = 1, math.min(n, #s.recent) do
        local r = s.recent[i]
        out[#out + 1] = string.format("%s  %s %s %s %s%s%s", date("%H:%M:%S", r.t),
            r.dir == "given" and "gave" or "got", r.buff, r.dir == "given" and "to" or "from",
            DBB.ClassColored(r.name, r.class), r.user and " |cff33ccff[addon]|r" or "",
            r.counted and "  |cff33ff33counted|r" or ("  |cffff5555not counted|r: " .. (r.why or "")))
    end
    return #out > 0 and table.concat(out, "\n") or "|cff888888Nothing yet.|r"
end

StaticPopupDialogs["DRIVEBYBUFFS_RESET"] = {
    text = "|cffff2020Reset all Drive-By Buffs stats for %s?|r\n\n"
        .. "This permanently deletes this character's buffs given and received, buff breakdowns, "
        .. "top givers, streaks and achievements.\n\n|cffff2020This can't be undone.|r",
    button1 = "Delete everything", button2 = CANCEL or "Cancel",
    showAlert = true,
    OnAccept = function()
        local keepName = DBB.cdb.myFullName
        wipe(DBB.cdb)
        for k, v in pairs(DBB.NewStats()) do DBB.cdb[k] = v end
        DBB.cdb.myFullName = keepName
        DBB.Print("All stats for this character were deleted.")
        DBB.OnStatsChanged()
        if DBB.ShareSoon then DBB:ShareSoon() end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["DRIVEBYBUFFS_FORGET"] = {
    text = "|cffff2020Forget every other player?|r\n\n"
        .. "This clears all other players from your leaderboards and their highlights. "
        .. "They'll come back the next time they share their numbers.\n\n|cffff2020This can't be undone.|r",
    button1 = "Forget everyone", button2 = CANCEL or "Cancel",
    showAlert = true,
    OnAccept = function()
        wipe(DBB.db.players)
        DBB.Print("Forgot all other players.")
        DBB.OnStatsChanged()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function DBB.BuildOptions()
    if panel then return end
    local db = DBB.db

    panel = CreateFrame("Frame", "DriveByBuffsOptionsPanel", UIParent)
    panel:SetSize(640, 560)
    panel:Hide()

    local scroll, page = UI.Scroll(panel)
    scroll:SetPoint("TOPLEFT", 0, -4)
    scroll:SetPoint("BOTTOMRIGHT", -26, 4)
    page:SetSize(600, 1000)

    local title = Label(page, "Drive-By Buffs Forever", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -16)
    local sub = Label(page, "Counts the buffs you give to (and get from) players outside your group.",
        "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)

    local open = Button(page, "Open Drive-By Buffs", 160, function() DBB:ToggleWindow() end)
    open:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -12)

    -- Display
    local h1 = Label(page, "Display", "GameFontNormalLarge")
    h1:SetPoint("TOPLEFT", open, "BOTTOMLEFT", 0, -18)
    local mm = Checkbox(page, "Show minimap button", "Left-click opens Drive-By Buffs, right-click opens these options, drag to move.",
        function() return db.showMinimap end,
        function(v) db.showMinimap = v; DBB:UpdateMinimapButton() end)
    mm:SetPoint("TOPLEFT", h1, "BOTTOMLEFT", -4, -6)
    local tt = Checkbox(page, "Show Drive-By Buffs numbers on player tooltips", nil,
        function() return db.showTooltip end, function(v) db.showTooltip = v end)
    tt:SetPoint("TOPLEFT", mm, "BOTTOMLEFT", 0, -2)
    local insp = Checkbox(page, "Show a highlights panel when inspecting players",
        "Shows another player's numbers, favorite buffs and achievements next to the inspect window, if they have the addon.",
        function() return db.showInspect end, function(v) db.showInspect = v end)
    insp:SetPoint("TOPLEFT", tt, "BOTTOMLEFT", 0, -2)

    -- Fun
    local h2 = Label(page, "Fun", "GameFontNormalLarge")
    h2:SetPoint("TOPLEFT", insp, "BOTTOMLEFT", 4, -18)
    local toasts = Checkbox(page, "Show a popup when you earn an achievement", nil,
        function() return db.showToasts end, function(v) db.showToasts = v end)
    toasts:SetPoint("TOPLEFT", h2, "BOTTOMLEFT", -4, -6)
    local bufferyMsg = Checkbox(page, "Chat message when a new buff joins your Buffery", nil,
        function() return db.announceBuffery end, function(v) db.announceBuffery = v end)
    bufferyMsg:SetPoint("TOPLEFT", toasts, "BOTTOMLEFT", 0, -2)
    local em = Checkbox(page, "Emote at players when you buff them",
        "Does the emote you pick at the player when you give them a counted drive-by buff, "
        .. "at most once every 30 to 60 seconds. Pick Random for a surprise every time.",
        function() return db.emoteOnBuff end, function(v) db.emoteOnBuff = v end)
    em:SetPoint("TOPLEFT", bufferyMsg, "BOTTOMLEFT", 0, -2)
    local msgLabel = Label(page, "Emote", "GameFontHighlightSmall")
    msgLabel:SetPoint("TOPLEFT", em, "BOTTOMLEFT", 32, -10)
    local emoteDD, emoteRefresh = UI.Chooser(page, 160, function() return DBB.EMOTES end,
        function() return db.emoteToken end,
        function(v) db.emoteToken = v end)
    emoteDD:SetPoint("LEFT", msgLabel, "RIGHT", 12, 0)
    refreshers[#refreshers + 1] = function()
        local on = db.emoteOnBuff
        emoteDD:SetAlpha(on and 1 or 0.5)
        if emoteDD.SetEnabled then emoteDD:SetEnabled(on) end
        msgLabel:SetAlpha(on and 1 or 0.5)
    end

    local thank = Checkbox(page, "Thank strangers who buff you",
        "Does /thank at a player outside your group when their buff counts as a drive-by. "
        .. "At most once per player every 5 minutes.",
        function() return db.autoThank end, function(v) db.autoThank = v end)
    thank:SetPoint("TOPLEFT", msgLabel, "BOTTOMLEFT", -32, -10)

    -- Buff queue
    local hq = Label(page, "Buff queue", "GameFontNormalLarge")
    hq:SetPoint("TOPLEFT", thank, "BOTTOMLEFT", 4, -18)
    local qNote = Label(page, "Lists strangers near you who are missing one of your buffs. Click it, or press "
        .. "its key, to buff the first one; keep pressing to work through the queue. It hides in combat, "
        .. "because the game locks click-to-cast buttons then. Drag it to move it. It sees your target, mouseover and players "
        .. "with nameplates showing, so turn on friendly nameplates to find more people.", "GameFontHighlightSmall")
    qNote:SetPoint("TOPLEFT", hq, "BOTTOMLEFT", 0, -6)
    qNote:SetWidth(560)
    local q = function() return db.queue end
    local qOn = Checkbox(page, "Show the buff queue", nil,
        function() return q().enabled end, function(v) q().enabled = v; if DBB.UpdateQueue then DBB.UpdateQueue() end end)
    qOn:SetPoint("TOPLEFT", qNote, "BOTTOMLEFT", -4, -6)
    local qMount = Checkbox(page, "Hide while mounted", nil,
        function() return q().hideMounted end, function(v) q().hideMounted = v end)
    qMount:SetPoint("TOPLEFT", qOn, "BOTTOMLEFT", 0, -2)

    local PCTS = {}
    for p = 5, 80, 5 do PCTS[#PCTS + 1] = { p .. "%", p } end
    local qLow = Checkbox(page, "Hide when my mana is below", nil,
        function() return q().hideLowMana end, function(v) q().hideLowMana = v end)
    qLow:SetPoint("TOPLEFT", qMount, "BOTTOMLEFT", 0, -2)
    local lowDD = UI.Chooser(page, 90, function() return PCTS end,
        function() return q().minMana end, function(v) q().minMana = v end)
    lowDD:SetPoint("LEFT", qLow, "RIGHT", 210, 0)

    local qRes = Checkbox(page, "Keep a mana reserve of",
        "Don't suggest a buff if casting it would leave you below this much mana.",
        function() return q().reserveMana end, function(v) q().reserveMana = v end)
    qRes:SetPoint("TOPLEFT", qLow, "BOTTOMLEFT", 0, -4)
    local resDD = UI.Chooser(page, 90, function() return PCTS end,
        function() return q().reservePct end, function(v) q().reservePct = v end)
    resDD:SetPoint("LEFT", qRes, "RIGHT", 210, 0)

    local qPvP = Checkbox(page, "Skip PvP-flagged players when I'm not flagged",
        "Buffing a PvP-flagged player flags you for PvP too.",
        function() return q().skipPvP end, function(v) q().skipPvP = v end)
    qPvP:SetPoint("TOPLEFT", qRes, "BOTTOMLEFT", 0, -4)
    local qAFK = Checkbox(page, "Skip AFK players", "When off, AFK players go to the end of the queue.",
        function() return q().skipAFK end, function(v) q().skipAFK = v end)
    qAFK:SetPoint("TOPLEFT", qPvP, "BOTTOMLEFT", 0, -2)
    local qFavor = Checkbox(page, "Put players who buffed me first",
        "Strangers who gave you a drive-by buff in the last 30 minutes jump to the front, tagged \"buffed you!\".",
        function() return q().returnFavor end, function(v) q().returnFavor = v end)
    qFavor:SetPoint("TOPLEFT", qAFK, "BOTTOMLEFT", 0, -2)
    local qEat = Checkbox(page, "Hide while eating or drinking", nil,
        function() return q().hideEating end, function(v) q().hideEating = v end)
    qEat:SetPoint("TOPLEFT", qFavor, "BOTTOMLEFT", 0, -2)
    refreshers[#refreshers + 1] = function()
        lowDD:SetAlpha(q().hideLowMana and 1 or 0.5)
        resDD:SetAlpha(q().reserveMana and 1 or 0.5)
    end

    -- Look and position
    local ROWS = { { "None (only the next player)", 0 } }
    for n = 1, 10 do ROWS[#ROWS + 1] = { n .. (n == 1 and " player" or " players"), n } end
    local rowsLabel = Label(page, "Also list", "GameFontHighlightSmall")
    rowsLabel:SetPoint("TOPLEFT", qEat, "BOTTOMLEFT", 32, -12)
    local rowsDD = UI.Chooser(page, 200, function() return ROWS end,
        function() return q().maxRows end,
        function(v) q().maxRows = v; if DBB.UpdateQueue then DBB.UpdateQueue() end end)
    rowsDD:SetPoint("LEFT", rowsLabel, "RIGHT", 12, 0)
    local growLabel = Label(page, "Grow", "GameFontHighlightSmall")
    growLabel:SetPoint("LEFT", rowsDD, "RIGHT", 20, 0)
    local growDD = UI.Chooser(page, 100, function() return { { "Up", "up" }, { "Down", "down" } } end,
        function() return q().grow end,
        function(v) q().grow = v; if DBB.QueueLayoutChanged then DBB:QueueLayoutChanged() end end)
    growDD:SetPoint("LEFT", growLabel, "RIGHT", 12, 0)
    UI.Tooltip(growDD, "Grow", "Up keeps the next player at the bottom and lists the rest above it. "
        .. "Down keeps it at the top.")

    local qLock = Checkbox(page, "Lock the queue in place", "When unlocked, drag it anywhere to move it.",
        function() return q().locked end, function(v) q().locked = v end)
    qLock:SetPoint("TOPLEFT", qEat, "BOTTOMLEFT", 0, -40)
    local qFade = Checkbox(page, "Fade it when the mouse isn't over it", nil,
        function() return q().fade end, function(v) q().fade = v end)
    qFade:SetPoint("TOPLEFT", qLock, "BOTTOMLEFT", 0, -2)

    -- Which buffs to cast (your class only)
    local className, classFile = UnitClass("player")
    local bLabel = Label(page, "Buffs to offer"
        .. (className and (" (" .. DBB.ClassColored(className, classFile) .. ")") or ""), "GameFontNormal")
    bLabel:SetPoint("TOPLEFT", qFade, "BOTTOMLEFT", 4, -10)
    local last = bLabel
    local mine = DBB.MyQueueBuffs and DBB.MyQueueBuffs() or {}
    if #mine == 0 then
        local none = Label(page, "|cff888888Your class has no buffs for the queue.|r", "GameFontHighlightSmall")
        none:SetPoint("TOPLEFT", bLabel, "BOTTOMLEFT", 0, -6)
        last = none
    end
    for i, b in ipairs(mine) do
        local cb = Checkbox(page, "|T" .. DBB.QueueBuffIcon(b) .. ":16|t " .. DBB.QueueBuffName(b), nil,
            function() return DBB.QueueBuffEnabled(b) end, function(v) db.queue.buffs[b.key] = v end)
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        cb:SetPoint("TOPLEFT", bLabel, "BOTTOMLEFT", -4 + col * 260, -4 - row * 28)
        refreshers[#refreshers + 1] = function() cb:SetAlpha(DBB.QueueBuffKnown(b) and 1 or 0.45) end
    end
    if #mine > 0 then
        local note = Label(page, "|cff888888Faded buffs aren't learned yet. Paladins give each player one Blessing: "
            .. "Kings first, then Wisdom for mana users and Might for everyone else.|r", "GameFontHighlightSmall")
        note:SetPoint("TOPLEFT", bLabel, "BOTTOMLEFT", 0, -10 - math.ceil(#mine / 2) * 28)
        note:SetWidth(560)
        last = note
    end

    -- Keybind and position
    local keyBtn = Button(page, "", 200, nil)
    keyBtn:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -10)
    local capturing = false
    local function keyText()
        if capturing then return "Press a key... (Esc cancels)" end
        local k = DBB.QueueKeyText and DBB.QueueKeyText()
        return k and ("Keybind: " .. k) or "Set keybind"
    end
    keyBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    keyBtn:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            DBB.SetQueueKey(nil)
            capturing = false
        else
            capturing = not capturing
        end
        self:EnableKeyboard(capturing)
        self:SetText(keyText())
    end)
    keyBtn:SetScript("OnKeyDown", function(self, key)
        if not capturing then return end
        if key == "ESCAPE" then
            capturing = false
        elseif key:find("SHIFT") or key:find("CTRL") or key:find("ALT") then
            return -- wait for the real key
        else
            local combo = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
                .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
            DBB.SetQueueKey(combo)
            capturing = false
        end
        self:EnableKeyboard(false)
        self:SetText(keyText())
    end)
    UI.Tooltip(keyBtn, "Buff queue keybind", "Left-click, then press a key. Right-click to clear. "
        .. "Also under Key Bindings > AddOns > Drive-By Buffs.")
    refreshers[#refreshers + 1] = function() keyBtn:SetText(keyText()) end

    local moveBtn = Button(page, "Show placeholder", 140, function(self)
        local on = DBB.ToggleQueuePreview and DBB:ToggleQueuePreview()
        self:SetText(on and "Hide placeholder" or "Show placeholder")
    end)
    UI.Tooltip(moveBtn, "Show placeholder", "Shows the queue even when nobody needs a buff, so you can drag it into place and see its size.")
    moveBtn:SetPoint("LEFT", keyBtn, "RIGHT", 8, 0)
    local resetBtn = Button(page, "Reset position", 120, function()
        if DBB.ResetQueuePosition then DBB:ResetQueuePosition() end
    end)
    resetBtn:SetPoint("LEFT", moveBtn, "RIGHT", 8, 0)

    -- Rules
    local h3 = Label(page, "What counts", "GameFontNormalLarge")
    h3:SetPoint("TOPLEFT", keyBtn, "BOTTOMLEFT", 0, -22)
    local rules = Label(page,
        "A buff counts when it lands fresh on a player outside your party or raid. Refreshing a buff "
        .. "they already have doesn't count, and buffing the same player with the same buff again "
        .. "only counts after 90% of its duration has passed. Scrolls count too.\n"
        .. "To count a buff that isn't on the list, type /dbb addbuff <name> [minutes].", "GameFontHighlightSmall")
    rules:SetPoint("TOPLEFT", h3, "BOTTOMLEFT", 0, -6)

    -- Your stats
    local h4 = Label(page, "This character", "GameFontNormalLarge")
    h4:SetPoint("TOPLEFT", rules, "BOTTOMLEFT", 0, -18)
    local stats = Label(page, "", "GameFontHighlightSmall")
    stats:SetPoint("TOPLEFT", h4, "BOTTOMLEFT", 0, -6)
    refreshers[#refreshers + 1] = function() stats:SetText(StatsLines(DBB.cdb)) end
    local recentH = Label(page, "Recent", "GameFontNormal")
    recentH:SetPoint("TOPLEFT", stats, "BOTTOMLEFT", 0, -10)
    local recent = Label(page, "", "GameFontHighlightSmall")
    recent:SetPoint("TOPLEFT", recentH, "BOTTOMLEFT", 0, -4)
    refreshers[#refreshers + 1] = function() recent:SetText(RecentLines(DBB.cdb, 6)) end

    -- Troubleshooting
    local h5 = Label(page, "Troubleshooting", "GameFontNormalLarge")
    h5:SetPoint("TOPLEFT", recent, "BOTTOMLEFT", 0, -18)
    local debug = Checkbox(page, "Debug messages in chat",
        "Prints every buff the addon sees, why it did or didn't count, and addon messages.",
        function() return db.debug end, function(v) db.debug = v end)
    debug:SetPoint("TOPLEFT", h5, "BOTTOMLEFT", -4, -6)

    -- Danger zone
    local h6 = Label(page, "Danger zone", "GameFontNormalLarge")
    h6:SetTextColor(1, 0.25, 0.25)
    h6:SetPoint("TOPLEFT", debug, "BOTTOMLEFT", 4, -18)
    local warn = Label(page, "These permanently delete data. You'll be asked to confirm.", "GameFontHighlightSmall")
    warn:SetPoint("TOPLEFT", h6, "BOTTOMLEFT", 0, -6)
    local reset = Button(page, "Reset this character's stats", 210, function()
        StaticPopup_Show("DRIVEBYBUFFS_RESET", DBB:MyFullName())
    end)
    reset:SetPoint("TOPLEFT", warn, "BOTTOMLEFT", 0, -8)
    local forget = Button(page, "Forget other players", 170, function() StaticPopup_Show("DRIVEBYBUFFS_FORGET") end)
    forget:SetPoint("LEFT", reset, "RIGHT", 8, 0)

    local help = Label(page,
        "Commands: /dbb (open), /dbb board, /dbb achievements, /dbb options, /dbb stats, /dbb recent, "
        .. "/dbb addbuff <name> [minutes], /dbb minimap, /dbb debug. Type /dbb help for the full list.",
        "GameFontDisableSmall")
    help:SetPoint("TOPLEFT", reset, "BOTTOMLEFT", 0, -18)

    local wrapped = { sub, rules, stats, recent, warn, help }
    local function Layout()
        local w = math.max(scroll:GetWidth(), 300)
        page:SetWidth(w)
        for _, fs in ipairs(wrapped) do fs:SetWidth(w - 32) end
        local top, bottom = page:GetTop(), help:GetBottom()
        if top and bottom then page:SetHeight(top - bottom + 20) end
    end
    scroll:SetScript("OnSizeChanged", Layout)

    panel:SetScript("OnShow", function()
        Refresh()
        Layout()
        C_Timer.After(0, Layout)
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "Drive-By Buffs Forever")
        Settings.RegisterAddOnCategory(category)
    else
        panel:SetPoint("CENTER")
        panel:SetFrameStrata("DIALOG")
        panel:EnableMouse(true)
        panel:SetMovable(true)
        panel:RegisterForDrag("LeftButton")
        panel:SetScript("OnDragStart", panel.StartMoving)
        panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
        local bg = panel:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.85)
        local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT")
        tinsert(UISpecialFrames, panel:GetName())
    end
end

function DBB.OpenOptions()
    if not panel then DBB.BuildOptions() end
    if category and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    else
        panel:SetShown(not panel:IsShown())
    end
end
