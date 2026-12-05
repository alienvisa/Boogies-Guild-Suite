-- Run with Lua 5.1 from the repository root. Two guilds online at once, on the real AceComm and
-- ChatThrottleLib: a guild's sync data goes only to its current members.
strmatch = string.match
function table.wipe(t) for k in pairs(t) do t[k] = nil end return t end
local function noop() end
local FILES = { "Libs/LibStub", "Libs/CallbackHandler-1.0", "Libs/ChatThrottleLib", "Libs/AceComm-3.0",
    "Libs/LibSerialize", "Libs/LibDeflate", "Debug", "Version", "Comm", "Repair", "Bounty", "Sync",
    "Crafting/Client", "Crafting/ProfCatalogForever", "Crafting/Professions", "Crafting/ProfDirectory",
    "Crafting/ProfSync", "Crafting/CraftOrders", "Crafting/Sync", "Crafting/Page", "MemberGear" }
local now, timers, inbox, everyone, sent = 2000000, {}, {}, {}, {}
local NOT_FOUND = "No player named '%s' is currently playing."

local function fire(c, event, ...)
    for _, f in ipairs(c.frames) do
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end
local function client(first, surname, guild)
    local c = { guild = guild, name = first .. " " .. surname, full = first .. "-" .. surname, frames = {}, got = {},
        asks = 0, gear = { [16] = "|cff00ff00|Hitem:123:0|h[Sword]|h|r" } }
    local env
    local function frame()
        local f = { events = {}, scripts = {}, shown = false }
        function f:RegisterEvent(event) self.events[event] = true end
        function f:UnregisterAllEvents() self.events = {} end
        function f:SetScript(name, fn) self.scripts[name] = fn end
        function f:Show() self.shown = true end
        function f:Hide() self.shown = false end
        for _, m in ipairs({ "SetSize", "SetPoint", "SetAlpha", "SetUnit" }) do f[m] = noop end
        f.GetDisplayInfo = function() return 0 end
        c.frames[#c.frames + 1] = f
        return f
    end
    local function roster()
        if c.roster then return c.roster end
        local list = {}
        for _, p in ipairs(everyone) do if c.guild and p.guild == c.guild then list[#list + 1] = p.full end end
        return list
    end
    env = setmetatable({
        CreateFrame = frame, Enum = {}, geterrorhandler = function() return function(e) error(e, 0) end end,
        hooksecurefunc = noop, GetFramerate = function() return 60 end, Ambiguate = function(n) return n end,
        securecallfunction = function(fn, ...) return fn(...) end,
        -- As in the client, and unlike Lua 5.1's own, this hands its arguments on.
        xpcall = function(fn, handler, ...)
            local args, n = { ... }, select("#", ...)
            return xpcall(function() return fn(unpack(args, 1, n)) end, handler)
        end,
        C_ChatInfo = { RegisterAddonMessagePrefix = noop, SendChatMessage = noop,
            SendAddonMessage = function(prefix, text, channel, target)
                local packet = { from = c, guild = c.guild, prefix = prefix, text = text, channel = channel, to = target }
                sent[#sent + 1], inbox[#inbox + 1] = packet, packet
                return true
            end },
        GetServerTime = function() return math.floor(now) end, GetTime = function() return now end,
        UnitFullName = function() return first, surname end,
        IsInGuild = function() return c.guild ~= nil end, GetGuildInfo = function() return c.guild and "Guild " .. c.guild end,
        GetRealmName = function() return "Forever" end, C_Club = { GetGuildClubId = function() return c.guild end },
        C_AddOns = { GetAddOnMetadata = function() return "0.14.0" end },
        C_GuildInfo = { GuildRoster = function() c.asks = c.asks + 1 end },
        GetProfessions = function() return 1 end,
        GetProfessionInfo = function() return "Alchemy", nil, 150, 150, nil, nil, 171 end,
        IsPlayerSpell = function(id) return id == 2329 end,
        GetNumGuildMembers = function() return #roster() end, GetGuildRosterInfo = function(i) return roster()[i] end,
        GetInventoryItemLink = function(_, slot) return c.gear[slot] end, GetInventoryItemID = function() return nil end,
        UnitRace = function() return "Human", "Human", 1 end, UnitSex = function() return 2 end,
        GetMoney = function() return 100 end, date = os.date, print = noop,
        issecretvalue = function(v) return v ~= nil and v == c.secret end,
        ERR_CHAT_PLAYER_NOT_FOUND_S = NOT_FOUND, ERR_GUILD_LEAVE_S = "%s has left the guild.",
        ERR_GUILD_REMOVE_SS = "%s has been kicked out of the guild by %s.", ERR_GUILD_JOIN_S = "%s has joined the guild.",
        C_Timer = { NewTicker = function(every, fn)
            local function again() fn() timers[#timers + 1] = { at = now + every, fn = again } end
            timers[#timers + 1] = { at = now + every, fn = again }
        end, After = function(delay, fn) timers[#timers + 1] = { at = now + delay, fn = fn } end },
    }, { __index = _G })
    env._G = env
    c.env = env
    for _, file in ipairs(FILES) do
        local chunk = assert(loadfile("BoogiesGuildSuite/" .. file .. ".lua"))
        setfenv(chunk, env)("BoogiesGuildSuite", c)
    end
    -- Everything that reaches this client, whole.
    c.codec, c.wire = env.LibStub("EVRFeatures-LibSerialize"), env.LibStub("LibDeflate")
    c.spy = {}
    -- Compressed or not (Comm.lua sends a long message compressed to copies that read it).
    for _, prefix in ipairs({ "EVRSync2", "EVRSyncZ" }) do
        env.LibStub("AceComm-3.0").RegisterComm(c.spy, prefix, function(_, text, channel, sender)
            local raw = c.wire:DecodeForWoWAddonChannel(text)
            if raw and prefix == "EVRSyncZ" then raw = c.wire:DecompressDeflate(raw) end
            local ok, m = c.codec:Deserialize(raw)
            if not ok and c.cutShort then return end
            assert(ok)
            c.got[#c.got + 1] = { m = m, channel = channel, from = sender, guild = c.guild }
        end)
    end
    everyone[#everyone + 1] = c
    return c
end

local function deliver()
    while #inbox > 0 do
        local p = table.remove(inbox, 1)
        local found
        for _, c in ipairs(everyone) do
            if p.channel == "GUILD" and p.guild and c.guild == p.guild or p.channel == "WHISPER" and p.to == c.full then
                found = true
                -- The one rule this file is about.
                assert(not (p.channel == "WHISPER" and (p.prefix == "EVRSync2" or p.prefix == "EVRSyncZ") and not p.forged)
                    or c.guild == p.guild,
                    p.from.name .. " whispered " .. c.name .. " of another guild")
                fire(c, "CHAT_MSG_ADDON", p.prefix, p.text, p.channel, p.from.full)
            end
        end
        if p.channel == "WHISPER" and not found then fire(p.from, "CHAT_MSG_SYSTEM", NOT_FOUND:format(p.to)) end
    end
end
local function pass(seconds)
    local stop = now + seconds
    while now < stop do
        now = now + 0.1
        for i = #timers, 1, -1 do
            local t = timers[i]
            if t.at <= now then
                table.remove(timers, i)
                t.fn()
            end
        end
        for _, c in ipairs(everyone) do
            for _, f in ipairs(c.frames) do
                if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.1) end
            end
        end
        deliver()
    end
end
local function logged(c, pattern)
    local n = 0
    for _, line in ipairs(c.DebugLog.Lines()) do if line:find(pattern) then n = n + 1 end end
    return n
end
local function join(c, guild, quietly)
    c.guild = guild
    if not quietly then fire(c, "PLAYER_GUILD_UPDATE") end
end
-- Messages `c` got since `mark` in an area and action.
local function got(c, mark, area, action)
    local n = 0
    for i = mark + 1, #c.got do
        local m = c.got[i].m
        if m.d == area and (not action or m.a == action) then n = n + 1 end
    end
    return n
end
-- Parts sent since `mark` by `c`, on `channel`.
local function parts(c, mark, channel)
    local n = 0
    for i = mark + 1, #sent do
        if sent[i].from == c and (not channel or sent[i].channel == channel) then n = n + 1 end
    end
    return n
end
local function forge(from, to, channel, message)
    local text = string.char(4) .. from.wire:EncodeForWoWAddonChannel(from.codec:Serialize(message))
    inbox[#inbox + 1] = { from = from, guild = from.guild, prefix = "EVRSync2", text = text, channel = channel,
        to = to.full, forged = true }
    deliver()
end

local anna, bob, cara = client("Anna", "Lemon", 7), client("Bob", "Lemon", 7), client("Cara", "Lemon", 7)
local dan, eve = client("Dan", "Lime", 9), client("Eve", "Lime", 9)
for _, c in ipairs(everyone) do fire(c, "PLAYER_LOGIN") fire(c, "PLAYER_ENTERING_WORLD") end
assert(not anna:Post("Target One", 100, "", "kos", "Horde", ""))
assert(not dan:Post("Target Two", 100, "", "kos", "Horde", ""))
pass(200)

-- Each guild shared with itself, and only with itself.
assert(bob.Profile.Get(anna.name) and bob.Records()[anna.name] and bob.Crafting.Professions:Get(anna.name))
assert(eve.Profile.Get(dan.name) and eve.Records()[dan.name] and eve.Crafting.Professions:Get(dan.name))
for _, c in ipairs(everyone) do
    for _, other in ipairs(everyone) do
        if other.guild ~= c.guild then
            assert(not c.Profile.Get(other.name) and not c.Records()[other.name] and not c.Crafting.Professions:Get(other.name))
        end
    end
    for _, g in ipairs(c.got) do assert(g.m.g == tostring(g.guild)) end
end
assert(anna.Comm:WhisperName(bob.name) == "Bob-Lemon" and not anna.Comm:WhisperName(dan.name))

-- Someone outside is neither read nor answered, whatever they claim.
local mark = #anna.got
local sentMark = #sent
forge(dan, anna, "WHISPER", { v = 2, g = "7", d = "memberGear", a = "request", p = {}, c = { memberGear = 1 } })
forge(dan, anna, "WHISPER", { v = 2, g = "7", d = "bounty", a = "get", p = anna.name })
pass(10)
assert(logged(anna, "whisper from Dan%-Lime  ·  not in the guild") == 2 and parts(anna, sentMark, "WHISPER") == 0)
assert(not anna.Comm:PeerCaps(dan.name) and not anna.Comm:WhisperName(dan.name))
-- A member's whisper about another guild is not read either.
forge(bob, anna, "WHISPER", { v = 2, g = "9", d = "memberGear", a = "request", p = {} })
-- A long message missing its end: the log says it was cut short.
do
    local whole = bob.codec:Serialize({ v = 2, g = "7", d = "memberGear", a = "gear", p = { items = { 1, 2, 3 }, time = 5 } })
    inbox[#inbox + 1] = { from = bob, guild = bob.guild, prefix = "EVRSync2", channel = "WHISPER", to = anna.full, forged = true,
        text = string.char(4) .. bob.wire:EncodeForWoWAddonChannel(whole:sub(1, #whole - 6)) }
    anna.cutShort = true
    deliver()
    anna.cutShort = nil
    assert(logged(anna, "could not read: it arrived cut short: a part of it was lost on the way") == 1)
end
assert(logged(anna, "from Bob%-Lemon  ·  another guild") == 1)
assert(anna.Comm:Supports(bob.name, "memberGear"))

-- A member who leaves stops counting at once, though the roster still names them.
anna.roster = { anna.full, bob.full, cara.full }
join(bob, nil)
pass(20)
local asks = anna.asks
fire(anna, "CHAT_MSG_SYSTEM", "Bob Lemon has left the guild.")
assert(anna.asks == asks + 1 and not anna.Comm:WhisperName(bob.name) and not anna.Comm:PeerCaps(bob.name))
sentMark = #sent
assert(anna.Comm:Send("bounty", "sheet", { rev = 1, posts = {} }, { target = bob.name }) == nil and parts(anna, sentMark) == 0)
forge(bob, anna, "WHISPER", { v = 2, g = "7", d = "bounty", a = "get", p = anna.name })
assert(logged(anna, "whisper from Bob%-Lemon  ·  not in the guild") == 1)
-- They join again: heard on the guild channel they count once more.
join(bob, 7, true)
now = now + 15
fire(anna, "CHAT_MSG_SYSTEM", "Bob Lemon has joined the guild.")
assert(anna.asks == asks + 2)
forge(bob, anna, "WHISPER", { v = 2, g = "7", d = "bounty", a = "hello", p = false })
assert(logged(anna, "whisper from Bob%-Lemon  ·  not in the guild") == 1, "on the roster, read")
assert(not anna.Comm:WhisperName(bob.name), "not before they are heard")
pass(1300)
assert(anna.Comm:WhisperName(bob.name) == "Bob-Lemon")
-- Removed by someone else: the one removed is the first name, in any order a language puts it.
fire(anna, "CHAT_MSG_SYSTEM", "Bob Lemon has been kicked out of the guild by Cara Lemon.")
assert(not anna.Comm:WhisperName(bob.name) and anna.Comm:WhisperName(cara.name) == "Cara-Lemon")
pass(1300)
anna.env.ERR_GUILD_REMOVE_SS = "%2$s entfernt: %1$s (Gilde)."
fire(anna, "CHAT_MSG_SYSTEM", "Cara Lemon entfernt: Bob Lemon (Gilde).")
assert(not anna.Comm:WhisperName(bob.name) and anna.Comm:WhisperName(cara.name) == "Cara-Lemon")
pass(1300)
-- Heard on the channel again without a "joined" message.
assert(anna.Comm:WhisperName(bob.name))
-- Other messages, and ones the client keeps secret, mean nothing.
anna.secret = "Bob Lemon has left the guild."
fire(anna, "CHAT_MSG_SYSTEM", anna.secret)
fire(anna, "CHAT_MSG_SYSTEM", "Bob Lemon has left the guilds.")
assert(anna.Comm:WhisperName(bob.name))
anna.secret = nil

-- Off the roster without a word: guild channel only, and the roster is asked for, now and then.
anna.roster = { anna.full, cara.full }
pass(20)
asks = anna.asks
assert(not anna.Comm:WhisperName(bob.name) and not anna.Comm:WhisperName(bob.name) and anna.asks == asks + 1)
now = now + 15
assert(not anna.Comm:WhisperName(bob.name) and anna.asks == asks + 2)
sentMark = #sent
assert(anna.Comm:Send("bounty", "hello", false, { target = bob.name }))
pass(1)
assert(parts(anna, sentMark, "WHISPER") == 0 and parts(anna, sentMark, "GUILD") > 0)
forge(bob, anna, "WHISPER", { v = 2, g = "7", d = "bounty", a = "hello", p = false })
assert(logged(anna, "whisper from Bob%-Lemon  ·  not in the guild") == 2)
-- A name kept secret is not compared.
anna.roster = { anna.full, bob.full }
anna.secret = bob.full
assert(not anna.Comm:WhisperName(bob.name))
anna.secret = nil
-- Someone new on the channel: the roster is asked for.
anna.roster = nil
pass(20)
anna.roster = { anna.full, cara.full }
asks = anna.asks
forge(bob, anna, "GUILD", { v = 2, g = "7", d = "bounty", a = "hello", p = false })
assert(anna.asks == asks + 1)
-- The roster has not loaded: those heard on the channel count, others do not.
anna.roster = {}
assert(anna.Comm:WhisperName(bob.name) == "Bob-Lemon")
forge(dan, anna, "WHISPER", { v = 2, g = "7", d = "bounty", a = "hello", p = false })
assert(logged(anna, "whisper from Dan%-Lime  ·  not in the guild") == 3)
anna.roster = nil
pass(20)

-- A whisper still in the queue when its target leaves is not sent, the rest of the queue is.
local function big(seed)
    local items = {}
    for i = 1, 400 do items[i] = (seed * 7919 + i * 104729) % 2000000000 end
    return { items = items }
end
local function busy(c) c.env.ChatThrottleLib:UpdateAvail() c.env.ChatThrottleLib.avail = 0 end
anna.Comm:Register("test", { label = "Test", priority = "BULK", handle = noop })
busy(anna)
mark = #cara.got
sentMark = #sent
assert(anna.Comm:Send("test", "one", big(1), { target = bob.name }))
assert(anna.Comm:Send("test", "all", big(2)))
pass(0.5)
local before = parts(anna, sentMark, "WHISPER")
fire(anna, "CHAT_MSG_SYSTEM", "Bob Lemon has left the guild.")
pass(60)
assert(parts(anna, sentMark, "WHISPER") == before and got(cara, mark, "test", "all") == 1)
assert(got(bob, 0, "test", "one") == 0 and logged(anna, "queued message  ·  Bob Lemon is not in the guild now") == 1)
pass(1300)
busy(anna)
mark = #bob.got
assert(anna.Comm:WhisperName(bob.name) and anna.Comm:Send("test", "one", big(3), { target = bob.name }))
pass(60)
assert(got(bob, mark, "test", "one") == 1, "a member's whisper gets through the queue")

-- Anna moves to the other guild, with messages to her old one in the queue, requests of its
-- members to answer, and no event to say so.
assert(dan.Comm:WhisperName(eve.name))
busy(anna)
mark, sentMark = #dan.got, #sent
anna.gear[16] = "|cff00ff00|Hitem:999:0|h[Axe]|h|r"
assert(anna.Comm:Send("test", "old", big(4)))
assert(anna.Comm:Send("bounty", "sheet", anna.Records()[anna.name]))
-- Long, they wait compressed.
local queue = anna.env.ChatThrottleLib.Prio.BULK.ByName.EVRSyncZ
assert(#queue > 5)
local checked = queue[1].f
assert(anna.Comm:Send("test", "again", big(5)) and queue[1].f == checked, "checked once")
-- An older copy was heard: messages to it wait in the queue too.
local text = string.char(4) .. bob.wire:EncodeForWoWAddonChannel(bob.codec:Serialize("7", "hello", false, "0.9.0"))
fire(anna, "CHAT_MSG_ADDON", "EVRBounty1", text, "GUILD", bob.full)
assert(anna.Comm:SendsLegacy() and anna.Comm:Send("bounty", "revision", 4242))
assert(#anna.env.ChatThrottleLib.Prio.NORMAL.ByName.EVRBounty1 > 0)
forge(bob, anna, "WHISPER", { v = 2, g = "7", d = "memberGear", a = "request", p = {} })
forge(bob, anna, "WHISPER", { v = 2, g = "7", d = "bounty", a = "get", p = anna.name })
anna.Comm:Send("test", "bounced", {}, { target = bob.name })
fire(anna, "CHAT_MSG_SYSTEM", "Cara Lemon has left the guild.")
anna.Comm:Send("test", "bounced", {}, { target = bob.name })
join(anna, 9, true)
fire(anna, "CHAT_MSG_SYSTEM", NOT_FOUND:format(bob.full))   -- before anything else notices the change
for _, name in ipairs({ bob.name, cara.name }) do
    assert(not anna.Comm:WhisperName(name) and not anna.Comm:PeerCaps(name) and not anna.Comm:Supports(name, "bounty"))
end
fire(anna, "CHAT_MSG_SYSTEM", NOT_FOUND:format(bob.full))
pass(30)
for i = mark + 1, #dan.got do assert(dan.got[i].m.g == "9") end
for i = sentMark + 1, #sent do assert(sent[i].from ~= anna or sent[i].channel ~= "WHISPER") end
for i = sentMark + 1, #sent do
    local p = sent[i]
    local raw = p.from == anna and p.guild == 9 and p.prefix == "EVRBounty1" and dan.wire:DecodeForWoWAddonChannel((p.text:gsub("^%c", "", 1)))
    local ok, guild = dan.codec:Deserialize(raw or "")
    assert(not raw or (ok and guild == "9"), "an old-format message to the old guild went out in the new one")
end
assert(got(dan, mark, "test") == 0 and logged(dan, "another guild") == 0)
assert(logged(anna, "queued message  ·  not in that guild now") >= 2)
for i = sentMark + 1, #sent do
    local p = sent[i]
    if p.from == anna and p.guild == 9 and p.text:find("^[\002\003]") then
        local started
        for j = i - 1, sentMark + 1, -1 do
            local q = sent[j]
            if q.from == anna and q.guild == 9 and q.prefix == p.prefix and q.text:find("^\001") then started = true end
        end
        assert(started, "a part of a message to the old guild went out in the new one")
    end
end
-- One who left the old guild is a member like any other in the new one.
join(cara, 9, true)
local outside = logged(anna, "whisper from Cara%-Lemon  ·  not in the guild")
forge(cara, anna, "WHISPER", { v = 2, g = "9", d = "bounty", a = "hello", p = false })
assert(logged(anna, "whisper from Cara%-Lemon  ·  not in the guild") == outside)
join(cara, 7, true)
-- Older copies in the new guild are looked for afresh, and the new guild hears what she reads.
assert(anna.Comm:SendsLegacy())
local said
anna.Comm:Send("test", "hello", {})
pass(5)
for i = mark + 1, #dan.got do said = said or dan.got[i].from == anna.full and dan.got[i].m.c end
assert(said)
-- Once the event comes she shares with her new guild, and not a thing from the old one.
fire(anna, "PLAYER_GUILD_UPDATE")
pass(900)
assert(dan.Profile.Get(anna.name) and dan.Profile.Get(anna.name).items[16] == "item:999:0")
assert(not dan.Profile.Get(bob.name) and not dan.Records()[bob.name] and not dan.Crafting.Professions:Get(bob.name))
assert(not (dan.Records()[anna.name] and #dan.Records()[anna.name].posts > 0), "her listing belongs to the old guild")
assert(bob.Profile.Get(anna.name).items[16] ~= "item:999:0")
assert(anna.Comm:WhisperName(dan.name) == "Dan-Lime" and not anna.Comm:WhisperName(bob.name))
for i = mark + 1, #dan.got do
    local g = dan.got[i]
    assert(g.m.g == "9" and not (g.m.to and g.m.to:find("Lemon") and g.m.to ~= anna.name))
end

-- What the old guild's records said is not sent on under the new guild's name: the copy binds to
-- the new guild first.
local orders = {}
mark = #dan.got
join(anna, 7, true)
anna.Crafting.SyncService:Publish("craftorder", "have", { l = orders })
pass(2)
assert(got(bob, 0, "craftorder", "have") == 0 and anna.Crafting.guild == "7")
anna.Crafting.SyncService:Publish("craftorder", "have", { l = orders })
pass(2)
assert(got(bob, 0, "craftorder", "have") == 1)

-- Asking and answering belong to one guild.
local asker = anna.Repair.Asker(1000)
assert(asker:Want(bob.name, "x", 1) and not asker:Want(bob.name, "x", 1) and asker:Asked(bob.name, "x") == 1)
local flushed = 0
local gather = anna.Repair.Gather(3, function(_, to) flushed = flushed + 1; assert(to == dan.name) end)
gather:Add(bob.full)
join(anna, 9, true)
assert(asker:Asked(bob.name, "x") == nil and asker:Want(bob.name, "x", 1))
pass(1)
gather:Add(dan.full)
pass(2.5)
assert(flushed == 0)
pass(1)
assert(flushed == 1)
gather:Add(dan.full)
join(anna, 7, true)
pass(5)
assert(flushed == 1)

-- A request for recipes still waiting when the guild changes is not sent.
join(anna, 7)
pass(120)
local before_ask = logged(anna, "Bob Lemon's recipes changed on 1 lines")
anna.Crafting.ProfSync:OnSummary(bob.name, bob.full, { [171] = { r = 10, m = 75, h = 1234, n = 3 } })
assert(logged(anna, "Bob Lemon's recipes changed on 1 lines") == before_ask + 1)
sentMark = #sent
join(anna, 9)
anna.Crafting.db.professions[bob.name] = { profs = { [171] = { r = 10, m = 75, h = 1234 } } }
local realAsked = anna.Crafting.ProfSync.asker.Asked
anna.Crafting.ProfSync.asker.Asked = function() return 1234 end
mark = #dan.got
pass(8)
assert(got(dan, mark, "prof", "req") == 0)
anna.Crafting.ProfSync.asker.Asked = realAsked

-- A guild not bound yet has no other guild's records: the message that binds it goes out.
join(anna, nil)
join(anna, 9, true)
mark = #dan.got
anna.Crafting.SyncService:Publish("craftorder", "have", { l = orders })
pass(1)
assert(got(dan, mark, "craftorder", "have") == 1)

-- Without a guild nothing is sent, read or whispered.
pass(4000)
join(anna, nil)
pass(60)
local dropped = logged(anna, "from Dan%-Lime  ·  another guild")
sentMark = #sent
assert(not anna.Comm:WhisperName(dan.name) and not anna.Comm:PeerCaps(dan.name))
assert(anna.Comm:Send("bounty", "hello", false) == nil)
forge(dan, anna, "WHISPER", { v = 2, d = "bounty", a = "hello", p = false })
text = string.char(4) .. dan.wire:EncodeForWoWAddonChannel(dan.codec:Serialize({ v = 2, d = "bounty", a = "hello", p = false }))
fire(anna, "CHAT_MSG_ADDON", "EVRSync2", text, "GUILD", dan.full)
assert(logged(anna, "from Dan%-Lime  ·  another guild") == dropped + 1)
pass(60)
assert(parts(anna, sentMark) == 0)
-- Back in the same guild it knows its members as before.
join(anna, 9)
assert(anna.Comm:WhisperName(dan.name) == "Dan-Lime")

-- Another guild may have older copies online.
assert(not anna.Comm:SendsLegacy())
join(anna, 7)
assert(anna.Comm:SendsLegacy())

-- A send queue this copy does not know is left alone.
local odd = { { f = "send" } }
anna.env.ChatThrottleLib = { Prio = { NORMAL = { ByName = { EVRSync2 = odd } } } }
assert(anna.Comm:Send("bounty", "hello", false) and odd[1].f == "send")
anna.env.ChatThrottleLib = nil
assert(anna.Comm:Send("bounty", "hello", false))
pass(5)
print("Guild privacy: two guilds, outsiders, leaving, removal, rosters, queued messages, bounces and changing guild passed.")
