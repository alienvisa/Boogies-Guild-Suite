local _, board = ...
local log = board.Log or function() end
local lifetime = 7 * 24 * 60 * 60
local limit = 20
local modes = { kos = "Kill on sight", camp = "Camp", both = "Kill on sight + camp" }
board.modes = modes
board.LIFETIME = lifetime

local function owner(name)
    if not name then
        local first, surname = UnitFullName("player")
        name = surname and surname ~= "" and first .. " " .. surname or first
    end
    return name and name:gsub("-", " ")
end
board.Owner = owner

local function clean(s, size)
    if type(s) ~= "string" then return "" end
    return s:gsub("[|%c]", ""):sub(1, size):match("^%s*(.-)%s*$")
end
board.Clean = clean

function board.GuildID()
    local id = IsInGuild() and C_Club.GetGuildClubId()
    if id then return tostring(id) end
end

local function records()
    local id = board.GuildID()
    if not id then return end
    BoogiesGuildSuiteBounties = BoogiesGuildSuiteBounties or {}
    local data = BoogiesGuildSuiteBounties[id]
    if not data then data = {}; BoogiesGuildSuiteBounties[id] = data end
    data.authors = data.authors or {}
    return data.authors
end
board.Records = records
local function refresh()
    if board.page and board.page:IsVisible() then board.page:Refresh() end
end
board.Refresh = refresh

local function prune(sheet, now)
    local removed, earliest = false, nil
    for i = #sheet.posts, 1, -1 do
        local expires = sheet.posts[i].time + lifetime
        if expires <= now then
            table.remove(sheet.posts, i)
            removed = true
        elseif not earliest or expires < earliest then
            earliest = expires
        end
    end
    return removed, earliest
end

local nextWake
local function maintain(data, broadcastOwn)
    if not data then return end
    local now, ownKey, earliest = GetServerTime(), owner(), nil
    for key, sheet in pairs(data) do
        local removed, expires = prune(sheet, now)
        if removed then log("Bounty", "Expired bounties removed from %s's sheet", key) end
        if expires and (not earliest or expires < earliest) then earliest = expires end
        -- Peers expire cached posts independently. Only the author advances the revision.
        if key == ownKey then
            if removed then sheet.rev = math.max(now, sheet.rev + 1) end
            if removed or broadcastOwn then board.SendSheet(sheet) end
        end
    end
    if earliest and (not nextWake or earliest < nextWake) then
        nextWake = earliest
        C_Timer.After(earliest - now, function()
            if nextWake ~= earliest then return end
            nextWake = nil
            maintain(records())
            refresh()
        end)
    end
end

function board:Broadcast()
    maintain(records(), true)
end

local function save(key, sheet)
    sheet.rev = math.max(GetServerTime(), sheet.rev + 1)
    records()[key] = sheet
    board:Broadcast()
    refresh()
end

local function validCopper(amount)
    return type(amount) == "number" and amount >= 1 and amount <= 999999999999
        and amount == math.floor(amount)
end

local function money(amount)
    return string.format("%dg %ds %dc", math.floor(amount / 10000), math.floor(amount / 100) % 100, amount % 100)
end

----------------------------------------------------------------------
-- Faces: a player's race and sex, so the board can show a face of their race
--
-- Learned from players in sight (the player, their target, focus or mouseover, the group, a
-- nameplate) and noted here per account (BoogiesGuildSuiteDB.faces[name] = { r = race token, s = 2 male or 3 female,
-- at }), MAX_FACES at most, and carried with bounties, claims and notes to guildmates.
----------------------------------------------------------------------
local MAX_FACES = 500
local Faces = {}
board.Faces = Faces
local function secretAny(...)
    if not issecretvalue then return false end
    for i = 1, select("#", ...) do
        if issecretvalue((select(i, ...))) then return true end
    end
    return false
end
-- "Orc", "NightElf", "Scourge": the client's race token, or nil.
function board.RaceToken(v)
    if type(v) == "string" and #v <= 24 and v:match("^%a+$") then return v end
