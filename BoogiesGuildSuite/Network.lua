local _, board = ...
----------------------------------------------------------------------
-- Boogie's Guild Suite - bounties of other guilds
--
-- Bounties posted with "Share with other guilds" reach the guilds of the same faction on the same
-- realm. Nothing else does: guild data goes by Comm.lua, inside the guild.
--
-- The client gives addons no channel that reaches strangers, so guilds find each other by meeting:
--   - A short hello (faction, guild and a digest of its shared bounties) goes out nearby now and
--     then, and to the group. It carries no bounties.
--   - Whoever answers, and anyone met before, is a contact, whispered a hello at login, now and
--     then, and after a post of this player's. Contacts are shared with guildmates.
--   - A member of another guild whose digest differs is asked for what changed, and answers by
--     whisper. Whispers do not cross factions, and every message names its faction as well.
--   - What comes back is passed on to the guild, and guildmates compare notes every SUM_EVERY
--     seconds, so one meeting serves everyone.
--
-- A member speaks for their own guild only. Sheets merge by revision per author, the author's own
-- count, so they can arrive in any order and by any way; posts expire seven days after posting.
--
-- The client cannot tell which guild a stranger is in, so a stranger's word is limited instead:
--   - Who spoke for a guild speaks for no other for BOUND_LIFE. A player in sight whose guild the
--     client does show must be in the one they name.
--   - What an author said directly (`own`) outranks any copy, even one with a higher revision. Any
--     other change of a sheet takes its source (`src`) or a contact known for a day.
--   - A full store drops the guild that the fewest players spoke for, never one with two or more.
--
--   outside (prefix BGSNet1)  { v, f = faction, g = guild ID, n = guild name, a, p }
--     hello   { d = digest, r = true to be answered, c = { guildmates to whisper } }
--     get     { [author] = revision held }         by whisper
--     sheets  { [author] = { rev, posts } }        by whisper, to who asked
--   inside (Comm area "network")
--     ask     { f }                                everyone answers with its sum
--     sum     { f, d = { [guild ID] = digest }, c = { [contact] = guild ID } }
--     get     { f, g, r = { [author] = revision held } }      to one
--     sheets  { f, g, n, s, w = contact }          to everyone, or to who asked; a sheet's own
--                                                  w (source) and o (when its author said it)
----------------------------------------------------------------------
local comm = LibStub("AceComm-3.0")
local codec = LibStub("EVRFeatures-LibSerialize")
local wire = LibStub("LibDeflate")
local noop = function() end
local log, logSync = board.Log or noop, board.LogSync or noop

local PREFIX, VERSION, AREA = "BGSNet1", 1, "network"
local MAX_BYTES, MAX_SHORT = 64000, 255
local DAY = 24 * 60 * 60
local POST_LIFE, SHEET_LIFE = 7 * DAY, 8 * DAY   -- an author's empty sheet says their posts are gone
local MAX_GUILDS, MAX_AUTHORS, MAX_POSTS, MAX_CONTACTS, CONTACT_LIFE = 100, 100, 100, 200, 14 * DAY
local NEAR_EVERY, REACH_EVERY, SUM_EVERY = 300, 600, 900
local BOUND_LIFE, KNOWN_AFTER = 3 * DAY, DAY
local RETRY, MAX_FAILS = 480, 5
local FACTIONS = { Alliance = true, Horde = true }
-- The channels a hello is read from; the rest goes by whisper only.
local HEARD_ON = { WHISPER = true, YELL = true, PARTY = true, RAID = true }

local Network = { AREA = AREA, PREFIX = PREFIX }
board.Network = Network

local asked, answered, replied, whispered, tried, failedAt = {}, {}, {}, {}, {}, {}
local closed, nearAt, groupAt, pushPending, askPending = {}, nil, nil, nil, nil

----------------------------------------------------------------------
-- What is held
----------------------------------------------------------------------
function Network.Enabled()
    return not (board.Options and board.Options.Get("network") == false)
end
local function myFaction()
    local faction = UnitFactionGroup("player")
    return FACTIONS[faction] and faction or nil
