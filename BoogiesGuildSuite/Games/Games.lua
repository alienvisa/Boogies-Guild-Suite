local _, board = ...
----------------------------------------------------------------------
-- Boogie's Guild Suite - minigames
--
-- Small games to play with guildmates (or alone) from the Games board (Games/Window.lua). This
-- file is the framework: each game registers its rules and its view with G.Register, and the
-- framework keeps the matches, shares the moves and tells the player when it is their turn.
--
-- A game for two takes turns, and every copy works out a match's state by replaying its moves
-- from the start, so a move is all anyone shares. A game is:
--
--   key      a short word, the game's name on the wire ("ttt")
--   name     what the board calls it; icon, a texture; about, a line on how it is played
--   players  2 (the default): a match against a guildmate; 1: played alone, for a score
--   new(seed)               -> state: the start of a match; seed is the match's random number
--   turn(state)             -> "a" or "b": whose move it is. Side "a" moves first; a side may
--                              move again (Mancala's extra turn).
--   play(state, move, side) -> true when `move` is allowed for `side`, and makes it. A move it
--                              refuses must leave the state as it was. Moves come from other
--                              copies too: play checks everything.
--   over(state)             -> nil while the match goes on, else "a", "b" (who won) or "draw"
--   view(parent)            -> view: what the board shows, built once in `parent`.
--                              view:Paint(match, state, side, myTurn, play) draws the match for the
--                              player, who is `side` ("a" or "b"); play(move) makes their move, and
--                              is given only when it is their turn.
--   sides                   optional names of the sides, { a = "Alliance", b = "Horde" }
-- A game for one has only key, name, icon, about, players = 1 and view; G.Score keeps its best.
--
-- Each member keeps one sheet of their games, as odd jobs do (Jobs/OddJobs.lua), and only they
-- write it. It holds what they did in each match they are in:
--   sheet = { rev, m = { [match id] = entry }, rec = { [game] = { wins, losses, draws } } }
--   entry = { g = game, a, b = the members on each side, by = who challenged, seed, ts = when the
--             challenge was made, at = when the entry last changed,
--             acc, dec = when they accepted or declined it, cnl = when its challenger took it back,
--             rs = when they resigned, mv = { [n] = move number n, for the moves they made },
--             ct = 1 once the match's result is in their record }
-- A match is the challenger's entry and the other side's, put together: the challenger's says
-- what was challenged, and each side's speaks only for that side: its answer, its moves, its
-- resignation. Move n is taken from the sheet of the side whose turn it is, so nobody can move for
-- the other. A challenge that is not answered within INVITE_FOR runs out; a finished match stays on
-- the sheets for KEEP_DAYS, and an entry at least until its challenge would have run out (so the
-- other side's challenge, still on their sheet, never looks open again).
--
-- Each member keeps their record in each game on their sheet, as they count it: a match counts when
-- it ends, once (ct on their entry). The leaderboard (G.Records) is everyone's records.
--
-- Sheets travel as odd jobs' do: a member puts theirs out on the guild channel when it changes, and
-- guildmates keep everyone's. Whoever is online passes on the sheets of those who are not
-- (Repair.Relay), so a challenge made to a guildmate who is offline reaches them when they log in,
-- though the challenger has left by then; and their answer reaches the challenger the same way.
-- Every member puts out a sheet, empty or not, so the guild knows who plays.
--
--   area "games" (GUILD, and whispers): hello, revision, get, sheet; digest, fetch, relay
--
-- The player hears (Notify.lua) of a challenge ("challenge") and that it is their turn ("turn"),
-- unless the board already shows that match, and a line in the chat when a match is answered or
-- ends. Each once, kept in .seen; what is older than NOTIFY_WITHIN is not told.
--
-- Kept per guild in BoogiesGuildSuiteDB.games[guild] = { s = { [member] = sheet }, seen, best }.
----------------------------------------------------------------------
local G = {}
board.Games = G
local noop = function() end
local log, logSync = board.Log or noop, board.LogSync or noop
local AREA, VERSION = "games", 2
local DAY = 86400
local ASK_TIMES, GATHER, SEND_AFTER = 5, 3, 0.5
G.AREA = AREA
G.INVITE_FOR = 7 * DAY
G.KEEP_DAYS = 3
G.KEEP = 30               -- entries on one sheet at most
G.MAX_MOVES = 600
G.ID_MAX = 32
G.NOTIFY_WITHIN = DAY
-- The factions' crests, from the client: for games played Alliance (side "a") against Horde ("b").
G.CREST = { a = "Interface\\FriendsFrame\\PlusManz-Alliance", b = "Interface\\FriendsFrame\\PlusManz-Horde" }

local defs, order = {}, {}
local listeners = {}
local replays, sides = {}, {}

local function now() return GetServerTime() end
local function me() return board.Owner() end
local function guildID() return board.GuildID and board.GuildID() or nil end

----------------------------------------------------------------------
-- The games
----------------------------------------------------------------------
function G.Register(def)
    assert(type(def) == "table" and type(def.key) == "string" and #def.key <= 12, "a game needs a short key")
    def.players = def.players == 1 and 1 or 2
    if def.players == 2 then
        assert(def.new and def.turn and def.play and def.over, "a game for two needs new, turn, play and over")
    end
    if not defs[def.key] then order[#order + 1] = def.key end
    defs[def.key] = def
end
function G.Def(key) return defs[key] end
-- The games, in the order they registered.
function G.List()
    local out = {}
    for _, key in ipairs(order) do out[#out + 1] = defs[key] end
    return out
end

----------------------------------------------------------------------
-- What is kept
----------------------------------------------------------------------
-- This guild's sheets, what the player was told and their best scores; nil outside a guild.
function G.Data()
    local id = guildID()
    if not id then return end
    if type(BoogiesGuildSuiteDB) ~= "table" then BoogiesGuildSuiteDB = {} end
    local all = BoogiesGuildSuiteDB.games
    if type(all) ~= "table" then all = {}; BoogiesGuildSuiteDB.games = all end
    local key = tostring(id)
    local data = all[key]
    if type(data) ~= "table" then data = {}; all[key] = data end
    data.m = nil   -- matches kept by an early test build
    data.s = type(data.s) == "table" and data.s or {}
    data.seen = type(data.seen) == "table" and data.seen or {}
    data.best = type(data.best) == "table" and data.best or {}
    return data
end
function G.Sheets()
    local data = G.Data()
    return data and data.s
end
local function own()
    local sheets = G.Sheets()
    return sheets and sheets[me()]
end
local function mySheet()
    local sheets = G.Sheets()
    if not sheets then return end
    local key = me()
    if not sheets[key] then sheets[key] = { rev = 0, m = {} } end
    return sheets[key]
end

-- fn() after a match changed.
function G.Listen(fn) listeners[#listeners + 1] = fn end
local function changed()
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn)
        if not ok and board.LogError then board.LogError("Games", "A listener failed", err) end
    end
end

----------------------------------------------------------------------
-- Sheets as heard, checked
----------------------------------------------------------------------
local function int(v, lo, hi)
    if type(v) == "number" and v == math.floor(v) and v >= lo and v <= hi then return v end
end
local function member(v) return type(v) == "string" and v ~= "" and #v <= 64 end
-- A move as it may be shared: a number, a short string, or a small table of those.
local function plain(v, depth)
    local kind = type(v)
    if kind == "number" then return v == v and math.abs(v) < 2 ^ 31 end
    if kind == "string" then return #v <= 64 end
    if kind == "boolean" then return true end
    if kind ~= "table" or (depth or 0) >= 2 then return false end
    local n = 0
    for k, x in pairs(v) do
        n = n + 1
        if n > 32 or not plain(k, 2) or not plain(x, (depth or 0) + 1) then return false end
    end
    return true
end
G.Plain = plain

local function cleanEntry(author, e, rev)
    if type(e) ~= "table" or not defs[e.g] then return end
    if not (member(e.a) and member(e.b) and member(e.by)) or e.a == e.b then return end
    if author ~= e.a and author ~= e.b then return end
    if e.by ~= e.a and e.by ~= e.b then return end
    local ts = int(e.ts, 1, rev)
    if not ts or not int(e.seed, 0, 2147483647) then return end
    local out = { g = e.g, a = e.a, b = e.b, by = e.by, seed = e.seed, ts = ts, at = int(e.at, 1, rev) or ts, mv = {} }
    for _, k in ipairs({ "acc", "dec", "cnl", "rs" }) do out[k] = int(e[k], 1, rev) end
    out.ct = e.ct == 1 and 1 or nil
    if type(e.mv) == "table" then
        local n = 0
        for k, move in pairs(e.mv) do
            if n >= G.MAX_MOVES then break end
            if int(k, 1, G.MAX_MOVES) and plain(move) then
                out.mv[k] = move
                n = n + 1
            end
        end
    end
    return out
end
-- A sheet as heard, checked entry by entry: what is wrong in one drops it, not the sheet.
function G.Clean(author, sheet)
    if type(sheet) ~= "table" then return end
    local rev = int(sheet.rev, 1, now() + DAY)
    if not rev then return end
    local out, n = { rev = rev, m = {}, rec = {} }, 0
    if type(sheet.rec) == "table" then
        for key, r in pairs(sheet.rec) do
            if type(key) == "string" and key:match("^%w+$") and #key <= 12 and type(r) == "table" then
                local w, l, d = int(r[1], 0, 1000000), int(r[2], 0, 1000000), int(r[3], 0, 1000000)
                if w and l and d then out.rec[key] = { w, l, d } end
            end
        end
    end
    if type(sheet.m) == "table" then
        for id, e in pairs(sheet.m) do
            if n >= G.KEEP then break end
            if type(id) == "string" and #id <= G.ID_MAX then
                local entry = cleanEntry(author, e, rev)
                if entry then
                    out.m[id] = entry
                    n = n + 1
                end
            end
        end
    end
    return out
end

----------------------------------------------------------------------
-- Matches, from the sheets
----------------------------------------------------------------------
local ENDED = { over = true, declined = true, cancelled = true, expired = true }
function G.Ended(o) return ENDED[o.st] == true end

-- A move's key, to see whether a replay kept still holds.
local function keyOf(move)
    if type(move) ~= "table" then return tostring(move) end
    local parts = {}
    for k, v in pairs(move) do parts[#parts + 1] = tostring(k) .. "=" .. tostring(v) end
    table.sort(parts)
    return "{" .. table.concat(parts, ",") .. "}"
end
-- The match's moves, replayed from the sheets of its two sides: kept between calls and carried on
-- from where it stopped, while what it replayed still matches the sheets.
local function replay(o, invite, other)
    local def = defs[o.g]
    local function fresh()
        sides[o.id] = {}
        return { seed = o.seed, n = 0, keys = {}, moves = {}, state = def.new(o.seed) }
    end
    local r = replays[o.id]
    if not r or r.seed ~= o.seed then r = fresh() end
    local sideOf = sides[o.id] or {}
    sides[o.id] = sideOf
    local function entryOf(side)
        local who = side == "a" and o.a or o.b
        return who == o.by and invite or other
    end
    for n = 1, r.n do
        local e = entryOf(sideOf[n])
        local move = e and e.mv[n]
        if move == nil or keyOf(move) ~= r.keys[n] then
            r = fresh()
            sideOf = sides[o.id]
            break
        end
    end
    replays[o.id] = r
    while r.n < G.MAX_MOVES do
        local side = def.turn(r.state)
        local e = entryOf(side)
        local move = e and e.mv[r.n + 1]
        if move == nil or not def.play(r.state, move, side) then break end
        r.n = r.n + 1
        r.keys[r.n], r.moves[r.n], sideOf[r.n] = keyOf(move), move, side
    end
    return r
end

-- The match `id` as the sheets tell it, or nil:
--   { id, g, a, b, by, seed, ts, at, st, m = { moves }, lastSide = who made the last move,
--     r = "a" | "b" | "draw" once over, how = "resign" when one side gave up }
local function build(id, sheets)
    local inviteSheet
    for author, sheet in pairs(sheets) do
        local e = sheet.m[id]
        if e and e.by == author then inviteSheet = author break end
    end
    if not inviteSheet then return end
    local invite = sheets[inviteSheet].m[id]
    local otherKey = invite.a == invite.by and invite.b or invite.a
    local otherSheet = sheets[otherKey]
    local other = otherSheet and otherSheet.m[id]
    if other and (other.g ~= invite.g or other.a ~= invite.a or other.b ~= invite.b) then other = nil end
    local o = { id = id, g = invite.g, a = invite.a, b = invite.b, by = invite.by, seed = invite.seed,
        ts = invite.ts, at = math.max(invite.at or 0, other and other.at or 0), m = {} }
    if other and other.dec then
        o.st = "declined"
    elseif other and other.acc and not (invite.cnl and invite.cnl < other.acc) then
        o.st = "live"
    elseif invite.cnl then
        o.st = "cancelled"
    elseif now() - o.ts > G.INVITE_FOR then
        o.st = "expired"
    else
        o.st = "invited"
    end
    if o.st ~= "live" then return o end
    local r = replay(o, invite, other or { mv = {} })
    for n = 1, r.n do o.m[n] = r.moves[n] end
    o.lastSide = r.n > 0 and sides[id][r.n] or nil
    local result = defs[o.g].over(r.state)
    if result then
        o.st, o.r = "over", result
    else
        -- A resignation ends it; when both gave up, the first did.
        local rsA = (o.a == o.by and invite or other or {}).rs
        local rsB = (o.b == o.by and invite or other or {}).rs
        if rsA or rsB then
            local loser = (rsA and (not rsB or rsA <= rsB)) and "a" or "b"
            o.st, o.r, o.how = "over", loser == "a" and "b" or "a", "resign"
        end
    end
    return o
end

-- The matches the player is in, by id.
local function mine()
    local sheets, key, out = G.Sheets(), me(), {}
    if not sheets then return out end
    local ids = {}
    for _, sheet in pairs(sheets) do
        for id, e in pairs(sheet.m) do
            if e.a == key or e.b == key then ids[id] = true end
        end
    end
    for id in pairs(ids) do
        local o = build(id, sheets)
        if o then out[id] = o end
    end
    return out
end

function G.Get(id)
    local sheets = G.Sheets()
    if not sheets or type(id) ~= "string" then return end
    local o = build(id, sheets)
    if o and (o.a == me() or o.b == me()) then return o end
end
-- The matches: those still going first (the player's turn before the rest), then the finished
-- ones, newest first. Those finished more than KEEP_DAYS ago are left out.
function G.Matches()
    local out, t = {}, now()
    for _, o in pairs(mine()) do
        if not (ENDED[o.st] and t - (o.at or 0) > G.KEEP_DAYS * DAY) then out[#out + 1] = o end
    end
    local function rank(o)
        if o.st == "live" then return G.MyTurn(o) and 0 or 2 end
        if o.st == "invited" then return o.by ~= me() and 1 or 3 end
        return 4
    end
    table.sort(out, function(x, y)
        local rx, ry = rank(x), rank(y)
        if rx ~= ry then return rx < ry end
        if (x.at or 0) ~= (y.at or 0) then return (x.at or 0) > (y.at or 0) end
        return x.id < y.id
    end)
    return out
end

-- The player's side in match `o`, or nil.
function G.Side(o, who)
    who = who or me()
    if o.a == who then return "a" elseif o.b == who then return "b" end
end
function G.Other(side) return side == "a" and "b" or "a" end
-- The other player of match `o`.
function G.Opponent(o) return o.a == me() and o.b or o.a end
-- The state after every move so far.
function G.State(o)
    local def = defs[o.g]
    if not def or def.players ~= 2 then return nil end
    local r = replays[o.id]
    if r and r.seed == o.seed and r.n == #o.m then return r.state end
    local state = def.new(o.seed)
    for _, move in ipairs(o.m) do def.play(state, move, def.turn(state)) end
    return state
end
-- Whose move it is: "a" or "b", or nil when the match is not going on.
function G.Turn(o)
    if o.st ~= "live" then return nil end
    local state = G.State(o)
    return state and defs[o.g].turn(state)
end
function G.MyTurn(o)
    local side = G.Side(o)
    return side ~= nil and G.Turn(o) == side
end

----------------------------------------------------------------------
-- Telling the player
----------------------------------------------------------------------
local function nameText(key)
    local O = board.Crafting and board.Crafting.CraftOrders
    return O and O.NameText and O.NameText(key) or tostring(key)
end
local function nameOf(key)
    local O = board.Crafting and board.Crafting.CraftOrders
    return O and O.NameOf and O.NameOf(key) or tostring(key)
end
G.NameOf = nameOf

-- Which match the board shows, so news of it is not told twice.
G.watching = nil

local function link(id) return "|Haddon:BoogiesGuildSuite:game:" .. id .. "|h|cffe8f25a[Open game]|r|h" end
function G.FromLink(l)
    if type(l) ~= "string" then return nil end
    local ok, id = pcall(string.match, l, "^addon:BoogiesGuildSuite:game:(.+)$")
    return ok and id or nil
end
local function say(o, text)
    print("|cffc2d65e[Boogie's Guild Suite]|r " .. text .. (o and (" " .. link(o.id)) or ""))
end
G.Say = say

-- The placeholders of the notifications.
function G.Values(kind, o)
    local def = defs[o.g]
    return { name = nameOf(G.Opponent(o)), game = def and def.name or o.g }
end
local function watched(o) return G.watching == o.id and board.GamesBoard ~= nil and board.GamesBoard:IsVisible() end
local function notify(kind, o)
    if watched(o) then return end
    local N = board.Notify
    if not N then return end
    if N.Chats(kind) then
        local words = { name = nameText(G.Opponent(o)), game = "|cffffffff" .. G.Values(kind, o).game .. "|r" }
        say(o, N.Text(kind, "text", words, function(s) return "|cffffd100" .. s .. "|r" end))
    end
    if N.Shows(kind) and board.GameBanner then board.GameBanner(kind, o) end
    N.Sound(kind)
end

local publish

-- Counts each match of the player's that has ended in their record, once. True when one was.
local function tally()
    local sheets, key = G.Sheets(), me()
    local sheet = sheets and sheets[key]
    if not sheet then return false end
    sheet.rec = sheet.rec or {}
    local counted = false
    for id, e in pairs(sheet.m) do
        if not e.ct then
            local o = build(id, sheets)
            if o and o.st == "over" then
                e.ct = 1
                local r = sheet.rec[o.g] or { 0, 0, 0 }
                sheet.rec[o.g] = r
                local i = o.r == "draw" and 3 or o.r == G.Side(o) and 1 or 2
                r[i] = r[i] + 1
                counted = true
            end
        end
    end
    return counted
end

-- Tells the player what is new in their matches, once each.
local function review()
    local data = G.Data()
    if not data then return end
    local seen, t, key, live = data.seen, now(), me(), {}
    local function fresh(what, o)
        if seen[what] then return false end
        seen[what] = t
        return t - (o.at or 0) <= G.NOTIFY_WITHIN
    end
    for id, o in pairs(mine()) do
        live[id] = true
        local def = defs[o.g]
        local them = G.Opponent(o)
        if o.by ~= key and o.st == "invited" and fresh("c|" .. id, o) then
            notify("challenge", o)
        end
        if o.by == key and (o.st == "live" or o.st == "over") and fresh("a|" .. id, o) then
            say(o, nameText(them) .. "|cff5fe05f accepted your challenge to " .. def.name
                .. (G.MyTurn(o) and ". Your move." or ".") .. "|r")
        end
        if o.by == key and o.st == "declined" and fresh("d|" .. id, o) then
            say(o, nameText(them) .. "|cffff8040 declined your challenge to " .. def.name .. ".|r")
        end
        -- A game may give a side another move: only the other side's move is news.
        if o.st == "live" and #o.m > 0 and G.MyTurn(o) and o.lastSide ~= G.Side(o)
            and fresh("t|" .. id .. "|" .. #o.m, o) then
            notify("turn", o)
        end
        if o.st == "over" and not watched(o) and fresh("o|" .. id, o) then
            local side = G.Side(o)
            if o.how == "resign" then
                if o.r == side then say(o, nameText(them) .. "|cff5fe05f resigned. You win at " .. def.name .. "!|r") end
            elseif o.r == "draw" then
                say(o, "|cffffd100" .. def.name .. " with |r" .. nameText(them) .. "|cffffd100 ends in a draw.|r")
            elseif o.r == side then
                say(o, "|cff5fe05fYou beat |r" .. nameText(them) .. "|cff5fe05f at " .. def.name .. "!|r")
            else
                say(o, nameText(them) .. "|cffff8040 beat you at " .. def.name .. ".|r")
            end
        end
    end
    -- What was told is forgotten with its match.
    for what in pairs(seen) do
        local id = what:match("^%a|([^|]+)")
        if not (id and live[id]) then seen[what] = nil end
    end
end
-- Marks what the player did themselves as told.
local function told(what)
    local data = G.Data()
    if data then data.seen[what] = now() end
end

----------------------------------------------------------------------
-- The guild channel
----------------------------------------------------------------------
local function describe(kind, payload)
    if kind == "revision" then return "revision " .. tostring(payload) end
    if kind == "get" then return "get games of " .. tostring(payload) end
    if kind == "sheet" and type(payload) == "table" then
        local n = 0
        for _ in pairs(type(payload.m) == "table" and payload.m or {}) do n = n + 1 end
        return string.format("games rev %s, %d matches", tostring(payload.rev), n)
    end
    if kind == "relay" and type(payload) == "table" then return "relay of " .. tostring(payload.a) .. "'s games" end
    return tostring(kind)
end
local function send(kind, payload, target)
    if not board.Comm then return end
    local bytes = board.Comm:Send(AREA, kind, payload, { target = target })
    if bytes then
        logSync("out", "Games", "%s%s  ·  %d bytes", describe(kind, payload), target and ("  ·  to " .. target) or "", bytes)
    end
end

-- Stores `sheet` as `author`'s when it is newer than the one held. True when it was.
function G.Import(author, sheet)
    local sheets = G.Sheets()
    if not sheets or not member(author) then return end
    if author == me() and sheets[author] and sheets[author].rev > 0 then return end
    local held = sheets[author]
    if held and held.rev >= (tonumber(type(sheet) == "table" and sheet.rev) or 0) then return end
    local fresh = G.Clean(author, sheet)
    if not fresh then return end
    sheets[author] = fresh
    review()
    if tally() then publish(mySheet()) end
    return true
end

-- Drops the player's entries for matches that ended more than KEEP_DAYS ago or are gone.
local function prune(sheet)
    local t, sheets = now(), G.Sheets() or {}
    local ids = {}
    for id, e in pairs(sheet.m) do
        local o = build(id, sheets)
        local over = (not o and t - (e.at or e.ts) > G.INVITE_FOR)
            or (o and ENDED[o.st] and t - (o.at or 0) > G.KEEP_DAYS * DAY and t - e.ts > G.INVITE_FOR)
        if over then sheet.m[id] = nil else ids[#ids + 1] = { id, e.at or e.ts } end
    end
    -- Too many: the oldest go.
    table.sort(ids, function(x, y) return x[2] > y[2] end)
    for i = G.KEEP + 1, #ids do sheet.m[ids[i][1]] = nil end
end
-- Puts out the player's sheet after a change: changes close together go out as one sheet.
local sending
function publish(sheet)
    tally()
    prune(sheet)
    sheet.rev = math.max(math.floor(now()), (sheet.rev or 0) + 1)
    review()
    changed()
    local guild = guildID()
    if sending == guild then return end
    sending = guild
    C_Timer.After(SEND_AFTER, function()
        sending = nil
        local s = guildID() == guild and own()
        if s then send("sheet", s) end
    end)
end

local function announce()
    local sheet = own()
    if sheet and sheet.rev > 0 then send("revision", sheet.rev) end
end
local scheduled = {}
local function once(kind, fn)
    local guild = guildID()
    if not guild or scheduled[kind] == guild then return end
    scheduled[kind] = guild
    C_Timer.After(0.5 + math.random(), function()
        if scheduled[kind] ~= guild then return end
        scheduled[kind] = nil
        if guildID() == guild then fn() end
    end)
end
function G.Request() once("hello", function() send("hello", false) end) end

local asker = board.Repair.Asker(50, ASK_TIMES)
local answers = board.Repair.Gather(GATHER, function(_, target)
    local sheet = own()
    if sheet and sheet.rev > 0 then send("sheet", sheet, target) end
end)
local relay = board.Repair.Relay({ area = AREA, version = VERSION, send = send,
    sheets = function() return G.Sheets() end,
    import = function(author, sheet) return G.Import(author, sheet) end,
    stored = function(author, from)
        log("Games", "Stored %s's games, passed on by %s", author, from)
        changed()
    end,
    reissue = function(rev)
        local sheet = own()
        if not sheet then return end
        sheet.rev = math.max(math.floor(now()), rev + 1)
        send("sheet", sheet)
    end })

local function receive(kind, payload, sender, info)
    local author = board.Owner(sender)
    logSync("in", "Games", "%s from %s  ·  %d bytes", describe(kind, payload), tostring(sender), info and info.bytes or 0)
    local sheets = G.Sheets()
    if not sheets then return end
    if relay:Heard(kind, payload, sender) then return end
    if kind == "hello" then
        once("revision", announce)
        relay:Hello()
    elseif kind == "revision" and type(payload) == "number" and payload > (sheets[author] and sheets[author].rev or 0)
        and asker:Want(author, "games", payload) then
        once("get:" .. author, function()
            if not sheets[author] or sheets[author].rev < payload then send("get", author, author) end
        end)
    elseif kind == "get" and payload == me() then
        answers:Add(sender)
    elseif kind == "sheet" then
        if G.Import(author, payload) then
            log("Games", "Stored %s's games", author)
            changed()
        end
    end
end
if board.Comm then
    board.Comm:Register(AREA, { label = "Games", priority = "NORMAL", maxBytes = 48000, version = VERSION, handle = receive })
end

----------------------------------------------------------------------
-- What the player does
----------------------------------------------------------------------
-- The player's entry for match `o`, made from what the challenge says when they have none yet.
local function entryFor(o)
    local sheet = mySheet()
    if not sheet then return end
    local e = sheet.m[o.id]
    if not e then
        e = { g = o.g, a = o.a, b = o.b, by = o.by, seed = o.seed, ts = o.ts, at = now(), mv = {} }
        sheet.m[o.id] = e
    end
    e.at = now()
    return sheet, e
end

-- Challenges guildmate `who`, online or not, to game `key`. The side that moves first is drawn by
-- lot. Returns the match, or nil and why not.
function G.Challenge(key, who)
    local def, sheet = defs[key], mySheet()
    if not sheet then return nil, "Join a guild to play." end
    if not def or def.players ~= 2 then return nil, "That game is not for two." end
    if not member(who) or who == me() then return nil, "Pick a guildmate to play." end
    local t = now()
    local id = string.format("%x%04x", t, math.random(0, 0xffff))
    local first = math.random(2) == 1
    sheet.m[id] = { g = key, a = first and me() or who, b = first and who or me(), by = me(),
        seed = math.random(1, 2147483646), ts = t, at = t, mv = {} }
    log("Games", "Challenged %s to %s (%s)", who, key, id)
    publish(sheet)
    return G.Get(id)
end
-- Answers a challenge.
function G.Accept(id)
    local o = G.Get(id)
    if not (o and o.st == "invited" and o.by ~= me()) then return false end
    local sheet, e = entryFor(o)
    e.acc = now()
    told("c|" .. id)
    publish(sheet)
    return true
end
function G.Decline(id)
    local o = G.Get(id)
    if not (o and o.st == "invited" and o.by ~= me()) then return false end
    local sheet, e = entryFor(o)
    e.dec = now()
    told("c|" .. id)
    publish(sheet)
    return true
end
-- Takes back a challenge not yet answered.
function G.Cancel(id)
    local o = G.Get(id)
    if not (o and o.st == "invited" and o.by == me()) then return false end
    local sheet, e = entryFor(o)
    e.cnl = now()
    publish(sheet)
    return true
end
-- Makes the player's move, when the game allows it.
function G.Move(id, move)
    local o = G.Get(id)
    local side = o and G.Side(o)
    if not (side and o.st == "live" and plain(move) and #o.m < G.MAX_MOVES) then return false end
    local def = defs[o.g]
    -- Tried on a state of its own: the kept replay takes it from the sheet.
    local trial = def.new(o.seed)
    for _, m in ipairs(o.m) do def.play(trial, m, def.turn(trial)) end
    if def.turn(trial) ~= side or not def.play(trial, move, side) then return false end
    local sheet, e = entryFor(o)
    e.mv[#o.m + 1] = move
    if def.over(trial) then told("o|" .. id) end
    publish(sheet)
    return true
end
function G.Resign(id)
    local o = G.Get(id)
    if not (o and o.st == "live" and G.Side(o)) then return false end
    local sheet, e = entryFor(o)
    e.rs = now()
    told("o|" .. id)
    publish(sheet)
    return true
end
-- The same game against the same guildmate again.
function G.Rematch(id)
    local o = G.Get(id)
    if not (o and G.Ended(o)) then return nil end
    return G.Challenge(o.g, G.Opponent(o))
end

-- A game for one ends with `score`: kept when it is the best yet. True when it is.
function G.Score(key, score)
    local data, def = G.Data(), defs[key]
    if not (data and def and type(score) == "number") then return false end
    local best = data.best[key]
    if best and best >= score then return false end
    data.best[key] = score
    changed()
    return true
end
function G.Best(key)
    local data = G.Data()
    return data and data.best[key] or nil
end

-- The leaderboard of game `key`: everyone's record in it, on the roster (or all, before the roster is
-- known), who has played it. Each is { key, w, l, d }; in no order.
function G.Records(key)
    local roster = board.Crafting and board.Crafting.ProfDirectory and board.Crafting.ProfDirectory.Roster() or {}
    local known = next(roster) ~= nil
    local out = {}
    for author, sheet in pairs(G.Sheets() or {}) do
        local r = sheet.rec and sheet.rec[key]
        if r and r[1] + r[2] + r[3] > 0 and (not known or roster[author] or author == me()) then
            out[#out + 1] = { key = author, w = r[1], l = r[2], d = r[3] }
        end
    end
    return out
end
-- The player's own record in game `key`: wins, losses, draws.
function G.Record(key)
    local sheet = own()
    local r = sheet and sheet.rec and sheet.rec[key]
    if r then return r[1], r[2], r[3] end
    return 0, 0, 0
end

-- The guildmates who play, online or not: those whose sheet is held, or heard this hour, and on the
-- roster. Online ones first. Each is { key, online }.
function G.Players()
    local out, seen = {}, {}
    local roster = board.Crafting and board.Crafting.ProfDirectory and board.Crafting.ProfDirectory.Roster() or {}
    local function add(key)
        local w = roster[key]
        if key ~= me() and w and not seen[key] then
            seen[key] = true
            out[#out + 1] = { key = key, online = w.online == true }
        end
    end
    for key in pairs(G.Sheets() or {}) do add(key) end
    if board.Comm then for _, key in ipairs(board.Comm:Members(AREA, 3600)) do add(key) end end
    table.sort(out, function(x, y)
        if x.online ~= y.online then return x.online end
        return x.key < y.key
    end)
    return out
end
-- Whether guildmate `key` is online, as the roster says.
function G.Online(key)
    local roster = board.Crafting and board.Crafting.ProfDirectory and board.Crafting.ProfDirectory.Roster() or {}
    local w = roster[key]
    return w ~= nil and w.online == true
end

----------------------------------------------------------------------
-- Login, and the repair loop
----------------------------------------------------------------------
-- Every member puts out a sheet, so the guild knows who plays.
function G.Update()
    local sheet = mySheet()
    if not sheet then return end
    if sheet.rev == 0 or tally() then publish(sheet) else review(); changed() end
end
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_GUILD_UPDATE")
events:SetScript("OnEvent", function()
    G.Update()
    G.Request()
end)
-- While a match goes on, the player's revision is said now and then, so a lost sheet is fetched.
C_Timer.NewTicker(60, function()
    local sheet = own()
    if not sheet then return end
    for id in pairs(sheet.m) do
        local o = G.Get(id)
        if o and not ENDED[o.st] then return announce() end
    end
end)