end
function board.SexToken(v)
    if v == 2 or v == 3 then return v end
end
local function norm(name) return board.Norm and board.Norm(name) or name:lower() end
local function faceStore()
    if type(BoogiesGuildSuiteDB) ~= "table" then BoogiesGuildSuiteDB = {} end
    if type(BoogiesGuildSuiteDB.faces) ~= "table" then BoogiesGuildSuiteDB.faces = {} end
    return BoogiesGuildSuiteDB.faces
end
function Faces.Note(name, race, sex)
    race, sex = board.RaceToken(race), board.SexToken(sex)
    if type(name) ~= "string" or name == "" or not race or secretAny(name) then return end
    local store, key = faceStore(), norm(name)
    if not store[key] then
        local n, oldest, oldestKey = 0, nil, nil
        for k, f in pairs(store) do
            n = n + 1
            if not oldest or (f.at or 0) < oldest then oldest, oldestKey = f.at or 0, k end
        end
        if n >= MAX_FACES and oldestKey then store[oldestKey] = nil end
    end
    store[key] = { r = race, s = board.SexToken(sex), at = GetServerTime() }
end
-- The race token and sex last seen for `name`, or nil.
function Faces.Get(name)
    if type(name) ~= "string" or name == "" then return end
    local f = faceStore()[norm(name)]
    if type(f) == "table" then return board.RaceToken(f.r), board.SexToken(f.s) end
end
local function unitName(unit)
    if not (UnitExists and UnitExists(unit) and UnitIsPlayer and UnitIsPlayer(unit)) then return end
    local first, surname = UnitFullName(unit)
    if secretAny(first, surname) or type(first) ~= "string" or first == "" then return end
    return surname and surname ~= "" and (first .. " " .. surname) or first
end
-- Notes the race and sex of the player behind `unit`.
function Faces.Remember(unit)
    local name = unitName(unit)
    if not name or not UnitRace then return end
    local _, race = UnitRace(unit)
    local sex = UnitSex and UnitSex(unit)
    if secretAny(race, sex) then return end
    Faces.Note(name, race, sex)
end
-- A unit token showing `name` now, or nil.
function Faces.Unit(name)
    if type(name) ~= "string" or name == "" then return end
    local key = norm(name)
    local function is(unit)
        local n = unitName(unit)
        return n ~= nil and norm(n) == key
    end
    for _, unit in ipairs({ "player", "target", "focus", "mouseover" }) do
        if is(unit) then return unit end
    end
    local raid = IsInRaid and IsInRaid()
    for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do
        local unit = (raid and "raid" or "party") .. i
        if is(unit) then return unit end
    end
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
            local unit = plate.namePlateUnitToken
            if unit and is(unit) then return unit end
        end
    end
end

local function readUnit(unit)
    if not unit or not UnitIsPlayer(unit) then return end
    local first, surname = UnitFullName(unit)
    local name = first and (surname and surname ~= "" and first .. " " .. surname or first)
    if not name or name == "" then return end
    Faces.Remember(unit)
    return { name = name, class = UnitClass(unit), faction = UnitFactionGroup(unit) }
end

local function matchName(text)
    local wanted = clean(text, 72):lower()
    if wanted == "" then return end
    local function matches(name)
        if not name then return false end
        local full = name:lower()
        return wanted == full or wanted == full:match("^([^-]+)")
    end
    local function matchUnit(unit)
        if UnitExists(unit) and UnitIsPlayer(unit) and UnitIsConnected(unit)
            and matches(GetUnitName(unit, true)) then return readUnit(unit) end
    end
    for _, unit in ipairs({"target", "mouseover", "focus"}) do
        local info = matchUnit(unit)
        if info then return info end
    end
    local raid = IsInRaid()
    for i = 1, GetNumGroupMembers() do
        local info = matchUnit((raid and "raid" or "party") .. i)
        if info then return info end
    end
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
            if plate.namePlateUnitToken then
                local info = matchUnit(plate.namePlateUnitToken)
                if info then return info end
            end
        end
    end
    if C_FriendList and C_FriendList.GetNumWhoResults and C_FriendList.GetWhoInfo then
        for i = 1, C_FriendList.GetNumWhoResults() or 0 do
            local who = C_FriendList.GetWhoInfo(i)
            if who and matches(who.fullName) then
                return { name = who.fullName, class = who.classStr or who.filename }
            end
        end
    end
