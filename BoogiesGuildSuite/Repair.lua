local _, addon = ...
----------------------------------------------------------------------
-- Boogie's Guild Suite - the shared repair loop
--
-- Every sync area heals the same way: a member's summary says what it holds, a guildmate whose
-- copy differs asks for those entries, and the holder answers. A lost summary, request or
-- answer is not retried on its own; the next summary shows the gap and the loop runs again.
-- These two pieces are the loop's bookkeeping, so every area asks and answers by one rule:
--
--   Repair.Asker(reaskAfter, times, rest)
--       Whether to ask a guildmate for an entry now: once per version of the entry, again when
--       no answer came within `reaskAfter` seconds, and `times` times in a row at most (no limit
--       when nil). Then the entry rests for `rest` seconds (REST by default) before the count
--       starts over: a difference that an answer cannot settle costs a few messages an hour, and
--       one whose answers were all lost is still repaired.
--   Repair.Gather(seconds, flush)
--       Requests gathered for `seconds`, then one answer per group: flush(items, target, group),
--       where target is the one member who asked, or nil when several did and the answer goes
--       to the whole guild.
--
-- Both belong to the guild they were used in: in another one nothing was asked yet, and requests
-- still waiting are not answered.
----------------------------------------------------------------------
local Repair = { REST = 1800 }
addon.Repair = Repair

local function owner(name) return addon.Owner and addon.Owner(name) or name end
local function guildID() return addon.GuildID and addon.GuildID() or nil end
local function tagOf(from, entry)
    return tostring(guildID()) .. ":" .. tostring(owner(from)) .. ":" .. tostring(entry)
end

local Asker = {}
Asker.__index = Asker

function Repair.Asker(reaskAfter, times, rest)
    return setmetatable({ reaskAfter = reaskAfter, times = times, rest = rest or Repair.REST, entries = {} }, Asker)
end

-- Whether to ask `from` for `entry` at version `stamp` now. Records the ask when it is due.
function Asker:Want(from, entry, stamp)
    local tag = tagOf(from, entry)
    local now = GetServerTime()
    local e = self.entries[tag]
    if e and e.stamp ~= stamp then e = nil end
    if e and self.times and e.n >= self.times and now - e.t >= self.rest then e = nil end
    if e and (now - e.t < self.reaskAfter or (self.times and e.n >= self.times)) then return false end
    self.entries[tag] = { stamp = stamp, t = now, n = (e and e.n or 0) + 1 }
    return true
end

-- The version last asked of `from` for `entry`, or nil.
function Asker:Asked(from, entry)
    local e = self.entries[tagOf(from, entry)]
    return e and e.stamp
end

function Asker:Reset() self.entries = {} end

local Gather = {}
Gather.__index = Gather

function Repair.Gather(seconds, flush)
    return setmetatable({ seconds = seconds, flush = flush, groups = {} }, Gather)
end

-- `sender` asked for `item` (optional) in `group` (optional, one answer per group).
function Gather:Add(sender, item, group)
    group = group == nil and "" or group
    local g = self.groups[group]
    local guild = guildID()
    if not g or g.guild ~= guild then
        g = { items = {}, to = {}, guild = guild }
        self.groups[group] = g
        C_Timer.After(self.seconds, function()
            if self.groups[group] ~= g then return end
            self.groups[group] = nil
            if guildID() ~= g.guild then return end
            local only, n = nil, 0
            for key in pairs(g.to) do only, n = key, n + 1 end
            self.flush(g.items, n == 1 and only or nil, group)
        end)
    end
    if item ~= nil then g.items[item] = true end
    g.to[owner(sender)] = true
end

-- Drops what is waiting, as when the guild changes.
function Gather:Reset() self.groups = {} end

