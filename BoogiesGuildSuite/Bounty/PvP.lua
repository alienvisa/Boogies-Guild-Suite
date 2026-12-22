local _, board = ...
local log = board.Log or function() end
----------------------------------------------------------------------
-- Boogie's Guild Suite - world PvP memory
--
-- Kills and deaths against players of the other faction in the open world (not in battlegrounds,
-- arenas, dungeons or raids), kept per character in BoogiesGuildSuiteDB.pvp[character]:
--
--   foes[key]  { name, class, race, level, k = times I killed them, d = times they killed me, at, zone }
--   log        newest first, LOG_SIZE at most: { at, kind = "kill"|"death", foe = key, zone }
--   k, d       all kills and deaths; streak, best: kills without dying
--
-- A kill is my killing blow (the combat log's PARTY_KILL). A client that keeps the combat log from
-- addons still says "<name> dies, honorable kill": that counts instead. My killer is the enemy
-- player who hurt me last, at most KILLER_WINDOW seconds before I died, or without the combat
-- log, an enemy player targeting me then.
--
-- Enemy players in sight (target, mouseover, focus, nameplates, the combat log) are told to the
-- listeners as they show up: the hunt (Hunt.lua) looks for bounties on them.
----------------------------------------------------------------------
local LOG_SIZE, MAX_FOES, KILLER_WINDOW, SAME_KILL, SEEN_EVERY = 100, 400, 20, 15, 30
local PLAYER_FLAG, HOSTILE_FLAG = 0x400, 0x40

local PvP = { LOG_SIZE = LOG_SIZE, KILLER_WINDOW = KILLER_WINDOW }
board.PvP = PvP

local function compat() return board.Crafting and board.Crafting.Compat end
local function secret(...)
    local c = compat()
    return c and c.IsSecret and c.IsSecret(...) or false
end
local function has(flags, flag)
    return type(flags) == "number" and not secret(flags) and math.floor(flags / flag) % 2 == 1
end
-- A real player of the other side, from the combat log: a player by its flags (not a pet, guardian
-- or creature), hostile, and a player's GUID, which no creature, pet or player copy has.
local function enemyPlayer(guid, flags)
    return has(flags, PLAYER_FLAG) and has(flags, HOSTILE_FLAG)
        and type(guid) == "string" and not secret(guid) and guid:sub(1, 7) == "Player-"
end
PvP.EnemyPlayer = enemyPlayer
local function now() return GetServerTime() end
local function zone()
    local z = GetRealZoneText and GetRealZoneText() or GetZoneText and GetZoneText() or ""
    return type(z) == "string" and not secret(z) and z ~= "" and z or nil
end
-- In the open world: kills and deaths elsewhere do not count.
function PvP.InWorld()
    if not IsInInstance then return true end
    local inside, kind = IsInInstance()
    return not inside and kind ~= "pvp" and kind ~= "arena"
end

----------------------------------------------------------------------
-- What is kept
----------------------------------------------------------------------
function PvP.Memory()
    if type(BoogiesGuildSuiteDB) ~= "table" then BoogiesGuildSuiteDB = {} end
    local all = BoogiesGuildSuiteDB.pvp
    if type(all) ~= "table" then all = {}; BoogiesGuildSuiteDB.pvp = all end
    local me = board.Owner() or "?"
    local m = all[me]
    if type(m) ~= "table" then m = {}; all[me] = m end
    m.foes = type(m.foes) == "table" and m.foes or {}
    m.log = type(m.log) == "table" and m.log or {}
    m.k, m.d, m.streak, m.best = m.k or 0, m.d or 0, m.streak or 0, m.best or 0
    return m
end

local listeners = { kill = {}, death = {}, seen = {} }
-- fn(foe) on "kill", "death" or "seen". A foe: { key, name, class, race, level, faction }.
function PvP.Listen(kind, fn) table.insert(listeners[kind], fn) end
local function tell(kind, foe)
    for _, fn in ipairs(listeners[kind]) do
        local ok, err = pcall(fn, foe)
        if not ok and board.LogError then board.LogError("PvP", "A " .. kind .. " listener failed", err) end
    end
end

-- What the board has learned about players in sight, by key, this session.
local known = {}
local function remember(foe)
    local held = known[foe.key]
    if held then
        for _, field in ipairs({ "class", "race", "level", "faction", "classFile" }) do
            if foe[field] then held[field] = foe[field] else foe[field] = held[field] end
        end
    else
        known[foe.key] = foe
    end
    return foe
end
function PvP.Known(name) return known[board.Norm(name)] end

local function prune(m)
    local n, oldest, oldestKey = 0, nil, nil
    for key, f in pairs(m.foes) do
        n = n + 1
        if not oldest or (f.at or 0) < oldest then oldest, oldestKey = f.at or 0, key end
    end
    if n > MAX_FOES and oldestKey then m.foes[oldestKey] = nil end
end

local lastKill = {}
local function record(kind, foe)
    local m, at = PvP.Memory(), now()
    if kind == "kill" then
        if lastKill[foe.key] and at - lastKill[foe.key] < SAME_KILL then return end
        lastKill[foe.key] = at
    end
    local f = m.foes[foe.key] or { name = foe.name, k = 0, d = 0 }
    f.name = foe.name or f.name
    f.class, f.race, f.level = foe.class or f.class, foe.race or f.race, foe.level or f.level
    f.classFile = foe.classFile or f.classFile
    f.at, f.zone = at, zone()
    if kind == "kill" then
        f.k = f.k + 1
        m.k, m.streak = m.k + 1, m.streak + 1
        m.best = math.max(m.best, m.streak)
    else
        f.d = f.d + 1
        m.d, m.streak = m.d + 1, 0
    end
    m.foes[foe.key] = f
    table.insert(m.log, 1, { at = at, kind = kind, foe = foe.key, zone = f.zone })
    while #m.log > LOG_SIZE do table.remove(m.log) end
    prune(m)
    log("PvP", "%s %s%s", kind == "kill" and "Killed" or "Killed by", foe.name, f.zone and (" in " .. f.zone) or "")
    if board.Ledger then board.Ledger.NotePvP(kind, m.best) end
    tell(kind, foe)
end
PvP.Record = record

----------------------------------------------------------------------
-- Reading players
----------------------------------------------------------------------
local function foeOf(name, extra)
    if type(name) ~= "string" or secret(name) or name == "" then return end
    local foe = extra or {}
    foe.name = (name:gsub("%-", " "))
    foe.key = board.Norm(name)
    return remember(foe)
end
-- An enemy player behind a unit token, or nil.
function PvP.FromUnit(unit)
    if not (unit and UnitExists and UnitExists(unit) and UnitIsPlayer(unit)) then return end
    local enemy = UnitIsEnemy and UnitIsEnemy("player", unit)
    if secret(enemy) or not enemy then return end
    local first, surname = UnitFullName(unit)
    if secret(first, surname) or type(first) ~= "string" then return end
    local name = surname and surname ~= "" and (first .. " " .. surname) or first
    local class, classFile = UnitClass(unit)
    local race = UnitRace and UnitRace(unit)
    local level = UnitLevel and UnitLevel(unit)
    local faction = UnitFactionGroup and UnitFactionGroup(unit)
    if secret(class, classFile, race, level, faction) then class, classFile, race, level, faction = nil, nil, nil, nil, nil end
    if board.Faces then board.Faces.Remember(unit) end
    return foeOf(name, { class = class, classFile = classFile, race = race,
        level = type(level) == "number" and level > 0 and level or nil, faction = faction })
end
local function fromGUID(guid, name)
    local foe = foeOf(name)
    if foe and guid and GetPlayerInfoByGUID and not secret(guid) then
        local ok, class, classFile, race, raceFile, sex = pcall(GetPlayerInfoByGUID, guid)
        if ok and not secret(class, classFile, race, raceFile, sex) then
            foe.class, foe.classFile, foe.race = class or foe.class, classFile or foe.classFile, race or foe.race
            if board.Faces then board.Faces.Note(foe.name, raceFile, sex) end
        end
    end
    return foe
end

local seenAt = {}
local function sighted(foe)
    if not foe or not PvP.InWorld() then return end
    local at = now()
    if seenAt[foe.key] and at - seenAt[foe.key] < SEEN_EVERY then return end
    seenAt[foe.key] = at
    tell("seen", foe)
end
function PvP.SeeUnit(unit) sighted(PvP.FromUnit(unit)) end

----------------------------------------------------------------------
-- Kills and deaths
----------------------------------------------------------------------
local cleuLive = false
local guidSeen = {}  -- [GUID] = when that enemy was last looked at in the combat log
local lastHit       -- { foe, at }: the last enemy player who hurt me
local HURTS = { SWING_DAMAGE = true, RANGE_DAMAGE = true, SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true,
    DAMAGE_SHIELD = true, DAMAGE_SPLIT = true, ENVIRONMENTAL_DAMAGE = false }

function PvP.CombatEvent(sub, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags)
    cleuLive = true
    if not PvP.InWorld() then return end
    local me = UnitGUID("player")
    local hostileSource = enemyPlayer(srcGUID, srcFlags)
    if sub == "PARTY_KILL" then
        if srcGUID == me and enemyPlayer(dstGUID, dstFlags) then
            local foe = fromGUID(dstGUID, dstName)
            if foe then record("kill", foe) end
        end
    elseif HURTS[sub] and dstGUID == me and hostileSource then
        local foe = fromGUID(srcGUID, srcName)
        if foe then lastHit = { foe = foe, at = GetTime() } end
    end
    -- Every hostile player's every hit comes through here: look at each one once in a while only.
    if hostileSource then
        local at = GetTime()
        if not guidSeen[srcGUID] or at - guidSeen[srcGUID] >= SEEN_EVERY then
            guidSeen[srcGUID] = at
            sighted(fromGUID(srcGUID, srcName))
        end
    end
end

-- "<name> dies, honorable kill ..." in the client's own words, as patterns that capture the name.
local honorPatterns
local function patterns()
    if honorPatterns then return honorPatterns end
    honorPatterns = {}
    for _, key in ipairs({ "COMBATLOG_HONORGAIN", "COMBATLOG_HONORGAIN_NO_RANK" }) do
        local fmt = _G[key]
        if type(fmt) == "string" and fmt:find("%s", 1, true) then
            local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
            p = p:gsub("%%s", "\1", 1):gsub("%%s", ".-"):gsub("%%d", "%%d+"):gsub("\1", "(.-)")
            if pcall(string.match, "", p) then honorPatterns[#honorPatterns + 1] = "^" .. p end
        end
    end
    honorPatterns[#honorPatterns + 1] = "^(.-) dies, honorable kill"
    return honorPatterns
end
function PvP.HonorMessage(text)
    if cleuLive or type(text) ~= "string" or secret(text) or not PvP.InWorld() then return end
    for _, p in ipairs(patterns()) do
        local name = text:match(p)
        if name and name ~= "" then
            local foe = foeOf(name)
            if foe then record("kill", foe) end
            return
        end
    end
end

local function units()
    local out = { "target", "focus", "mouseover" }
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
            if plate.namePlateUnitToken then out[#out + 1] = plate.namePlateUnitToken end
        end
    end
    return out
end
-- Without the combat log: an enemy player who has me targeted.
local function attackerInSight()
    for _, unit in ipairs(units()) do
        local foe = PvP.FromUnit(unit)
        local onMe = foe and UnitIsUnit and UnitIsUnit(unit .. "target", "player")
        if foe and onMe and not secret(onMe) then return foe end
    end
end
function PvP.Died()
    if not PvP.InWorld() then lastHit = nil return end
    local foe
    if lastHit and GetTime() - lastHit.at <= KILLER_WINDOW then foe = lastHit.foe
    elseif not cleuLive then foe = attackerInSight() end
    lastHit = nil
    if foe then record("death", foe) else log("PvP", "Died, not to an enemy player in sight") end
end

-- Whether kills are read from the combat log (true) or from honor messages.
function PvP.CombatLogLive() return cleuLive end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_DEAD", "CHAT_MSG_COMBAT_HONOR_GAIN", "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED",
    "UPDATE_MOUSEOVER_UNIT", "PLAYER_FOCUS_CHANGED" }) do
    pcall(events.RegisterEvent, events, event)
end
-- A client with secret values (WoW Forever) keeps the combat log for its own UI: merely registering
-- for it is blocked, with the "only available to the Blizzard UI" warning, which pcall cannot catch.
-- There it is not asked for at all, and honor messages count kills.
local combatLog = false
if not issecretvalue and CombatLogGetCurrentEventInfo then
    combatLog = pcall(events.RegisterEvent, events, "COMBAT_LOG_EVENT_UNFILTERED")
end
log("PvP", combatLog and "Reading the combat log" or "The combat log is closed to addons: honor messages count kills")
events:SetScript("OnEvent", function(_, event, arg)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        local _, sub, _, srcGUID, srcName, srcFlags, _, dstGUID, dstName, dstFlags = CombatLogGetCurrentEventInfo()
        if secret(sub) then return end
        PvP.CombatEvent(sub, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags)
    elseif event == "PLAYER_DEAD" then
        PvP.Died()
    elseif event == "CHAT_MSG_COMBAT_HONOR_GAIN" then
        PvP.HonorMessage(arg)
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        PvP.SeeUnit(arg)
    elseif event == "PLAYER_TARGET_CHANGED" then
        PvP.SeeUnit("target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        PvP.SeeUnit("mouseover")
    elseif event == "PLAYER_FOCUS_CHANGED" then
        PvP.SeeUnit("focus")
    end
end)