end

-- Posts a bounty. It is the guild's alone: nothing of the board leaves the guild.
function board:Post(target, copper, reason, mode, faction, class)
    local data = records()
    if not data then return "Join a guild and reload to post a bounty." end
    target, reason = clean(target, 72), clean(reason, 180)
    if target == "" then return "Enter a bounty target name." end
    if not modes[mode] then return "Select Kill on sight, Camp, or both." end
    if not validCopper(copper) then return "Enter a reward of at least one copper." end
    if faction ~= "Alliance" and faction ~= "Horde" then return "Choose a faction." end
    local key = owner()
    local sheet = data[key] or { rev = 0, posts = {} }
    prune(sheet, GetServerTime())
    if #sheet.posts >= limit then return "Withdraw an open bounty before posting another." end
    log("Bounty", "Posted a bounty on %s", target)
    local race, sex = Faces.Get(target)
    table.insert(sheet.posts, 1, { target = target, reward = money(copper), copper = copper, class = clean(class, 40), reason = reason, mode = mode,
        faction = faction, time = GetServerTime(), race = race, sex = race and sex or nil })
    save(key, sheet)
end

-- Takes the player's own posts off the board once a kill fulfilled them (Bounty/Hunt.lua).
function board:CloseFulfilled(posts)
    local data = records()
    local key = owner()
    local sheet = data and data[key]
    if not sheet or #posts == 0 then return end
    local closing, closed = {}, 0
    for _, post in ipairs(posts) do closing[post] = true end
    for i = #sheet.posts, 1, -1 do
        if closing[sheet.posts[i]] then
            log("Bounty", "The bounty on %s was fulfilled and is closed", sheet.posts[i].target)
            table.remove(sheet.posts, i)
            closed = closed + 1
        end
    end
    if closed > 0 then save(key, sheet) end
    return closed
end

function board:Withdraw(post)
    local data = records()
    local key = owner()
    local sheet = data and data[key]
    if not sheet then return end
    for i, entry in ipairs(sheet.posts) do
        if entry == post then
            log("Bounty", "Withdrew the bounty on %s", post.target)
            table.remove(sheet.posts, i)
            save(key, sheet)
            return
        end
    end
end

board.ReadUnit = readUnit
board.MatchName = matchName

function board.Import(bucket, author, sheet)
    bucket.authors = bucket.authors or {}
    local data = bucket.authors
    local now = GetServerTime()
    if type(author) ~= "string" or author == "" or type(sheet) ~= "table"
        or type(sheet.rev) ~= "number" or sheet.rev ~= math.floor(sheet.rev)
        or sheet.rev <= 0 or sheet.rev > now + 86400
        or type(sheet.posts) ~= "table" or #sheet.posts > limit
        or (data[author] and data[author].rev >= sheet.rev) then return end
    local posts = {}
    for _, p in ipairs(sheet.posts) do
        if type(p) ~= "table" or not modes[p.mode] or (p.faction ~= "Horde" and p.faction ~= "Alliance")
            or type(p.time) ~= "number" or not (p.time > 0 and p.time <= sheet.rev)
            or clean(p.target,72) == "" then return end
        local reward = validCopper(p.copper) and money(p.copper) or clean(p.reward,64)
        if reward == "" then return end
        if now < p.time + lifetime then
            posts[#posts+1] = {target=clean(p.target,72), faction=p.faction, class=clean(p.class,40),
                reward=reward, copper=validCopper(p.copper) and p.copper or nil, mode=p.mode,
                reason=clean(p.reason,180), time=p.time, race=board.RaceToken(p.race), sex=board.SexToken(p.sex)}
        end
    end
    data[author] = { rev=sheet.rev, posts=posts }
    return true
end

function board.Update()
    maintain(records())
    refresh()
end