----------------------------------------------------------------------
-- Repair.Relay(spec): the sheets of guildmates who are away, passed on by whoever holds them
--
-- An area that keeps one sheet per author, stamped with the author's revision, hears each sheet from
-- its author, and only while the author is online. A member who logs in after the author left would
-- not see it until the author came back. So a "hello" is also answered with a digest of every sheet
-- held, { [author] = revision }: by one or two members only, each waiting a moment and keeping quiet
-- when a digest heard meanwhile already shows all its own would. A member behind on any of it asks
-- that member ("fetch"), who passes those sheets on ("relay").
--
--   - A relay is taken only from a copy that reads the area at this version or newer, so a copy that
--     drops fields it does not know never passes on a sheet without them; and only when it is newer
--     than the one held, by the author's revision. Digests and relays say that version themselves
--     ({ v, r = revisions } and { v, a = author, s = sheet }): a member who just logged in has not
--     heard anyone's capabilities yet.
--   - The author has the last word: one who hears a digest with their own sheet at a revision newer
--     than theirs puts out their own again above it. Their own sheet comes back to them by relay only
--     when they hold none, as after their saved data was lost.
--   - A relay speaks for someone else, so it is taken only where the author cannot speak: never for
--     a guildmate the roster shows online (they answer for themselves), only from the member it was
--     asked of, for the sheets asked for, and never more than AHEAD seconds ahead of the clock, so
--     the author's next change always tops it.
--
-- spec = { area, version = the area's version (Comm), send(kind, payload, target),
--          sheets() -> { [author] = sheet } or nil, import(author, sheet) -> true when stored,
--          stored(author) after a relay was stored, reissue() to put out the player's own sheet
--          above every revision heard of it }
-- relay:Hello() when a guildmate said hello; relay:Heard(kind, payload, sender) for "digest",
-- "fetch" and "relay", true when it was one of those.
----------------------------------------------------------------------
local DIGEST_WAIT, FETCH_GATHER, MAX_FETCH, MAX_DIGEST, AHEAD = 4, 2, 40, 400, 60
local Relay = {}
Relay.__index = Relay
Repair.DIGEST_WAIT = DIGEST_WAIT

function Repair.Relay(spec)
    local r = setmetatable({ spec = spec, asker = Repair.Asker(50, 3), asked = {} }, Relay)
    r.answers = Repair.Gather(FETCH_GATHER, function(_, target, author)
        local sheet = (spec.sheets() or {})[author]
        if sheet then spec.send("relay", { v = spec.version or 1, a = author, s = sheet }, target) end
    end)
    return r
end

