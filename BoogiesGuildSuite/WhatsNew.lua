local _, addon = ...
local log = addon.Log or function() end
----------------------------------------------------------------------
-- Boogie's Guild Suite - the What's New window
--
-- After an update that brings something new, a few seconds into the first login the window lists
-- what changed since the version the player had, newest release first: the entries of
-- WhatsNewNotes.lua they have not seen. An update that only fixes things adds no entries, so it
-- shows nothing. BoogiesGuildSuiteDB.whatsNew keeps the last entry seen and the version run.
--
-- A new install sees nothing: everything is new to it. A copy from before this window (it has
-- saved data but no record) sees the newest release's entries. /bgs news, or the button in
-- Options, shows every entry; the Options switch "whatsNew" (on unless false) stops the popup.
--
-- An update installed while the game runs shows at the /reload after it: the version comes from
-- Version.lua, which the reload runs again, not from the TOC, which the client read at launch.
-- Files the update added load only once the game restarts, so the window and a chat line say so.
----------------------------------------------------------------------
local WhatsNew = {}
addon.WhatsNew = WhatsNew

local DELAY = 4            -- seconds after login: past the loading screen and the login chatter
local WIDTH, HEIGHT = 480, 440
local T, frame

local function notes() return addon.WhatsNewNotes or {} end

-- { major, minor, patch } of "1.3.0", "v1.3.0" or "1.3.0-beta.2", or nil.
local function parse(v)
    local a, b, c = tostring(v or ""):match("^v?(%d+)%.(%d+)%.(%d+)")
    if a then return { tonumber(a), tonumber(b), tonumber(c) } end
end
-- -1, 0 or 1 as version `x` comes before, with or after `y`, by its numbers.
local function compare(x, y)
    x, y = parse(x) or { 0, 0, 0 }, parse(y) or { 0, 0, 0 }
    for i = 1, 3 do
        if x[i] ~= y[i] then return x[i] < y[i] and -1 or 1 end
    end
    return 0
end
-- The release part of a version: "1.3.0" of "1.3.0-beta.2".
local function plain(v)
    local p = parse(v)
    return p and table.concat(p, ".") or nil
end

local function record()
    if type(BoogiesGuildSuiteDB) ~= "table" then BoogiesGuildSuiteDB = {} end
    local r = BoogiesGuildSuiteDB.whatsNew
    return type(r) == "table" and r or nil
end
local function lastId()
    local n = 0
    for _, e in ipairs(notes()) do n = math.max(n, e.id or 0) end
    return n
end

