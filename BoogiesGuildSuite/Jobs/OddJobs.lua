local _, board = ...
----------------------------------------------------------------------
-- Boogie's Guild Suite - odd jobs
--
-- A member asks the guild for a hand with anything: farming mobs for materials, a dungeon run for
-- a quest or an item, an escort. A job says what kind it is, what it asks, where, how many helpers
-- it needs (up to MAX_HELPERS) and what it pays: gold for each helper, paid on trust as tips are,
-- and a reward in words ("you keep the drops"). Guildmates sign up, first come first: those past
-- the number needed wait, and move up when someone leaves or the poster takes someone off. The
-- poster marks it done, which names who helped, or withdraws it. An open job runs out after
-- OPEN_DAYS; a finished one stays listed KEEP_DAYS.
--
-- Each member keeps one sheet, as bounties and dungeon progress do, and only they write it:
--   sheet = { rev, j = { the jobs they posted }, s = { [job key] = when they signed up } }
--   job   = { id, at, k = kind, st = "open" | "done" | "closed", t = title, d = details, w = where,
--             n = helpers needed, g = copper for each helper, r = reward in words, e = when it ended,
--             x = { [member] = true } taken off, h = { members } who helped, once done }
-- A job's key is its poster and its id: "First Surname/1700000000". Its helpers are read from
-- everyone's sheets, so a member signs up while the poster is away, and the poster's copy counts
-- them when the sheet arrives.
--
--   area "jobs" (GUILD, and whispers): hello, revision, get, sheet; digest, fetch, relay (Repair.Relay)
--
-- The player is told (Notify.lua) when someone signs up for a job of theirs ("signup") and when a
-- job they helped with is marked done ("jobdone"): once each, kept in "jobsSeen".
----------------------------------------------------------------------
local J = {}
board.OddJobs = J
local noop = function() end
local log, logSync = board.Log or noop, board.LogSync or noop
local AREA, VERSION = "jobs", 1
local ASK_TIMES, GATHER = 5, 3
local DAY = 86400

J.OPEN_PER = 5                 -- open jobs one member may have
J.KEEP = 12                    -- jobs on one sheet at most
J.MAX_HELPERS = 5
J.OPEN_DAYS = 7                -- an open job runs out
J.KEEP_DAYS = 3                -- a finished job stays listed
J.SIGNS_MAX = 20               -- jobs one member is signed up for at most
J.TITLE_MAX, J.DETAILS_MAX, J.WHERE_MAX, J.REWARD_MAX = 48, 200, 40, 60
J.GOLD_MAX = 100000 * 10000    -- copper: 100,000 gold
J.NOTIFY_WITHIN = DAY          -- older news is not announced
J.AREA = AREA

