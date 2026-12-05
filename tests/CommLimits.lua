-- Run with Lua 5.1 from the repository root. Only the WoW transport is mocked.
-- The limits of the guild channel and of whispers: whispers stay under the server's pace and go on
-- the guild channel, addressed, once spent; long messages go compressed to copies that read them;
-- an area's messages may wait out combat and be handled a few each frame.
strmatch = string.match
local function noop() end
CreateFrame = function() return { SetScript = noop, RegisterEvent = noop } end
dofile("BoogiesGuildSuite/Libs/LibStub.lua")
dofile("BoogiesGuildSuite/Libs/LibSerialize.lua")
dofile("BoogiesGuildSuite/Libs/LibDeflate.lua")
local codec, wire = LibStub("EVRFeatures-LibSerialize"), LibStub("LibDeflate")
local now, packets, pending = 2000000, {}, {}
local combat, clockMs = false, nil

local function client(first, surname)
    local c = { guild = 7, name = first .. " " .. surname, whisperName = first .. "-" .. surname, heard = {}, frames = {} }
    local comm, handlers = {}, {}
    function comm.RegisterComm(_, prefix, callback) handlers[prefix] = callback end
    c.receive = function(prefix, ...) if handlers[prefix] then handlers[prefix](prefix, ...) end end
    function comm:SendCommMessage(prefix, message, channel, target, prio)
        packets[#packets + 1] = { prefix, message, channel, c.name, prio, to = target }
    end
    local function frame()
        local f = { events = {} }
        function f.RegisterEvent(self, event) self.events[event] = true end
        function f.SetScript(self, name, fn) self[name] = fn end
        c.frames[#c.frames + 1] = f
        return f
    end
    c.fire = function(event, ...)
        for _, f in ipairs(c.frames) do if f.events[event] and f.OnEvent then f.OnEvent(f, event, ...) end end
    end
    local env = setmetatable({
        LibStub = function(name) if name == "AceComm-3.0" then return comm end return LibStub(name) end,
        CreateFrame = frame,
        GetServerTime = function() return now end, GetTime = function() return now end,
        UnitFullName = function() return first, surname end,
        IsInGuild = function() return true end, GetRealmName = function() return "Forever" end,
        C_Club = { GetGuildClubId = function() return c.guild end },
        C_AddOns = { GetAddOnMetadata = function() return "0.19.0" end },
        ERR_GENERIC_THROTTLE = "You are doing that too fast.",
        InCombatLockdown = function() return combat end,
        debugprofilestop = function() if clockMs then clockMs = clockMs + 5 return clockMs end end,
        date = os.date, print = noop,
        C_Timer = { NewTicker = noop, After = function(delay, fn) pending[#pending + 1] = { at = now + math.max(delay, 0.01), fn = fn } end },
    }, { __index = _G })
    for _, file in ipairs({ "Debug", "Version", "Comm", "Repair", "Bounty" }) do
        local chunk = assert(loadfile("BoogiesGuildSuite/" .. file .. ".lua"))
        setfenv(chunk, env)("BoogiesGuildSuite", c)
    end
    if not clockMs then env.debugprofilestop = nil end
    c.env = env
    -- A test area: what arrives is noted, in order.
    c.Comm:Register("test", { label = "Test", priority = "BULK", maxBytes = 96000, handle = function(action, payload, sender, info)
        c.heard[#c.heard + 1] = { action = action, payload = payload, sender = sender, target = info.target, bytes = info.bytes }
    end })
    return c
end
local a, b, c = client("First", "Lemon"), client("Second", "Lemon"), client("Third", "Lemon")
local everyone = { a, b, c }
local sent = {}
local function deliver(until_)
    while true do
        while #packets > 0 do
            local packet = table.remove(packets, 1)
            sent[#sent + 1] = packet
            for _, peer in ipairs(everyone) do
                if peer.name ~= packet[4] and (not packet.to or packet.to == peer.whisperName) then peer.receive(unpack(packet)) end
            end
        end
        table.sort(pending, function(x, y) return x.at < y.at end)
        if #pending == 0 or pending[1].at > (until_ or now) then break end
        local timer = table.remove(pending, 1)
        now = math.max(now, timer.at)
        timer.fn()
    end
end
local function since(mark, prefix, channel)
    local n = 0
    for i = mark, #sent do
        if (not prefix or sent[i][1] == prefix) and (not channel or sent[i][3] == channel) then n = n + 1 end
    end
    return n
end
-- Everyone hears everyone, and learns what they read.
for _, p in ipairs(everyone) do p.Comm:Send("test", "hi", {}) end
deliver()
for _, p in ipairs(everyone) do p.heard = {} end
assert(a.Comm:Supports(b.name, "z") and a.Comm:Supports(b.name, "test"))

----------------------------------------------------------------------
-- Whispers stay under the server's pace
----------------------------------------------------------------------
local every, tokens = a.Comm:WhisperPace()
assert(every == 4 and tokens == 4)
local mark = #sent + 1
for i = 1, 10 do a.Comm:Send("test", "get", i, { target = b.name }) end
deliver()
assert(since(mark, nil, "WHISPER") == 4 and since(mark, nil, "GUILD") == 6, "four whispers, then the guild channel")
assert(#b.heard == 10, "every one reached its member")
for i, h in ipairs(b.heard) do assert(h.payload == i and h.target == b.name) end
assert(#c.heard == 0, "one for another member is not handled")
-- The bucket fills again: one part every four seconds.
now = now + 4
mark = #sent + 1
a.Comm:Send("test", "get", 11, { target = b.name })
a.Comm:Send("test", "get", 12, { target = b.name })
deliver()
assert(since(mark, nil, "WHISPER") == 1 and since(mark, nil, "GUILD") == 1)
-- A long whisper counts every part, and leaves the bucket in debt.
now = now + 16
local long = {}
for i = 1, 400 do long[i] = (i * 7919) % 100003 end
mark = #sent + 1
a.Comm:Send("test", "list", long, { target = b.name })
deliver()
assert(since(mark, nil, "WHISPER") == 1)
every, tokens = a.Comm:WhisperPace()
assert(tokens < 0, "the parts of a long message are paid for")
-- The server's "too fast": twice the wait, an empty bucket, and back to the pace after a quiet spell.
now = now + 60
a.fire("UI_ERROR_MESSAGE", 3, "You are doing that too fast.")
every, tokens = a.Comm:WhisperPace()
assert(every == 8 and tokens == 0)
a.fire("UI_ERROR_MESSAGE", 3, "You are doing that too fast.")
assert(a.Comm:WhisperPace() == 16)
now = now + 60
assert(a.Comm:WhisperPace() == 8)
now = now + 60
assert(a.Comm:WhisperPace() == 4)
a.fire("UI_ERROR_MESSAGE", 3, "Not enough mana.")
assert(a.Comm:WhisperPace() == 4)
a.fire("UI_ERROR_MESSAGE", "You are doing that too fast.")   -- an older client: the message alone
assert(a.Comm:WhisperPace() == 8)
now = now + 600

----------------------------------------------------------------------
-- Long messages go compressed to copies that read them
----------------------------------------------------------------------
b.heard = {}
mark = #sent + 1
a.Comm:Send("test", "list", long, { target = b.name })
a.Comm:Send("test", "short", { 1, 2, 3 }, { target = b.name })
deliver()
assert(sent[mark][1] == "EVRSyncZ" and sent[mark][3] == "WHISPER", "a long one, compressed")
assert(sent[mark + 1][1] == "EVRSync2", "a short one as it was")
assert(#b.heard == 2 and #b.heard[1].payload == 400 and b.heard[1].payload[400] == long[400])
assert(b.heard[1].bytes > #sent[mark][2], "the size an area sees is what it unpacked to")
-- On the guild channel, when every guildmate heard lately reads it.
mark = #sent + 1
a.Comm:Send("test", "list", long)
deliver()
assert(sent[mark][1] == "EVRSyncZ" and sent[mark][3] == "GUILD" and #c.heard == 1 and #c.heard[1].payload == 400)
-- A guildmate on an older copy, heard lately: plain for the guild, and plain by whisper to them.
local old = { v = 2, g = "7", d = "test", a = "hi", p = {}, ver = "0.18.1", c = { test = 1 } }
a.receive("EVRSync2", wire:EncodeForWoWAddonChannel(codec:Serialize(old)), "GUILD", "Old Lemon")
assert(a.Comm:PeerCaps("Old Lemon").test == 1 and not a.Comm:Supports("Old Lemon", "z"))
now = now + 30   -- the bucket fills again after the whispers above
mark = #sent + 1
a.Comm:Send("test", "list", long)
a.Comm:Send("test", "list", long, { target = "Old Lemon" })
deliver()
assert(sent[mark][1] == "EVRSync2" and sent[mark + 1][1] == "EVRSync2" and sent[mark + 1][3] == "WHISPER")
-- Not heard for an hour: compressed again.
now = now + 3601
mark = #sent + 1
a.Comm:Send("test", "list", long)
deliver()
assert(sent[mark][1] == "EVRSyncZ")
-- A compressed message that unpacks past the largest message is dropped, and so is one that is not.
b.heard = {}
local huge = {}
for i = 1, 60000 do huge[i] = 1000 end
local bomb = { v = 2, g = "7", d = "test", a = "list", p = huge, ver = "0.19.0" }
b.receive("EVRSyncZ", wire:EncodeForWoWAddonChannel(wire:CompressDeflate(codec:Serialize(bomb))), "GUILD", a.name)
b.receive("EVRSyncZ", "not compressed at all", "GUILD", a.name)
assert(#b.heard == 0)

----------------------------------------------------------------------
-- An area's messages may wait out combat, and are handled a few each frame
----------------------------------------------------------------------
local order = {}
for _, p in ipairs(everyone) do
    p.Comm:Register("slow", { label = "Slow", priority = "BULK", maxBytes = 96000, defer = true,
        handle = function(action, payload, sender) if p == b then order[#order + 1] = payload end end })
end
-- Out of combat and with time to spare, at once.
a.Comm:Send("slow", "x", 1)
deliver()
assert(#order == 1 and b.Comm:Waiting() == 0)
-- In combat, they wait, in the order they came.
combat = true
for i = 2, 4 do a.Comm:Send("slow", "x", i) end
deliver()
assert(#order == 1 and b.Comm:Waiting() == 3)
deliver(now + 5)
assert(#order == 1, "still in combat")
combat = false
deliver(now + 2)
assert(#order == 4 and order[2] == 2 and order[4] == 4 and b.Comm:Waiting() == 0)
-- A message for another guild than the one it came in is not handled after all.
combat = true
a.Comm:Send("slow", "x", 5)
deliver()
b.guild = 8
combat = false
deliver(now + 2)
b.guild = 7
assert(#order == 4 and b.Comm:Waiting() == 0)
-- Little time each frame: what does not fit waits for the next. Here each takes 5 ms of the 8.
local before = #order
clockMs = 0
b.env.debugprofilestop = function() clockMs = clockMs + 5 return clockMs end
for i = 6, 10 do a.Comm:Send("slow", "x", i) end
deliver()
assert(#order == before + 2 and b.Comm:Waiting() == 3, "two in this frame")
deliver(now + 1)
assert(#order == before + 5 and order[#order] == 10 and b.Comm:Waiting() == 0)
print("Comm limits: whispers keep the server's pace and fall back to the guild channel, long messages go compressed to copies that read them, deferred areas wait out combat.")
