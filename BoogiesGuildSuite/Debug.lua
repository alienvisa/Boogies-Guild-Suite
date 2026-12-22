local addonName, addon = ...
----------------------------------------------------------------------
-- Boogie's Guild Suite debug log
--
-- The last LIMIT addon events, kept from login so the window shows what happened before it
-- opened. Sync traffic is tagged In (from a guildmate), Out (sent to the guild) or Drop (a
-- message this client ignored, and why). /bgs debug opens the window.
--
--   addon.Log(category, format, ...)                 an addon event
--   addon.LogSync("in"|"out"|"drop", category, format, ...)   a sync message
--   addon.LogError(category, what, err)              an error the addon caught itself
--
-- Lua errors from the addon's code are kept apart from the log, with their stack and locals, so
-- sync traffic does not push them out. Other addons' errors are left alone.
----------------------------------------------------------------------
local LIMIT = 500
local MAX_TEXT = 400
local MAX_ERRORS, MAX_STACK, MAX_LOCALS = 25, 3000, 1500
local entries, first, count = {}, 1, 0
local errors = {}    -- oldest first: { message, stack, locals, count, first, last }
local paused, syncOnly = false, false
local frame, output, copyScroll, copyBox, status, pauseButton, copyButton

local DIRECTIONS = {
    ["in"] = { tag = "In", color = "ff66dd66" },
    out = { tag = "Out", color = "ff66ccff" },
    drop = { tag = "Drop", color = "ffff9933" },
    error = { tag = "Error", color = "ffff5555" },
}

local function compose(fmt, ...)
    local n = select("#", ...)
    local text = tostring(fmt)
    if n > 0 then
        local args = { ... }
        for i = 1, n do
            if type(args[i]) ~= "number" then args[i] = tostring(args[i]) end
        end
        local ok, formatted = pcall(string.format, text, unpack(args, 1, n))
        if ok then text = formatted end
    end
    return (text:gsub("%c+", " "):sub(1, MAX_TEXT))
end

local function prefix(entry)
    local dir = DIRECTIONS[entry.dir]
    return entry.cat .. (dir and (" " .. dir.tag) or "")
end

-- A line as the window shows it: the tag colored by direction, and | escaped so a message
-- cannot draw textures or links.
local function display(entry)
    local tag = "[" .. prefix(entry) .. "]"
    local dir = DIRECTIONS[entry.dir]
    if dir then tag = "|c" .. dir.color .. tag .. "|r" end
    return entry.time .. "  " .. tag .. "  " .. entry.text:gsub("|", "||")
end

local function plain(entry)
    return entry.time .. "  [" .. prefix(entry) .. "]  " .. entry.text
end

local function visible(entry)
    return not syncOnly or (entry.dir ~= nil and entry.dir ~= "error")
end

local function each(fn)
    for i = 1, count do fn(entries[(first + i - 2) % LIMIT + 1]) end
end

