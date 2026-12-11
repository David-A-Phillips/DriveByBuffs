-- Drive-By Buffs: small UI helpers shared by the window, pages and options.
local ADDON, ns = ...
local DBB = ns.DBB

local UI = {}
DBB.UI = UI
DBB.PAGES = {} -- { key, title, build(parent) -> refresh function }

function UI.Label(parent, text, template)
    local fs = parent:CreateFontString(nil, "ARTWORK", template or "GameFontHighlight")
    fs:SetText(text)
    fs:SetJustifyH("LEFT")
    return fs
end

function UI.Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 80, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

function UI.Tooltip(widget, title, body)
    widget:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        if body then GameTooltip:AddLine(body, nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", GameTooltip_Hide)
end

-- A square icon texture with the default border trimmed off.
function UI.Icon(parent, size)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    return t
end

-- Thin horizontal line.
function UI.Divider(parent, width)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(1, 1, 1, 0.12)
    t:SetSize(width, 1)
    return t
end

-- Dropdown (modern menu) with a click-to-cycle fallback.
-- getOptions returns { { label, value }, ... }. Returns the widget and a refresh function.
function UI.Chooser(parent, width, getOptions, getter, setter)
    local function labelFor(value)
        for _, opt in ipairs(getOptions()) do
            if opt[2] == value then return opt[1] end
        end
        return tostring(value)
    end

    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    if ok and dd and dd.SetupMenu then
        dd:SetWidth(width)
        local function IsSelected(value) return getter() == value end
        local function Select(value) setter(value) end
        dd:SetupMenu(function(_, root)
            for _, opt in ipairs(getOptions()) do
                root:CreateRadio(opt[1], IsSelected, Select, opt[2])
            end
        end)
        if dd.SetSelectionText then
            dd:SetSelectionText(function() return labelFor(getter()) end)
        end
        return dd, function() if dd.GenerateMenu then dd:GenerateMenu() end end
    end

    local b = UI.Button(parent, "", width, nil)
    local function refresh() b:SetText(labelFor(getter()) .. "  >") end
    b:SetScript("OnClick", function()
        local opts, cur, nextIndex = getOptions(), getter(), 1
        for i, opt in ipairs(opts) do
            if opt[2] == cur then nextIndex = (i % #opts) + 1 end
        end
        setter(opts[nextIndex][2])
        refresh()
    end)
    refresh()
    return b, refresh
end

-- Turn a { { key, label }, ... } list into the { label, key } pairs UI.Chooser wants.
function UI.KeyLabelOptions(list)
    local out = {}
    for i, e in ipairs(list) do out[i] = { e[2], e[1] } end
    return out
end

-- A vertical scroll area. Returns scrollFrame, content frame.
function UI.Scroll(parent)
    local scroll
    local ok, sf = pcall(CreateFrame, "ScrollFrame", nil, parent, "ScrollFrameTemplate")
    if ok and sf then scroll = sf else scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate") end
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(10, 10)
    scroll:SetScrollChild(content)
    return scroll, content
end

---------------------------------------------------------------------------
-- Whisper / right-click menu on player names
---------------------------------------------------------------------------

function UI.Whisper(name)
    if not name or name == "" then return end
    if ChatFrame_SendTell then
        ChatFrame_SendTell(name)
    elseif ChatFrameUtil and ChatFrameUtil.SendTell then
        ChatFrameUtil.SendTell(name)
    else
        local eb = ChatEdit_ChooseBoxForSend and ChatEdit_ChooseBoxForSend()
        if eb then
            ChatEdit_ActivateChat(eb)
            eb:SetText("/w " .. name .. " ")
        end
    end
end

local function Invite(name)
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        C_PartyInfo.InviteUnit(name)
    elseif InviteUnit then
        InviteUnit(name)
    end
end

-- Right-click menu for a player name: whisper or invite.
function UI.NameMenu(owner, display, whisper, class)
    if not whisper or whisper == "" then return end
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle(DBB.ClassColored(display or whisper, class))
            root:CreateButton(WHISPER or "Whisper", function() UI.Whisper(whisper) end)
            root:CreateButton(PARTY_INVITE or "Invite", function() Invite(whisper) end)
        end)
    else
        UI.Whisper(whisper)
    end
end

-- Make a frame show the name menu on right-click. getInfo() returns display, whisper, class.
function UI.EnableNameMenu(frame, getInfo)
    if frame.RegisterForClicks then frame:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    frame:SetScript("OnClick", function(self, button)
        if button ~= "RightButton" then return end
        local display, whisper, class = getInfo(self)
        UI.NameMenu(self, display, whisper, class)
    end)
end