-- The kinds of job, in the order the menus list them.
J.KINDS = {
    { key = "grind", label = "Grinding", icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01" },
    { key = "carry", label = "Dungeon carry", icon = "Interface\\Icons\\INV_Shield_06" },
    { key = "quest", label = "Quest help", icon = "Interface\\Icons\\INV_Misc_Note_01" },
    { key = "escort", label = "Escort", icon = "Interface\\Icons\\Ability_Mount_RidingHorse" },
    { key = "other", label = "Other", icon = "Interface\\Icons\\INV_Misc_Bag_07" },
}
local KIND = {}
for _, k in ipairs(J.KINDS) do KIND[k.key] = k end
function J.Kind(key) return KIND[key] or KIND.other end
local STATES = { open = true, done = true, closed = true }

local function me() return board.Owner() end
-- Whether `author` is the player: their key, or their name alone, as a copy of their own message
-- may come back named.
local function isMe(author)
    return author == me() or (UnitName and author == UnitName("player"))
end
local function now() return GetServerTime() end

----------------------------------------------------------------------
-- What is kept
----------------------------------------------------------------------
-- { [member] = sheet } for the guild, or nil outside one.
function J.Sheets()
    local id = board.GuildID and board.GuildID()
    if not id then return end
    BoogiesGuildSuiteBounties = BoogiesGuildSuiteBounties or {}
    local data = BoogiesGuildSuiteBounties[id]
    if not data then data = {}; BoogiesGuildSuiteBounties[id] = data end
    data.jobs = data.jobs or {}
    return data.jobs
end
-- What the player was already told: { [what] = when }.
local function seen()
    local id = board.GuildID and board.GuildID()
    local data = id and BoogiesGuildSuiteBounties and BoogiesGuildSuiteBounties[id]
    if not data then return {} end
    data.jobsSeen = data.jobsSeen or {}
    return data.jobsSeen
end

local function text(v, max)
    if type(v) ~= "string" then return "" end
    return (v:gsub("[|%c]", ""):sub(1, max):match("^%s*(.-)%s*$"))
end
J.Text = text
local function int(v, lo, hi)
    if type(v) == "number" and v == math.floor(v) and v >= lo and v <= hi then return v end
end
local function member(v) return type(v) == "string" and v ~= "" and #v <= 64 end

local function cleanJob(j, rev)
    local id, at = int(j.id, 1, rev), int(j.at, 1, rev)
    if not (id and at) or not KIND[j.k] or not STATES[j.st] then return end
    local title = text(j.t, J.TITLE_MAX)
    if title == "" then return end
    local job = { id = id, at = at, k = j.k, st = j.st, t = title, d = text(j.d, J.DETAILS_MAX),
        w = text(j.w, J.WHERE_MAX), r = text(j.r, J.REWARD_MAX), n = int(j.n, 1, J.MAX_HELPERS) or 1,
        g = int(j.g, 0, J.GOLD_MAX) or 0, e = int(j.e, 1, rev), x = {} }
    if job.st ~= "open" and not job.e then job.e = at end
    if type(j.x) == "table" then
        local n = 0
        for who, on in pairs(j.x) do
            if n >= 20 then break end
            if member(who) and on == true then job.x[who] = true; n = n + 1 end
        end
    end
    if job.st == "done" and type(j.h) == "table" then
        job.h = {}
        for i = 1, math.min(#j.h, J.MAX_HELPERS) do
            if member(j.h[i]) then job.h[#job.h + 1] = j.h[i] end
        end
    end
    return job
end
-- A sheet as heard, checked field by field: what is wrong in a job drops that job, not the sheet.
-- nil when it is no sheet at all.
function J.Clean(sheet)
    if type(sheet) ~= "table" then return end
    local rev = int(sheet.rev, 1, now() + DAY)
    if not rev then return end
    local out, ids = { rev = rev, j = {}, s = {} }, {}
    if type(sheet.j) == "table" then
        for i = 1, math.min(#sheet.j, J.KEEP) do
            local job = type(sheet.j[i]) == "table" and cleanJob(sheet.j[i], rev)
            if job and not ids[job.id] then
                ids[job.id] = true
                out.j[#out.j + 1] = job
            end
        end
    end
    if type(sheet.s) == "table" then
        local n = 0
        for key, t in pairs(sheet.s) do
            if n >= J.SIGNS_MAX then break end
            if type(key) == "string" and #key <= 80 and key:find("./%d+$") and int(t, 1, rev) then
                out.s[key] = t
                n = n + 1
            end
        end
    end
    return out
end

function J.Key(author, id) return author .. "/" .. id end
local function split(key)
    if type(key) ~= "string" then return end
    local author, id = key:match("^(.+)/(%d+)$")
    return author, tonumber(id)
end
J.Split = split
-- The job `key` names: its poster and the job, or nil.
function J.Find(key)
    local author, id = split(key)
    local sheet = author and (J.Sheets() or {})[author]
    if not sheet then return end
    for _, job in ipairs(sheet.j) do
        if job.id == id then return author, job end
    end
end

-- "open", "done", "closed" (withdrawn) or "expired".
function J.StateOf(job, t)
    if job.st ~= "open" then return job.st end
    if (t or now()) >= job.at + J.OPEN_DAYS * DAY then return "expired" end
    return "open"
end
function J.IsOpen(job) return J.StateOf(job) == "open" end
-- When it stopped running: ended, or ran out.
local function endedAt(job)
    if job.st ~= "open" then return job.e or job.at end
    return job.at + J.OPEN_DAYS * DAY
end
-- Whether it is still listed at all.
local function listed(job, t)
    return J.StateOf(job, t) == "open" or (t or now()) < endedAt(job) + J.KEEP_DAYS * DAY
end

-- Who signed up for `job` of `author`, first come first: { { key, at, state } } where state is
-- "in" (one of the helpers it needs), "waiting" (past that number) or "off" (taken off by the
-- poster); and how many are in. A finished job names those who helped.
function J.Helpers(author, job)
    local data = J.Sheets() or {}
    local key = J.Key(author, job.id)
    local list, n = {}, 0
    if job.st == "done" and job.h then
        for _, who in ipairs(job.h) do
            local sheet = data[who]
            list[#list + 1] = { key = who, at = sheet and sheet.s[key] or job.e, state = "in" }
        end
        return list, #list
    end
    for who, sheet in pairs(data) do
        local t = who ~= author and type(sheet.s) == "table" and sheet.s[key]
        if t then list[#list + 1] = { key = who, at = t, off = job.x[who] } end
    end
    table.sort(list, function(a, b)
        if a.at ~= b.at then return a.at < b.at end
        return a.key < b.key
    end)
    for _, h in ipairs(list) do
        if h.off then h.state = "off"
        elseif n < job.n then n = n + 1; h.state = "in"
        else h.state = "waiting" end
    end
    return list, n
end
-- Whether the player is signed up for `key`.
function J.Signed(key)
    local sheet = (J.Sheets() or {})[me()]
    return sheet ~= nil and sheet.s[key] ~= nil
end
-- The player's place on job `key`: "in", "waiting", "off" or nil.
function J.MyPlace(key)
    local author, job = J.Find(key)
    if not job then return end
    for _, h in ipairs((J.Helpers(author, job))) do
        if h.key == me() then return h.state end
    end
end

-- The jobs a list shows: filter "open" (every open job), "mine" (those the player posted), "helping"
-- (those they signed up for) or "past" (finished, withdrawn or run out); of `kind` alone when given.
-- Each is { key, author, job, state, helpers = how many are in }.
function J.Rows(filter, kind)
    local data, t, mine, out = J.Sheets() or {}, now(), me(), {}
    local signs = data[mine] and data[mine].s or {}
    for author, sheet in pairs(data) do
        for _, job in ipairs(sheet.j or {}) do
            local key, state = J.Key(author, job.id), J.StateOf(job, t)
            local helped = false
            if job.h then for _, who in ipairs(job.h) do if who == mine then helped = true end end end
            local show = listed(job, t) and (not kind or job.k == kind) and (
                filter == "open" and state == "open"
                or filter == "mine" and author == mine
                or filter == "helping" and author ~= mine and (signs[key] ~= nil or helped)
                or filter == "past" and state ~= "open")
            if show then
                local _, n = J.Helpers(author, job)
                out[#out + 1] = { key = key, author = author, job = job, state = state, helpers = n }
            end
        end
    end
    table.sort(out, function(a, b)
        local ao, bo = a.state == "open", b.state == "open"
        if ao ~= bo then return ao end
        local at, bt = ao and a.job.at or endedAt(a.job), bo and b.job.at or endedAt(b.job)
        if at ~= bt then return at > bt end
        return a.key < b.key
    end)
    return out
end

----------------------------------------------------------------------
-- The guild channel
----------------------------------------------------------------------
local function describe(kind, payload)
    if kind == "hello" then return "hello (asks for revisions)" end
    if kind == "revision" then return "revision " .. tostring(payload) end
    if kind == "get" then return "get jobs of " .. tostring(payload) end
    if kind == "digest" and type(payload) == "table" then
        local n = 0
        for _ in pairs(type(payload.r) == "table" and payload.r or {}) do n = n + 1 end
        return "digest of " .. n .. " job sheets"
    end
    if kind == "fetch" and type(payload) == "table" then return "fetch " .. #payload .. " job sheets" end
    if kind == "relay" and type(payload) == "table" then return "relay of " .. tostring(payload.a) .. "'s jobs" end
    if kind == "sheet" and type(payload) == "table" then
        return string.format("jobs rev %s, %d jobs", tostring(payload.rev), type(payload.j) == "table" and #payload.j or 0)
    end
    return tostring(kind)
end
local function send(kind, payload, target)
    if not board.Comm then return end
    local bytes = board.Comm:Send(AREA, kind, payload, { target = target })
    if bytes then
        logSync("out", "Jobs", "%s%s  ·  %d bytes", describe(kind, payload), target and ("  ·  to " .. target) or "", bytes)
    end
end
local function own()
    local data = J.Sheets()
    return data and data[me()]
end
local function changed()
    if J.uiRefresh then J.uiRefresh() end
end

----------------------------------------------------------------------
-- News for the player
----------------------------------------------------------------------
local function name(key) return board.Crafting and board.Crafting.CraftOrders and board.Crafting.CraftOrders.NameOf(key) or key end
J.Name = name
-- "50g each, and you keep the drops", or nil when it names none.
function J.Reward(job)
    local parts = {}
    if (job.g or 0) > 0 then
        local T = board.Theme
        parts[#parts + 1] = (T and T.Coins(job.g) or (math.floor(job.g / 10000) .. "g")) .. " each"
    end
    if (job.r or "") ~= "" then parts[#parts + 1] = job.r end
    if #parts == 0 then return nil end
    return table.concat(parts, ", ")
end
-- What fills the placeholders of `kind` ("signup" or "jobdone") about `job` of `author`, `who`
-- being the guildmate who signed up.
function J.Values(kind, author, job, who)
    local _, n = J.Helpers(author, job)
    local v = { job = job.t, kind = J.Kind(job.k).label, poster = name(author) }
    if kind == "signup" then
        v.name = name(who)
        v.helpers = n .. " of " .. job.n .. (job.n == 1 and " helper" or " helpers")
    else
        local reward = J.Reward(job)
        v.reward = reward and ("Reward: " .. reward) or "No reward was named."
    end
    return v
end
function J.Link(key, caption)
    return "|Haddon:BoogiesGuildSuite:job:" .. key:gsub(" ", "+") .. "|h" .. caption .. "|h"
end
function J.FromLink(link)
    if type(link) ~= "string" then return nil end
    if issecretvalue and issecretvalue(link) then return nil end
    local key = link:match("^addon:BoogiesGuildSuite:job:(.+)$")
    return key and (key:gsub("%+", " "))
end
local function tell(kind, author, job, who)
    local N = board.Notify
    if not N then return end
    local key = J.Key(author, job.id)
    log("Jobs", "News: %s, job %s", kind, key)
    if N.Chats(kind) then
        local line = N.Text(kind, "text", J.Values(kind, author, job, who))
        if line ~= "" and board.Crafting then board.Crafting:Print(line .. " " .. J.Link(key, "|cffe8f25a[View job]|r")) end
    end
    N.Sound(kind)
    if N.Shows(kind) and board.JobBanner then board.JobBanner(kind, author, job, who) end
end
-- What a sheet just heard from `author` says to the player: a guildmate signed up for a job of
-- theirs, or a job they helped with was marked done.
local function news(author, before, after)
    local mine, t, told = own(), now(), seen()
    local function fresh(what, at)
        if told[what] or (at or 0) < t - J.NOTIFY_WITHIN then return false end
        told[what] = t
        return true
    end
    if mine and author ~= me() then
        for _, job in ipairs(mine.j) do
            local key = J.Key(me(), job.id)
            local at = after.s[key]
            if at and J.IsOpen(job) and not job.x[author] and not (before and before.s[key])
                and fresh("s|" .. key .. "|" .. author, at) then
                tell("signup", me(), job, author)
            end
        end
    end
    for _, job in ipairs(after.j) do
        if job.st == "done" and job.h then
            local helped = false
            for _, who in ipairs(job.h) do if who == me() then helped = true end end
            local key = J.Key(author, job.id)
            if helped and author ~= me() and fresh("d|" .. key, job.e) then tell("jobdone", author, job) end
        end
    end
    -- What was told stays known as long as the news could come again.
    for what, at in pairs(told) do
        if at < t - (J.OPEN_DAYS + J.KEEP_DAYS) * DAY then told[what] = nil end
    end
end

-- Stores `sheet` as `author`'s when it is newer than the one held. True when it was.
function J.Import(author, sheet)
    local data = J.Sheets()
    if not data or type(author) ~= "string" or author == "" or type(sheet) ~= "table" then return end
    if isMe(author) and data[me()] then return end
    local held = data[author]
    if held and held.rev >= (tonumber(sheet.rev) or 0) then return end
    local fresh = J.Clean(sheet)
    if not fresh then return end
    data[author] = fresh
    news(author, held, fresh)
    return true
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
function J.Request() once("hello", function() send("hello", false) end) end

local asker = board.Repair.Asker(50, ASK_TIMES)
local answers = board.Repair.Gather(GATHER, function(_, target)
    local sheet = own()
    if sheet then send("sheet", sheet, target) end
end)
local relay = board.Repair.Relay({ area = AREA, version = VERSION, send = send,
    sheets = function() return J.Sheets() end,
    import = function(author, sheet) return J.Import(author, sheet) end,
    stored = function(author, from)
        log("Jobs", "Stored %s's jobs, passed on by %s", author, from)
        changed()
    end,
    reissue = function(rev)
        local sheet = own()
        if not sheet then return end
        sheet.rev = math.max(math.floor(now()), rev + 1)
        log("Jobs", "Own jobs put out again above revision %d heard of them", rev)
        send("sheet", sheet)
    end })
local function receive(kind, payload, sender, info)
    local author = board.Owner(sender)
    logSync("in", "Jobs", "%s from %s  ·  %d bytes", describe(kind, payload), sender, info.bytes)
    local data = J.Sheets()
    if not data then return end
    if relay:Heard(kind, payload, sender) then return end
    if kind == "hello" then
        once("revision", announce)
        relay:Hello()
    elseif kind == "revision" and type(payload) == "number" and payload > (data[author] and data[author].rev or 0)
        and asker:Want(author, "jobs", payload) then
        once("get:" .. author, function()
            if not data[author] or data[author].rev < payload then send("get", author, author) end
        end)
    elseif kind == "get" and payload == me() then
        answers:Add(sender)
    elseif kind == "sheet" then
        if J.Import(author, payload) then
            log("Jobs", "Stored %s's jobs", author)
            changed()
        else
            log("Jobs", "Ignored %s's jobs: older than the ones held, or invalid", author)
        end
    end
end
if board.Comm then
    board.Comm:Register(AREA, { label = "Jobs", priority = "NORMAL", maxBytes = 16000, version = VERSION, handle = receive })
end

----------------------------------------------------------------------
-- The player's own sheet
----------------------------------------------------------------------
-- Drops what is no longer listed: finished jobs past KEEP_DAYS, and sign-ups for jobs that ended
-- or are gone. True when anything went.
local function prune(sheet)
    local t, data, gone = now(), J.Sheets() or {}, false
    for i = #sheet.j, 1, -1 do
        if not listed(sheet.j[i], t) then
            table.remove(sheet.j, i)
            gone = true
        end
    end
    for key, at in pairs(sheet.s) do
        local author = split(key)
        local _, job = J.Find(key)
        local over = job and not listed(job, t)
        local lost = not job and author and data[author] ~= nil
        if over or lost or at < t - (J.OPEN_DAYS + J.KEEP_DAYS) * DAY then
            sheet.s[key] = nil
            gone = true
        end
    end
    return gone
end
-- Puts out the player's sheet after a change: changes close together go out as one sheet, SEND_AFTER
-- seconds after the first.
local SEND_AFTER, sending = 0.5, nil
local function publish(sheet)
    prune(sheet)
    sheet.rev = math.max(math.floor(now()), (sheet.rev or 0) + 1)
    changed()
    local guild = board.GuildID and board.GuildID()
    if sending == guild then return end
    sending = guild
    C_Timer.After(SEND_AFTER, function()
        sending = nil
        local mine = board.GuildID and board.GuildID() == guild and own()
        if mine then send("sheet", mine) end
    end)
end
local function mySheet()
    local data = J.Sheets()
    if not data then return end
    local key = me()
    if not data[key] then data[key] = { rev = 0, j = {}, s = {} } end
    return data[key]
end
local function myJob(id)
    local sheet = mySheet()
    if not sheet then return end
    for _, job in ipairs(sheet.j) do
        if job.id == id then return sheet, job end
    end
end

-- What the form gave, checked: { k, t, d, w, n, g, r }. The fields, or nil and why not.
local function fields(f)
    local kind = f.k or "other"
    if not KIND[kind] then return nil, "Choose what kind of job it is." end
    local title = text(f.t, J.TITLE_MAX)
    if title == "" then return nil, "Say in a few words what the job is." end
    local n = tonumber(f.n) or 1
    if n ~= math.floor(n) or n < 1 or n > J.MAX_HELPERS then
        return nil, "Ask for 1 to " .. J.MAX_HELPERS .. " helpers."
    end
    local g = tonumber(f.g) or 0
    if g ~= math.floor(g) or g < 0 or g > J.GOLD_MAX then return nil, "That is more gold than a job may offer." end
    return { k = kind, t = title, d = text(f.d, J.DETAILS_MAX), w = text(f.w, J.WHERE_MAX), n = n, g = g,
        r = text(f.r, J.REWARD_MAX) }
end

-- Posts a job: f = { k, t, d, w, n, g, r }. The job's key, or nil and why not.
function J.Post(f)
    local sheet = mySheet()
    if not sheet then return nil, "Join a guild to post odd jobs." end
    local v, err = fields(f)
    if not v then return nil, err end
    local open = 0
    for _, job in ipairs(sheet.j) do if J.IsOpen(job) then open = open + 1 end end
    if open >= J.OPEN_PER then
        return nil, "You have " .. J.OPEN_PER .. " open odd jobs: mark one done or withdraw it first."
    end
    prune(sheet)
    local id, taken = math.floor(now()), {}
    for _, job in ipairs(sheet.j) do taken[job.id] = true end
    while taken[id] do id = id + 1 end
    v.id, v.at, v.st, v.x = id, math.floor(now()), "open", {}
    table.insert(sheet.j, 1, v)
    -- Full: the finished job that ended first makes room.
    while #sheet.j > J.KEEP do
        local oldest
        for i, job in ipairs(sheet.j) do
            if not J.IsOpen(job) and (not oldest or endedAt(job) < endedAt(sheet.j[oldest])) then oldest = i end
        end
        table.remove(sheet.j, oldest or #sheet.j)
    end
    log("Jobs", "Posted %s", v.t)
    publish(sheet)
    return J.Key(me(), id)
end
-- Changes an open job of the player's. True, or nil and why not.
function J.Change(id, f)
    local sheet, job = myJob(id)
    if not job then return nil, "That odd job is no longer listed." end
    if not J.IsOpen(job) then return nil, "Only an open job can be changed." end
    local v, err = fields(f)
    if not v then return nil, err end
    for k, value in pairs(v) do job[k] = value end
    log("Jobs", "Changed %s", job.t)
    publish(sheet)
    return true
end
-- Marks an open job done: those signed up and in are named as its helpers.
function J.Done(id)
    local sheet, job = myJob(id)
    if not (job and J.IsOpen(job)) then return nil, "Only an open job can be marked done." end
    local helpers, h = J.Helpers(me(), job), {}
    for _, who in ipairs(helpers) do if who.state == "in" then h[#h + 1] = who.key end end
    job.st, job.e, job.h = "done", math.floor(now()), h
    log("Jobs", "Marked %s done, with %d helpers", job.t, #h)
    publish(sheet)
    return true
end
-- Withdraws an open job.
function J.Withdraw(id)
    local sheet, job = myJob(id)
    if not (job and J.IsOpen(job)) then return nil, "Only an open job can be withdrawn." end
    job.st, job.e = "closed", math.floor(now())
    log("Jobs", "Withdrew %s", job.t)
    publish(sheet)
    return true
end
-- Takes `who` off an open job: the next one waiting moves up.
function J.TakeOff(id, who)
    local sheet, job = myJob(id)
    if not (job and J.IsOpen(job)) or not member(who) or who == me() then return nil, "Nobody to take off." end
    job.x[who] = true
    log("Jobs", "Took %s off %s", who, job.t)
    publish(sheet)
    return true
end
-- Signs the player up for job `key`.
function J.SignUp(key)
    local author, job = J.Find(key)
    if not job then return nil, "That odd job is no longer listed." end
    if author == me() then return nil, "That is your own job." end
    if not J.IsOpen(job) then return nil, "That job is no longer open." end
    if job.x[me()] then return nil, J.Name(author) .. " took you off this job." end
    local sheet = mySheet()
    if sheet.s[key] then return true end
    local n = 0
    for _ in pairs(sheet.s) do n = n + 1 end
    if n >= J.SIGNS_MAX then return nil, "You are signed up for " .. J.SIGNS_MAX .. " jobs already." end
    sheet.s[key] = math.floor(now())
    log("Jobs", "Signed up for %s", key)
    publish(sheet)
    return true
end
-- Takes the player's name off job `key`.
function J.Leave(key)
    local sheet = mySheet()
    if not (sheet and sheet.s[key]) then return nil, "You are not signed up for it." end
    sheet.s[key] = nil
    log("Jobs", "Left %s", key)
    publish(sheet)
    return true
end

-- Prunes the player's sheet and puts it out when anything went; the page follows.
function J.Update()
    local sheet = own()
    if sheet and prune(sheet) then publish(sheet) else changed() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_GUILD_UPDATE")
events:SetScript("OnEvent", function()
    J.Update()
    J.Request()
end)
C_Timer.NewTicker(60, function() J.Update(); announce() end)
