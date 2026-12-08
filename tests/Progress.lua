-- Run with Lua 5.1 from the repository root. Dungeon and raid progress: each member's own
-- statistics are read, kept and shared with the guild, counted this week and all time, and the
-- Dungeons & Raids board shows them. Only the WoW API, the widgets and the transport are mocked.
strmatch = string.match
local function noop() end

-- Widgets: any method not listed does nothing.
local widgets, methods = {}, {}
local function widget(kind, parent)
    local w = setmetatable({ kind = kind, scripts = {}, events = {}, shown = true, text = "", parent = parent },
        { __index = function(_, k) return methods[k] or (type(k) == "string" and k:match("^%u") and noop) or nil end })
    widgets[#widgets + 1] = w
    return w
end
function methods:SetScript(k, fn) self.scripts[k] = fn end
function methods:GetScript(k) return self.scripts[k] end
function methods:HookScript(k, fn) self.scripts[k] = fn end
function methods:RegisterEvent(e) self.events[e] = true end
function methods:SetText(t) self.text = t == nil and "" or tostring(t) end
function methods:GetText() return self.text end
function methods:Show() self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
function methods:Hide() self.shown = false end
function methods:SetShown(v) self.shown = v and true or false end
function methods:IsShown() return self.shown end
function methods:IsVisible()
    local w = self
    while w do
        if not w.shown then return false end
        w = w.parent
    end
    return true
end
function methods:SetTexture(t) self.texture = t end
function methods:SetFont() return true end
function methods:SetHeight(h) self.height = h end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:GetHeight() return self.height or 14 end
function methods:GetStringWidth() return #self.text * 6 end
function methods:GetStringHeight() return 12 end
function methods:GetFrameLevel() return self.level or 1 end
function methods:SetFrameLevel(v) self.level = v end
function methods:CreateFontString() return widget("FontString", self) end
function methods:CreateTexture() return widget("Texture", self) end
UIParent = widget("Frame")
GameTooltip = setmetatable({}, { __index = function() return noop end })
CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, PRIEST = { 0.5, 0.75, 0.25, 0.5 } }
UnitExists = function(unit) return unit == "player" end
UnitIsPlayer = UnitExists
UnitIsUnit = function(a, b) return a == b end
UnitClass = function() return "Warrior", "WARRIOR" end
UnitRace = function() return "Human", "Human" end
UnitSex = function() return 2 end
SetPortraitTexture = noop
GetNumGroupMembers = function() return 0 end
IsInGroup, IsInRaid = function() return false end, function() return false end

dofile("BoogiesGuildSuite/Libs/LibStub.lua")
dofile("BoogiesGuildSuite/Libs/LibSerialize.lua")
dofile("BoogiesGuildSuite/Libs/LibDeflate.lua")

-- The game's statistics: Boss Kills in its own order (new dungeons first, as Forever lists them),
-- dungeons and raids entered, and deaths in them.
local KILLS = {
    { 63572, "Shade of the Archmage Kills (City of Dalaran)" },
    { 63589, "Lyn the Ignored Kills (City of Dalaran)" },
    { 70001, "Someone New Kills (A New Place)" },
    { 63570, "Edwin VanCleef Kills (Deadmines)" },
    { 1098, "Onyxia kills (Onyxia's Lair)" },
    { 15027, "Bazzalan kills (Ragefire Chasm)" },
    { 1095, "Emperor Dagran Thaurissan kills (Blackrock Depths)" },
}
local CATEGORIES = {
    [14821] = KILLS,
    [14807] = { { 932, "Total 5-player dungeons entered" }, { 933, "Total 10-player raids entered" },
        { 934, "Total 20-player raids entered" }, { 64184, "Total 40-player raids entered" } },
    [125] = { { 321, "Total raid and dungeon deaths" }, { 918, "Total deaths in 5-player dungeons" } },
}
local NAMES = {}
for _, list in pairs(CATEGORIES) do for _, s in ipairs(list) do NAMES[s[1]] = s[2] end end

