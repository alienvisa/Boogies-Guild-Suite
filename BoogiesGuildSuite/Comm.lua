local _, addon = ...
----------------------------------------------------------------------
-- Boogie's Guild Suite guild messages
--
-- Every sync message is one table with named fields, sent on the guild channel under PREFIX:
--
--   v    protocol version (PROTOCOL); a message with a higher one is dropped
--   g    guild ID, checked against the receiver's own
--   d    area, such as "bounty" or "craftorder"
--   a    action within the area
--   p    payload, checked by the area
--   ver  the sender's addon version, for the update reminder
--   to   the member a guild message is for, when it is for one only
--   c    the areas the sender understands, { [area] = version }: on its first message, then
--        at most every CAPS_EVERY seconds, and sooner when a new guildmate appears
--
-- A receiver reads the fields it knows and ignores the rest, so a field can be added without
-- breaking older copies. An area registers once with Comm:Register and sends with Comm:Send.
--
-- A message for one member goes by whisper when that member has sent this format on the guild
-- channel (every such copy reads whispers), and on the guild channel with `to` set otherwise.
-- A whisper that bounces ("no player named ...", as across some realms) is sent again on the
-- guild channel, and that member gets guild messages for LEGACY_FOR seconds.
--
-- Only the guild gets the guild's data:
--   - A message goes out only under the guild the player is in, and is dropped under any other.
--   - A whisper goes only to, and is read only from, a current member: one on the guild roster,
--     or, until the roster has loaded, one heard on this guild's channel. A member who leaves or
--     is removed stops counting at once.
--   - What was heard from or sent to members of one guild is forgotten in the next one.
--   - A message still queued when the player leaves the guild, or its target does, is not sent.
--     Nor is a new one for a member who left.
--
-- The server takes about thirty whispers a minute from one client, each part of a long message
-- counting as one, and refuses the rest with "You are doing that too fast" (WoW: Forever; seen by
-- GuildOS). So whispers spend from a bucket: WHISPER_BURST parts back to back after a quiet spell,
-- then one every WHISPER_EVERY seconds. A message the bucket cannot pay for goes on the guild
-- channel with `to` instead, at once. The error itself doubles the wait (up to WHISPER_MAX_EVERY)
-- and empties the bucket; each WHISPER_RECOVER seconds without it halves the wait again.
--
-- A message longer than one part goes compressed, on ZPREFIX, to copies that say they read it
-- (capability "z"): by whisper when its member does, on the guild channel when every guildmate
-- heard within COMPRESS_PEERS_FOR seconds does. A copy that does not misses nothing for long: the
-- repair loop asks again, and the answer goes by whisper, as it reads it.
--
-- An area may ask (`defer`) that its messages be handled out of combat and a few each frame, as
-- many arrive at once at login: what waits is handled in the order it came, FRAME_BUDGET
-- milliseconds of it a frame.
--
-- Copies from before this format (0.9.0 and older) listen only on the old prefixes. Every
-- message also goes out in the old format for STARTUP_LEGACY seconds after login, long enough
-- to hear any older copy online (they send a profession summary every 10 minutes), and for
-- LEGACY_FOR seconds after an older copy was last heard. The old-format copy is marked, so
-- newer clients skip it and read the new one instead.
----------------------------------------------------------------------
local comm = LibStub("AceComm-3.0")
local codec = LibStub("EVRFeatures-LibSerialize")
local wire = LibStub("LibDeflate")
local noop = function() end
local logSync = addon.LogSync or noop
local version, noteVersion = addon.Version or noop, addon.NoteVersion or noop

local PROTOCOL = 2
-- The prefixes kept their names when EVIL Rises became this addon: copies of it still sync.
local PREFIX = "EVRSync2"
local ZPREFIX = "EVRSyncZ"
local MAX_BYTES = 96000
-- The old prefixes, the area names their messages map to, and their old size limits.
local LEGACY = {
    bounty = { prefix = "EVRBounty1", maxBytes = 32000 },
    crafts = { prefix = "EVRCrafts1", maxBytes = 96000 },
}