-- The entries after `seen` (an id), none of a version later than this copy's, grouped by version,
-- newest first: { { version = "1.3.0", entries = { ... } }, ... }.
function WhatsNew.Groups(seen)
    local mine, byVersion, order = addon.Version(), {}, {}
    for _, e in ipairs(notes()) do
        if (e.id or 0) > (seen or 0) and not (mine and compare(e.version, mine) > 0) then
            local g = byVersion[e.version]
            if not g then
                g = { version = e.version, entries = {} }
                byVersion[e.version] = g
                order[#order + 1] = g
            end
            g.entries[#g.entries + 1] = e
        end
    end
    table.sort(order, function(x, y) return compare(x.version, y.version) > 0 end)
    for _, g in ipairs(order) do
        table.sort(g.entries, function(x, y) return x.id < y.id end)
    end
    return order
end

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------
local function openWord(word)
    local slash = SlashCmdList and SlashCmdList.BOOGIESGUILDSUITE
    if slash then slash(word) end
end

-- The parts made for the content, by kind ("section", "entry"), reused when it is painted again.
local pools = { section = {}, entry = {} }
local function piece(kind, i, make)
    local p = pools[kind][i]
    if not p then
        p = make()
        pools[kind][i] = p
    end
    p:Show()
    return p
end

local function paint(groups, since)
    local child, width = frame.child, WIDTH - 64
    for _, pool in pairs(pools) do
        for _, p in ipairs(pool) do p:Hide() end
    end
    local mine = addon.Version()
    local heading = mine and ("Boogie's Guild Suite " .. mine) or "Boogie's Guild Suite"
    if addon.NeedsRestart() then
        heading = T.Color(T.RED, "Restart the game to finish updating to " .. mine .. ".")
    elseif since then
        heading = heading .. T.Color(T.FADED, "   since " .. since)
    end
    frame.sub:SetText(heading)
    local y, used = -4, { section = 0, entry = 0 }
    local function take(kind, make)
        used[kind] = used[kind] + 1
        return piece(kind, used[kind], make)
    end
    for _, g in ipairs(groups) do
        local section = take("section", function()
            local f = CreateFrame("Frame", nil, child)
            f.text = T.Section(f, "")
            f.text:SetPoint("LEFT")
            f.text.rule:SetPoint("RIGHT", f, "RIGHT", 0, 0)
            return f
        end)
        section:ClearAllPoints()
        section:SetPoint("TOPLEFT", 0, y)
        section:SetSize(width, 16)
        section.text:SetText(("Version " .. g.version):upper())
        y = y - 24
        for _, e in ipairs(g.entries) do
            local row = take("entry", function()
                local f = CreateFrame("Frame", nil, child)
                f.title = T.Text(f, 15, T.INK, true)
                f.title:SetPoint("TOPLEFT", 10, 0)
                f.text = T.Para(f, 12, T.INK, width - 10)
                f.text:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -3)
                f.show = T.Button(f, "Show me", 76, function(self) openWord(self.word) end)
                f.show:SetHeight(20)
                f.show:SetPoint("TOPRIGHT", 0, 2)
                return f
            end)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, y)
            row:SetWidth(width)
            row.title:SetText(e.title or "")
            row.title:SetPoint("RIGHT", row, "RIGHT", e.open and -84 or 0, 0)
            row.text:SetText(e.text or "")
            row.show.word = e.open
            row.show:SetShown(e.open ~= nil)
            local h = 20 + math.max(12, row.text:GetStringHeight() or 12)
            row:SetHeight(h)
            row.entry = e
            y = y - h - 12
        end
        y = y - 4
    end
    child:SetHeight(math.max(1, -y))
    if frame.scroll.SetVerticalScroll then frame.scroll:SetVerticalScroll(0) end
end

local function build()
    T = addon.Theme
    frame = CreateFrame("Frame", "BoogiesGuildSuiteWhatsNew", UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER", 0, 40)
    -- Over the game's Options window too, where its button opens it.
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    T.Wood(frame)
    local paper = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    paper:SetPoint("TOPLEFT", 10, -10)
    paper:SetPoint("BOTTOMRIGHT", -10, 10)
    T.Paper(paper)
    T.Rim(frame, T.EDGE, 0.9)
    T.Brass(frame, 16)

    local logo = frame:CreateTexture(nil, "ARTWORK")
    logo:SetTexture("Interface\\AddOns\\BoogiesGuildSuite\\Logo")
    logo:SetSize(40, 40)
    logo:SetPoint("TOPLEFT", 22, -20)
    frame.title = T.Text(frame, 22, T.RED, true)
    frame.title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -1)
    frame.title:SetText("What's New")
    frame.sub = T.Text(frame, 12, T.INK)
    frame.sub:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 1, -4)
    frame.sub:SetPoint("RIGHT", -40, 0)

    local close = T.Make("Button", frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -12, -12)
    close:SetScript("OnClick", function() frame:Hide() end)

    frame.scroll = T.Make("ScrollFrame", frame, "UIPanelScrollFrameTemplate")
    frame.scroll:SetPoint("TOPLEFT", 26, -76)
    frame.scroll:SetPoint("BOTTOMRIGHT", -38, 52)
    frame.child = CreateFrame("Frame", nil, frame.scroll)
    frame.child:SetSize(WIDTH - 64, 1)
    frame.scroll:SetScrollChild(frame.child)
    local top = T.Rule(frame)
    top:SetPoint("TOPLEFT", 22, -70)
    top:SetPoint("TOPRIGHT", -22, -70)
    local bottom = T.Rule(frame)
    bottom:SetPoint("BOTTOMLEFT", 22, 46)
    bottom:SetPoint("BOTTOMRIGHT", -22, 46)

    frame.again = T.Check(frame, "Show this after an update")
    frame.again:SetPoint("BOTTOMLEFT", 22, 16)
    frame.again.label:ClearAllPoints()
    frame.again.label:SetPoint("LEFT", frame.again, "RIGHT", 3, 1)
    frame.again:SetScript("OnClick", function(self)
        if addon.Options then addon.Options.Set("whatsNew", self:GetChecked() and true or false) end
        if addon.Options and addon.Options.Refresh then addon.Options.Refresh() end
    end)
    frame.ok = T.Button(frame, "Got it", 96, function() frame:Hide() end)
    frame.ok:SetPoint("BOTTOMRIGHT", -24, 18)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "BoogiesGuildSuiteWhatsNew") end