-- Every sheet held, newest MAX_DIGEST of them, as { [author] = revision }; nil when none.
function Relay:Digest()
    local list = {}
    for author, sheet in pairs(self.spec.sheets() or {}) do
        if type(author) == "string" and type(sheet) == "table" and type(sheet.rev) == "number" then
            list[#list + 1] = { author, sheet.rev }
        end
    end
    if #list == 0 then return end
    table.sort(list, function(a, b) return a[2] > b[2] end)
    local out = {}
    for i = 1, math.min(#list, MAX_DIGEST) do out[list[i][1]] = list[i][2] end
    return out
end

local function covers(theirs, mine)
    for author, rev in pairs(mine) do
        if (tonumber(theirs[author]) or 0) < rev then return false end
    end
    return true
end

-- Everything waiting belongs to one guild: in another, it starts over.
local function settle(self)
    local guild = guildID()
    if self.guild ~= guild then
        self:Reset()
        self.guild = guild
    end
end

function Relay:Hello()
    settle(self)
    local guild = guildID()
    if not guild or (self.waiting and self.waiting.guild == guild) then return end
    local w = { guild = guild, heard = {} }
    self.waiting = w
    C_Timer.After(1 + math.random() * DIGEST_WAIT, function()
        if self.waiting ~= w then return end
        self.waiting = nil
        if guildID() ~= w.guild then return end
        local mine = self:Digest()
        if mine and not covers(w.heard, mine) then self.spec.send("digest", { v = self.spec.version or 1, r = mine }) end
    end)
end

local function current(self, payload)
    return type(payload) == "table" and type(payload.v) == "number" and payload.v >= (self.spec.version or 1)
end

local function secret(...)
    local compat = addon.Crafting and addon.Crafting.Compat
    return compat and compat.IsSecret and compat.IsSecret(...) or false
end
-- The guildmates the roster shows online, by name; nil while the roster has not loaded (one that
-- has names the player too).
local function online()
    if not (GetNumGuildMembers and GetGuildRosterInfo) then return end
    local n = GetNumGuildMembers() or 0
    if type(n) ~= "number" or secret(n) then return end
    local out, me, loaded = {}, owner(), false
    for i = 1, n do
        local full, _, _, _, _, _, _, _, on = GetGuildRosterInfo(i)
        if type(full) == "string" and not secret(full, on) then
            local name = owner(full)
            if name == me then loaded = true end
            if on then out[name] = true end
        end
    end
    return loaded and out or nil
end
Repair.Online = online
-- What was asked of `sender`, in this guild: { [author] = true }.
local function askedOf(self, sender)
    local tag = tostring(guildID()) .. ":" .. tostring(owner(sender))
    self.asked[tag] = self.asked[tag] or {}
    return self.asked[tag]
end

function Relay:Heard(kind, payload, sender)
    if kind ~= "digest" and kind ~= "fetch" and kind ~= "relay" then return end
    settle(self)
    if kind == "digest" then
        if type(payload) ~= "table" or type(payload.r) ~= "table" then return true end
        local revs = payload.r
        local w = self.waiting
        if w and w.guild == guildID() then
            for author, rev in pairs(revs) do
                if type(author) == "string" and type(rev) == "number" then w.heard[author] = math.max(w.heard[author] or 0, rev) end
            end
        end
        if not current(self, payload) then return true end
        local held, me, now, want = self.spec.sheets() or {}, owner(), GetServerTime(), {}
        local on = online() or {}
        for author, rev in pairs(revs) do
            if #want >= MAX_FETCH then break end
            if type(author) == "string" and author ~= "" and type(rev) == "number" and rev <= now + AHEAD then
                local mine = held[author]
                if author == me then
                    if mine and rev > mine.rev and self.spec.reissue then self.spec.reissue(rev) end
                    if not mine and self.asker:Want(sender, author, rev) then want[#want + 1] = author end
                elseif not on[author] and rev > (mine and mine.rev or 0) and self.asker:Want(sender, author, rev) then
                    want[#want + 1] = author
                end
            end
        end
        if #want > 0 then
            local asked = askedOf(self, sender)
            for _, author in ipairs(want) do asked[author] = true end
            self.spec.send("fetch", want, sender)
        end
        return true
    elseif kind == "fetch" then
        if type(payload) ~= "table" then return true end
        local held = self.spec.sheets() or {}
        for i = 1, math.min(#payload, MAX_FETCH) do
            local author = payload[i]
            if type(author) == "string" and held[author] then self.answers:Add(sender, nil, author) end
        end
        return true
    elseif kind == "relay" then
        if type(payload) ~= "table" or type(payload.a) ~= "string" or type(payload.s) ~= "table" then return true end
        if not current(self, payload) then return true end
        local author, sheet = payload.a, payload.s
        local asked = askedOf(self, sender)
        if not asked[author] then return true end
        asked[author] = nil
        local held = (self.spec.sheets() or {})[author]
        if author == owner() and held then return true end
        if author ~= owner() and (online() or {})[author] then return true end
        if type(sheet.rev) ~= "number" or sheet.rev > GetServerTime() + AHEAD then return true end
        if self.spec.import(author, sheet) and self.spec.stored then self.spec.stored(author, sender) end
        return true
    end
end

function Relay:Reset()
    self.waiting = nil
    self.asked = {}
    self.asker:Reset()
    self.answers:Reset()
end