end
-- This guild's ID and name, and the player's faction; nil unless all are known.
local function me()
    local id, faction = board.GuildID(), myFaction()
    local name = id and GetGuildInfo("player")
    if not (faction and type(name) == "string" and name ~= "" and Network.Enabled()) then return nil end
    return id, name, faction
end
local function validGuild(id)
    return type(id) == "string" and #id <= 24 and id:match("^%d+$") ~= nil
end
-- { guilds = { [id] = { name, authors, at } }, contacts = { [whisper name] = { g, at, fails, since,
-- heard } } } of this realm and faction. `since`: known for that guild; `heard`: last spoke for it.
local function store()
    local faction = myFaction()
    if not faction then return nil end
    if type(BoogiesGuildSuiteNetwork) ~= "table" then BoogiesGuildSuiteNetwork = {} end
    local key = (GetRealmName() or "") .. "-" .. faction
    local s = BoogiesGuildSuiteNetwork[key]
    if type(s) ~= "table" or type(s.guilds) ~= "table" or type(s.contacts) ~= "table" then
        s = { guilds = {}, contacts = {} }
        BoogiesGuildSuiteNetwork[key] = s
    end
    return s
end
local function live(post, now) return now < post.time + POST_LIFE end
local function livePosts(sheet, now)
    local n = 0
    for _, p in ipairs(sheet.posts) do if live(p, now) then n = n + 1 end end
    return n
