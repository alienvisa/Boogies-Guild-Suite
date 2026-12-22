local _, board = ...
----------------------------------------------------------------------
-- Boogie's Guild Suite - Employee of the Month
--
-- Each day, every character in the guild may vote for one guildmate (not themselves). Whoever
-- has the most votes in a month is Employee of the Month for the month after: the votes of
-- December choose January's. A tie goes to whoever reached that many votes first, then by name.
-- Days and months are the realm's (its calendar clock), so they turn at the same moment for the
-- whole guild.
--
-- Votes travel as games do (Games/Games.lua): each member keeps one sheet of their own votes,
-- which only they write and the guild channel carries; whoever is online passes on the sheets of
-- those who are not (Repair.Relay), so every copy counts the same votes.
--   sheet = { rev, v = { [day "2026-12-15"] = the guildmate voted for },
--             h = { [month "2026-11"] = that month's employee, as its author counted } }
-- A sheet holds the votes of this month and the last, and up to HALL months of the hall of fame;
-- a member who joins later learns the past employees from the others' sheets.
--
-- Kept per guild in BoogiesGuildSuiteDB.employee[guild] = { s = { [member] = sheet },
--   hall = { [month] = { key, votes } }, told = { [month] = true } }.
-- The player hears of a new Employee of the Month once (Notify.lua, "employee").
----------------------------------------------------------------------
local E = {}
board.Employee = E
local noop = function() end
local log, logSync = board.Log or noop, board.LogSync or noop
local AREA, VERSION = "employee", 1
local ASK_TIMES, GATHER, SEND_AFTER = 5, 3, 0.5
E.AREA = AREA
E.HALL = 12           -- months of the hall of fame a sheet carries
E.TELL_AFTER = 20     -- seconds after login before the new employee is announced: sheets arrive first

local listeners = {}
local function now() return GetServerTime() end
local function me() return board.Owner() end
local function guildID() return board.GuildID and board.GuildID() or nil end

----------------------------------------------------------------------
-- The realm's calendar
----------------------------------------------------------------------
-- Days since 1970-01-01 of a date (proleptic Gregorian).
local function daysFrom(y, m, d)
    y = m <= 2 and y - 1 or y
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local doy = math.floor((153 * (m + (m > 2 and -3 or 9)) + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end
-- Seconds the realm's clock is ahead of UTC, to the quarter hour; 0 without a calendar.
local function realmOffset()
    local get = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime
    local ct = get and get()
    if type(ct) ~= "table" or not ct.year then return 0 end
    local realm = daysFrom(ct.year, ct.month, ct.monthDay) * 86400 + (ct.hour or 0) * 3600 + (ct.minute or 0) * 60
    return math.floor((realm - now()) / 900 + 0.5) * 900
end
-- "2026-12-15": the realm's day at time `t` (now when nil).
function E.Day(t) return date("!%Y-%m-%d", (t or now()) + realmOffset()) end
-- "2026-12": the realm's month at time `t`.
function E.Month(t) return E.Day(t):sub(1, 7) end
-- The month before and after "2026-12".
function E.Prev(month)
    local y, m = month:match("^(%d+)%-(%d+)$")
    y, m = tonumber(y), tonumber(m) - 1
    if m == 0 then y, m = y - 1, 12 end
    return string.format("%04d-%02d", y, m)
end
function E.Next(month)
    local y, m = month:match("^(%d+)%-(%d+)$")
    y, m = tonumber(y), tonumber(m) + 1
    if m == 13 then y, m = y + 1, 1 end
    return string.format("%04d-%02d", y, m)
end
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September",
    "October", "November", "December" }
-- "December 2026".
function E.MonthName(month, short)
    local y, m = month:match("^(%d+)%-(%d+)$")
    local name = MONTHS[tonumber(m)] or month
    return short and name or (name .. " " .. y)
end

----------------------------------------------------------------------
-- What is kept
----------------------------------------------------------------------
function E.Data()
    local id = guildID()
    if not id then return end
    if type(BoogiesGuildSuiteDB) ~= "table" then BoogiesGuildSuiteDB = {} end
    local all = BoogiesGuildSuiteDB.employee
    if type(all) ~= "table" then all = {}; BoogiesGuildSuiteDB.employee = all end
    local key = tostring(id)
    local data = all[key]
    if type(data) ~= "table" then data = {}; all[key] = data end
    data.s = type(data.s) == "table" and data.s or {}
    data.hall = type(data.hall) == "table" and data.hall or {}
    data.told = type(data.told) == "table" and data.told or {}
    return data
end
function E.Sheets()
    local data = E.Data()
    return data and data.s
end
local function own()
    local sheets = E.Sheets()
    return sheets and sheets[me()]
end
local function mySheet()
    local sheets = E.Sheets()
    if not sheets then return end
    local key = me()
    if not sheets[key] then sheets[key] = { rev = 0, v = {}, h = {} } end
    return sheets[key]
end

-- fn() after the votes changed.
function E.Listen(fn) listeners[#listeners + 1] = fn end
local function changed()
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn)
        if not ok and board.LogError then board.LogError("Employee", "A listener failed", err) end
    end
end

----------------------------------------------------------------------
-- Sheets as heard, checked
----------------------------------------------------------------------
local function member(v) return type(v) == "string" and v ~= "" and #v <= 64 end
local function isDay(v) return type(v) == "string" and v:match("^%d%d%d%d%-%d%d%-%d%d$") ~= nil end
local function isMonth(v) return type(v) == "string" and v:match("^%d%d%d%d%-%d%d$") ~= nil end
-- The months whose votes a sheet holds: this one and the last.
local function kept(day)
    local month, this = day:sub(1, 7), E.Month()
    return month == this or month == E.Prev(this)
end

-- `sheet` as `author` may have written it: their votes of this month and the last, none for a day
-- still to come or for themselves; nil when it is no sheet.
function E.Clean(author, sheet)
    if type(sheet) ~= "table" then return end
    local rev = tonumber(sheet.rev)
    if not rev or rev < 1 or rev ~= math.floor(rev) then return end
    local out = { rev = rev, v = {}, h = {} }
    local today = E.Day(now() + 86400)   -- a day of grace for clocks that disagree
    if type(sheet.v) == "table" then
        for day, who in pairs(sheet.v) do
            if isDay(day) and day <= today and kept(day) and member(who) and who ~= author then out.v[day] = who end
        end
    end
    if type(sheet.h) == "table" then
        local n = 0
        for month, who in pairs(sheet.h) do
            if isMonth(month) and member(who) and n < E.HALL then
                out.h[month] = who
                n = n + 1
            end
        end
    end
    return out
end

----------------------------------------------------------------------
-- The count
----------------------------------------------------------------------
local function roster()
    local dir = board.Crafting and board.Crafting.ProfDirectory
    return dir and dir.Roster() or {}
end
-- The standings of `month`: { { key, votes, first = the day they reached that many } }, most
-- first, ties to whoever got there first, then by name. Only votes cast by and for those on the
-- guild roster count (all of them before the roster is known).
function E.Standings(month)
    local list = roster()
    local known = next(list) ~= nil
    local function on(key) return not known or list[key] ~= nil end
    local days = {}
    for author, sheet in pairs(E.Sheets() or {}) do
        if on(author) then
            for day, who in pairs(sheet.v or {}) do
                if day:sub(1, 7) == month and on(who) and who ~= author then days[#days + 1] = { day, who } end
            end
        end
    end
    table.sort(days, function(x, y) return x[1] < y[1] end)
    local by, out = {}, {}
    for _, vote in ipairs(days) do
        local row = by[vote[2]]
        if not row then
            row = { key = vote[2], votes = 0 }
            by[vote[2]] = row
            out[#out + 1] = row
        end
        row.votes = row.votes + 1
        row.first = vote[1]
    end
    table.sort(out, function(x, y)
        if x.votes ~= y.votes then return x.votes > y.votes end
        if x.first ~= y.first then return x.first < y.first end
        return x.key < y.key
    end)
    return out
end

-- The hall of fame: { { month, key, votes } }, the newest first, the current employee included.
-- What the player counted themselves wins; a month they did not see is what most sheets say.
function E.Hall()
    local data = E.Data()
    if not data then return {} end
    local months = {}
    for month, entry in pairs(data.hall) do months[month] = { key = entry[1], votes = entry[2] } end
    local said = {}
    for _, sheet in pairs(data.s) do
        for month, who in pairs(sheet.h or {}) do
            if not months[month] then
                said[month] = said[month] or {}
                said[month][who] = (said[month][who] or 0) + 1
            end
        end
    end
    for month, counts in pairs(said) do
        local best, most
        for who, n in pairs(counts) do
            if not most or n > most or (n == most and who < best) then best, most = who, n end
        end
        months[month] = { key = best }
    end
    local out = {}
    for month, entry in pairs(months) do
        out[#out + 1] = { month = E.Next(month), voted = month, key = entry.key, votes = entry.votes }
    end
    table.sort(out, function(x, y) return x.month > y.month end)
    return out
end

-- Writes last month's winner into the hall, while its votes are still held. True when it changed.
local function record()
    local data = E.Data()
    if not data then return false end
    local last = E.Prev(E.Month())
    local top = E.Standings(last)[1]
    local held = data.hall[last]
    if not top then return false end
    if held and held[1] == top.key and held[2] == top.votes then return false end
    data.hall[last] = { top.key, top.votes }
    -- Forget what is past the hall's reach.
    local months = {}
    for month in pairs(data.hall) do months[#months + 1] = month end
    table.sort(months, function(x, y) return x > y end)
    for i = E.HALL + 1, #months do data.hall[months[i]] = nil end
    return true
end

-- The Employee of the Month for `month` (this one when nil): { key, votes, voted = the month of
-- the votes }, or nil when nobody had a vote.
function E.Employee(month)
    month = month or E.Month()
    local voted = E.Prev(month)
    local top = E.Standings(voted)[1]
    if top then return { key = top.key, votes = top.votes, voted = voted } end
    for _, entry in ipairs(E.Hall()) do
        if entry.month == month then return { key = entry.key, votes = entry.votes, voted = voted } end
    end
end

-- Who the player voted for today, or nil.
function E.Voted()
    local sheet = own()
    return sheet and sheet.v[E.Day()]
end
-- The player's votes this month.
function E.MyVotes(month)
    month = month or E.Month()
    local n, sheet = 0, own()
    for day in pairs(sheet and sheet.v or {}) do
        if day:sub(1, 7) == month then n = n + 1 end
    end
    return n
end
-- The guildmates the player may vote for: { key, online }, online ones first, then by name.
function E.Candidates()
    local out = {}
    for key, w in pairs(roster()) do
        if key ~= me() then out[#out + 1] = { key = key, online = w.online == true } end
    end
    table.sort(out, function(x, y)
        if x.online ~= y.online then return x.online end
        return x.key < y.key
    end)
    return out
end

-- The guildmates whose names best match what the player typed, at most `n` (8): { key, online },
-- the closest first: the whole name, then names that start with it, then a word that does, then
-- names that hold it anywhere; online ones before offline ones, then by name. None for no text.
function E.Suggest(text, n)
    text = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return {} end
    local escaped = text:gsub("%p", "%%%0")
    local found = {}
    for _, c in ipairs(E.Candidates()) do
        local name = E.NameOf(c.key):lower()
        local score
        if name == text then score = 0
        elseif name:sub(1, #text) == text then score = 1
        elseif name:find("[%s%-]" .. escaped) then score = 2
        elseif name:find(text, 1, true) then score = 3 end
        if score then found[#found + 1] = { key = c.key, online = c.online, score = score, name = name } end
    end
    table.sort(found, function(x, y)
        if x.score ~= y.score then return x.score < y.score end
        if x.online ~= y.online then return x.online end
        return x.name < y.name
    end)
    for i = (n or 8) + 1, #found do found[i] = nil end
    return found
end

----------------------------------------------------------------------
-- Telling the player
----------------------------------------------------------------------
local function nameOf(key)
    local w = roster()[key]
    return (w and w.name) or (board.Crafting and board.Crafting.CraftOrders and board.Crafting.CraftOrders.NameOf(key)) or key
end
E.NameOf = nameOf
local function link() return "|Haddon:BoogiesGuildSuite:employee|h|cffe8f25a[Employee of the Month]|r|h" end
function E.FromLink(l) return type(l) == "string" and l == "addon:BoogiesGuildSuite:employee" end

-- What fills the placeholders of the "employee" notification.
function E.Values(entry)
    local name = entry.key == me() and "You" or nameOf(entry.key)
    return { name = name, month = E.MonthName(entry.month or E.Month(), true),
        votes = entry.votes and (entry.votes == 1 and "1 vote" or entry.votes .. " votes") or "the most votes",
        voted = E.MonthName(entry.voted, true) }
end
-- Tells the player who this month's employee is, once a month.
function E.Announce()
    local data = E.Data()
    if not data then return end
    local month = E.Month()
    if data.told[month] then return end
    local entry = E.Employee(month)
    if not entry then return end
    data.told[month] = true
    for m in pairs(data.told) do
        if m < E.Prev(month) then data.told[m] = nil end
    end
    entry.month = month
    log("Employee", "%s is Employee of the Month for %s", entry.key, month)
    local N = board.Notify
    if not N then return end
    if N.Chats("employee") then
        local v = E.Values(entry)
        v.name = "|cffffffff" .. v.name .. "|r"
        local text = N.Text("employee", "text", v, function(s) return "|cffffd100" .. s .. "|r" end)
        print("|cffe8f25aBoogie's Guild Suite:|r " .. text .. " " .. link())
    end
    if N.Shows("employee") and board.CardBanner then
        board.CardBanner("employee", { id = "employee/" .. month, icon = "Interface\\Icons\\INV_Misc_Note_02",
            item = E.MonthName(month), values = E.Values(entry),
            open = function() if board.ShowEmployee then board.ShowEmployee() end end,
            hint = "Left-click to open the Leaderboard  ·  Right-click to dismiss" })
    end
    N.Sound("employee")
end

----------------------------------------------------------------------
-- The guild channel
----------------------------------------------------------------------
local function describe(kind, payload)
    if kind == "revision" then return "revision " .. tostring(payload) end
    if kind == "get" then return "get votes of " .. tostring(payload) end
    if kind == "sheet" and type(payload) == "table" then
        local n = 0
        for _ in pairs(type(payload.v) == "table" and payload.v or {}) do n = n + 1 end
        return string.format("votes rev %s, %d votes", tostring(payload.rev), n)
    end
    if kind == "relay" and type(payload) == "table" then return "relay of " .. tostring(payload.a) .. "'s votes" end
    return tostring(kind)
end
local function send(kind, payload, target)
    if not board.Comm then return end
    local bytes = board.Comm:Send(AREA, kind, payload, { target = target })
    if bytes then
        logSync("out", "Employee", "%s%s  ·  %d bytes", describe(kind, payload), target and ("  ·  to " .. target) or "", bytes)
    end
end

-- Drops the player's votes of months past, and keeps their hall of fame on their sheet.
local function prune(sheet)
    for day in pairs(sheet.v) do
        if not kept(day) then sheet.v[day] = nil end
    end
    sheet.h = {}
    local data = E.Data()
    for month, entry in pairs(data and data.hall or {}) do sheet.h[month] = entry[1] end
end
-- Puts out the player's sheet after a change.
local sending
local function publish(sheet)
    record()
    prune(sheet)
    sheet.rev = math.max(math.floor(now()), (sheet.rev or 0) + 1)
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

-- Stores `sheet` as `author`'s when it is newer than the one held. True when it was.
function E.Import(author, sheet)
    local sheets = E.Sheets()
    if not sheets or not member(author) then return end
    if author == me() and sheets[author] and sheets[author].rev > 0 then return end
    local held = sheets[author]
    if held and held.rev >= (tonumber(type(sheet) == "table" and sheet.rev) or 0) then return end
    local fresh = E.Clean(author, sheet)
    if not fresh then return end
    sheets[author] = fresh
    if record() and own() then publish(own()) end
    return true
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
function E.Request() once("hello", function() send("hello", false) end) end

local asker = board.Repair.Asker(50, ASK_TIMES)
local answers = board.Repair.Gather(GATHER, function(_, target)
    local sheet = own()
    if sheet and sheet.rev > 0 then send("sheet", sheet, target) end
end)
local relay = board.Repair.Relay({ area = AREA, version = VERSION, send = send,
    sheets = function() return E.Sheets() end,
    import = function(author, sheet) return E.Import(author, sheet) end,
    stored = function(author, from)
        log("Employee", "Stored %s's votes, passed on by %s", author, from)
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
    logSync("in", "Employee", "%s from %s  ·  %d bytes", describe(kind, payload), tostring(sender), info and info.bytes or 0)
    local sheets = E.Sheets()
    if not sheets then return end
    if relay:Heard(kind, payload, sender) then return end
    if kind == "hello" then
        once("revision", announce)
        relay:Hello()
    elseif kind == "revision" and type(payload) == "number" and payload > (sheets[author] and sheets[author].rev or 0)
        and asker:Want(author, "employee", payload) then
        once("get:" .. author, function()
            if not sheets[author] or sheets[author].rev < payload then send("get", author, author) end
        end)
    elseif kind == "get" and payload == me() then
        answers:Add(sender)
    elseif kind == "sheet" then
        if E.Import(author, payload) then
            log("Employee", "Stored %s's votes", author)
            changed()
        end
    end
end
if board.Comm then
    board.Comm:Register(AREA, { label = "Employee of the Month", priority = "BULK", maxBytes = 24000, version = VERSION,
        handle = receive })
end

----------------------------------------------------------------------
-- What the player does
----------------------------------------------------------------------
-- Votes for guildmate `key` today. True when the vote counts; false and why when it cannot.
function E.Vote(key)
    local sheet = mySheet()
    if not sheet then return false, "You are not in a guild." end
    if key == me() then return false, "You cannot vote for yourself." end
    local list = roster()
    if next(list) and not list[key] then return false, "They are not in the guild." end
    if not member(key) then return false, "Choose a guildmate." end
    local today = E.Day()
    if sheet.v[today] then return false, "You have voted today. Vote again tomorrow." end
    sheet.v[today] = key
    log("Employee", "Voted for %s on %s", key, today)
    publish(sheet)
    return true
end

----------------------------------------------------------------------
-- Login, and a new month
----------------------------------------------------------------------
local lastMonth
function E.Update()
    local sheet = mySheet()
    if not sheet then return end
    lastMonth = E.Month()
    -- A member who never voted has nothing to say; one who has puts out last month's winner.
    if record() and sheet.rev > 0 then publish(sheet) else changed() end
end
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_GUILD_UPDATE")
events:SetScript("OnEvent", function()
    E.Update()
    E.Request()
    C_Timer.After(E.TELL_AFTER, function() E.Announce() end)
end)
-- A month that turns while the player is online is counted, and its employee announced.
C_Timer.NewTicker(60, function()
    if not E.Data() then return end
    local month = E.Month()
    if month == lastMonth then return end
    -- A new month, or the guild known only now (it may come after login).
    local turned = lastMonth ~= nil
    lastMonth = month
    local sheet = own()
    if turned and sheet then publish(sheet) end
    E.Announce()
end)
