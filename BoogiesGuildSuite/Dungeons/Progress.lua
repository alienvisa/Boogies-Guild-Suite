local _, board = ...
local noop = function() end
local log, logSync = board.Log or noop, board.LogSync or noop
----------------------------------------------------------------------
-- Boogie's Guild Suite - dungeon and raid progress
--
-- What each character has done in dungeons and raids, as the game's own statistics count it, read
-- by the character's own copy of the addon and shared with the guild:
--
--   Boss Kills (category KILLS)          one statistic per end boss: "Edwin VanCleef Kills
--                                        (Deadmines)". A dungeon with two end bosses has two.
--   Dungeons & Raids (ENTERED)           5-player dungeons entered, and raids of 10, 20 and 40
--   Deaths > Dungeons and Raids (DEATHS) deaths in them, all and by size
--
-- The dungeons are what the game lists under Boss Kills, named from the statistics themselves, so
-- one the game adds shows up by itself. RAIDS says which are raids, LEVELS the level a dungeon is
-- for, which sets the order; one not in LEVELS goes after those that are.
--
-- Other files read more statistics into the same sheet with P.Keep: PvPStats.lua the player vs.
-- player ones.
--
-- One sheet per character, BoogiesGuildSuiteBounties[guild].progress[name]:
--   { rev, v = { [statistic] = count }, wk = the week of the reading, b = { [statistic] = count } as
--     they stood when that week began, pv = 1 once it counts the statistics kept with P.Keep }
-- so "this week" is v - b while wk is this week, and nothing once it is not. Zeros are left out.
-- A sheet without pv was read by a copy that did not count them: its b lacks them, so the first
-- reading with them starts their week from where they stand.
--
-- Shared as the ledger is (Ledger.lua): everyone says which revision they hold every ANNOUNCE
-- seconds, a member who is behind asks the author, and the author answers; a guildmate who is
-- offline has theirs passed on by whoever holds it (Repair.Relay). Only members running the addon
-- are counted: the game shows another player's statistics only to an inspect up close.
----------------------------------------------------------------------
local AREA = "progress"
local VERSION = 1
local ANNOUNCE, ASK_TIMES, GATHER, READ_EVERY, MAX_STATS = 120, 5, 3, 300, 120
local KILLS, ENTERED, DEATHS = 14821, 14807, 125
local DUNGEONS_ENTERED, ALL_DEATHS = 932, 321
local RAIDS_ENTERED = { 933, 934, 64184 }
-- End boss statistics of raids: Onyxia's Lair, Hyjal Summit and the Barrow Deeps.
local RAIDS = { [1098] = true, [63580] = true, [63581] = true }
-- The level each dungeon is for, by its end boss statistic.
local LEVELS = {
    [63573] = 13, [15027] = 13, [63571] = 15, [15028] = 17, [63570] = 17, [1092] = 22, [6137] = 24,
    [15029] = 24, [63572] = 28, [63589] = 28, [6140] = 29, [6139] = 29, [1093] = 34, [6786] = 34,
    [6141] = 37, [6142] = 41, [1094] = 44, [6143] = 46, [63575] = 48, [6144] = 50, [1095] = 52,
    [6145] = 55, [1096] = 55, [6146] = 56, [63574] = 58, [15030] = 58, [15031] = 58,
    [1098] = 60, [63580] = 60, [63581] = 60,
}
-- Each one's emblem (Textures/Dungeons, drawn by art/make_dungeon_icons.py), by its end boss
-- statistic; one the addon does not know gets Unknown.
local EMBLEMS = {
    [15027] = "RagefireChasm", [63573] = "HallOfThanes", [63571] = "RuinsOfLordaeron",
    [15028] = "WailingCaverns", [63570] = "Deadmines", [1092] = "ShadowfangKeep", [6137] = "BlackfathomDeeps",
    [15029] = "StormwindStockade", [63572] = "CityOfDalaran", [63589] = "CityOfDalaran", [6140] = "Gnomeregan",
    [6139] = "RazorfenKraul", [1093] = "ScarletMonastery", [6786] = "ScarletMonastery", [6141] = "RazorfenDowns",
    [6142] = "Uldaman", [1094] = "ZulFarrak", [6143] = "Maraudon", [63575] = "AlcazPrison",
    [6144] = "SunkenTemple", [1095] = "BlackrockDepths", [6145] = "LowerBlackrockSpire",
    [1096] = "UpperBlackrockSpire", [6146] = "DireMaul", [63574] = "ShapersTerrace", [15030] = "Scholomance",
    [15031] = "Stratholme", [1098] = "OnyxiasLair", [63580] = "HyjalSummit", [63581] = "BarrowDeeps",
}
local EMBLEM_PATH = "Interface\\AddOns\\BoogiesGuildSuite\\Textures\\Dungeons\\"
local WEEK, EPOCH = 7 * 24 * 60 * 60, 4 * 24 * 60 * 60

