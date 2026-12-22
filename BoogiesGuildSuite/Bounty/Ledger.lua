local _, board = ...
local noop = function() end
local log, logSync = board.Log or noop, board.LogSync or noop
----------------------------------------------------------------------
-- Boogie's Guild Suite - the guild's ledger
--
-- What each member did on the Bounty Board, kept by that member and shared with the guild:
--
--   claims   bounties they fulfilled by a kill in world PvP, newest first, MAX_CLAIMS at most:
--            { t = target, p = poster, pt = when it was posted, c = the poster's reward in copper,
--              at, z = zone, cl = class, r = reason, m = mode, ra = race token, sx = sex (Bounty.lua's
--              Faces), bk = { { n = backer, c = copper } }: the gold guildmates added, MAX_BACKERS }
--   backs    gold they added to guildmates' open bounties: { k = bounty key, c = copper, at }; c = 0
--            once taken back, kept so the killer can tell they did before the kill
--   paid     their part of a fulfilled bounty, paid: { k = bounty key, n = the killer, at }
--   got      a payer's part of a bounty they fulfilled, received: { k = bounty key, n = payer, at }
--   seen     where they last saw the target of an open bounty, one per bounty, newest first:
--            { k = bounty key, m = map, x, y = thousandths of the map, z = zone, at }
--   tot      every claim they ever made: { n = count, c = copper }
--   pvp      world PvP: { k = kills, d = deaths, w = week, wk, wd = this week's, s = best streak }
--   shame    players of their own faction they put to shame: { n = name, r = reason, at, cl = class }
--   kudos    and the ones they give kudos to, the same way
--
-- One sheet per author, merged by the author's revision as the bounty sheets are (Sync.lua), on
-- the same repair loop: everyone says which revision they hold every ANNOUNCE seconds, a member
-- who is behind asks the author, and the author answers. Only the author answers, so a copy that
-- does not know a field never passes on a sheet without it. A guildmate who is offline has theirs
-- passed on by whoever holds it (Repair.Relay), only between copies that read this version or newer.
--
-- Who owes whom for a fulfilled bounty: its poster their reward, and each backer their part, to the
-- killer. The payer says they paid; the killer says it came. Nobody writes in another's sheet. A
-- backer owes no more than their own sheet held before the kill: the killer's copy may have been
-- behind.
----------------------------------------------------------------------
local AREA = "ledger"
local ANNOUNCE, ASK_TIMES, GATHER, QUIET = 90, 5, 3, 20
-- Version 2 passes on the sheets of guildmates who are away (Repair.Relay); 3 adds backs, paid, got,
-- seen and a claim's backers, so a version 2 copy may not pass on a sheet of 3.
local VERSION = 3
local MAX_CLAIMS, MAX_NOTES = 40, 30
local MAX_BACKERS, MAX_BACKS, MAX_PAID, MAX_GOT, MAX_SEEN = 10, 20, 40, 60, 20
local MAX_BACK = 1000 * 10000               -- a backer's part: 1000 gold at most
local KEEP_BACKS = 8 * 24 * 60 * 60         -- a bounty lives 7 days; its backs a day longer
local REMIND_FOR = 14 * 24 * 60 * 60        -- payments are asked after for two weeks
local WEEK, EPOCH = 7 * 24 * 60 * 60, 4 * 24 * 60 * 60   -- weeks start on Monday 00:00 UTC
local KINDS = { shame = true, kudos = true }

local Ledger = { AREA = AREA, MAX_CLAIMS = MAX_CLAIMS, MAX_NOTES = MAX_NOTES, KINDS = KINDS, MAX_BACK = MAX_BACK,
    MAX_BACKERS = MAX_BACKERS, MAX_BACKS = MAX_BACKS, VERSION = VERSION, REMIND_FOR = REMIND_FOR }
board.Ledger = Ledger
local clean = board.Clean

-- A player's name as the board compares it: lower case, a space between name and surname.
function board.Norm(name)
    if type(name) ~= "string" then return "" end
    return (name:gsub("-", " "):gsub("%s+", " "):match("^%s*(.-)%s*$"):lower())
end
function board.Week(t) return math.floor(((t or GetServerTime()) - EPOCH) / WEEK) end
function board.WeekStart(week) return EPOCH + week * WEEK end

----------------------------------------------------------------------
-- What is held
----------------------------------------------------------------------
-- The guild's sheets, by author, or nil outside a guild.
function Ledger.Sheets()
    local id = board.GuildID()
    if not id then return end
    BoogiesGuildSuiteBounties = BoogiesGuildSuiteBounties or {}
    local data = BoogiesGuildSuiteBounties[id]
    if not data then data = {}; BoogiesGuildSuiteBounties[id] = data end
    data.ledger = data.ledger or {}
    return data.ledger
end

local listeners = {}
-- fn(author) after a sheet changed: author is nil when several did.
function Ledger.Listen(fn) listeners[#listeners + 1] = fn end
local function changed(author)
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, author)
        if not ok and board.LogError then board.LogError("Ledger", "A listener failed", err) end
    end
end

local function whole(v, max)
    if type(v) == "number" and v >= 0 and v <= (max or 1e15) and v == math.floor(v) then return v end
end
local function text(v, size)
    local s = clean(v, size)
    if s ~= "" then return s end
end
local function claimOf(c, now)
    if type(c) ~= "table" then return end
    local at, pt = whole(c.at), whole(c.pt)
    local t, p = text(c.t, 72), text(c.p, 72)
    if not (at and pt and t and p) or at > now + 86400 then return end
    local bk
    if type(c.bk) == "table" then
        for _, b in ipairs(c.bk) do
            local n, copper = type(b) == "table" and text(b.n, 72), type(b) == "table" and whole(b.c, MAX_BACK)
            if n and copper and copper > 0 then
                bk = bk or {}
                bk[#bk + 1] = { n = n, c = copper }
                if #bk >= MAX_BACKERS then break end
            end
        end
    end
    return { t = t, p = p, pt = pt, at = at, c = whole(c.c, 999999999999) or 0, z = text(c.z, 48),
        cl = text(c.cl, 40), r = text(c.r, 180), m = board.modes[c.m] and c.m or nil,
        ra = board.RaceToken(c.ra), sx = board.SexToken(c.sx), bk = bk }
end
local function backOf(b, now)
    if type(b) ~= "table" then return end
    local k, c, at = text(b.k, 160), whole(b.c, MAX_BACK), whole(b.at)
    if not (k and c and at) or at > now + 86400 then return end
    return { k = k, c = c, at = at }
end
local function paidOf(v, now)
    if type(v) ~= "table" then return end
    local k, n, at = text(v.k, 160), text(v.n, 72), whole(v.at)
    if not (k and n and at) or at > now + 86400 then return end
    return { k = k, n = n, at = at }
end
local function seenOf(v, now)
    if type(v) ~= "table" then return end
    local k, m, x, y, at = text(v.k, 160), whole(v.m, 1e7), whole(v.x, 1000), whole(v.y, 1000), whole(v.at)
    if not (k and at) or at > now + 86400 then return end
    if not (m and x and y) then m, x, y = nil, nil, nil end
    return { k = k, m = m, x = x, y = y, z = text(v.z, 48), at = at }
end
local function noteOf(n, now)
    if type(n) ~= "table" then return end
    local at, name, reason = whole(n.at), text(n.n, 72), text(n.r, 180)
    if not (at and name and reason) or at > now + 86400 then return end
    return { n = name, r = reason, at = at, cl = text(n.cl, 40), ra = board.RaceToken(n.ra), sx = board.SexToken(n.sx) }
end
local function list(src, max, of, now)
    local out = {}
    if type(src) ~= "table" then return out end
    for _, v in ipairs(src) do
        local item = of(v, now)
        if item then out[#out + 1] = item end
        if #out >= max then break end
    end
    return out
end

-- A sheet as it may be stored: every field checked, anything unknown dropped. nil when it cannot be.
function Ledger.Clean(sheet, now)
    now = now or GetServerTime()
    if type(sheet) ~= "table" then return end
    local rev = whole(sheet.rev)
    if not rev or rev == 0 or rev > now + 86400 then return end
    local out = { rev = rev, claims = list(sheet.claims, MAX_CLAIMS, claimOf, now) }
    local tot = type(sheet.tot) == "table" and sheet.tot or {}
    out.tot = { n = whole(tot.n) or #out.claims, c = whole(tot.c) or 0 }
    local p = type(sheet.pvp) == "table" and sheet.pvp or {}
    out.pvp = { k = whole(p.k) or 0, d = whole(p.d) or 0, w = whole(p.w) or 0, wk = whole(p.wk) or 0,
        wd = whole(p.wd) or 0, s = whole(p.s) or 0 }
    for kind in pairs(KINDS) do out[kind] = list(sheet[kind], MAX_NOTES, noteOf, now) end
    out.backs = list(sheet.backs, MAX_BACKS, backOf, now)
    out.paid = list(sheet.paid, MAX_PAID, paidOf, now)
    out.got = list(sheet.got, MAX_GOT, paidOf, now)
    out.seen = list(sheet.seen, MAX_SEEN, seenOf, now)
    return out
end

-- Stores `author`'s sheet when it is newer than the one held. True when it did.
function Ledger.Import(author, sheet)
    local data = Ledger.Sheets()
    if not data or type(author) ~= "string" or author == "" then return end
    local held = data[author]
    if type(sheet) ~= "table" or (held and held.rev >= (tonumber(sheet.rev) or 0)) then return end
    local fresh = Ledger.Clean(sheet)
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
    if kind == "get" then return "get ledger of " .. tostring(payload) end
    if kind == "digest" and type(payload) == "table" then
        local n = 0
        for _ in pairs(type(payload.r) == "table" and payload.r or {}) do n = n + 1 end
        return "digest of " .. n .. " ledgers"
    end
    if kind == "fetch" and type(payload) == "table" then return "fetch " .. #payload .. " ledgers" end
    if kind == "relay" and type(payload) == "table" then return "relay of " .. tostring(payload.a) .. "'s ledger" end
    if kind == "sheet" and type(payload) == "table" then
        return string.format("ledger rev %s, %d claims", tostring(payload.rev), type(payload.claims) == "table" and #payload.claims or 0)
    end
    return tostring(kind)
end
local function send(kind, payload, target)
    if not board.Comm then return end
    local bytes = board.Comm:Send(AREA, kind, payload, { target = target })
    if bytes then
        logSync("out", "Ledger", "%s%s  ·  %d bytes", describe(kind, payload), target and ("  ·  to " .. target) or "", bytes)
    end
end
local function own()
    local data = Ledger.Sheets()
    return data and data[board.Owner()]
end
local function announce()
    local sheet = own()
    if sheet then send("revision", sheet.rev) end
end
local scheduled = {}
local function once(kind, fn)
    local guild = board.GuildID()
    if not guild or scheduled[kind] == guild then return end
    scheduled[kind] = guild
    C_Timer.After(0.5 + math.random(), function()
        if scheduled[kind] ~= guild then return end
        scheduled[kind] = nil
        if board.GuildID() == guild then fn() end
    end)
end
function Ledger.Request() once("hello", function() send("hello", false) end) end

local asker = board.Repair.Asker(50, ASK_TIMES)
local answers = board.Repair.Gather(GATHER, function(_, target)
    local sheet = own()
    if sheet then send("sheet", sheet, target) end
end)
local relay = board.Repair.Relay({ area = AREA, version = VERSION, send = send,
    sheets = function() return Ledger.Sheets() end,
    import = function(author, sheet) return Ledger.Import(author, sheet) end,
    stored = function(author, from)
        log("Ledger", "Stored %s's ledger, passed on by %s", author, from)
        changed(author)
    end,
    reissue = function(rev)
        local sheet = own()
        if not sheet then return end
        sheet.rev = math.max(math.floor(GetServerTime()), rev + 1)
        log("Ledger", "Own ledger put out again above revision %d heard of it", rev)
        send("sheet", sheet)
    end })
local function receive(kind, payload, sender, info)
    local author = board.Owner(sender)
    logSync("in", "Ledger", "%s from %s  ·  %d bytes", describe(kind, payload), sender, info.bytes)
    local data = Ledger.Sheets()
    if not data then return end
    if relay:Heard(kind, payload, sender) then return end
    if kind == "hello" then
        once("revision", announce)
        relay:Hello()
    elseif kind == "revision" and type(payload) == "number" and payload > (data[author] and data[author].rev or 0)
        and asker:Want(author, "ledger", payload) then
        once("get:" .. author, function()
            if not data[author] or data[author].rev < payload then send("get", author, author) end
        end)
    elseif kind == "get" and payload == board.Owner() then
        answers:Add(sender)
    elseif kind == "sheet" then
        if Ledger.Import(author, payload) then
            log("Ledger", "Stored %s's ledger", author)
            changed(author)
        else
            log("Ledger", "Ignored %s's ledger: older than the one held, or invalid", author)
        end
    end
end
if board.Comm then
    board.Comm:Register(AREA, { label = "Ledger", priority = "NORMAL", maxBytes = 32000, version = VERSION, handle = receive })
end

----------------------------------------------------------------------
-- The player's own sheet
----------------------------------------------------------------------
local quietAt
-- Changes the player's own sheet with fn(sheet) and sends it: now, or with `quiet` within QUIET
-- seconds, so that a fight's kills go out as one.
function Ledger.Change(fn, quiet)
    local data = Ledger.Sheets()
    if not data then return end
    local key = board.Owner()
    local sheet = data[key] or Ledger.Clean({ rev = 1 })
    -- A sheet kept by an older copy has none of the lists added since.
    for _, field in ipairs({ "backs", "paid", "got", "seen" }) do sheet[field] = sheet[field] or {} end
    fn(sheet)
    sheet.rev = math.max(GetServerTime(), sheet.rev + 1)
    data[key] = sheet
    changed(key)
    if not quiet then
        quietAt = nil
        send("sheet", sheet)
    elseif not quietAt then
        quietAt = sheet.rev
        C_Timer.After(QUIET, function()
            quietAt = nil
            local now = own()
            if now then send("sheet", now) end
        end)
    end
    return sheet
end

-- What a claim earned its killer: the poster's reward and every backer's part.
function Ledger.ClaimTotal(c)
    local copper = c.c or 0
    for _, b in ipairs(c.bk or {}) do copper = copper + b.c end
    return copper
end

-- Bounties fulfilled by the player's kill, newest first.
function Ledger.AddClaims(claims)
    if #claims == 0 then return end
    Ledger.Change(function(sheet)
        for _, c in ipairs(claims) do
            table.insert(sheet.claims, 1, c)
            sheet.tot.n, sheet.tot.c = sheet.tot.n + 1, sheet.tot.c + Ledger.ClaimTotal(c)
        end
        while #sheet.claims > MAX_CLAIMS do table.remove(sheet.claims) end
    end)
end

local function roll(p, now)
    local week = board.Week(now)
    if p.w ~= week then p.w, p.wk, p.wd = week, 0, 0 end
end
-- A world PvP kill or death of the player's ("kill" or "death"), and the best streak so far.
function Ledger.NotePvP(kind, best)
    Ledger.Change(function(sheet)
        local p = sheet.pvp
        roll(p, GetServerTime())
        if kind == "kill" then p.k, p.wk = p.k + 1, p.wk + 1 else p.d, p.wd = p.d + 1, p.wd + 1 end
        p.s = math.max(p.s, best or 0)
    end, true)
end

-- Puts `name` on the player's shame or kudos list. Returns an error to show, or nil.
function Ledger.AddNote(kind, name, reason, class)
    if not KINDS[kind] then return "Choose shame or kudos." end
    name, reason = clean(name, 72), clean(reason, 180)
    if name == "" then return "Enter a player's name." end
    if reason == "" then return "Give a reason." end
    if board.Norm(name) == board.Norm(board.Owner()) then return "That is you." end
    if not Ledger.Sheets() then return "Join a guild to keep these lists." end
    local sheet = own()
    for _, n in ipairs(sheet and sheet[kind] or {}) do
        if board.Norm(n.n) == board.Norm(name) then return name .. " is on your list already." end
    end
    if sheet and #sheet[kind] >= MAX_NOTES then return "Remove one of yours before adding another." end
    Ledger.Change(function(s)
        local race, sex = board.Faces.Get(name)
        table.insert(s[kind], 1, { n = name, r = reason, at = GetServerTime(), cl = text(class, 40), ra = race, sx = race and sex or nil })
    end)
    log("Ledger", "Added %s to the %s list", name, kind)
end
function Ledger.RemoveNote(kind, note)
    local sheet = own()
    if not (sheet and KINDS[kind]) then return end
    for i, n in ipairs(sheet[kind]) do
        if n == note then
            Ledger.Change(function(s) table.remove(s[kind], i) end)
            log("Ledger", "Removed %s from the %s list", note.n, kind)
            return true
        end
    end
end

----------------------------------------------------------------------
-- Reading it
----------------------------------------------------------------------
-- Every claim held, as { author, claim }, newest first.
function Ledger.Claims()
    local out = {}
    for author, sheet in pairs(Ledger.Sheets() or {}) do
        for _, c in ipairs(sheet.claims) do out[#out + 1] = { author = author, claim = c } end
    end
    table.sort(out, function(a, b)
        if a.claim.at ~= b.claim.at then return a.claim.at > b.claim.at end
        return a.author < b.author
    end)
    return out
end
-- The key of a bounty: who posted it, when, and on whom.
function Ledger.BountyKey(poster, posted, target)
    return board.Norm(poster) .. "~" .. tostring(posted) .. "~" .. board.Norm(target)
end
-- Claims by the key of the bounty they fulfilled.
function Ledger.Claimed()
    local out = {}
    for _, item in ipairs(Ledger.Claims()) do
        local c = item.claim
        local key = Ledger.BountyKey(c.p, c.pt, c.t)
        if not out[key] or out[key].claim.at > c.at then out[key] = item end
    end
    return out
end
-- Every shame or kudos note, as { author, note }, newest first.
function Ledger.Notes(kind)
    local out = {}
    for author, sheet in pairs(Ledger.Sheets() or {}) do
        for _, n in ipairs(sheet[kind] or {}) do out[#out + 1] = { author = author, note = n } end
    end
    table.sort(out, function(a, b)
        if a.note.at ~= b.note.at then return a.note.at > b.note.at end
        return a.author < b.author
    end)
    return out
end
----------------------------------------------------------------------
-- Pots: gold guildmates add to a bounty
----------------------------------------------------------------------
-- Every backer's part of the bounty `key`, biggest first: { { n = backer, c = copper, at } }.
function Ledger.Pot(key)
    local out = {}
    for author, sheet in pairs(Ledger.Sheets() or {}) do
        for _, b in ipairs(sheet.backs or {}) do
            if b.k == key and b.c > 0 then out[#out + 1] = { n = author, c = b.c, at = b.at } end
        end
    end
    table.sort(out, function(a, b)
        if a.c ~= b.c then return a.c > b.c end
        return a.n < b.n
    end)
    return out
end
-- The player's part of the bounty `key`, in copper, or nil.
function Ledger.MyBack(key)
    for _, b in ipairs((own() or {}).backs or {}) do
        if b.k == key and b.c > 0 then return b.c end
    end
end
-- The keys of the open bounties on the board, or nil when the board has not loaded.
local function openKeys()
    if not (board.Hunt and board.Hunt.Bounties and board.Records and board.Records()) then return end
    local out = {}
    for _, b in ipairs(board.Hunt.Bounties()) do
        if not b.claim then out[b.key] = true end
    end
    return out
end
-- A back that no longer counts: taken back, too old, on a bounty past its lifetime, or fulfilled.
local function spent(b, now, claimed)
    local posted = tonumber(b.k:match("~(%d+)~"))
    return b.c == 0 or now - b.at > KEEP_BACKS or (posted and now - posted > (board.LIFETIME or WEEK))
        or claimed[b.k] ~= nil
end
-- Whether a back still holds a place: not spent, and on an open bounty when the board says which.
local function live(b, now, claimed, open)
    return not spent(b, now, claimed) and (not open or open[b.k] == true)
end
-- Makes room for one more back: drops those past keeping first, then those that hold no place.
local function makeRoom(sheet, now, claimed, open)
    for i = #sheet.backs, 1, -1 do
        local b = sheet.backs[i]
        if now - b.at > KEEP_BACKS then table.remove(sheet.backs, i) end
    end
    for i = #sheet.backs, 1, -1 do
        if #sheet.backs < MAX_BACKS then return end
        if not live(sheet.backs[i], now, claimed, open) then table.remove(sheet.backs, i) end
    end
end
-- Adds `copper` to the player's part of the bounty `key`. An error message when it cannot.
function Ledger.Back(key, copper)
    if type(key) ~= "string" or key == "" then return "Choose a bounty." end
    if type(copper) ~= "number" or copper < 1 or copper ~= math.floor(copper) then return "Enter at least one gold." end
    if not Ledger.Sheets() then return "Join a guild to add to bounties." end
    local claimed, open, now = Ledger.Claimed(), openKeys(), GetServerTime()
    if claimed[key] or (open and not open[key]) then return "That bounty is no longer open." end
    local mine = Ledger.MyBack(key) or 0
    if mine + copper > MAX_BACK then return "A part is 1000 gold at most." end
    if mine == 0 then
        local held = 0
        for _, b in ipairs((own() or {}).backs or {}) do
            if live(b, now, claimed, open) then held = held + 1 end
        end
        if held >= MAX_BACKS then return "Take back a part of yours before adding another." end
    end
    Ledger.Change(function(s)
        for _, b in ipairs(s.backs) do
            if b.k == key then
                b.c, b.at = b.c + copper, now
                return
            end
        end
        makeRoom(s, now, claimed, open)
        table.insert(s.backs, 1, { k = key, c = copper, at = now })
    end)
    log("Ledger", "Added %d copper to the bounty %s", copper, key)
end
-- Takes the player's part of the bounty `key` back. True when there was one. The back stays, at
-- 0, so that a killer whose copy was behind cannot bill it.
function Ledger.Unback(key)
    for _, b in ipairs((own() or {}).backs or {}) do
        if b.k == key and b.c > 0 then
            Ledger.Change(function(s)
                for _, mine in ipairs(s.backs) do
                    if mine.k == key then mine.c, mine.at = 0, GetServerTime() end
                end
            end)
            log("Ledger", "Took back the part of the bounty %s", key)
            return true
        end
    end
end

----------------------------------------------------------------------
-- Who owes whom
----------------------------------------------------------------------
local function marked(author, field, key, name)
    local sheet = (Ledger.Sheets() or {})[author]
    for _, v in ipairs(sheet and sheet[field] or {}) do
        if v.k == key and board.Norm(v.n) == board.Norm(name) then return v.at end
    end
end
-- A backer's part of the bounty `key` as the claim billed it, but no more than their own sheet held
-- before the kill at `at`: the killer's copy of the pot may have been behind.
local function partOf(backer, key, billed, at)
    local sheet = (Ledger.Sheets() or {})[backer]
    for _, b in ipairs(sheet and sheet.backs or {}) do
        if b.k == key and b.at <= at then return math.min(billed, b.c) end
    end
    return billed
end
-- What a fulfilled bounty owes: one line per payer, the poster first (none when the poster fulfilled
-- it themselves). { key, killer, payer, copper, target, at, paid = when the payer said so, got = when
-- the killer did, old = the claim is older than REMIND_FOR }. `item` is { author = killer, claim } as
-- Ledger.Claimed gives it.
function Ledger.Payments(item)
    local c, out = item.claim, {}
    local key = Ledger.BountyKey(c.p, c.pt, c.t)
    local old = GetServerTime() - c.at > REMIND_FOR
    local function add(payer, copper)
        if copper <= 0 or board.Norm(payer) == board.Norm(item.author) then return end
        out[#out + 1] = { key = key, killer = item.author, payer = payer, copper = copper, target = c.t, at = c.at,
            paid = marked(payer, "paid", key, item.author), got = marked(item.author, "got", key, payer), old = old }
    end
    add(c.p, c.c or 0)
    for _, b in ipairs(c.bk or {}) do add(b.n, partOf(b.n, key, b.c, c.at)) end
    return out
end
-- Every payment of every fulfilled bounty, newest first; `who` keeps those the player pays ("owe")
-- or is paid ("owed"); `recent` only those of the last REMIND_FOR seconds.
function Ledger.Debts(who, recent)
    local out, me = {}, board.Owner()
    local items, since = {}, recent and GetServerTime() - REMIND_FOR or nil
    for _, item in pairs(Ledger.Claimed()) do
        if not since or item.claim.at >= since then items[#items + 1] = item end
    end
    table.sort(items, function(a, b) return a.claim.at > b.claim.at end)
    for _, item in ipairs(items) do
        for _, pay in ipairs(Ledger.Payments(item)) do
            if not who or (who == "owe" and pay.payer == me) or (who == "owed" and pay.killer == me) then
                out[#out + 1] = pay
            end
        end
    end
    return out
end
local function mark(field, key, name, max)
    if marked(board.Owner(), field, key, name) then return end
    Ledger.Change(function(s)
        table.insert(s[field], 1, { k = key, n = name, at = GetServerTime() })
        while #s[field] > max do table.remove(s[field]) end
    end)
    return true
end
-- The player paid their part of the bounty `key` to `killer`.
function Ledger.MarkPaid(key, killer)
    if mark("paid", key, killer, MAX_PAID) then log("Ledger", "Paid %s for the bounty %s", killer, key) end
end
-- `payer`'s part of the bounty `key`, which the player fulfilled, came.
function Ledger.MarkGot(key, payer)
    if mark("got", key, payer, MAX_GOT) then log("Ledger", "Got %s's part of the bounty %s", payer, key) end
end

----------------------------------------------------------------------
-- Where the target of a bounty was seen
----------------------------------------------------------------------
-- The player saw the target of the bounty `key` here: m map, x and y in thousandths, z zone.
function Ledger.Saw(key, m, x, y, z)
    Ledger.Change(function(s)
        for i = #s.seen, 1, -1 do
            if s.seen[i].k == key then table.remove(s.seen, i) end
        end
        table.insert(s.seen, 1, { k = key, m = m, x = x, y = y, z = z, at = GetServerTime() })
        while #s.seen > MAX_SEEN do table.remove(s.seen) end
    end, true)
end
-- The latest sighting of the target of the bounty `key`: { by, m, x, y, z, at }, or nil.
function Ledger.LastSeen(key)
    local best
    for author, sheet in pairs(Ledger.Sheets() or {}) do
        for _, v in ipairs(sheet.seen or {}) do
            if v.k == key and (not best or v.at > best.at) then
                best = { by = author, m = v.m, x = v.x, y = v.y, z = v.z, at = v.at }
            end
        end
    end
    return best
end

-- The notes on one player, of both kinds.
function Ledger.NotesOn(name)
    local key, out = board.Norm(name), {}
    for kind in pairs(KINDS) do
        for _, item in ipairs(Ledger.Notes(kind)) do
            if board.Norm(item.note.n) == key then
                item.kind = kind
                out[#out + 1] = item
            end
        end
    end
    return out
end

-- Days since each guildmate was last online, by name (0 for those online now), from the guild
-- roster; nil when the roster has not loaded.
local AWAY_FOR = 60
Ledger.AWAY_FOR = AWAY_FOR
-- A roster that does not name the player has not loaded (or not all of it): nil then, and no one is
-- left off for it.
local function secret(...)
    local c = board.Crafting and board.Crafting.Compat
    return c and c.IsSecret and c.IsSecret(...) or false
end
function Ledger.Roster()
    if not (GetNumGuildMembers and GetGuildRosterInfo) then return end
    local n = GetNumGuildMembers() or 0
    if type(n) ~= "number" or secret(n) or n == 0 then return end
    local out, me, loaded = {}, board.Owner(), false
    for i = 1, n do
        local full, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
        if type(full) == "string" and not secret(full, online) then
            local days = 0
            if not online and GetGuildRosterLastOnline then
                local y, m, d = GetGuildRosterLastOnline(i)
                if not secret(y, m, d) then
                    days = (tonumber(y) or 0) * 365 + (tonumber(m) or 0) * 30 + (tonumber(d) or 0)
                end
            end
            local name = board.Owner(full)
            out[name] = days
            if name == me then loaded = true end
        end
    end
    return loaded and out or nil
end

-- The leaderboard: one row per member with a sheet, best first. `week` counts this week only.
-- A member no longer in the guild, or not online for AWAY_FOR days, is left off.
--   { name, claims, copper, kills, deaths, best, rank }
function Ledger.Standings(week)
    local now = GetServerTime()
    local current = board.Week(now)
    local since = board.WeekStart(current)
    local rows, roster, me = {}, Ledger.Roster(), board.Owner()
    for author, sheet in pairs(Ledger.Sheets() or {}) do
        local away = roster and roster[author]
        local gone = roster and author ~= me and (away == nil or away >= AWAY_FOR)
        local row = { name = author, best = sheet.pvp.s }
        if gone then
            row = nil
        elseif week then
            row.claims, row.copper = 0, 0
            for _, c in ipairs(sheet.claims) do
                if c.at >= since then row.claims, row.copper = row.claims + 1, row.copper + Ledger.ClaimTotal(c) end
            end
            local thisWeek = sheet.pvp.w == current
            row.kills, row.deaths = thisWeek and sheet.pvp.wk or 0, thisWeek and sheet.pvp.wd or 0
        else
            row.claims, row.copper = sheet.tot.n, sheet.tot.c
            row.kills, row.deaths = sheet.pvp.k, sheet.pvp.d
        end
        if row and (row.claims > 0 or row.kills > 0 or row.deaths > 0 or not week) then rows[#rows + 1] = row end
    end
    table.sort(rows, function(a, b)
        if a.claims ~= b.claims then return a.claims > b.claims end
        if a.copper ~= b.copper then return a.copper > b.copper end
        if a.kills ~= b.kills then return a.kills > b.kills end
        if a.deaths ~= b.deaths then return a.deaths < b.deaths end
        return a.name < b.name
    end)
    for i, row in ipairs(rows) do row.rank = i end
    return rows
end
-- Seconds until the week's standings start over.
function Ledger.ResetsIn()
    local now = GetServerTime()
    return board.WeekStart(board.Week(now) + 1) - now
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_GUILD_UPDATE")
events:SetScript("OnEvent", function()
    Ledger.Request()
    changed(nil)
end)
C_Timer.NewTicker(ANNOUNCE, announce)