end

local function show(groups, since)
    if #groups == 0 then return false end
    if not frame then build() end
    frame.again:SetChecked(not (addon.Options and addon.Options.Get("whatsNew") == false))
    paint(groups, since)
    frame:Show()
    frame:Raise()
    return true
end

-- Shows every entry, newest release first (/bgs news, the button in Options).
function WhatsNew.Open()
    show(WhatsNew.Groups(0))
end
function WhatsNew.Frame() return frame end

----------------------------------------------------------------------
-- After an update
----------------------------------------------------------------------
-- At login: the entries this copy brings that the player has not seen, if any, and the record
-- moved on to them. Returns the groups to show and the version they had (nil when not known).
function WhatsNew.Check()
    if type(BoogiesGuildSuiteDB) ~= "table" then BoogiesGuildSuiteDB = {} end
    local r, mine, last = record(), addon.Version(), lastId()
    if not r then
        if addon.FreshInstall then
            BoogiesGuildSuiteDB.whatsNew = { seen = last, version = mine }
            return {}
        end
        -- A copy from before this window: the newest release's entries are the news.
        local newest
        for _, e in ipairs(notes()) do
            if not (mine and compare(e.version, mine) > 0) and (not newest or compare(e.version, newest) > 0) then newest = e.version end
        end
        local seen = 0
        for _, e in ipairs(notes()) do
            if newest and compare(e.version, newest) < 0 then seen = math.max(seen, e.id) end
        end
        r = { seen = seen }
    end
    local groups = WhatsNew.Groups(tonumber(r.seen) or 0)
    local since = r.version and mine and compare(r.version, mine) < 0 and plain(r.version) or nil
    local seen = tonumber(r.seen) or 0
    for _, g in ipairs(groups) do
        for _, e in ipairs(g.entries) do seen = math.max(seen, e.id) end
    end
    BoogiesGuildSuiteDB.whatsNew = { seen = seen, version = mine or r.version }
    return groups, since
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        if addon.NeedsRestart() then
            print(string.format("|cffffd100Boogie's Guild Suite:|r updated to %s while the game was running. Restart the game to finish: /reload does not load the files an update adds.",
                addon.Version()))
            log("Addon", "Updated to %s while the game ran; the TOC is still %s's", addon.Version(), addon.TocVersion())
        end
        local groups, since = WhatsNew.Check()
        if #groups == 0 then return end
        if addon.Options and addon.Options.Get("whatsNew") == false then
            log("Addon", "What's New is switched off: %d release(s) of news not shown", #groups)
            return
        end
        self.pending = { groups, since }
        C_Timer.After(DELAY, function()
            if InCombatLockdown and InCombatLockdown() then
                self:RegisterEvent("PLAYER_REGEN_ENABLED")
            else
                self:GetScript("OnEvent")(self, "SHOW")
            end
        end)
    elseif self.pending then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        local p = self.pending
        self.pending = nil
        if show(p[1], p[2]) then log("Addon", "Showed What's New since %s", tostring(p[2] or "the last update")) end
    end
end)