-- Monday noon: the week began twelve hours ago.
local now, packets, timers = 4 * 86400 + 2900 * 7 * 86400 + 12 * 3600, {}, {}
local roster = { { "First-Lemon", 60, "Warrior", "WARRIOR" }, { "Second-Lemon", 42, "Priest", "PRIEST" } }
local function client(first, surname)
    local c = { guild = 7, name = first .. " " .. surname, chat = {}, counts = {} }
    local comm, prefixes = {}, {}
    function comm.RegisterComm(_, prefix, callback) prefixes[prefix] = callback end
    c.receive = function(prefix, ...) if prefixes[prefix] then prefixes[prefix](prefix, ...) end end
    function comm:SendCommMessage(prefix, message, channel, target)
        packets[#packets + 1] = { prefix, message, channel, c.name, to = target }
    end
    local frames = {}
    c.fire = function(event, ...)
        for _, f in ipairs(frames) do
            if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
        end
    end
    local env = setmetatable({
        LibStub = function(name) if name == "AceComm-3.0" then return comm end return LibStub(name) end,
        CreateFrame = function(kind, _, parent)
            local f = widget(kind, parent)
            frames[#frames + 1] = f
            return f
        end,
        GetServerTime = function() return now end, GetTime = function() return now end,
        UnitFullName = function(token) if token == "player" then return first, surname end end,
        IsInGuild = function() return c.guild ~= nil end, GetGuildInfo = function() return "Lemons" end,
        GetRealmName = function() return "Forever" end, C_Club = { GetGuildClubId = function() return c.guild end },
        DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) c.chat[#c.chat + 1] = text end },
        C_Timer = { NewTicker = noop, After = function(delay, fn) timers[#timers + 1] = { at = now + delay, fn = fn } end },
        BoogiesGuildSuiteDB = {},
        GetNumGuildMembers = function() return #roster end,
        GetGuildRosterInfo = function(i)
            local m = roster[i]
            if m then return m[1], "Member", 1, m[2], m[3], "Orgrimmar", "", "", m.offline == nil, 0, m[4] end
        end,
        GetGuildRosterLastOnline = function(i) local m = roster[i] return 0, 0, m and m.offline or 0 end,
        GetStatisticsCategoryList = function() return { 14821, 14807, 125 } end,
        GetCategoryNumAchievements = function(cat) return CATEGORIES[cat] and #CATEGORIES[cat] or 0 end,
        GetStatistic = function(cat, i)
            local s = CATEGORIES[cat] and CATEGORIES[cat][i]
            if not s then return end
            local n = c.counts[s[1]] or 0
            return n > 0 and (n >= 1000 and "1,0" .. string.format("%02d", n - 1000) or tostring(n)) or "--", nil, s[1]
        end,
        GetAchievementInfo = function(id) if NAMES[id] then return id, NAMES[id] end end,
    }, { __index = _G })
    env._G = env
    c.env = env
    c.Crafting = { Compat = { IsSecret = function() return false end, Coins = function(n) return n .. "c" end }, Print = noop }
    for _, file in ipairs({ "Comm", "Repair", "Bounty", "Bounty/Ledger", "Bounty/Theme", "Bounty/Window",
        "Dungeons/Progress", "Dungeons/PvPStats", "Dungeons/Window", "Dungeons/LeaderboardPage", "Dungeons/PvPPage", "Dungeons/InstancesPage", "Dungeons/RecordsPage" }) do
        local chunk = assert(loadfile("BoogiesGuildSuite/" .. file .. ".lua"))
        setfenv(chunk, env)("BoogiesGuildSuite", c)
    end
    return c
end
local a, b = client("First", "Lemon"), client("Second", "Lemon")
local clients = { a, b }
local function run(seconds)
    local stop = now + (seconds or 0)
    repeat
        local busy = false
        while #packets > 0 do
            busy = true
            local packet = table.remove(packets, 1)
            for _, c in ipairs(clients) do
                if c.name ~= packet[4] and (not packet.to or packet.to:gsub("-", " ") == c.name) then c.receive(unpack(packet)) end
            end
        end
        table.sort(timers, function(x, y) return x.at < y.at end)
        if timers[1] and timers[1].at <= stop then
            busy = true
            local t = table.remove(timers, 1)
            now = math.max(now, t.at)
            t.fn()
        end
    until not busy
    now = math.max(now, stop)
end

----------------------------------------------------------------------
-- What the game counts
----------------------------------------------------------------------
local P = a.Progress
assert(P.Count("--") == 0 and P.Count("12") == 12 and P.Count("1,234") == 1234 and P.Count(7) == 7 and P.Count(nil) == 0)
local boss, place = P.Split("Edwin VanCleef Kills (Deadmines)")
assert(boss == "Edwin VanCleef" and place == "Deadmines")
boss, place = P.Split("Onyxia kills (Onyxia's Lair)")
assert(boss == "Onyxia" and place == "Onyxia's Lair")

-- The dungeons by level, a new one the addon does not know after them, the raids last; a dungeon
-- with two end bosses is one.
local names = {}
for _, e in ipairs(P.Catalog()) do names[#names + 1] = e.name end
assert(table.concat(names, ",") == "Ragefire Chasm,Deadmines,City of Dalaran,Blackrock Depths,A New Place,Onyxia's Lair",
    table.concat(names, ","))
local dalaran = P.Catalog()[3]
assert(#dalaran.stats == 2 and dalaran.level == 28 and not dalaran.raid and dalaran.bosses[2] == "Lyn the Ignored")
assert(P.Catalog()[6].raid and #P.Instances(true) == 1 and #P.Instances(false) == 5)
assert(a.Dungeons.Bosses(dalaran) == "Shade of the Archmage and Lyn the Ignored")
-- Each has its emblem; one the addon does not know gets Unknown.
local EMBLEMS = "Interface\\AddOns\\BoogiesGuildSuite\\Textures\\Dungeons\\"
assert(dalaran.emblem == EMBLEMS .. "CityOfDalaran" and P.Catalog()[6].emblem == EMBLEMS .. "OnyxiasLair")
assert(P.Catalog()[5].emblem == EMBLEMS .. "Unknown")

----------------------------------------------------------------------
-- Each member's own, shared with the guild
----------------------------------------------------------------------
a.counts = { [63570] = 3, [15027] = 1, [63589] = 2, [1098] = 1, [932] = 9, [933] = 1, [321] = 4 }
b.counts = { [63570] = 1, [932] = 2, [321] = 1 }
for _, c in ipairs(clients) do
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
end
run(30)
local held = a.Progress.Sheets()
assert(held["First Lemon"] and held["Second Lemon"], "each holds both sheets")
assert(held["Second Lemon"].v[63570] == 1 and held["Second Lemon"].v[932] == 2)
assert(b.Progress.Sheets()["First Lemon"].v[1098] == 1)
assert(held["First Lemon"].v[64184] == nil, "zeros are left out")

local rows = a.Progress.Standings(false)
assert(#rows == 2 and rows[1].name == "First Lemon" and rows[1].rank == 1)
local first = rows[1]
assert(first.cleared == 3 and first.raids == 1 and first.kills == 6 and first.raidKills == 1, "Dalaran counts once")
assert(first.entered == 9 and first.raidsEntered == 1 and first.deaths == 4 and first.done["Deadmines"] == 3)
local ranking, total = a.Progress.Ranking(P.Catalog()[2])
assert(#ranking == 2 and ranking[1].name == "First Lemon" and ranking[1].kills == 3 and total == 4)
local t = a.Progress.Totals(false)
assert(t.members == 2 and t.cleared == 3 and t.raids == 1 and t.kills == 7 and t.entered == 11 and t.deaths == 5)

-- Nothing new, nothing sent; a kill is read and shared.
local before = held["First Lemon"].rev
a.fire("PLAYER_ENTERING_WORLD")
run(10)
assert(held["First Lemon"].rev == before)
b.counts[1095] = 1
b.fire("BOSS_KILL")
run(10)
assert(held["Second Lemon"].v[1095] == 1, "the new kill reached the guild")

-- A sheet is checked before it is kept.
local clean = P.Clean({ rev = now, v = { [63570] = 2, [1] = -1, x = 3, [2] = 1.5, [3] = "4" }, b = "junk", wk = 2.5 })
assert(clean.v[63570] == 2 and clean.v[1] == nil and clean.v.x == nil and clean.v[2] == nil and clean.v[3] == nil)
assert(next(clean.b) == nil and clean.wk == a.Week(now))
assert(not P.Clean({ rev = now + 2 * 86400, v = {} }) and not P.Clean({ v = {} }) and not P.Clean("x"))
assert(not a.Progress.Import("Second Lemon", { rev = 1, v = { [63570] = 99 } }), "an older sheet is not kept")

----------------------------------------------------------------------
-- This week
----------------------------------------------------------------------
-- Last week's kills do not count this week; a new week starts from what was last read.
now = now + 7 * 86400
local week = a.Progress.Standings(true)
assert(#week == 0, "nobody did anything this week yet")
b.counts[63570] = 3
b.fire("BOSS_KILL")
run(10)
week = a.Progress.Standings(true)
assert(#week == 1 and week[1].name == "Second Lemon" and week[1].kills == 2 and week[1].cleared == 1)
assert(a.Progress.Standings(false)[2].kills == 4, "all time still counts everything")
a.fire("PLAYER_ENTERING_WORLD")
run(10)
assert(held["First Lemon"].wk == a.Week(now) and held["First Lemon"].b[63570] == 3, "a new week starts where the last ended")
assert(#a.Progress.Standings(true) == 1)

-- A member who left the guild is left off; the player never is.
table.remove(roster, 2)
assert(#a.Progress.Standings(false) == 1 and a.Progress.Standings(false)[1].name == "First Lemon")
roster[2] = { "Second-Lemon", 42, "Priest", "PRIEST" }

----------------------------------------------------------------------
-- The board
----------------------------------------------------------------------
local D = a.Dungeons
local host = widget("Frame")
D.Attach(host)
D.Open()
assert(D.Current() == "progress" and D:IsVisible())
local function find(text)
    for _, w in ipairs(widgets) do if w.text == text and w:IsVisible() then return w end end
end
local function has(pattern)
    for _, w in ipairs(widgets) do if type(w.text) == "string" and w.text:find(pattern) and w:IsVisible() then return w end end
end
assert(find("Leaderboard") and find("First Lemon") and find("3/5") and find("1/1"))
assert(find("#1 ALL TIME") and find("Deadmines") and find("×3") and find("Onyxia's Lair"))
-- Choosing a dungeon opens it on its page.
local page = D.pages.progress
for _, w in ipairs(widgets) do
    if w.item and w.item.key == "Deadmines" and w:IsVisible() and w.scripts.OnClick then w.scripts.OnClick(w) break end
end
assert(D.Current() == "dungeons" and find("LEVEL 17 DUNGEON") and find("End boss: Edwin VanCleef"))
local function shows(texture)
    for _, w in ipairs(widgets) do if w.texture == texture and w:IsVisible() then return w end end
end
assert(shows(EMBLEMS .. "Deadmines") and find("Lv 17  ·  Edwin VanCleef"))
assert(find("3 kills") and find("6") and find("2/2"), "both cleared it three times")
D.Show("raids")
assert(find("Raids") and find("RAID") and find("End boss: Onyxia"))
D.Show("records")
assert(find("Dungeon Veteran") and find("Raider") and has("^3 dungeons cleared") and has("^1 raid boss slain"))
assert(has("2 guildmates share their progress"))
-- This week, nobody has the raid title.
local recs = D.pages.records
recs.week = true
recs:Refresh()
assert(has("Nobody yet") and has("^1 dungeon cleared"))
-- A member on the leaderboard opens from a title.
D.Show("progress", "Second Lemon")
assert(page.member.name == "Second Lemon" and find("#2 ALL TIME"))

-- Outside a guild there is nothing to show.
assert(D.Holders({})["veteran"] == nil)
print("Progress: statistics read, catalog, sharing, this week, roster, the leaderboard, dungeons, raids and records passed.")
