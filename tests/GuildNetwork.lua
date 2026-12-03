-- Run with Lua 5.1 from the repository root. Bounties between guilds of one faction, on the real
-- AceComm and ChatThrottleLib: meeting, contacts, passing on, withdrawal, and what must not travel.
strmatch = string.match
function table.wipe(t) for k in pairs(t) do t[k] = nil end return t end
local function noop() end
local FILES = { "Libs/LibStub", "Libs/CallbackHandler-1.0", "Libs/ChatThrottleLib", "Libs/AceComm-3.0",
    "Libs/LibSerialize", "Libs/LibDeflate", "Debug", "Version", "Comm", "Repair", "Bounty", "Sync", "Network",
    "Crafting/Client", "Crafting/ProfCatalogForever", "Crafting/Professions", "Crafting/ProfDirectory",
    "Crafting/ProfSync", "Crafting/CraftOrders", "Crafting/Sync", "Crafting/Page", "MemberGear" }
local now, timers, inbox, everyone, sent = 2000000, {}, {}, {}, {}
local NOT_FOUND = "No player named '%s' is currently playing."

local function fire(c, event, ...)
    for _, f in ipairs(c.frames) do
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end
local function client(first, surname, guild, faction)
    local c = { first = first, surname = surname, faction = faction or "Horde", near = true, filters = {}, options = {}, guild = guild, name = first .. " " .. surname, full = first .. "-" .. surname, frames = {}, got = {},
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
                if c.refuse == channel then return 4 end
                if c.offline then return true end
                local packet = { from = c, guild = c.guild, prefix = prefix, text = text, channel = channel, to = target }
                sent[#sent + 1], inbox[#inbox + 1] = packet, packet
                return true
            end },
        GetServerTime = function() return math.floor(now) end, GetTime = function() return now end,
        UnitFullName = function(unit)
            if unit ~= "player" then
                local p = c.units and c.units[unit]
                return p and p.first, p and p.surname
            end
            return first, surname
        end,
        UnitFactionGroup = function() return c.faction end, IsInInstance = function() return c.instance == true end,
        IsInGroup = function() return c.group ~= nil end, IsInRaid = function() return c.raid == true end,
        ChatFrame_AddMessageEventFilter = function(_, fn) c.filters[#c.filters + 1] = fn end,
        IsInGuild = function() return c.guild ~= nil end, GetGuildInfo = function(unit)
            local p = unit == "player" and c or c.units and c.units[unit]
            return p and p.guild and "Guild " .. p.guild
        end,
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
    c.Options = { Get = function(key) return c.options[key] end }
    c.net = {}
    env.LibStub("AceComm-3.0").RegisterComm(c.net, "BGSNet1", function(_, text, channel, sender)
        local ok, m = c.codec:Deserialize(c.wire:DecodeForWoWAddonChannel(text))
        if ok then c.net[#c.net + 1] = { m = m, channel = channel, from = sender } end
    end)
    c.codec, c.wire = env.LibStub("EVRFeatures-LibSerialize"), env.LibStub("LibDeflate")
    c.spy = {}
    env.LibStub("AceComm-3.0").RegisterComm(c.spy, "EVRSync2", function(_, text, channel, sender)
        local ok, m = c.codec:Deserialize(c.wire:DecodeForWoWAddonChannel(text))
        assert(ok)
        c.got[#c.got + 1] = { m = m, channel = channel, from = sender, guild = c.guild }
    end)
    everyone[#everyone + 1] = c
    return c
end

local function deliver()
    while #inbox > 0 do
        local p = table.remove(inbox, 1)
        local found
        for _, c in ipairs(everyone) do
            if p.channel == "GUILD" and p.guild and c.guild == p.guild or p.channel == "WHISPER" and p.to == c.full and not c.offline
                or p.channel == "YELL" and c.near and p.from.near or p.channel == "PARTY" and p.from.group and c.group == p.from.group then
                found = true
                assert(not (p.channel == "WHISPER" and p.prefix == "EVRSync2" and not p.forged) or c.guild == p.guild,
                    p.from.name .. " whispered " .. c.name .. " of another guild")
                fire(c, "CHAT_MSG_ADDON", p.prefix, p.text, p.channel, p.from.full)
            end
        end
        if p.channel == "WHISPER" and not found then
            local text, hidden = NOT_FOUND:format(p.to), false
            for _, filter in ipairs(p.from.filters) do hidden = hidden or filter(nil, "CHAT_MSG_SYSTEM", text) end
            p.from.seen = (p.from.seen or 0) + (hidden and 0 or 1)
            fire(p.from, "CHAT_MSG_SYSTEM", text)
        end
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
local function forge(from, to, channel, message, prefix)
    local text = string.char(4) .. from.wire:EncodeForWoWAddonChannel(from.codec:Serialize(message))
    inbox[#inbox + 1] = { from = from, guild = from.guild, prefix = prefix or "EVRSync2", text = text, channel = channel,
        to = to.full, forged = true }
    deliver()
end

local NET = "BGSNet1"
local function login(c) fire(c, "PLAYER_LOGIN") fire(c, "PLAYER_ENTERING_WORLD") end
-- The posts `c` sees of `guild` on its board: { "author: target", ... }.
local function sees(c, guild)
    local out = {}
    for _, b in ipairs(c.Network.Bounties()) do
        if b.guild == "Guild " .. guild then out[#out + 1] = b.author .. ": " .. b.post.target end
    end
    table.sort(out)
    return table.concat(out, ", ")
end
local function msg(c, guild, faction, action, payload)
    return { v = 1, f = faction, g = tostring(guild), n = "Guild " .. guild, a = action, p = payload }
end
local function bucket(c) return c.env.BoogiesGuildSuiteNetwork["Forever-" .. c.faction] end

local anna, bob = client("Anna", "Lemon", 7), client("Bob", "Lemon", 7)
local dan, eve = client("Dan", "Lime", 9), client("Eve", "Lime", 9)
local ally = client("Alma", "Plum", 11, "Alliance")
for _, c in ipairs(everyone) do c.near = false login(c) end
assert(not anna:Post("Shared One", 100, "why", "kos", "Alliance", ""))
assert(not anna:Post("Guild Only", 100, "", "kos", "Alliance", "", true))
assert(not bob:Post("Quiet", 100, "", "kos", "Alliance", "", true))
pass(120)
assert(#bob.Records()[anna.name].posts == 2)
assert(sees(dan, 7) == "", "nobody has met")

-- Anna and Dan pass each other, with an Alliance player nearby too. Dan's guild gets the shared
-- post, with its guild and poster, and nothing else.
anna.near, dan.near, ally.near = true, true, true
anna.Network.CallNearby()
pass(60)
assert(sees(dan, 7) == "Anna Lemon: Shared One")
assert(sees(eve, 7) == "Anna Lemon: Shared One", "passed on to the guild")
local held = bucket(dan).guilds["7"]
assert(held.name == "Guild 7" and not held.authors[bob.name] and #held.authors[anna.name].posts == 1)
local post = held.authors[anna.name].posts[1]
assert(post.reward == "0g 1s 0c" and post.reason == "why" and post.mode == "kos" and post.faction == "Alliance")
for _, p in ipairs(dan.net) do assert(not p.m.p.s) end
-- The Alliance neither keeps, answers nor asks.
assert(#ally.net > 0 and #ally.Network.Bounties() == 0 and logged(ally, "another faction") > 0)
for _, p in ipairs(sent) do assert(p.from ~= ally or p.prefix ~= NET or p.channel == "YELL") end
for _, c in ipairs({ anna, bob, dan, eve }) do assert(not c.env.BoogiesGuildSuiteNetwork["Forever-Alliance"]) end
-- Nothing but whispers carried bounties.
for _, c in ipairs(everyone) do
    for _, p in ipairs(c.net) do assert(p.m.a == "hello" or p.channel == "WHISPER") end
end
anna.near, dan.near, ally.near = false, false, false

-- They are contacts now, and so are the guildmates of both: a new post goes out by whisper.
pass(1300)
assert(bucket(bob).contacts[dan.full], "contacts are shared in the guild")
assert(not anna:Post("Shared Two", 5, "", "camp", "Alliance", ""))
pass(60)
assert(sees(dan, 7) == "Anna Lemon: Shared One, Anna Lemon: Shared Two" and sees(eve, 7) == sees(dan, 7))
assert(not dan:Post("Lime One", 5, "", "camp", "Alliance", ""))
pass(60)
assert(sees(anna, 9) == "Dan Lime: Lime One" and sees(bob, 9) == sees(anna, 9))
-- A withdrawal reaches them too, down to the last post.
anna:Withdraw(anna.Records()[anna.name].posts[1])
pass(60)
assert(sees(dan, 7) == "Anna Lemon: Shared One" and sees(eve, 7) == sees(dan, 7))
for _, p in ipairs({ unpack(anna.Records()[anna.name].posts) }) do
    if p.shared then anna:Withdraw(p) end
end
pass(60)
assert(sees(dan, 7) == "" and sees(eve, 7) == "" and #anna.Records()[anna.name].posts == 1)
assert(not anna:Post("Shared Three", 5, "", "camp", "Alliance", ""))
pass(60)

-- A guildmate who was away catches up from the guild, without meeting anyone.
local finn = client("Finn", "Lime", 9)
finn.near = false
login(finn)
pass(400)
assert(sees(finn, 7) == "Anna Lemon: Shared Three")
-- A group with someone of another guild is a meeting.
local gail = client("Gail", "Pear", 13)
gail.near = false
login(gail)
pass(200)
assert(#gail.Network.Bounties() == 0)
gail.group, bob.group = 1, 1
fire(gail, "GROUP_ROSTER_UPDATE")
pass(60)
assert(sees(gail, 7) == "Anna Lemon: Shared Three" and sees(gail, 9) == "", "a member speaks for their own guild only")
gail.group, bob.group = nil, nil

-- A contact who is offline: the client's line is hidden, and they are given up in the end.
for _, c in ipairs({ dan, eve, finn }) do c.offline = true end
local seen = bob.seen or 0
for _ = 1, 130 do pass(600) bob.Network.Reach(6) end
assert((bob.seen or 0) == seen and not bucket(bob).contacts[dan.full])
for _, c in ipairs({ dan, eve, finn }) do c.offline = nil end
-- The player's own whisper to someone offline says so.
for _, filter in ipairs(bob.filters) do assert(not filter(nil, "CHAT_MSG_SYSTEM", NOT_FOUND:format("Someone-Else"))) end
pass(20)
for _, filter in ipairs(bob.filters) do assert(not filter(nil, "CHAT_MSG_SYSTEM", NOT_FOUND:format(dan.full))) end

-- What must not be believed.
local good = { rev = math.floor(now) - 10, posts = { { target = "Forged", faction = "Alliance", reward = "1g", mode = "kos", time = math.floor(now) - 10 } } }
local function sheets(author) return { [author or "Mallory Fig"] = good } end
local mallory = client("Mallory", "Fig", 21)
mallory.near = false
-- Not asked for.
forge(mallory, anna, "WHISPER", msg(mallory, 21, "Horde", "sheets", sheets()), NET)
assert(sees(anna, 21) == "" and logged(anna, "sheets from Mallory%-Fig  ·  not asked for") == 1)
-- Another faction, a guildmate's name for another guild, the guild's own data from outside.
forge(mallory, anna, "WHISPER", msg(mallory, 21, "Alliance", "hello", { d = "AB", r = true }), NET)
assert(logged(anna, "from Mallory%-Fig on WHISPER  ·  another faction") == 1)
forge(bob, anna, "WHISPER", msg(bob, 21, "Horde", "hello", { d = "AB" }), NET)
assert(logged(anna, "a guildmate speaking for another guild") == 1 and not bucket(anna).contacts[bob.full])
local mark = #sent
forge(mallory, anna, "WHISPER", msg(mallory, 7, "Horde", "get", {}), NET)
pass(15)
for i = mark + 1, #sent do assert(sent[i].from ~= anna or sent[i].channel ~= "WHISPER" or sent[i].to ~= mallory.full) end
-- Bounties are asked for and answered by whisper only.
forge(mallory, anna, "YELL", msg(mallory, 21, "Horde", "get", {}), NET)
anna.near, mallory.near = true, true
inbox[#inbox + 1] = { from = mallory, guild = 21, prefix = NET, channel = "YELL", forged = true,
    text = string.char(4) .. mallory.wire:EncodeForWoWAddonChannel(mallory.codec:Serialize(msg(mallory, 21, "Horde", "get", {}))) }
deliver()
anna.near, mallory.near = false, false
assert(logged(anna, "get from Mallory%-Fig on YELL  ·  read by whisper only") == 1)
-- Not a message.
for _, bad in ipairs({ { v = 1 }, { v = 2, f = "Horde", g = "21", n = "x", a = "hello", p = {} },
    { v = 1, f = "Horde", g = "x", n = "x", a = "hello", p = {} }, { v = 1, f = "Horde", g = "21", n = "||", a = "hello", p = {} },
    { v = 1, f = "Horde", g = "21", n = "x", a = "hello" } }) do
    forge(mallory, anna, "WHISPER", bad, NET)
end
assert(logged(anna, "from Mallory%-Fig on WHISPER  ·  could not read") == 5)
-- Asked for: only valid sheets are kept, and a name cannot carry markup.
mallory.offline = true
forge(mallory, anna, "WHISPER", msg(mallory, 21, "Horde", "hello", { d = "ABCD", c = { "Friend-Fig", "Bad|Name", 7, "Fourth-Fig" } }), NET)
pass(6)
assert(bucket(anna).contacts["Friend-Fig"] and not bucket(anna).contacts["Bad|Name"] and not bucket(anna).contacts["Fourth-Fig"])
forge(mallory, anna, "WHISPER", msg(mallory, 21, "Horde", "sheets", {
    ["Mallory Fig"] = good, ["Bad|r Fig"] = good, ["Late Fig"] = { rev = math.floor(now) + 4000, posts = {} }, [7] = good,
    ["None Fig"] = "x", ["Mode Fig"] = { rev = 5, posts = { { target = "x", faction = "Horde", reward = "1g", mode = "?", time = 1 } } },
}), NET)
assert(sees(anna, 21) == "Mallory Fig: Forged")
local n = 0
for _ in pairs(bucket(anna).guilds["21"].authors) do n = n + 1 end
assert(n == 1)
-- Inside the guild another faction's messages are dropped too.
forge(bob, anna, "GUILD", { v = 2, g = "7", d = "network", a = "sheets", p = { f = "Alliance", g = "30", n = "Guild 30", s = sheets() } })
assert(sees(anna, 30) == "")
forge(bob, anna, "GUILD", { v = 2, g = "7", d = "network", a = "sheets", p = { f = "Horde", g = "7", n = "Guild 7", s = sheets() } })
assert(not bucket(anna).guilds["7"] and sees(anna, 7) == "" and not anna.Records()["Mallory Fig"], "the guild's own bounties do not come this way")

-- Posts expire here as everywhere.
now = now + 8 * 86400
assert(#anna.Network.Bounties() == 0 and #dan.Network.Bounties() == 0)

-- Limits: answers and requests to one member, who is whispered, how many guilds are kept.
local function sentTo(from, to, mark)
    local n = 0
    for i = mark + 1, #sent do if sent[i].from == from and sent[i].to == to.full and sent[i].channel == "WHISPER" then n = n + 1 end end
    return n
end
assert(not anna:Post("Limits", 100, "", "kos", "Alliance", ""))
local nina = client("Nina", "Oak", 31)
nina.near = false
nina.offline = true
pass(30)
mark = #sent
for _ = 1, 3 do forge(nina, anna, "WHISPER", msg(nina, 31, "Horde", "get", {}), NET) end
pass(5)
assert(sentTo(anna, nina, mark) == 1, "one answer to one member at a time")
mark = #sent
pass(40)
forge(nina, anna, "WHISPER", msg(nina, 31, "Horde", "get", { [anna.name] = anna.Records()[anna.name].rev }), NET)
pass(5)
assert(sentTo(anna, nina, mark) == 0, "nothing newer to send")
forge(nina, anna, "WHISPER", msg(nina, 31, "Horde", "hello", { d = "AA" }), NET)
forge(nina, anna, "WHISPER", msg(nina, 31, "Horde", "hello", { d = "AB" }), NET)
pass(20)
assert(sentTo(anna, nina, mark) == 1, "one request, and no reply to a hello that wants none")
mark = #sent
forge(nina, anna, "WHISPER", msg(nina, 31, "Horde", "hello", { d = "", r = true }), NET)
pass(5)
assert(sentTo(anna, nina, mark) == 1, "a hello that wants a reply gets one")
mark = #sent
pass(70)
inbox[#inbox + 1] = { from = nina, guild = 31, prefix = NET, channel = "PARTY", forged = true,
    text = string.char(4) .. nina.wire:EncodeForWoWAddonChannel(nina.codec:Serialize(msg(nina, 31, "Horde", "hello", { d = "" }))) }
nina.group, anna.group = 5, 5
deliver()
nina.group, anna.group = nil, nil
pass(15)
assert(sentTo(anna, nina, mark) == 1, "so does one to the group")
-- Asked by someone whose guild changed sides of the conversation meanwhile: nothing goes out.
pass(70)
mark = #sent
forge(nina, anna, "WHISPER", msg(nina, 31, "Horde", "hello", { d = "AC" }), NET)
anna.options.network = false
pass(10)
anna.options.network = nil
assert(sentTo(anna, nina, mark) == 0)
-- Being heard makes a contact; being named by someone does not refresh or replace one.
assert(bucket(anna).contacts[nina.full].g == "31")
bucket(anna).contacts[nina.full].fails = 2
forge(nina, anna, "WHISPER", msg(nina, 31, "Horde", "hello", { d = "", c = { nina.full, anna.full } }), NET)
assert(bucket(anna).contacts[nina.full].at > now - 60 and not bucket(anna).contacts[anna.full])
bucket(anna).contacts["Old-Oak"] = { g = "31", at = math.floor(now) - 5, fails = 2 }
forge(nina, anna, "WHISPER", msg(nina, 31, "Horde", "hello", { d = "", c = { "Old-Oak" } }), NET)
assert(bucket(anna).contacts["Old-Oak"].fails == 2 and bucket(anna).contacts["Old-Oak"].at > now - 60)
bucket(anna).contacts["Old-Oak"].at = math.floor(now) - 15 * 86400
anna.Network.Bounties()
assert(not bucket(anna).contacts["Old-Oak"], "not heard for two weeks")
-- Two of a guild at a time.
for i = 1, 5 do bucket(anna).contacts["Many" .. i .. "-Oak"] = { g = "31", at = math.floor(now), fails = 0 } end
mark = #sent
anna.Network.Reach(6, true)
pass(3)
n = 0
for i = mark + 1, #sent do if sent[i].from == anna and (sent[i].to or ""):find("%-Oak$") then n = n + 1 end end
assert(n == 2)
-- The parts of one long message that bounce count once.
bucket(anna).contacts = { ["Gone-Oak"] = { g = "31", at = math.floor(now), fails = 0 } }
anna.Network.Reach(6, true)
pass(0.5)
for _ = 1, 4 do fire(anna, "CHAT_MSG_SYSTEM", NOT_FOUND:format("Gone-Oak")) end
assert(bucket(anna).contacts["Gone-Oak"].fails == 1)
-- A call nearby at most once a minute.
anna.near = true
now = now + 61
mark = #sent
anna.Network.CallNearby()
anna.Network.CallNearby()
n = 0
for i = mark + 1, #sent do if sent[i].from == anna and sent[i].channel == "YELL" then n = n + 1 end end
assert(n == 1)
anna.near = false
-- Inside the guild: read by the one it is for, and the board is drawn anew.
local drawn = 0
local refresh = anna.Refresh
anna.Refresh = function() drawn = drawn + 1 end
local fresh = { rev = math.floor(now) - 10, posts = { { target = "Inside", faction = "Alliance", reward = "1g", mode = "kos", time = math.floor(now) - 10 } } }
local inside = { f = "Horde", g = "40", n = "Guild 40", s = { ["Pia Elm"] = fresh }, w = "Pia-Elm" }
forge(bob, anna, "GUILD", { v = 2, g = "7", d = "network", a = "sheets", p = inside, to = "Someone Else" })
assert(sees(anna, 40) == "" and drawn == 0)
forge(bob, anna, "GUILD", { v = 2, g = "7", d = "network", a = "sheets", p = inside })
assert(sees(anna, 40) == "Pia Elm: Inside" and drawn == 1 and bucket(anna).contacts["Pia-Elm"].g == "40")
anna.Refresh = refresh
-- No more guilds than it can hold, and none without a name.
forge(bob, anna, "GUILD", { v = 2, g = "7", d = "network", a = "sheets", p = { f = "Horde", g = "41", n = "||", s = { ["Pia Elm"] = fresh } } })
assert(not bucket(anna).guilds["41"])
for i = 1, 120 do
    forge(bob, anna, "GUILD", { v = 2, g = "7", d = "network", a = "sheets", p = { f = "Horde", g = tostring(1000 + i), n = "G", s = { ["Pia Elm"] = fresh } } })
end
n = 0
for _ in pairs(bucket(anna).guilds) do n = n + 1 end
assert(n == 100)
bucket(anna).guilds = {}

-- Nobody can prove their guild, so nobody speaks for a second one, here or through a guildmate.
local function post(target, age)
    local t = math.floor(now) - (age or 10)
    return { rev = t, posts = { { target = target, faction = "Alliance", reward = "1g", mode = "kos", time = t } } }
end
local function tell(from, guild, list, to)
    to = to or anna
    forge(from, to, "WHISPER", msg(from, guild, "Horde", "hello", { d = "AB" .. math.random(1e6) }), NET)
    pass(6)
    forge(from, to, "WHISPER", msg(from, guild, "Horde", "sheets", list), NET)
    pass(3)
end
local ivan, jo, kim = client("Ivan", "Elm", 50), client("Jo", "Elm", 50), client("Kim", "Fig", 51)
for _, c in ipairs({ ivan, jo, kim }) do c.near, c.offline = false, true end
tell(kim, 51, { ["Kim Fig"] = post("Mine") })
assert(sees(anna, 51) == "Kim Fig: Mine" and sees(bob, 51) == "Kim Fig: Mine")
for g = 60, 63 do tell(kim, g, { ["Kim Fig"] = post("Mine") }) end
assert(sees(anna, 60) == "" and logged(anna, "Kim%-Fig  ·  spoke for another guild") > 0)
tell(kim, 64, { ["Kim Fig"] = post("Mine") }, bob)
assert(sees(bob, 64) == "")
forge(bob, anna, "GUILD", { v = 2, g = "7", d = "network", a = "sheets", p = { f = "Horde", g = "65", n = "Guild 65", s = { ["Kim Fig"] = post("Mine") }, w = kim.full } })
assert(sees(anna, 65) == "")
-- One who changes guild is heard again in a few days.
bucket(anna).contacts[kim.full].heard = math.floor(now) - 4 * 86400
tell(kim, 66, { ["Kim Fig"] = post("Moved") })
assert(sees(anna, 66) == "Kim Fig: Moved")
-- A player in sight is in the guild the client shows.
local lou = client("Lou", "Yew", 52)
lou.near, lou.offline = false, true
anna.units = { target = lou }
tell(lou, 50, { ["Ivan Elm"] = post("Lie") })
assert(sees(anna, 50) == "" and logged(anna, "Lou%-Yew  ·  not in the guild they name") > 0)
tell(lou, 52, { ["Lou Yew"] = post("Truth") })
assert(sees(anna, 52) == "Lou Yew: Truth")
anna.units = nil
-- A copy that came first, with a higher revision, gives way to its author; what the author said does
-- not give way to a stranger, and their word counts for guildmates who never met them.
bucket(bob).contacts[jo.full], bucket(anna).contacts[jo.full] = nil, nil
tell(jo, 50, { ["Ivan Elm"] = post("Forged", 1), ["Lena Elm"] = post("Other", 100) })
assert(sees(anna, 50) == "Ivan Elm: Forged, Lena Elm: Other" and sees(bob, 50) == sees(anna, 50))
ivan.net = {}
tell(ivan, 50, { ["Ivan Elm"] = post("Real", 500) })
assert(sees(anna, 50) == "Ivan Elm: Real, Lena Elm: Other", sees(anna, 50))
assert(sees(bob, 50) == sees(anna, 50), sees(bob, 50))
assert(bucket(anna).guilds["50"].authors["Ivan Elm"].own)
pass(40)
tell(jo, 50, { ["Ivan Elm"] = post("Forged", 1) })
assert(sees(anna, 50) == "Ivan Elm: Real, Lena Elm: Other" and sees(bob, 50) == sees(anna, 50))
-- Nor does one stranger's copy give way to another's, or the guild's name; a contact known for a day
-- brings news, and so does the one it came from.
local max = client("Max", "Elm", 50)
max.near, max.offline = false, true
forge(max, anna, "WHISPER", msg(max, 50, "Horde", "hello", { d = "ABBA" }), NET)
pass(6)
local lie = msg(max, 50, "Horde", "sheets", { ["Lena Elm"] = post("Wrong"), ["Max Elm"] = post("Own") })
lie.n = "Renamed"
forge(max, anna, "WHISPER", lie, NET)
assert(sees(anna, 50) == "Ivan Elm: Real, Lena Elm: Other, Max Elm: Own", sees(anna, 50))
bucket(anna).contacts[max.full].since = math.floor(now) - 2 * 86400
tell(max, 50, { ["Lena Elm"] = post("News") })
assert(sees(anna, 50):find("Lena Elm: News", 1, true))
tell(max, 50, { ["Lena Elm"] = post("Newer", 1) })
assert(sees(anna, 50):find("Lena Elm: Newer", 1, true))
-- The author of a copy is asked for their sheet whole.
pass(70)
mark = #sent
forge(jo, anna, "WHISPER", msg(jo, 50, "Horde", "hello", { d = "CAFE" }), NET)
bucket(anna).guilds["50"].authors["Jo Elm"] = { rev = math.floor(now) - 1, posts = {}, src = max.full }
jo.offline, jo.net = nil, {}
pass(6)
local whole
for _, p in ipairs(jo.net) do if p.m.a == "get" then whole = p.m.p["Jo Elm"] end end
assert(whole == 0)
jo.offline = true
-- A full store makes room by what the fewest stand for; a guild two speak for stays.
for i = 1, 110 do
    forge(bob, anna, "GUILD", { v = 2, g = "7", d = "network", a = "sheets", p = { f = "Horde", g = tostring(2000 + i), n = "G", s = { ["Pia Elm"] = fresh } } })
end
local olga = client("Olga", "Ash", 53)
olga.near, olga.offline = false, true
tell(olga, 53, { ["Olga Ash"] = post("Late") })
assert(sees(anna, 53) == "Olga Ash: Late" and sees(anna, 50) ~= "")
n = 0
for _ in pairs(bucket(anna).guilds) do n = n + 1 end
assert(n == 100)
for _, guild in pairs(bucket(anna).guilds) do
    guild.authors = { ["Pia Elm"] = { rev = fresh.rev, posts = fresh.posts, src = "Pia-Elm" },
        ["Rue Elm"] = { rev = fresh.rev, posts = fresh.posts, src = "Rue-Elm" } }
end
local tess = client("Tess", "Ash", 54)
tess.near, tess.offline = false, true
tell(tess, 54, { ["Tess Ash"] = post("Full") })
assert(sees(anna, 54) == "")
for _, c in ipairs({ anna, bob }) do bucket(c).guilds = {} end
for _, c in ipairs({ ivan, jo, kim, lou, max, olga, tess }) do bucket(anna).contacts[c.full], bucket(bob).contacts[c.full] = nil, nil end
fresh = post("Inside")
-- A guildmate logging in asks, and is answered; without that, the round of summaries would do.
bucket(bob).guilds["40"] = { name = "Guild 40", authors = { ["Pia Elm"] = fresh } }
local kate = client("Kate", "Lemon", 7)
kate.near = false
login(kate)
pass(100)
assert(sees(kate, 40) == "Pia Elm: Inside")
bucket(kate).guilds, bucket(bob).guilds["40"] = {}, nil
bucket(anna).guilds["40"] = { name = "Guild 40", authors = { ["Pia Elm"] = fresh } }
pass(1900)
assert(sees(kate, 40) == "Pia Elm: Inside" and sees(bob, 40) == "Pia Elm: Inside")
-- The guildmates named to other guilds: heard lately, running this, and still here.
local named = anna.Comm:Members("network", 900)
assert(#named == 2 and named[1] == bob.name and named[2] == kate.name and #anna.Comm:Members("nothing", 900) == 0)
fire(anna, "CHAT_MSG_SYSTEM", "Kate Lemon has left the guild.")
assert(#anna.Comm:Members("network", 900) == 1)
now = now + 1000
assert(#anna.Comm:Members("network", 900) == 0)
pass(300)

-- A hello still in the queue when the guild changes does not go out.
local other = client("Hale", "Fig", 23)
other.near = false
login(other)
pass(60)
local queue = other.env.ChatThrottleLib
bucket(other).contacts["Mallory-Fig"] = { g = "21", at = math.floor(now), fails = 0 }
mark = #sent
queue:UpdateAvail()
queue.avail = 0
other.Network.Reach(6, true)
assert(queue.Prio.BULK.ByName[NET])
other.guild = 24
pass(20)
for i = mark + 1, #sent do assert(sent[i].from ~= other or sent[i].prefix ~= NET) end

-- Switched off by one member: guildmates who keep it on pass on nothing of theirs, and what had been
-- shared is withdrawn from the other guilds. The guild keeps it all.
now = now + 60
assert(not anna:Post("Seen", 5, "", "camp", "Alliance", ""))
anna.near, dan.near = true, true
anna.Network.CallNearby()
pass(200)
anna.near, dan.near = false, false
assert(sees(dan, 7):find("Anna Lemon: Seen", 1, true), sees(dan, 7))
anna.options.network = false
anna.Update()
assert(not anna:Post("Hushed", 5, "", "camp", "Alliance", ""))
pass(60)
local titles = {}
for _, p in ipairs(bob.Records()[anna.name].posts) do
    titles[p.target] = true
    assert(not p.shared, p.target)
end
assert(titles.Seen and titles.Hushed)
-- One who never shared is not named to other guilds for posting with it off.
bob.options.network = false
assert(not bob:Post("Low", 5, "", "camp", "Alliance", "") and not bob.Records()[bob.name].shared)
bob.options.network = nil
bob.near, dan.near = true, true
bob.Network.CallNearby()
pass(400)
bob.near, dan.near = false, false
assert(not sees(dan, 7):find("Anna", 1, true), sees(dan, 7))
-- Once only: a sheet with nothing left to take off is not sent again.
local rev = anna.Records()[anna.name].rev
anna.Update()
pass(130)
assert(anna.Records()[anna.name].rev == rev)
anna.options.network = nil
-- Switched off: nothing goes out, nothing is read, nothing is shown.
now = now + 60
anna.options.network = false
mark = #sent
assert(not anna:Post("Silent", 5, "", "camp", "Alliance", ""))
anna.near, dan.near = true, true
anna.Network.CallNearby()
anna.Network.Reach(6, true)
dan.Network.CallNearby()
pass(200)
for i = mark + 1, #sent do assert(sent[i].from ~= anna or sent[i].prefix ~= NET) end
assert(#anna.Network.Bounties() == 0)
anna.options.network = nil
-- Not from inside an instance.
now = now + 100
anna.instance = true
mark = #sent
anna.Network.CallNearby()
for i = mark + 1, #sent do assert(sent[i].from ~= anna or sent[i].channel ~= "YELL") end
anna.instance = nil
-- A channel the client refuses is not used again.
anna.refuse = "YELL"
anna.Network.CallNearby()
assert(logged(anna, "hello  ·  YELL  ·  %d+ bytes  ·  not allowed here") == 1)
anna.refuse = nil
pass(400)
for i = mark + 1, #sent do assert(sent[i].from ~= anna or sent[i].channel ~= "YELL") end
-- Without a guild there is no one to speak for.
anna.guild = nil
mark = #sent
anna.Network.Reach(6, true)
anna.Network.CallGroup()
pass(60)
for i = mark + 1, #sent do assert(sent[i].from ~= anna or sent[i].prefix ~= NET) end
-- Someone who joins another guild: its bounties are its own from then on.
now = now + 60
assert(not dan:Post("Lime Two", 5, "", "camp", "Alliance", ""))
bob.near, dan.near = true, true
dan.Network.CallNearby()
pass(60)
assert(sees(bob, 9) == "Dan Lime: Lime Two")
bob.near, dan.near = false, false
bob.guild = 9
fire(bob, "PLAYER_GUILD_UPDATE")
pass(60)
assert(sees(bob, 9) == "" and not bucket(bob).guilds["9"])
for name, c in pairs(bucket(bob).contacts) do assert(c.g ~= "9", name) end
print("Guild network: meeting, sharing, contacts, withdrawal, catching up, factions, forgeries, expiry and the switch passed.")