local P = { AREA = AREA, VERSION = VERSION, KILLS = KILLS, ENTERED = ENTERED, DEATHS = DEATHS,
    DUNGEONS_ENTERED = DUNGEONS_ENTERED, ALL_DEATHS = ALL_DEATHS, RAIDS_ENTERED = RAIDS_ENTERED, RAIDS = RAIDS }
board.Progress = P

local function week(t)
    if board.Week then return board.Week(t) end
    return math.floor(((t or GetServerTime()) - EPOCH) / WEEK)
end
local function secret(...)
    local c = board.Crafting and board.Crafting.Compat
    return c and c.IsSecret and c.IsSecret(...) or false
end

----------------------------------------------------------------------
-- What the game counts
----------------------------------------------------------------------
-- A count as the statistics window shows it: "--" for none, "1,234" with separators.
function P.Count(q)
    if type(q) == "number" then return q >= 0 and math.floor(q) or 0 end
    if type(q) ~= "string" then return 0 end
    return tonumber((q:gsub("[^%d]", ""))) or 0
end

-- The statistics of `category` in the game's order: { { id, count } }, or nil when the game has none.
local function category(id)
    if not (GetCategoryNumAchievements and GetStatistic) then return end
    local ok, n = pcall(GetCategoryNumAchievements, id)
    if not ok or type(n) ~= "number" or secret(n) then return end
    local out = {}
    for i = 1, n do
        local fine, q, _, stat = pcall(GetStatistic, id, i)
        if fine and type(stat) == "number" and not secret(q, stat) then
            out[#out + 1] = { stat, P.Count(q) }
        end
    end
    return out
end
-- Whether the game keeps statistics at all.
function P.Supported() return GetStatisticsCategoryList ~= nil and GetStatistic ~= nil end

local function title(stat)
    if not GetAchievementInfo then return end
    local ok, _, name = pcall(GetAchievementInfo, stat)
    if ok and type(name) == "string" and not secret(name) then return name end
end
-- "Edwin VanCleef Kills (Deadmines)" -> "Edwin VanCleef", "Deadmines".
function P.Split(name)
    local place = name:match("%(([^()]+)%)%s*$")
    local boss = name:gsub("%s*%([^()]*%)%s*$", ""):gsub("%s+[Kk]ills$", "")
    return boss, place or boss
end

local catalog
-- The dungeons and raids, dungeons first, each by level:
--   { key = its name, name, level, raid, emblem = texture, stats = { end boss statistics },
--     bosses = { names } }
-- Built once from the game; empty when it keeps no statistics.
function P.Catalog()
    if catalog then return catalog end
    local list, byName = {}, {}
    for i, s in ipairs(category(KILLS) or {}) do
        local stat = s[1]
        local name = title(stat)
        if name then
            local boss, place = P.Split(name)
            local entry = byName[place]
            if not entry then
                entry = { key = place, name = place, level = LEVELS[stat], raid = RAIDS[stat] or false, stats = {},
                    bosses = {}, index = i }
                byName[place] = entry
                list[#list + 1] = entry
            end
            entry.stats[#entry.stats + 1] = stat
            entry.bosses[#entry.bosses + 1] = boss
            entry.level = entry.level or LEVELS[stat]
            entry.raid = entry.raid or RAIDS[stat] or false
            entry.emblem = entry.emblem or (EMBLEMS[stat] and EMBLEM_PATH .. EMBLEMS[stat])
        end
    end
    for _, entry in ipairs(list) do entry.emblem = entry.emblem or EMBLEM_PATH .. "Unknown" end
    table.sort(list, function(a, b)
        if a.raid ~= b.raid then return not a.raid end
        if (a.level or 99) ~= (b.level or 99) then return (a.level or 99) < (b.level or 99) end
        return a.index < b.index
    end)
    if #list > 0 then catalog = list end
    return list
end
-- The catalog's dungeons, or its raids.
function P.Instances(raid)
    local out = {}
    for _, e in ipairs(P.Catalog()) do
        if e.raid == (raid and true or false) then out[#out + 1] = e end
    end
    return out
end

local kept = {}
-- Reads the statistics `stats` ({ [statistic] = true }) of the category `id` too.
function P.Keep(id, stats)
    kept[id] = kept[id] or {}
    for stat in pairs(stats) do kept[id][stat] = true end
end

-- The player's own counts: { [statistic] = count }, zeros left out; nil when the game has none.
function P.Read()
    local out, any = {}, false
    local function add(id, only)
        local list = category(id)
        if not list then return end
        any = true
        for _, s in ipairs(list) do
            if s[2] > 0 and (not only or only[s[1]]) then out[s[1]] = s[2] end
        end
    end
    for _, id in ipairs({ KILLS, ENTERED, DEATHS }) do add(id) end
    for id, only in pairs(kept) do add(id, only) end
    return any and out or nil
end

----------------------------------------------------------------------
-- What is held
----------------------------------------------------------------------
-- The guild's sheets, by character, or nil outside a guild.
function P.Sheets()
    local id = board.GuildID and board.GuildID()
    if not id then return end
    BoogiesGuildSuiteBounties = BoogiesGuildSuiteBounties or {}
    local data = BoogiesGuildSuiteBounties[id]
    if not data then data = {}; BoogiesGuildSuiteBounties[id] = data end
    data.progress = data.progress or {}
    return data.progress
end

local listeners = {}
-- fn(author) after a sheet changed: author is nil when several did.
function P.Listen(fn) listeners[#listeners + 1] = fn end
local function changed(author)
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, author)
        if not ok and board.LogError then board.LogError("Progress", "A listener failed", err) end
    end
end

local function whole(v, max)
    if type(v) == "number" and v >= 0 and v <= (max or 1e15) and v == math.floor(v) then return v end
end
local function counts(src)
    local out, n = {}, 0
    if type(src) ~= "table" then return out end
    for stat, count in pairs(src) do
        stat, count = whole(stat, 1e7), whole(count, 1e9)
        if stat and count and count > 0 then
            out[stat] = count
            n = n + 1
            if n >= MAX_STATS then break end
        end
    end
    return out
end
-- A sheet as it may be stored: every field checked, anything unknown dropped. nil when it cannot be.
function P.Clean(sheet, now)
    now = now or GetServerTime()
    if type(sheet) ~= "table" then return end
    local rev = whole(sheet.rev)
    if not rev or rev == 0 or rev > now + 86400 then return end
    local wk = whole(sheet.wk) or week(now)
    return { rev = rev, v = counts(sheet.v), wk = wk, b = counts(sheet.b), pv = sheet.pv == 1 and 1 or nil }
end

-- Stores `author`'s sheet when it is newer than the one held. True when it did.
function P.Import(author, sheet)
    local data = P.Sheets()
    if not data or type(author) ~= "string" or author == "" then return end
    local held = data[author]
    if type(sheet) ~= "table" or (held and held.rev >= (tonumber(sheet.rev) or 0)) then return end
    local fresh = P.Clean(sheet)
    if not fresh then return end
    data[author] = fresh
    return true
end

----------------------------------------------------------------------
-- The guild channel
----------------------------------------------------------------------
local function describe(kind, payload)
    if kind == "hello" then return "hello (asks for revisions)" end
    if kind == "revision" then return "revision " .. tostring(payload) end
    if kind == "get" then return "get progress of " .. tostring(payload) end
    if kind == "digest" and type(payload) == "table" then
        local n = 0
        for _ in pairs(type(payload.r) == "table" and payload.r or {}) do n = n + 1 end
        return "digest of " .. n .. " progress sheets"
    end
    if kind == "fetch" and type(payload) == "table" then return "fetch " .. #payload .. " progress sheets" end
    if kind == "relay" and type(payload) == "table" then return "relay of " .. tostring(payload.a) .. "'s progress" end
    if kind == "sheet" and type(payload) == "table" then return "progress rev " .. tostring(payload.rev) end
    return tostring(kind)
end
local function send(kind, payload, target)
    if not board.Comm then return end
    local bytes = board.Comm:Send(AREA, kind, payload, { target = target })
    if bytes then
        logSync("out", "Progress", "%s%s  ·  %d bytes", describe(kind, payload), target and ("  ·  to " .. target) or "", bytes)
    end
end
local function own()
    local data = P.Sheets()
    return data and data[board.Owner()]
end
local function announce()
    local sheet = own()
    if sheet then send("revision", sheet.rev) end
end
local scheduled = {}
local function once(kind, fn)
    local guild = board.GuildID and board.GuildID()
    if not guild or scheduled[kind] == guild then return end
    scheduled[kind] = guild
    C_Timer.After(0.5 + math.random(), function()
        if scheduled[kind] ~= guild then return end
        scheduled[kind] = nil
        if board.GuildID() == guild then fn() end
    end)
end
function P.Request() once("hello", function() send("hello", false) end) end

local asker = board.Repair.Asker(50, ASK_TIMES)
local answers = board.Repair.Gather(GATHER, function(_, target)
    local sheet = own()
    if sheet then send("sheet", sheet, target) end
end)
local relay = board.Repair.Relay({ area = AREA, version = VERSION, send = send,
    sheets = function() return P.Sheets() end,
    import = function(author, sheet) return P.Import(author, sheet) end,
    stored = function(author, from)
        log("Progress", "Stored %s's progress, passed on by %s", author, from)
        changed(author)
    end,
    reissue = function(rev)
        local sheet = own()
        if not sheet then return end
        sheet.rev = math.max(math.floor(GetServerTime()), rev + 1)
        log("Progress", "Own progress put out again above revision %d heard of it", rev)
        send("sheet", sheet)
    end })
local function receive(kind, payload, sender, info)
    local author = board.Owner(sender)
    logSync("in", "Progress", "%s from %s  ·  %d bytes", describe(kind, payload), sender, info.bytes)
    local data = P.Sheets()
    if not data then return end
    if relay:Heard(kind, payload, sender) then return end
    if kind == "hello" then
        once("revision", announce)
        relay:Hello()
    elseif kind == "revision" and type(payload) == "number" and payload > (data[author] and data[author].rev or 0)
        and asker:Want(author, "progress", payload) then
        once("get:" .. author, function()
            if not data[author] or data[author].rev < payload then send("get", author, author) end
        end)
    elseif kind == "get" and payload == board.Owner() then
        answers:Add(sender)
    elseif kind == "sheet" then
        if P.Import(author, payload) then
            log("Progress", "Stored %s's progress", author)
            changed(author)
        else
            log("Progress", "Ignored %s's progress: older than the one held, or invalid", author)
        end
    end
end
if board.Comm then
    board.Comm:Register(AREA, { label = "Progress", priority = "BULK", maxBytes = 8000, version = VERSION, defer = true,
        handle = receive })
end

----------------------------------------------------------------------
-- The player's own sheet
----------------------------------------------------------------------
local function same(a, b)
    for k, v in pairs(a) do if b[k] ~= v then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
-- Reads the player's statistics and, when they changed or a new week began, stores and sends the
-- sheet. Returns it.
function P.Update()
    local data = P.Sheets()
    local values = data and P.Read()
    if not values then return end
    local key, now = board.Owner(), GetServerTime()
    local wk, held = week(now), data[key]
    if held and held.pv and held.wk == wk and same(held.v, values) then return held end
    -- The week turned since the last reading: what that reading held is where this week starts.
    local base = held and (held.wk == wk and held.b or held.v) or values
    if held and not held.pv then
        -- The first reading with the kept statistics: their week starts here.
        local seeded = {}
        for stat, count in pairs(base) do seeded[stat] = count end
        for _, only in pairs(kept) do
            for stat in pairs(only) do seeded[stat] = values[stat] end
        end
        base = seeded
    end
    local sheet = { rev = math.max(math.floor(now), held and held.rev + 1 or 1), v = values, wk = wk, b = base, pv = 1 }
    data[key] = sheet
    log("Progress", "Own progress read: rev %d", sheet.rev)
    changed(key)
    send("sheet", sheet)
    return sheet
end

----------------------------------------------------------------------
-- What the pages show
----------------------------------------------------------------------
-- What `sheet` counts for `stat`: this week only with `thisWeek`.
function P.Value(sheet, stat, thisWeek)
    local v = sheet.v[stat] or 0
    if not thisWeek then return v end
    if sheet.wk ~= week() then return 0 end
    return math.max(0, v - (sheet.b[stat] or 0))
end
-- End boss kills of `entry` (a catalog entry) in `sheet`.
function P.Kills(sheet, entry, thisWeek)
    local n = 0
    for _, stat in ipairs(entry.stats) do n = n + P.Value(sheet, stat, thisWeek) end
    return n
end
local function sum(sheet, stats, thisWeek)
    local n = 0
    for _, stat in ipairs(stats) do n = n + P.Value(sheet, stat, thisWeek) end
    return n
end

-- The members counted, { [name] = sheet }: a character no longer in the guild, or not online for the
-- ledger's AWAY_FOR days, is left off (the player never is).
local function members()
    local roster = board.Ledger and board.Ledger.Roster and board.Ledger.Roster()
    local away = board.Ledger and board.Ledger.AWAY_FOR or 60
    local me, out = board.Owner(), {}
    for author, sheet in pairs(P.Sheets() or {}) do
        local days = roster and roster[author]
        if not roster or author == me or (days ~= nil and days < away) then out[author] = sheet end
    end
    return out
end
P.Members = members

-- A member's record: { name, cleared, raids, kills, raidKills, entered, raidsEntered, deaths, done = { [key] = kills } }
function P.Record(name, sheet, thisWeek)
    local row = { name = name, cleared = 0, raids = 0, kills = 0, raidKills = 0, done = {} }
    for _, entry in ipairs(P.Catalog()) do
        local k = P.Kills(sheet, entry, thisWeek)
        row.done[entry.key] = k
        if k > 0 then
            if entry.raid then
                row.raids, row.raidKills = row.raids + 1, row.raidKills + k
            else
                row.cleared, row.kills = row.cleared + 1, row.kills + k
            end
        end
    end
    row.entered = P.Value(sheet, DUNGEONS_ENTERED, thisWeek)
    row.raidsEntered = sum(sheet, RAIDS_ENTERED, thisWeek)
    row.deaths = P.Value(sheet, ALL_DEATHS, thisWeek)
    return row
end

-- The leaderboard, best first: most dungeons cleared, then raids, then end boss kills. `thisWeek`
-- counts this week only and leaves off who did nothing in it.
function P.Standings(thisWeek)
    local rows = {}
    for name, sheet in pairs(members()) do
        local row = P.Record(name, sheet, thisWeek)
        if not thisWeek or row.kills + row.raidKills + row.entered + row.raidsEntered > 0 then rows[#rows + 1] = row end
    end
    table.sort(rows, function(a, b)
        if a.cleared ~= b.cleared then return a.cleared > b.cleared end
        if a.raids ~= b.raids then return a.raids > b.raids end
        if a.kills + a.raidKills ~= b.kills + b.raidKills then return a.kills + a.raidKills > b.kills + b.raidKills end
        if a.deaths ~= b.deaths then return a.deaths < b.deaths end
        return a.name < b.name
    end)
    for i, row in ipairs(rows) do row.rank = i end
    return rows
end

-- Who killed `entry`'s end boss, most kills first: { { name, kills, rank } }, and the guild's total.
function P.Ranking(entry, thisWeek)
    local rows, total = {}, 0
    for name, sheet in pairs(members()) do
        local k = P.Kills(sheet, entry, thisWeek)
        if k > 0 then
            rows[#rows + 1] = { name = name, kills = k }
            total = total + k
        end
    end
    table.sort(rows, function(a, b)
        if a.kills ~= b.kills then return a.kills > b.kills end
        return a.name < b.name
    end)
    for i, row in ipairs(rows) do row.rank = i end
    return rows, total
end

-- The guild's totals: { kills, raidKills, cleared = dungeons anyone cleared, raids, entered, deaths, members }
function P.Totals(thisWeek)
    local t = { kills = 0, raidKills = 0, cleared = 0, raids = 0, entered = 0, raidsEntered = 0, deaths = 0, members = 0 }
    local any = {}
    for name, sheet in pairs(members()) do
        local row = P.Record(name, sheet, thisWeek)
        t.members = t.members + 1
        t.kills, t.raidKills = t.kills + row.kills, t.raidKills + row.raidKills
        t.entered, t.raidsEntered, t.deaths = t.entered + row.entered, t.raidsEntered + row.raidsEntered, t.deaths + row.deaths
        for key, k in pairs(row.done) do if k > 0 then any[key] = true end end
    end
    for _, entry in ipairs(P.Catalog()) do
        if any[entry.key] then
            if entry.raid then t.raids = t.raids + 1 else t.cleared = t.cleared + 1 end
        end
    end
    return t
end

-- Seconds until the week's counts start over.
function P.ResetsIn()
    local now = GetServerTime()
    return EPOCH + (week(now) + 1) * WEEK - now
end

----------------------------------------------------------------------
-- When to read
----------------------------------------------------------------------
local pending
-- Reads again `delay` seconds from now, once however often it is asked.
function P.ReadSoon(delay)
    if pending then return end
    pending = true
    C_Timer.After(delay or 3, function()
        pending = nil
        P.Update()
    end)
end
local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_GUILD_UPDATE", "PLAYER_ENTERING_WORLD", "BOSS_KILL", "ENCOUNTER_END",
    "PLAYER_PVP_KILLS_CHANGED", "DUEL_FINISHED" }) do
    pcall(events.RegisterEvent, events, event)
end
-- Honorable kills come one after another in a fight: they are read PVP_DELAY seconds after the
-- first, and inside a battleground only on leaving it (PLAYER_ENTERING_WORLD) or at the READ_EVERY
-- reading, so a fight sends one sheet, not one a kill.
local PVP_DELAY = 60
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" or event == "PLAYER_GUILD_UPDATE" then
        P.Request()
        changed(nil)
    end
    if event == "PLAYER_PVP_KILLS_CHANGED" then
        if not (IsInInstance and IsInInstance()) then P.ReadSoon(PVP_DELAY) end
        return
    end
    P.ReadSoon(event == "PLAYER_ENTERING_WORLD" and 5 or 3)
end)
C_Timer.NewTicker(ANNOUNCE, announce)
C_Timer.NewTicker(READ_EVERY, function() P.Update() end)