local Comm = { PROTOCOL = PROTOCOL, PREFIX = PREFIX, ZPREFIX = ZPREFIX, STARTUP_LEGACY = 900, LEGACY_FOR = 3600,
    CAPS_EVERY = 600, BOUNCE_WITHIN = 15, ROSTER_EVERY = 15,
    WHISPER_BURST = 4, WHISPER_EVERY = 4, WHISPER_MAX_EVERY = 64, WHISPER_RECOVER = 60,
    COMPRESS_PEERS_FOR = 3600, FRAME_BUDGET = 8 }
addon.Comm = Comm

local areas = {}   -- [area] = { label, priority, maxBytes, legacy, version, handle }
local peers = {}   -- [member key] = { caps = { [area] = version }, at = time heard, guild = heard as a member }
local whispered = {} -- [member key] = { { area, action, payload, options, at } } sent by whisper lately
local noWhisper = {} -- [member key] = time until which that member gets guild messages instead
local gone = {}      -- [member key] = true for who left this guild lately, until heard in it again
local capsWhispered = {} -- [member key] = when this copy's capabilities last went to them by whisper
local legacyUntil, capsSentAt, capsDue, boundTo, rosterAskedAt

local function owner(name) return addon.Owner and addon.Owner(name) end
-- The guild the player is in. In another guild than the last, everything heard there is dropped.
local function guildID()
    local id = addon.GuildID and addon.GuildID()
    if id and id ~= boundTo then
        boundTo = id
        peers, whispered, noWhisper, gone, capsWhispered = {}, {}, {}, {}, {}
        legacyUntil, capsSentAt, capsDue = nil, nil, nil
    end
    return id
end
local function secret(...)
    local compat = addon.Crafting and addon.Crafting.Compat
    return compat and compat.IsSecret and compat.IsSecret(...) or false
end

-- Whether `key` is on the guild roster, or nil while the roster has not loaded: one that has
-- names the player too.
local function onRoster(key)
    if not (GetNumGuildMembers and GetGuildRosterInfo) then return nil end
    local me, loaded = owner(), nil
    for i = 1, GetNumGuildMembers() or 0 do
        local full = GetGuildRosterInfo(i)
        if type(full) == "string" and not secret(full) then
            local name = owner(full)
            if name == key then return true end
            if name == me then loaded = true end
        end
    end
    if loaded then return false end
    return nil
end
-- Asks the server for the roster, as when someone new is heard.
local function askRoster()
    local ask = C_GuildInfo and C_GuildInfo.GuildRoster or GuildRoster
    local now = GetServerTime()
    if not ask or (rosterAskedAt and now - rosterAskedAt < Comm.ROSTER_EVERY) then return end
    rosterAskedAt = now
    ask()
end
-- Whether `key` is in the player's guild now (see the top of this file).
local function isMember(key)
    local guild = guildID()
    if not (guild and key) or gone[key] then return false end
    local listed = onRoster(key)
    if listed == nil then
        local peer = peers[key]
        return peer ~= nil and peer.guild == guild
    end
    if not listed then askRoster() end
    return listed
end

-- spec = { label = debug log category, priority = "BULK"|"NORMAL"|"ALERT", maxBytes = largest
-- message accepted, legacy = "bounty"|"crafts" for areas that existed before this format,
-- version = this area's capability number (1 by default), handle = function(action, payload,
-- sender, info) where info = { target = the member it was for, or nil; bytes = its size },
-- defer = true to have it handled out of combat, a few each frame (see the top of this file) }
function Comm:Register(area, spec)
    areas[area] = {
        label = spec.label or area, priority = spec.priority or "NORMAL",
        maxBytes = math.min(spec.maxBytes or MAX_BYTES, MAX_BYTES), legacy = spec.legacy,
        version = spec.version or 1, handle = spec.handle, defer = spec.defer,
    }
end

function Comm:Caps()
    local caps = {}
    for area, spec in pairs(areas) do caps[area] = spec.version end
    caps.z = 1   -- reads compressed messages
    return caps
end

-- What a guildmate said it understands, or nil when it has not said yet.
function Comm:PeerCaps(sender)
    if not guildID() then return nil end
    local peer = peers[owner(sender) or ""]
    return peer and peer.caps