local function updateStatus()
    if not frame then return end
    status:SetText((paused and "Paused" or "Recording") .. "  ·  " .. count .. "/" .. LIMIT
        .. (errors[1] and ("  ·  |cffff5555Errors: " .. #errors .. "|r") or ""))
    pauseButton:SetText(paused and "Resume" or "Pause")
end

local function record(dir, cat, fmt, ...)
    if paused then return end
    local entry = { time = date("%H:%M:%S"), dir = dir, cat = tostring(cat), text = compose(fmt, ...) }
    entries[(first + count - 1) % LIMIT + 1] = entry
    if count == LIMIT then first = first % LIMIT + 1 else count = count + 1 end
    if frame and frame:IsShown() then
        if visible(entry) then output:AddMessage(display(entry)) end
        updateStatus()
    end
end

function addon.Log(cat, fmt, ...) record(nil, cat, fmt, ...) end
function addon.LogSync(dir, cat, fmt, ...) record(DIRECTIONS[dir] and dir or nil, cat, fmt, ...) end

----------------------------------------------------------------------
-- Lua errors
----------------------------------------------------------------------
local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end

-- Text an edit box can show: it shows nothing at all when given control characters or broken UTF-8,
-- which the locals of a sync error hold.
local function printable(v, size)
    if v == nil then return "" end
    if secret(v) then return "(hidden by the game)" end
    local text = tostring(v)
    if #text > size then text = text:sub(1, size) .. "..." end
    if C_StringUtil and C_StringUtil.EscapeDecimalNonPrintables then
        return C_StringUtil.EscapeDecimalNonPrintables(text)
    end
    return (text:gsub("[^\n\32-\126]", "?"))
end

-- Keeps an error, or counts it again; true if it is new. Kept while the log is paused, too.
local function keep(message, stack, locals)
    message, stack, locals = printable(message, MAX_TEXT), printable(stack, MAX_STACK), printable(locals, MAX_LOCALS)
    local now = date("%H:%M:%S")
    for _, e in ipairs(errors) do
        if e.message == message then
            e.count, e.last = e.count + 1, now
            return false
        end
    end
    if #errors == MAX_ERRORS then table.remove(errors, 1) end
    errors[#errors + 1] = { message = message, stack = stack, locals = locals, count = 1, first = now, last = now }
    return true, message
end

-- Whether an error is this addon's: raised in one of its files, or in code that one of them called.
-- Its libraries are shared, so another addon's error that only passed through them is not.
local OURS = addonName .. "[/\\]"
local function ours(message, stack)
    if type(message) == "string" and not secret(message) then
        local place = message:match("^(.-):%d+:")
        if place and place:find(OURS) then return true end
    end
    if type(stack) ~= "string" or secret(stack) then return false end
    for line in stack:gmatch("[^\n]+") do
        if line:find(OURS) and not line:find(OURS .. "Libs[/\\]") then return true end
    end
    return false
end

local function capture(message, stack, locals)
    if not ours(message, stack) then return end
    local new, text = keep(message, stack, locals)
    if new then record("error", "Lua", "%s", text) else updateStatus() end
end

function addon.LogError(cat, what, err)
    local new, text = keep(what .. ": " .. (secret(err) and "(hidden by the game)" or tostring(err)))
    if new then record("error", cat, "%s", text) else updateStatus() end
end

-- The game's own error window gets every Lua error, shown or not. Hooking it, rather than setting an
-- error handler, leaves the game's error handling untainted. A hook's own error would come back here,
-- hence the pcall.
if ScriptErrorsFrame and ScriptErrorsFrame.DisplayMessageInternal then
    hooksecurefunc(ScriptErrorsFrame, "DisplayMessageInternal", function(_, message, _, stack, locals)
        pcall(capture, message, stack, locals)
    end)
end
-- BugGrabber keeps errors from that window and passes them on itself. It leaves "Interface/AddOns/"
-- out of paths, and makes errors of blocked actions, which are taken from their events below.
local grabbing = false
local function listenToBugGrabber()
    local grabber = BugGrabber
    if grabbing or type(grabber) ~= "table" or type(grabber.RegisterCallback) ~= "function" then return end
    grabbing = pcall(grabber.RegisterCallback, errors, "BugGrabber_BugGrabbed", function(_, e)
        if type(e) ~= "table" then return end
        if type(e.message) == "string" and not secret(e.message) and e.message:find("^%[ADDON_ACTION_") then return end
        pcall(capture, e.message, e.stack, e.locals)
    end)
end
listenToBugGrabber()

local debug = {}
addon.DebugLog = debug

-- The errors kept, oldest first.
function debug.Errors() return errors end

-- The recorded lines, oldest first, without color codes.
function debug.Lines()
    local out = {}
    each(function(entry) out[#out + 1] = plain(entry) end)
    return out
end

function debug.Clear()
    entries, first, count, errors = {}, 1, 0, {}
    if output then output:Clear() end
    updateStatus()
end

-- What Copy log gives: the versions, the errors in full, then the log.
function debug.Report()
    local version = addon.Version and addon.Version() or "?"
    local game, build = GetBuildInfo()
    local lines = { string.format("Boogie's Guild Suite %s  ·  WoW %s (%s)", version, tostring(game), tostring(build)),
        errors[1] and ("Lua errors: " .. #errors) or "No Lua errors" }
    for i, e in ipairs(errors) do
        local when = e.first == e.last and e.first or (e.first .. " to " .. e.last)
        lines[#lines + 1] = string.format("\n%d. %dx  %s  %s", i, e.count, when, e.message)
        if e.stack ~= "" then lines[#lines + 1] = "Stack:\n" .. e.stack end
        if e.locals ~= "" then lines[#lines + 1] = "Locals:\n" .. e.locals end
    end
    lines[#lines + 1] = "\nLog:"
    for _, line in ipairs(debug.Lines()) do lines[#lines + 1] = line end
    return table.concat(lines, "\n")
end

local function replay()
    output:Clear()
    each(function(entry) if visible(entry) then output:AddMessage(display(entry)) end end)
end

local function showLog()
    copyScroll:Hide()
    copyBox:ClearFocus()
    output:Show()
    copyButton:SetText("Copy log")
end

local function showCopy()
    output:Hide()
    copyScroll:Show()
    copyBox:SetText(debug.Report())
    copyBox:SetCursorPosition(0)
    copyBox:HighlightText()
    copyBox:SetFocus()
    copyButton:SetText("Back")
end

local function button(text, width)
    local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    return b
end

local function build()
    frame = CreateFrame("Frame", "BoogiesGuildSuiteDebugWindow", UIParent, "BackdropTemplate")
    frame:Hide()
    frame:SetFrameStrata("DIALOG")
    frame:SetSize(680, 380)
    frame:SetPoint("CENTER")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    frame:SetBackdropColor(0.1, 0.1, 0.1, 1)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("|TInterface\\AddOns\\BoogiesGuildSuite\\Logo:16|t Boogie's Guild Suite debug log")
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("RIGHT", close, "LEFT", -4, 0)

    output = CreateFrame("ScrollingMessageFrame", nil, frame)
    output:SetPoint("TOPLEFT", 12, -36)
    output:SetPoint("BOTTOMRIGHT", -12, 44)
    output:SetFontObject(GameFontHighlightSmall)
    output:SetJustifyH("LEFT")
    output:SetFading(false)
    output:SetMaxLines(LIMIT)
    output:EnableMouseWheel(true)
    output:SetScript("OnMouseWheel", function(self, delta)
        if IsShiftKeyDown() then
            if delta > 0 then self:ScrollToTop() else self:ScrollToBottom() end
        elseif delta > 0 then self:ScrollUp() else self:ScrollDown() end
    end)

    -- Copy view: the whole log, selected, in an edit box the player can Ctrl+C from.
    copyScroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    copyScroll:SetPoint("TOPLEFT", 12, -36)
    copyScroll:SetPoint("BOTTOMRIGHT", -32, 44)
    copyScroll:Hide()
    copyBox = CreateFrame("EditBox", nil, copyScroll)
    copyBox:SetMultiLine(true)
    copyBox:SetAutoFocus(false)
    copyBox:SetFontObject(GameFontHighlightSmall)
    copyBox:SetWidth(620)
    copyBox:SetScript("OnEscapePressed", showLog)
    copyScroll:SetScrollChild(copyBox)
    copyScroll:SetScript("OnSizeChanged", function(_, width) copyBox:SetWidth(math.max(1, width)) end)

    pauseButton = button("Pause", 82)
    pauseButton:SetPoint("BOTTOMLEFT", 12, 12)
    pauseButton:SetScript("OnClick", function()
        if paused then
            paused = false
            addon.Log("Debug", "Recording resumed")
        else
            addon.Log("Debug", "Recording paused")
            paused = true
        end
        updateStatus()
    end)
    copyButton = button("Copy log", 88)
    copyButton:SetPoint("LEFT", pauseButton, "RIGHT", 6, 0)
    copyButton:SetScript("OnClick", function()
        if copyScroll:IsShown() then showLog() else showCopy() end
    end)
    local filter = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    filter:SetSize(24, 24)
    filter:SetPoint("LEFT", copyButton, "RIGHT", 10, 0)
    filter.Text:SetText("Sync only")
    filter:SetScript("OnClick", function(self)
        syncOnly = self:GetChecked() and true or false
        replay()
    end)
    local clear = button("Clear", 72)
    clear:SetPoint("BOTTOMRIGHT", -12, 12)
    clear:SetScript("OnClick", debug.Clear)

    frame:SetScript("OnShow", function()
        showLog()
        replay()
        updateStatus()
    end)
    table.insert(UISpecialFrames, "BoogiesGuildSuiteDebugWindow")
end

function debug.Toggle()
    if not frame then build() end
    frame:SetShown(not frame:IsShown())
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
events:SetScript("OnEvent", function(_, event, culprit, action)
    if event ~= "PLAYER_LOGIN" then
        -- Not a Lua error, but the game blames this addon for it.
        if culprit ~= addonName then return end
        local new, text = keep("The game blocked " .. tostring(action), debugstack and debugstack(2))
        if new then record("error", "Action", "%s", text) else updateStatus() end
        return
    end
    listenToBugGrabber()
    local version = addon.Version and addon.Version()
    addon.Log("Addon", "Boogie's Guild Suite %s loaded%s", version or "?",
        addon.NeedsRestart and addon.NeedsRestart() and (" (the game still has the TOC of " .. addon.TocVersion() .. ")") or "")
end)