end
-- Drops what expired, and what this guild now keeps itself.
local function prune(s)
    local now, own = GetServerTime(), board.GuildID()
    for id, guild in pairs(s.guilds) do
        for author, sheet in pairs(guild.authors) do
            for i = #sheet.posts, 1, -1 do
                if not live(sheet.posts[i], now) then table.remove(sheet.posts, i) end
            end
            if #sheet.posts == 0 and sheet.rev < now - SHEET_LIFE then guild.authors[author] = nil end
        end
        if id == own or next(guild.authors) == nil then s.guilds[id] = nil end
    end
    local list = {}
    for name, c in pairs(s.contacts) do
        if c.g == own or now - c.at > CONTACT_LIFE then
            s.contacts[name] = nil
        else
            list[#list + 1] = name
        end
    end
    table.sort(list, function(a, b) return s.contacts[a].at > s.contacts[b].at end)
    for i = MAX_CONTACTS + 1, #list do s.contacts[list[i]] = nil end
end

-- Two copies that hold the same posts have the same digest.
local function digest(authors)
    local now, list = GetServerTime(), {}
    for author, sheet in pairs(authors) do
        if livePosts(sheet, now) > 0 then list[#list + 1] = author .. ":" .. sheet.rev end
    end
    if #list == 0 then return "" end
    table.sort(list)
    return string.format("%08X", wire:Adler32(table.concat(list, "\n")))
end
-- What other guilds may know of this one: { [author] = { rev, posts } }, the posts shared with them
-- and no field more.
local function shared()
    local out, list, now, room = {}, {}, GetServerTime(), MAX_POSTS
    for author, sheet in pairs(board.Records() or {}) do
        if sheet.shared then list[#list + 1] = author end
    end
    local records = board.Records()
    table.sort(list, function(a, b)
        if records[a].rev ~= records[b].rev then return records[a].rev > records[b].rev end
        return a < b
    end)
    for i = 1, math.min(#list, MAX_AUTHORS) do
        local sheet, posts = records[list[i]], {}
        for _, p in ipairs(sheet.posts) do
            if p.shared and live(p, now) and #posts < room then
                posts[#posts + 1] = { target = p.target, faction = p.faction, class = p.class, reward = p.reward,
                    copper = p.copper, mode = p.mode, reason = p.reason, time = p.time }
            end
        end
        if #posts > 0 or sheet.rev >= now - SHEET_LIFE then out[list[i]] = { rev = sheet.rev, posts = posts } end
        room = room - #posts
    end
    return out
end
local function revisions(authors)
    local out = {}
    for author, sheet in pairs(authors or {}) do out[author] = sheet.rev end
    return out
end
-- The sheets of `authors` newer than the revisions in `held`. For guildmates (`inside`), with where
-- each came from, and an author's own word even against a higher revision.
local function newer(authors, held, inside)
    local out
    for author, sheet in pairs(authors or {}) do
        local rev = held[author]
        if type(rev) ~= "number" or rev < sheet.rev or (inside and sheet.own and rev > sheet.rev) then
            -- An empty sheet only matters to who holds an older one.
            if rev ~= nil or livePosts(sheet, GetServerTime()) > 0 then
                out = out or {}
                out[author] = { rev = sheet.rev, posts = sheet.posts, w = inside and sheet.src or nil,
                    o = inside and sheet.own or nil }
            end
        end
    end
    return out
end
local function count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end
-- Whether `name` spoke for another guild too lately to speak for `id`.
local function bound(name, id)
    local c = store().contacts[name]
    return c and c.heard and c.g ~= id and GetServerTime() - c.heard < BOUND_LIFE or false
end
local function established(name, id)
    local c = name and store().contacts[name]
    return c and c.g == id and GetServerTime() - (c.since or 0) >= KNOWN_AFTER or false
end
-- How many players spoke for a guild.
local function voices(s, id)
    local who = {}
    for name, c in pairs(s.contacts) do
        if c.g == id and c.heard then who[name] = true end
    end
    for _, sheet in pairs(s.guilds[id].authors) do
        if sheet.src then who[sheet.src] = true end
    end
    return count(who)
end
-- Room for one more guild: the one the fewest spoke for goes, the longest unheard of those.
local function makeRoom(s)
    if count(s.guilds) < MAX_GUILDS then return true end
    local worst, fewest
    for id, guild in pairs(s.guilds) do
        local n = voices(s, id)
        if n <= 1 and (not worst or n < fewest
            or (n == fewest and (guild.at or 0) < (s.guilds[worst].at or 0))) then
            worst, fewest = id, n
        end
    end
    if not worst then return false end
    log("Network", "Dropped %s for room", s.guilds[worst].name)
    s.guilds[worst] = nil
    return true
end
-- A place for an author who speaks for themselves in a full guild: the oldest hearsay gives way.
local function displace(guild)
    local oldest
    for author, sheet in pairs(guild.authors) do
        if not sheet.own and (not oldest or sheet.rev < guild.authors[oldest].rev) then oldest = author end
    end
    if oldest then guild.authors[oldest] = nil end
    return oldest ~= nil
end
-- Merges sheets of another guild. `from` is the contact who sent them here, or whom a guildmate had
-- them from; `inside` when a guildmate passes them on. Returns the ones that were news, or nil.
local function merge(id, name, sheets, from, inside)
    local s = store()
    if not s or id == board.GuildID() or type(sheets) ~= "table" then return nil end
    name = board.Clean(name, 48)
    local guild = s.guilds[id]
    if not guild then
        if name == "" then return nil end
        guild = { name = name, authors = {} }
    end
    local now, news, held, knows = GetServerTime(), nil, count(guild.authors), false
    for author, sheet in pairs(sheets) do
        if type(author) == "string" and author ~= "" and board.Clean(author, 72) == author
            and type(sheet) == "table" and type(sheet.rev) == "number" and sheet.rev <= now + 300 then
            local had, src, own = guild.authors[author], from, nil
            if inside then
                if type(sheet.w) == "string" and #sheet.w <= 72 then src = sheet.w end
                if type(sheet.o) == "number" and sheet.o <= now + 300 then own = sheet.o end
            elseif board.Owner(from) == author then
                own = now
            end
            -- The author's word given after a copy that nobody but its sender stands for.
            local outranks = had and own and not had.own and own >= (had.at or 0)
            local allowed = not had or own or (src and src == had.src) or established(src, id)
                -- An older copy of the addon does not say where it has a sheet from.
                or (inside and not src and not had.own)
            if allowed and not had and held >= MAX_AUTHORS then
                allowed = own and displace(guild)
                if allowed then held = held - 1 end
            end
            if allowed then
                if outranks then guild.authors[author] = nil end
                if board.Import(guild, author, sheet) then
                    if not had then held = held + 1 end
                    local kept = guild.authors[author]
                    kept.src, kept.own, kept.at = src, own, now
                    knows = knows or established(src, id)
                    news = news or {}
                    news[author] = kept
                elseif outranks then
                    guild.authors[author] = had
                end
            end
        end
    end
    if news then
        if s.guilds[id] ~= guild and not makeRoom(s) then return nil end
        s.guilds[id] = guild
        guild.at = now
        if name ~= "" and (knows or voices(s, id) <= 1) then guild.name = name end
        log("Network", "Stored %d sheets of %s", count(news), guild.name)
        board.Refresh()
    end
    return news
end

-- Open bounties of other guilds: { { author, guild, post, index } }.
function Network.Bounties()
    local s = Network.Enabled() and store()
    if not s then return {} end
    prune(s)
    local out = {}
    for _, guild in pairs(s.guilds) do
        for author, sheet in pairs(guild.authors) do
            for i, post in ipairs(sheet.posts) do
                out[#out + 1] = { author = author, guild = guild.name, post = post, index = i }
            end
        end
    end
    return out
end

----------------------------------------------------------------------
-- Contacts
----------------------------------------------------------------------
local function noteContact(name, id, at)
    local s = store()
    if not s or type(name) ~= "string" or #name > 72 or not name:match("^[^|%c%s]+$") then return end
    if not validGuild(id) or id == board.GuildID() or board.Owner(name) == board.Owner() then return end
    local c = s.contacts[name]
    if at then
        -- Named by someone else: tried, not trusted.
        if not c then s.contacts[name] = { g = id, at = at, fails = 0, since = GetServerTime() } end
    else
        local now = GetServerTime()
        s.contacts[name] = { g = id, at = now, fails = 0, since = c and c.g == id and (c.since or 0) or now, heard = now }
    end
end
-- Whether the client shows `sender` in a guild of another name than they say.
local UNITS = { "target", "mouseover", "focus" }
for i = 1, 4 do UNITS[#UNITS + 1] = "party" .. i end
for i = 1, 40 do
    UNITS[#UNITS + 1] = "raid" .. i
    UNITS[#UNITS + 1] = "nameplate" .. i
end
local function belied(sender, name)
    local key, secret = board.Owner(sender), board.Comm.Secret
    for _, unit in ipairs(UNITS) do
        local first, realm = UnitFullName(unit)
        if not secret(first) and not secret(realm) and type(first) == "string" and first ~= ""
            and board.Owner(first .. (type(realm) == "string" and realm ~= "" and "-" .. realm or "")) == key then
            local guild = GetGuildInfo(unit)
            if type(guild) == "string" and not secret(guild) and guild ~= "" then return board.Clean(guild, 48) ~= name end
        end
    end
    return false
end
-- Up to `n` contacts worth whispering now, two of a guild at most, in random order.
local function pick(n, force)
    local s = store()
    if not s then return {} end
    prune(s)
    local now, list = GetServerTime(), {}
    for name, c in pairs(s.contacts) do
        local wait = RETRY * (1 + (c.fails or 0) * 4)
        local last = tried[name]
        if not last or now - last >= wait or (force and (c.fails or 0) == 0) then list[#list + 1] = name end
    end
    table.sort(list)
    for i = #list, 2, -1 do
        local j = math.random(i)
        list[i], list[j] = list[j], list[i]
    end
    local out, per = {}, {}
    for _, name in ipairs(list) do
        local g = s.contacts[name].g
        if #out < n and (per[g] or 0) < 2 then
            per[g] = (per[g] or 0) + 1
            out[#out + 1] = name
        end
    end
    return out
end
-- Guildmates running this who were heard lately, for another guild to whisper.
local function mates()
    local out = {}
    for _, key in ipairs(board.Comm:Members(AREA, 900)) do
        if #out < 3 then out[#out + 1] = (key:gsub(" ", "-", 1)) end
    end
    return out
end

----------------------------------------------------------------------
-- Outside
----------------------------------------------------------------------
local function encode(action, payload)
    local id, name, faction = me()
    if not id then return nil end
    local message = { v = VERSION, f = faction, g = id, n = name, a = action, p = payload }
    return wire:EncodeForWoWAddonChannel(codec:Serialize(message)), id
end
local function whisper(target, action, payload)
    local text, id = encode(action, payload)
    if not text then return end
    whispered[board.Owner(target)] = GetServerTime()
    logSync("out", "Network", "%s  ·  to %s  ·  %d bytes", action, target, #text)
    comm:SendCommMessage(PREFIX, text, "WHISPER", target, "BULK")
    board.Comm.GuardQueued(PREFIX, "BULK", id)
end
-- A hello everyone on `channel` hears. One that the client refuses is not tried again.
local function call(channel)
    if closed[channel] or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    local text = encode("hello", { d = digest(shared()) })
    if not text or #text >= MAX_SHORT then return end
    -- \004 is AceComm's mark for a whole message whose text may start with a control character.
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, "\004" .. text, channel)
    local refused = not ok or result == false or result == 4
    if refused then closed[channel] = true end
    logSync("out", "Network", "hello  ·  %s  ·  %d bytes%s", channel, #text, refused and "  ·  not allowed here" or "")
end
function Network.CallNearby()
    local now = GetServerTime()
    if not me() or (nearAt and now - nearAt < 60) or (IsInInstance and IsInInstance()) then return end
    nearAt = now
    call("YELL")
end
function Network.CallGroup()
    local now = GetServerTime()
    if not me() or (groupAt and now - groupAt < 120) then return end
    if not (IsInGroup and IsInGroup(LE_PARTY_CATEGORY_HOME)) then return end
    groupAt = now
    call(IsInRaid(LE_PARTY_CATEGORY_HOME) and "RAID" or "PARTY")
end
local function hello(target, wantsReply)
    whisper(target, "hello", { d = digest(shared()), r = wantsReply or nil, c = mates() })
end
function Network.Reach(n, force)
    if not me() then return end
    for _, name in ipairs(pick(n, force)) do
        tried[name] = GetServerTime()
        hello(name, true)
    end
end
-- This player's shared posts changed: contacts hear of it once things are quiet for a moment.
function Network.Push()
    if pushPending or not me() then return end
    pushPending = true
    C_Timer.After(6, function()
        pushPending = nil
        Network.Reach(6, true)
    end)
end

local function onHello(p, id, sender, channel)
    local s = store()
    local held = s.guilds[id]
    if type(p.d) == "string" and p.d ~= digest(held and held.authors or {}) then
        local now = GetServerTime()
        if not asked[sender] or now - asked[sender] >= 60 then
            asked[sender] = now
            C_Timer.After(math.random(1, 4), function()
                if store() ~= s or not me() then return end
                local guild, author = s.guilds[id], board.Owner(sender)
                local held = revisions(guild and guild.authors)
                -- Only they can say whether a copy of their own sheet is true: asked for it whole.
                if held[author] and not guild.authors[author].own then held[author] = 0 end
                whisper(sender, "get", held)
            end)
        end
    end
    if type(p.c) == "table" and channel == "WHISPER" then
        for i = 1, 3 do noteContact(p.c[i], id, GetServerTime() - DAY) end
    end
    if channel ~= "WHISPER" or p.r then
        local now = GetServerTime()
        if not replied[sender] or now - replied[sender] >= 60 then
            replied[sender] = now
            C_Timer.After(channel == "WHISPER" and 1 or math.random(1, 10), function()
                if store() == s then hello(sender) end
            end)
        end
    end
end
local function onOutside(action, p, id, name, sender, channel)
    if action == "hello" then
        onHello(p, id, sender, channel)
    elseif channel ~= "WHISPER" then
        logSync("drop", "Network", "%s from %s on %s  ·  read by whisper only", tostring(action), sender, channel)
    elseif action == "get" then
        local now = GetServerTime()
        if answered[sender] and now - answered[sender] < 30 then return end
        answered[sender] = now
        local sheets = newer(shared(), p)
        if sheets then whisper(sender, "sheets", sheets) end
    elseif action == "sheets" then
        if not asked[sender] or GetServerTime() - asked[sender] > 300 then
            logSync("drop", "Network", "sheets from %s  ·  not asked for", sender)
            return
        end
        local news = merge(id, name, p, sender)
        if news then
            local _, _, faction = me()
            local pass = {}
            for author, sheet in pairs(news) do pass[author] = { rev = sheet.rev, posts = sheet.posts, w = sheet.src, o = sheet.own } end
            board.Comm:Send(AREA, "sheets", { f = faction, g = id, n = name, s = pass, w = sender }, { newOnly = true })
        end
    end
end
comm.RegisterComm(Network, PREFIX, function(_, text, channel, sender)
    local own, _, faction = me()
    if not own or type(sender) ~= "string" or board.Owner(sender) == board.Owner() then return end
    if not HEARD_ON[channel] or #text > MAX_BYTES then
        logSync("drop", "Network", "from %s on %s  ·  %d bytes", sender, channel, #text)
        return
    end
    local raw = wire:DecodeForWoWAddonChannel(text)
    local ok, m
    if raw then ok, m = codec:Deserialize(raw) end
    if not ok or type(m) ~= "table" or type(m.v) ~= "number" or m.v >= VERSION + 1 or type(m.p) ~= "table"
        or not validGuild(m.g) or type(m.n) ~= "string" or board.Clean(m.n, 48) == "" then
        logSync("drop", "Network", "from %s on %s  ·  could not read", sender, channel)
        return
    end
    -- A guildmate's hello to others.
    if m.g == own then return end
    if m.f ~= faction then
        logSync("drop", "Network", "from %s on %s  ·  another faction", sender, channel)
        return
    end
    if board.Comm:OnRoster(sender) then
        logSync("drop", "Network", "from %s  ·  a guildmate speaking for another guild", sender)
        return
    end
    if bound(sender, m.g) then
        logSync("drop", "Network", "from %s  ·  spoke for another guild", sender)
        return
    end
    if belied(sender, board.Clean(m.n, 48)) then
        logSync("drop", "Network", "from %s  ·  not in the guild they name", sender)
        return
    end
    logSync("in", "Network", "%s from %s <%s>  ·  %s  ·  %d bytes", tostring(m.a), sender, board.Clean(m.n, 48), channel, #text)
    noteContact(sender, m.g)
    onOutside(m.a, m.p, m.g, m.n, sender, channel)
end)

----------------------------------------------------------------------
-- Inside: guildmates compare what they hold of other guilds
----------------------------------------------------------------------
local asker = board.Repair.Asker(120, 3)
local function send(action, payload, target)
    local _, _, faction = me()
    if not faction then return end
    payload.f = faction
    local bytes = board.Comm:Send(AREA, action, payload, { newOnly = true, target = target })
    if bytes then
        logSync("out", "Network", "guild %s%s  ·  %d bytes", action, target and ("  ·  to " .. target) or "", bytes)
    end
end
local function summarize()
    local s = store()
    if not s or not me() then return end
    prune(s)
    local d, c, n = {}, {}, 0
    for id, guild in pairs(s.guilds) do d[id] = digest(guild.authors) end
    for name, contact in pairs(s.contacts) do
        if n < 10 and (contact.fails or 0) == 0 and GetServerTime() - contact.at < DAY / 2 then
            c[name] = contact.g
            n = n + 1
        end
    end
    if next(d) or next(c) then send("sum", { d = d, c = c }) end
end
local function receive(action, p, sender, info)
    local own, _, faction = me()
    if not own or type(p) ~= "table" then return end
    if p.f ~= faction then
        logSync("drop", "Network", "guild %s from %s  ·  another faction", tostring(action), sender)
        return
    end
    if info.target and board.Owner(info.target) ~= board.Owner() then return end
    logSync("in", "Network", "guild %s from %s  ·  %d bytes", tostring(action), sender, info.bytes)
    local s = store()
    if action == "ask" then
        if askPending then return end
        askPending = true
        C_Timer.After(math.random(2, 12), function()
            askPending = nil
            summarize()
        end)
    elseif action == "sum" and type(p.d) == "table" then
        local n = 0
        for id, theirs in pairs(p.d) do
            n = n + 1
            if n > MAX_GUILDS then break end
            local held = s.guilds[id]
            if validGuild(id) and id ~= own and type(theirs) == "string" and theirs ~= digest(held and held.authors or {})
                and asker:Want(sender, id, theirs) then
                send("get", { g = id, r = revisions(held and held.authors) }, sender)
            end
        end
        if type(p.c) == "table" then
            n = 0
            for name, id in pairs(p.c) do
                n = n + 1
                if n > 10 then break end
                noteContact(name, id, GetServerTime() - DAY)
            end
        end
    elseif action == "get" and validGuild(p.g) and type(p.r) == "table" then
        local guild = s.guilds[p.g]
        local sheets = guild and newer(guild.authors, p.r, true)
        if sheets then send("sheets", { g = p.g, n = guild.name, s = sheets }, sender) end
    elseif action == "sheets" and validGuild(p.g) then
        local from = type(p.w) == "string" and p.w or nil
        if from and bound(from, p.g) then
            logSync("drop", "Network", "guild sheets of %s  ·  spoke for another guild", from)
            return
        end
        if from then
            noteContact(from, p.g, GetServerTime() - DAY)
            -- They spoke to a guildmate, which binds them here as well.
            local c = s.contacts[from]
            if c and c.g == p.g then c.heard = GetServerTime() end
        end
        merge(p.g, p.n, p.s, from, true)
    end
end
board.Comm:Register(AREA, { label = "Network", priority = "BULK", maxBytes = MAX_BYTES, handle = receive })

----------------------------------------------------------------------
-- When
----------------------------------------------------------------------
-- A contact who is offline: the client's line about it is hidden, as the player whispered nobody.
local function bounced(text)
    if type(text) ~= "string" or board.Comm.Secret(text) then return nil end
    local name = board.Comm.Named(text, ERR_CHAT_PLAYER_NOT_FOUND_S)
    local key = name and board.Owner(name)
    local at = key and whispered[key]
    return at and GetServerTime() - at <= 10 and key or nil
end
local function failed(key)
    -- A long message brings the line once for each of its parts.
    if failedAt[key] == whispered[key] then return end
    failedAt[key] = whispered[key]
    local s = store()
    for name, c in pairs(s and s.contacts or {}) do
        if board.Owner(name) == key then
            c.fails = (c.fails or 0) + 1
            if c.fails >= MAX_FAILS then s.contacts[name] = nil end
            return
        end
    end
end
local addFilter = ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
if addFilter then
    pcall(addFilter, "CHAT_MSG_SYSTEM", function(_, _, text) return bounced(text) ~= nil end)
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, text)
    if event == "CHAT_MSG_SYSTEM" then
        local key = bounced(text)
        if key then failed(key) end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        C_Timer.After(8, Network.CallNearby)
    elseif event == "GROUP_ROSTER_UPDATE" then
        C_Timer.After(3, Network.CallGroup)
    else
        C_Timer.After(math.random(20, 40), function()
            send("ask", {})
            Network.CallNearby()
            Network.CallGroup()
            Network.Reach(6)
        end)
    end
end)
for _, event in ipairs({ "PLAYER_LOGIN", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE", "CHAT_MSG_SYSTEM" }) do
    pcall(events.RegisterEvent, events, event)
end
C_Timer.NewTicker(NEAR_EVERY, Network.CallNearby)
C_Timer.NewTicker(REACH_EVERY, function() Network.Reach(4) end)
C_Timer.NewTicker(SUM_EVERY, summarize)