end

-- The guildmates heard within `seconds` who read `area`.
function Comm:Members(area, seconds)
    local out, now = {}, GetServerTime()
    if not guildID() then return out end
    for key, peer in pairs(peers) do
        if peer.guild and peer.caps and peer.caps[area] and now - peer.at <= seconds and not gone[key] then out[#out + 1] = key end
    end
    table.sort(out)
    return out
end

-- Whether the guild roster names `who`.
function Comm:OnRoster(who) return onRoster(owner(who)) == true end

-- Whether a guildmate said it reads `area` at version `atLeast` (1 by default) or newer.
function Comm:Supports(sender, area, atLeast)
    local caps = self:PeerCaps(sender)
    local n = caps and caps[area]
    return type(n) == "number" and n >= (atLeast or 1)
end

-- The name to whisper `target` by, or nil when a message for it goes on the guild channel.
function Comm:WhisperName(target)
    local key = type(target) == "string" and owner(target)
    if not (isMember(key) and peers[key] and peers[key].caps and peers[key].guild == guildID()) then return nil end
    if (noWhisper[key] or 0) > GetServerTime() then return nil end
    -- A member key is "Name Realm" or "Name"; a realm has no spaces in it.
    return (key:gsub(" ", "-", 1))
end

-- Whether messages also go out in the old format (see the top of this file).
function Comm:SendsLegacy()
    local now = GetServerTime()
    if legacyUntil == nil then legacyUntil = now + self.STARTUP_LEGACY end
    return now < legacyUntil
end

-- A long message waits in the send queue. What still waits there of one sent in `guild` (to the
-- member `key`, when whispered) is checked again as each part goes out, and skipped once the
-- player is not in that guild, or the member is not.
local function guardQueued(prefix, priority, guild, key)
    local queue = ChatThrottleLib
    local prio = type(queue) == "table" and type(queue.Prio) == "table" and queue.Prio[priority]
    local pipe = type(prio) == "table" and type(prio.ByName) == "table" and prio.ByName[prefix]
    if type(pipe) ~= "table" then return end
    local skipped
    for i = #pipe, 1, -1 do
        local part = pipe[i]
        local send = part.f
        -- The queue reuses its tables and sets f anew each time.
        if type(send) ~= "function" or part.bgsGuard == send then return end
        part.f = function(...)
            if not skipped and guildID() == guild and not (key and not isMember(key)) then return send(...) end
            if not skipped then
                skipped = true
                logSync("drop", "Sync", "queued message  ·  %s", key and guildID() == guild
                    and key .. " is not in the guild now" or "not in that guild now")
            end
            return true
        end
        part.bgsGuard = part.f
    end
end

-- A message longer than one chat message goes out in parts, and the copy receiving it rebuilds one
-- long message at a time per sender and prefix. The send queue takes turns between priorities, so
-- two long messages sent at different priorities had their parts mixed, and both arrived cut short.
-- Every long message goes at BULK, where messages leave in the order sent. A short one keeps its
-- area's priority, unless a message of its area still waits at BULK: then it follows that one, so
-- it cannot arrive first.
local ONE_PART = 254
local atBulk = {}   -- [prefix .. "	" .. area] = messages of that area at BULK not yet sent
local function lane(prefix, area, spec, text)
    if spec.priority == "BULK" then return "BULK" end
    -- Compressed or not, an area's new-format messages keep their order.
    local key = (prefix == ZPREFIX and PREFIX or prefix) .. "	" .. area
    if #text <= ONE_PART and not atBulk[key] then return spec.priority end
    atBulk[key] = (atBulk[key] or 0) + 1
    -- Called as each part goes out; the last part has sent the whole length.
    return "BULK", function(_, sent, total)
        if sent < total then return end
        local n = (atBulk[key] or 1) - 1
        atBulk[key] = n > 0 and n or nil
    end
end

-- The whisper bucket (see the top of this file), in parts.
local bucket = { at = nil, every = nil, stepAt = 0 }
local function clock() return GetTime and GetTime() or GetServerTime() end
local function fill(t)
    bucket.every = bucket.every or Comm.WHISPER_EVERY
    if not bucket.at then bucket.at, bucket.tokens = t, Comm.WHISPER_BURST end
    while bucket.every > Comm.WHISPER_EVERY and t - bucket.stepAt >= Comm.WHISPER_RECOVER do
        bucket.every = math.max(Comm.WHISPER_EVERY, bucket.every / 2)
        bucket.stepAt = bucket.stepAt + Comm.WHISPER_RECOVER
    end
    bucket.tokens = math.min(Comm.WHISPER_BURST, bucket.tokens + (t - bucket.at) / bucket.every)
    bucket.at = t
end
local function partsOf(n) return n <= 255 and 1 or math.ceil(n / 254) end
-- Whether a whisper of `parts` parts may go now; takes them when so. One long message may leave the
-- bucket in debt, which the next ones wait out.
local function mayWhisper(parts)
    fill(clock())
    if bucket.tokens < 1 then return false end
    bucket.tokens = bucket.tokens - parts
    return true
end
-- The server said "You are doing that too fast": wait twice as long between whispers for a while.
function Comm:Throttled()
    local t = clock()
    fill(t)
    bucket.every = math.min(self.WHISPER_MAX_EVERY, bucket.every * 2)
    bucket.tokens, bucket.stepAt = 0, t
    logSync("drop", "Sync", "the server refused whispers as too fast  ·  one every %d seconds now", bucket.every)
end
-- Seconds between whispers now, and the parts that may go at once (tests, the debug log).
function Comm:WhisperPace()
    fill(clock())
    return bucket.every, bucket.tokens
end

-- Whether every guildmate heard within COMPRESS_PEERS_FOR seconds reads compressed messages.
local function guildReadsZ()
    local guild, now = guildID(), GetServerTime()
    for key, peer in pairs(peers) do
        if peer.guild == guild and not gone[key] and now - peer.at <= Comm.COMPRESS_PEERS_FOR
            and not (peer.caps and peer.caps.z) then return false end
    end
    return true
end
-- `message` as it goes on the wire, and its prefix: compressed on ZPREFIX when `z` and it is longer
-- than one part and comes out shorter, as it is on PREFIX otherwise.
local function pack(message, z)
    local raw = codec:Serialize(message)
    local plain = wire:EncodeForWoWAddonChannel(raw)
    if z and #plain > ONE_PART then
        local packed = wire:EncodeForWoWAddonChannel(wire:CompressDeflate(raw))
        if #packed < #plain then return packed, ZPREFIX end
    end
    return plain, PREFIX
end
Comm.Pack = pack

-- Sends one message to the guild. options = { target = the member it is for, newOnly = true for
-- an action older copies do not know, so no old-format copy is sent }. Returns the new-format
-- message's size in bytes, or nil when nothing was sent (no guild, or an unknown area).
function Comm:Send(area, action, payload, options)
    local spec, guild = areas[area], guildID()
    if not (spec and guild) then return nil end
    local target = options and options.target
    if target and gone[owner(target) or ""] then return nil end
    local now = GetServerTime()
    local message = { v = PROTOCOL, g = guild, d = area, a = action, p = payload, ver = version(), to = target }
    local whisper = target and self:WhisperName(target)
    if whisper then
        local key = owner(target)
        -- Capabilities go along now and then: a guildmate who never hears this copy on the guild
        -- channel learns from them that it may whisper back.
        local capsAt = capsWhispered[key]
        if now - (capsAt or 0) >= self.CAPS_EVERY then
            message.c, capsWhispered[key] = self:Caps(), now
        end
        local encoded, prefix = pack(message, self:Supports(target, "z"))
        if not mayWhisper(partsOf(#encoded)) then
            -- Too many whispers lately: this one goes on the guild channel, addressed.
            message.c, capsWhispered[key] = nil, capsAt
            whisper = nil
            logSync("out", spec.label, "%s %s  ·  whispers spent for now, on the guild channel to %s", area, action, key)
        end
        if whisper then
            local priority, sent = lane(prefix, area, spec, encoded)
            comm:SendCommMessage(prefix, encoded, "WHISPER", whisper, priority, sent)
            guardQueued(prefix, priority, guild, key)
            local list = whispered[key] or {}
            whispered[key] = list
            while list[1] and now - list[1].at > self.BOUNCE_WITHIN do table.remove(list, 1) end
            list[#list + 1] = { area = area, action = action, payload = payload, options = options, at = now }
            return #encoded
        end
    end
    -- Capabilities go on guild messages, where every guildmate hears them.
    if capsDue or not capsSentAt or now - capsSentAt >= self.CAPS_EVERY then
        message.c, capsSentAt, capsDue = self:Caps(), now, nil
    end
    local encoded, prefix = pack(message, guildReadsZ())
    local priority, sent = lane(prefix, area, spec, encoded)
    comm:SendCommMessage(prefix, encoded, "GUILD", nil, priority, sent)
    guardQueued(prefix, priority, guild)
    local legacy = spec.legacy and LEGACY[spec.legacy]
    if legacy and not (options and options.newOnly) and self:SendsLegacy() then
        -- The old fields in their old order, then PROTOCOL: older copies ignore the extra value,
        -- and newer ones read it as "this is a copy".
        local old
        if spec.legacy == "bounty" then
            old = codec:Serialize(guild, action, payload, version(), PROTOCOL)
        else
            old = codec:Serialize(guild, area, action, payload, target, version(), PROTOCOL)
        end
        old = wire:EncodeForWoWAddonChannel(old)
        local oldPriority, oldSent = lane(legacy.prefix, area, spec, old)
        comm:SendCommMessage(legacy.prefix, old, "GUILD", nil, oldPriority, oldSent)
        guardQueued(legacy.prefix, oldPriority, guild)
    end
    return #encoded
end

-- A whisper to `name` bounced: what went to it lately goes again on the guild channel.
function Comm:Bounced(name)
    local guild, key = guildID(), type(name) == "string" and owner(name)
    local list = guild and key and whispered[key]
    if not list then return end
    whispered[key] = nil
    local now = GetServerTime()
    noWhisper[key] = now + self.LEGACY_FOR
    for _, m in ipairs(list) do
        if now - m.at <= self.BOUNCE_WITHIN then
            local spec = areas[m.area]
            logSync("drop", spec and spec.label or "Sync", "%s %s  ·  whisper to %s bounced, sent on the guild channel",
                m.area, m.action, key)
            self:Send(m.area, m.action, m.payload, m.options)
        end
    end
end

-- `member`: heard on the guild channel, or in a whisper from someone on the roster.
local function hear(sender, caps, member)
    local key = owner(sender)
    local peer = peers[key]
    if not peer then
        -- Someone this copy has not heard yet: it likely has not heard this copy either.
        peer = {}
        peers[key] = peer
        capsDue = true
    end
    peer.at = GetServerTime()
    if member then
        peer.guild = guildID()
        gone[key] = nil
        -- Someone who just joined: the roster may not name them yet.
        if onRoster(key) == false then askRoster() end
    end
    if type(caps) == "table" then
        local clean = {}
        for area, n in pairs(caps) do
            if type(area) == "string" and type(n) == "number" then clean[area] = n end
        end
        peer.caps = clean
    end
end

-- Messages of `defer` areas waiting to be handled, in the order they came (see the top of this file).
local waiting, frameAt, frameSpent, stepping = {}, nil, 0, false
local function fighting() return InCombatLockdown and InCombatLockdown() or false end
-- Whether this frame's time for waiting messages is used up (there is no clock off the game).
local function frameFull()
    if not debugprofilestop then return false end
    local t = GetTime and GetTime()
    if t ~= frameAt then frameAt, frameSpent = t, 0 end
    return frameSpent >= Comm.FRAME_BUDGET
end
local function handle(item)
    local started = debugprofilestop and debugprofilestop()
    -- Still in the guild it came in.
    if guildID() == item[1] then item[2].handle(item[3], item[4], item[5], item[6]) end
    if started then frameSpent = frameSpent + (debugprofilestop() - started) end
end
local step
step = function()
    stepping = false
    while waiting[1] and not fighting() and not frameFull() do handle(table.remove(waiting, 1)) end
    if waiting[1] then
        stepping = true
        -- In combat, look again in a second; otherwise next frame.
        C_Timer.After(fighting() and 1 or 0, step)
    end
end
function Comm.Defer(guild, spec, action, payload, sender, info)
    local item = { guild, spec, action, payload, sender, info }
    if not waiting[1] and not fighting() and not frameFull() then return handle(item) end
    waiting[#waiting + 1] = item
    if not stepping then
        stepping = true
        C_Timer.After(fighting() and 1 or 0, step)
    end
end
-- How many messages wait to be handled (tests, the debug log).
function Comm:Waiting() return #waiting end

-- Checks shared by both formats, then the area's handler.
local function dispatch(label, area, action, payload, sender, target, bytes, guild, theirs, caps, channel)
    if not guild or guild ~= guildID() then
        logSync("drop", label, "from %s  ·  another guild", sender)
        return
    end
    -- A guild channel may not carry every member's messages to every other (seen on Forever), so a
    -- whisper from a member counts as hearing them too.
    hear(sender, caps, channel == "GUILD" or channel == "WHISPER")
    noteVersion(sender, theirs)
    local spec = areas[area]
    if not spec or type(action) ~= "string" then
        logSync("drop", label, "%s %s from %s  ·  unknown message", tostring(area), tostring(action), sender)
        return
    end
    if bytes > spec.maxBytes then
        logSync("drop", spec.label, "from %s  ·  %d bytes  ·  too large", sender, bytes)
        return
    end
    -- One for another member, on the guild channel (as when whispers are spent): only theirs.
    if target ~= nil and owner(target) ~= owner() then return end
    local info = { target = target, bytes = bytes, channel = channel }
    if spec.defer then return Comm.Defer(guild, spec, action, payload, sender, info) end
    spec.handle(action, payload, sender, info)
end

-- Own messages come back on the guild channel, and a sender must be a named player.
-- Not the player: a copy of their own message may come back named "Name-Realm" or "Name" alone, and
-- a guildmate of another realm always comes with theirs.
local function fromGuildmate(sender)
    local from = type(sender) == "string" and owner(sender)
    return from and from ~= owner() and not (UnitName and sender == UnitName("player"))
end

local function decode(label, message, channel, sender, limit, whispers, compressed)
    if not (channel == "GUILD" or (whispers and channel == "WHISPER")) or #message > limit then
        logSync("drop", label, "from %s on %s  ·  %d bytes  ·  not the guild channel or too large",
            sender, channel, #message)
        return nil
    end
    local raw = wire:DecodeForWoWAddonChannel(message)
    if raw and compressed then raw = wire:DecompressDeflate(raw) end
    if not raw then
        logSync("drop", label, "from %s  ·  could not decode", sender)
        return nil
    end
    -- Compressed, what it unpacks to counts against the limit too.
    if #raw > MAX_BYTES then
        logSync("drop", label, "from %s  ·  %d bytes unpacked  ·  too large", sender, #raw)
        return nil
    end
    return raw
end

-- Why a message could not be read, as the debug log says it. A long message travels in parts: when
-- one is lost on the way, what arrives ends early, and reading it runs out of bytes.
local function unreadable(ok, m)
    if ok then return "not a message" end
    if tostring(m):find("a nil value", 1, true) then
        return "it arrived cut short: a part of it was lost on the way"
    end
    return tostring(m)
end

local function receive(message, channel, sender, compressed)
    if not fromGuildmate(sender) then return end
    if channel == "WHISPER" and not isMember(owner(sender)) then
        logSync("drop", "Sync", "whisper from %s  ·  not in the guild", sender)
        return
    end
    local raw = decode("Sync", message, channel, sender, MAX_BYTES, true, compressed)
    if not raw then return end
    local ok, m = codec:Deserialize(raw)
    if not ok or type(m) ~= "table" or type(m.v) ~= "number" or type(m.d) ~= "string" then
        logSync("drop", "Sync", "from %s on %s  ·  %d bytes  ·  could not read: %s", sender, channel, #message,
            unreadable(ok, m))
        return
    end
    local spec = areas[m.d]
    local label = spec and spec.label or "Sync"
    if math.floor(m.v) > PROTOCOL then
        logSync("drop", label, "from %s  ·  newer message format (%d)", sender, math.floor(m.v))
        return
    end
    -- A whisper is for this member whatever it says.
    local target = m.to
    if channel == "WHISPER" then target = owner() end
    dispatch(label, m.d, m.a, m.p, sender, target, compressed and #raw or #message, m.g, m.ver, m.c, channel)
end
comm.RegisterComm(Comm, PREFIX, function(_, message, channel, sender) receive(message, channel, sender) end)
comm.RegisterComm(Comm, ZPREFIX, function(_, message, channel, sender) receive(message, channel, sender, true) end)

-- The old formats, from copies before this one. A message marked as a copy came from a newer
-- client, which sent the same message in the new format too.
local function legacyHandler(kind)
    local legacy = LEGACY[kind]
    local label = kind == "bounty" and "Bounty" or "Craft"
    return function(_, message, channel, sender)
        if not fromGuildmate(sender) then return end
        local raw = decode(label, message, channel, sender, legacy.maxBytes)
        if not raw then return end
        local ok, guild, area, action, payload, target, theirs, marker
        if kind == "bounty" then
            area = "bounty"
            ok, guild, action, payload, theirs, marker = codec:Deserialize(raw)
        else
            ok, guild, area, action, payload, target, theirs, marker = codec:Deserialize(raw)
        end
        if not ok or not guild then
            logSync("drop", label, "from %s  ·  could not read", sender)
            return
        end
        if type(marker) == "number" and marker >= PROTOCOL then return end
        legacyUntil = math.max(legacyUntil or 0, GetServerTime() + Comm.LEGACY_FOR)
        dispatch(label, area, action, payload, sender, target, #message, guild, theirs, nil, channel)
    end
end

for kind, legacy in pairs(LEGACY) do
    comm.RegisterComm(Comm, legacy.prefix, legacyHandler(kind))
end

-- `who` left the guild or was removed: nothing more goes to them.
function Comm:Left(who)
    local key = type(who) == "string" and owner(who)
    if not (key and guildID()) then return end
    gone[key], peers[key], whispered[key] = true, nil, nil
    logSync("drop", "Sync", "%s left the guild  ·  nothing more is sent to them", key)
    askRoster()
end

-- The player named in `text`, a message the client builds from `format` ("%s has left the
-- guild."), or nil when it is another message. Localized formats may number their names ("%1$s").
local function named(text, format)
    if type(format) ~= "string" then return nil end
    local order = {}
    local pattern = format:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    pattern = pattern:gsub("%%%%(%d?)(%%?%$?)s", function(n)
        order[#order + 1] = tonumber(n) or #order + 1
        return "(.-)"
    end)
    local found = { text:match("^" .. pattern .. "$") }
    for i, n in ipairs(order) do
        if n == 1 then return found[i] end
    end
end
Comm.GuardQueued, Comm.Named, Comm.Secret = guardQueued, named, secret
local events = CreateFrame("Frame")
events:RegisterEvent("CHAT_MSG_SYSTEM")
pcall(events.RegisterEvent, events, "UI_ERROR_MESSAGE")
events:SetScript("OnEvent", function(_, event, text, message)
    if event == "UI_ERROR_MESSAGE" then
        -- (errorType, message) now, (message) on older clients.
        local throttle = ERR_GENERIC_THROTTLE
        if throttle and (text == throttle or message == throttle) then Comm:Throttled() end
        return
    end
    if type(text) ~= "string" or secret(text) then return end
    -- "No player named '%s' is currently playing.": the whisper to that name bounced.
    local name = named(text, ERR_CHAT_PLAYER_NOT_FOUND_S)
    if name then return Comm:Bounced(name) end
    name = named(text, ERR_GUILD_LEAVE_S) or named(text, ERR_GUILD_REMOVE_SS)
    if name then return Comm:Left(name) end
    name = named(text, ERR_GUILD_JOIN_S)
    if name then
        gone[owner(name)] = nil
        askRoster()
    end
end)
