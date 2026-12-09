local _, board = ...
local P = board.Progress
----------------------------------------------------------------------
-- Boogie's Guild Suite - player vs. player statistics
--
-- What each character did against other players, as the game's own statistics count it, read into
-- the character's progress sheet (Progress.lua) with the dungeons and shared the same way:
--
--   Battlegrounds (category 153)      battles and victories, all and in each battleground, and its
--                                     objectives: flags, bases, towers
--   Honorable Kills (136)             all, in the world, in battlegrounds and in each one
--   Killing Blows (137)               the same
--   Deaths > Battlegrounds (124)      deaths in each battleground
--   Player vs. Player (21)            deaths to the other faction, anywhere
--   Player vs. Player > World (154)   duels won and lost
--
-- Only the statistics below are kept: the others are not counts ("Continent with the most
-- Honorable Kills") or not about players ("Deaths from Vanndar Stormpike").
--
-- World PvP is what happened outside battlegrounds: the game counts world honorable kills itself;
-- deaths there are the deaths to the other faction less the deaths in battlegrounds. The game
-- counts every death in a battleground, to a player or not, so that can come out a little low, and
-- never below zero. Its "World Killing Blows" count creatures too, so world killing blows are the
-- member's own: killing blows on enemy players in the open world (Bounty/PvP.lua), shared in their
-- ledger (Ledger.lua's pvp). All of PvP's killing blows are those and the battlegrounds'.
----------------------------------------------------------------------
local BATTLEGROUNDS_CAT, HONOR_CAT, BLOWS_CAT, BG_DEATHS_CAT, PVP_CAT, DUELS_CAT = 153, 136, 137, 124, 21, 154
local PLAYED, WON, BG_HK, BG_KB = 839, 840, 382, 1491
local WORLD_HK, WORLD_KB, TOTAL_HK, TOTAL_KB = 381, 1488, 588, 1487
local FACTION_DEATHS, DUELS_WON, DUELS_LOST = 318, 319, 320

-- Each battleground, in the order of the levels it opens at: its statistics, its objectives
-- ({ statistic, what one counts, what more count }) and its emblem (Textures/Battlegrounds, drawn by
-- art/make_battleground_icons.py).
local EMBLEM_PATH = "Interface\\AddOns\\BoogiesGuildSuite\\Textures\\Battlegrounds\\"
local BATTLEGROUNDS = {
    { key = "Warsong Gulch", name = "Warsong Gulch", played = 52, won = 105, hk = 1115, kb = 1497, deaths = 56,
        emblem = EMBLEM_PATH .. "WarsongGulch", goals = { { 395, "flag captured", "flags captured" }, { 586, "flag returned", "flags returned" } } },
    { key = "Arathi Basin", name = "Arathi Basin", played = 55, won = 51, hk = 1114, kb = 1496, deaths = 59,
        emblem = EMBLEM_PATH .. "ArathiBasin", goals = { { 64348, "base assaulted", "bases assaulted" }, { 64349, "base defended", "bases defended" } } },
    { key = "Alterac Valley", name = "Alterac Valley", played = 53, won = 49, hk = 1113, kb = 1495, deaths = 57,
        emblem = EMBLEM_PATH .. "AlteracValley", goals = { { 394, "tower captured", "towers captured" }, { 393, "tower defended", "towers defended" } } },
    { key = "Darkspear Islands", name = "Darkspear Islands", played = 64179, won = 64176, hk = 64180, kb = 64181,
        deaths = 64182, emblem = EMBLEM_PATH .. "DarkspearIslands",
        goals = { { 64350, "base assaulted", "bases assaulted" }, { 64351, "base defended", "bases defended" },
            { 64352, "flag captured", "flags captured" } } },
}

local S = { BATTLEGROUNDS = BATTLEGROUNDS, PLAYED = PLAYED, WON = WON, WORLD_HK = WORLD_HK, WORLD_KB = WORLD_KB,
    FACTION_DEATHS = FACTION_DEATHS }
board.PvPStats = S

----------------------------------------------------------------------
-- What is read
----------------------------------------------------------------------
local function set(...)
    local out = {}
    for _, stat in ipairs({ ... }) do out[stat] = true end
    return out
end
local battles, honor, blows, deaths = set(PLAYED, WON), set(TOTAL_HK, WORLD_HK, BG_HK), set(TOTAL_KB, WORLD_KB, BG_KB), {}
for _, bg in ipairs(BATTLEGROUNDS) do
    battles[bg.played], battles[bg.won] = true, true
    for _, goal in ipairs(bg.goals) do battles[goal[1]] = true end
    honor[bg.hk], blows[bg.kb], deaths[bg.deaths] = true, true, true
end
-- Every statistic this file reads, for the tests and for checking a sheet: { [statistic] = true }.
S.STATS = {}
for _, group in ipairs({ battles, honor, blows, deaths, set(FACTION_DEATHS, DUELS_WON, DUELS_LOST) }) do
    for stat in pairs(group) do S.STATS[stat] = true end
end
P.Keep(BATTLEGROUNDS_CAT, battles)
P.Keep(HONOR_CAT, honor)
P.Keep(BLOWS_CAT, blows)
P.Keep(BG_DEATHS_CAT, deaths)
P.Keep(PVP_CAT, set(FACTION_DEATHS))
P.Keep(DUELS_CAT, set(DUELS_WON, DUELS_LOST))

----------------------------------------------------------------------
-- What the pages show
----------------------------------------------------------------------
-- Whether `sheet` counts these statistics: read by a copy that knows them, or holding some.
function S.Counted(sheet)
    if sheet.pv then return true end
    for stat in pairs(sheet.v) do
        if S.STATS[stat] then return true end
    end
    return false
end

local function bgDeaths(sheet, thisWeek)
    local n = 0
    for _, bg in ipairs(BATTLEGROUNDS) do n = n + P.Value(sheet, bg.deaths, thisWeek) end
    return n
end

-- A member's killing blows on enemy players in the open world, from their ledger: 0 without one.
function S.WorldKills(name, thisWeek)
    local ledger = board.Ledger and board.Ledger.Sheets and board.Ledger.Sheets()
    local p = ledger and ledger[name] and ledger[name].pvp
    if type(p) ~= "table" then return 0 end
    if thisWeek then return p.w == board.Week(GetServerTime()) and (p.wk or 0) or 0 end
    return p.k or 0
end

-- A member's world PvP: { name, hk, kb, deaths, duelsWon, duelsLost, allHK, allKB }
function S.World(name, sheet, thisWeek)
    local v = function(stat) return P.Value(sheet, stat, thisWeek) end
    local kb = S.WorldKills(name, thisWeek)
    return { name = name, hk = v(WORLD_HK), kb = kb,
        deaths = math.max(0, v(FACTION_DEATHS) - bgDeaths(sheet, thisWeek)),
        duelsWon = v(DUELS_WON), duelsLost = v(DUELS_LOST), allHK = v(TOTAL_HK), allKB = kb + v(BG_KB) }
end

-- A member's battlegrounds: { name, played, won, hk, kb, deaths, by = { [key] = { played, won, hk,
-- kb, deaths, goals = { counts, as the battleground's goals } } } }
function S.Battles(name, sheet, thisWeek)
    local v = function(stat) return P.Value(sheet, stat, thisWeek) end
    local row = { name = name, played = v(PLAYED), won = v(WON), hk = v(BG_HK), kb = v(BG_KB),
        deaths = bgDeaths(sheet, thisWeek), by = {} }
    for _, bg in ipairs(BATTLEGROUNDS) do
        local one = { played = v(bg.played), won = v(bg.won), hk = v(bg.hk), kb = v(bg.kb), deaths = v(bg.deaths), goals = {} }
        for i, goal in ipairs(bg.goals) do one.goals[i] = v(goal[1]) end
        row.by[bg.key] = one
    end
    return row
end

-- "62%", or "—" before the first battle.
function S.Rate(won, played)
    if played <= 0 then return "—" end
    return math.floor(100 * won / played + 0.5) .. "%"
end
-- Killing blows per death: "2.5", "Never died" or "—".
function S.Ratio(kills, died)
    if died > 0 then return string.format("%.1f", kills / died) end
    return kills > 0 and "Never died" or "—"
end

local function rank(rows, better)
    table.sort(rows, function(a, b)
        local x = better(a, b)
        if x ~= nil then return x end
        return a.name < b.name
    end)
    for i, row in ipairs(rows) do row.rank = i end
    return rows
end
-- The first difference of the fields, larger first; a field starting with "-" smaller first.
local function by(...)
    local fields = { ... }
    return function(a, b)
        for _, f in ipairs(fields) do
            local lower = f:sub(1, 1) == "-"
            local k = lower and f:sub(2) or f
            if a[k] ~= b[k] then
                if lower then return a[k] < b[k] end
                return a[k] > b[k]
            end
        end
    end
end

-- The world PvP leaderboard, best first: most honorable kills, then killing blows, then the fewest
-- deaths. `thisWeek` leaves off who did nothing in it; all time leaves off who shares none.
function S.WorldStandings(thisWeek)
    local rows = {}
    for name, sheet in pairs(P.Members()) do
        if S.Counted(sheet) then
            local row = S.World(name, sheet, thisWeek)
            if not thisWeek or row.hk + row.kb + row.deaths + row.duelsWon + row.duelsLost > 0 then rows[#rows + 1] = row end
        end
    end
    return rank(rows, by("hk", "kb", "-deaths"))
end

-- The battleground leaderboard, best first: most victories, then honorable kills, then killing
-- blows, then the fewest battles. The same members as S.WorldStandings.
function S.BattleStandings(thisWeek)
    local rows = {}
    for name, sheet in pairs(P.Members()) do
        if S.Counted(sheet) then
            local row = S.Battles(name, sheet, thisWeek)
            if not thisWeek or row.played + row.hk + row.kb + row.deaths > 0 then rows[#rows + 1] = row end
        end
    end
    return rank(rows, by("won", "hk", "kb", "-played"))
end

----------------------------------------------------------------------
-- Each place: the open world and every battleground, for the PvP page
----------------------------------------------------------------------
-- The open world first, then the battlegrounds: { key, name, emblem, world = true for the open world,
-- and a battleground's fields }.
S.WORLD = { key = "World PvP", name = "World PvP", world = true,
    emblem = EMBLEM_PATH .. "WorldPvP" }
function S.Places()
    local out = { S.WORLD }
    for _, bg in ipairs(BATTLEGROUNDS) do out[#out + 1] = bg end
    return out
end

-- Who fought at `place`, best first, and the guild's totals there:
--   rows   { { name, rank, hk, kb, deaths, and in a battleground played, won, goals } }; in the open
--          world most honorable kills first, in a battleground most victories
--   total  { hk, kb, deaths, and duelsWon, duelsLost in the open world, played, won, goals = { counts,
--          as the battleground's goals } in a battleground }
-- Only members who did something there count; all time leaves off who shares no PvP.
function S.Ranking(place, thisWeek)
    local rows = {}
    local total = { hk = 0, kb = 0, deaths = 0, duelsWon = 0, duelsLost = 0, played = 0, won = 0, goals = {} }
    for i in ipairs(place.goals or {}) do total.goals[i] = 0 end
    for name, sheet in pairs(P.Members()) do
        if S.Counted(sheet) then
            local row
            if place.world then
                row = S.World(name, sheet, thisWeek)
                total.duelsWon, total.duelsLost = total.duelsWon + row.duelsWon, total.duelsLost + row.duelsLost
                if row.hk + row.kb + row.deaths == 0 then row = nil end
            else
                local one = S.Battles(name, sheet, thisWeek).by[place.key]
                row = { name = name, played = one.played, won = one.won, hk = one.hk, kb = one.kb, deaths = one.deaths,
                    goals = one.goals }
                if row.played + row.hk + row.kb == 0 then row = nil end
            end
            if row then
                rows[#rows + 1] = row
                total.hk, total.kb, total.deaths = total.hk + row.hk, total.kb + row.kb, total.deaths + row.deaths
                if not place.world then
                    total.played, total.won = total.played + row.played, total.won + row.won
                    for i, n in ipairs(row.goals) do total.goals[i] = total.goals[i] + n end
                end
            end
        end
    end
    if place.world then return rank(rows, by("hk", "kb", "-deaths")), total end
    return rank(rows, by("won", "hk", "kb", "-played")), total
end

-- How many members share their PvP statistics.
function S.Sharing()
    local n = 0
    for _, sheet in pairs(P.Members()) do
        if S.Counted(sheet) then n = n + 1 end
    end
    return n
end
