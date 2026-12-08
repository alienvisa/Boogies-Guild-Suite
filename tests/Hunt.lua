-- Run with Lua 5.1 from the repository root. The hunt: world PvP kills and deaths, bounties they
-- fulfill, the guild's ledger, wanted players in sight, and shame and kudos in a group. Only the
-- WoW API and the transport are mocked.
strmatch = string.match
local function noop() end
CreateFrame = function() return { SetScript = noop, RegisterEvent = noop } end
dofile("BoogiesGuildSuite/Libs/LibStub.lua")
dofile("BoogiesGuildSuite/Libs/LibSerialize.lua")
dofile("BoogiesGuildSuite/Libs/LibDeflate.lua")

local now, packets, timers = 2000000000, {}, {}
local HOSTILE_PLAYER = 0x548   -- player, hostile, outsider
local function client(first, surname)
    local c = { guild = 7, name = first .. " " .. surname, chat = {}, banners = {}, units = {}, group = {},
        inside = false, guid = "Player-" .. first }
    local comm, handlers = {}, {}
    function comm.RegisterComm(_, prefix, callback) handlers[prefix] = callback end
    c.receive = function(prefix, ...) if handlers[prefix] then handlers[prefix](prefix, ...) end end
    function comm:SendCommMessage(prefix, message, channel, target)
        packets[#packets + 1] = { prefix, message, channel, c.name, to = target }
    end
    local function unit(token) return c.units[token] end
    local env = setmetatable({
        LibStub = function(name) if name == "AceComm-3.0" then return comm end return LibStub(name) end,
        GetServerTime = function() return now end, GetTime = function() return now end,
        UnitFullName = function(token)
            if token == "player" then return first, surname end
            local u = unit(token)
            if u then return u.first, u.surname end
        end,
        UnitGUID = function(token) return token == "player" and c.guid or (unit(token) and unit(token).guid) end,
        UnitExists = function(token) return token == "player" or unit(token) ~= nil end,
        UnitIsPlayer = function(token) return token == "player" or unit(token) ~= nil end,
        UnitIsEnemy = function(_, token) return unit(token) ~= nil and unit(token).enemy == true end,
        UnitIsUnit = function(a, b)
            if b == "player" then
                local u = unit(a:match("^(.-)target$") or "")
                return u ~= nil and u.onMe == true
            end
            return a == b
        end,
        UnitClass = function(token) local u = unit(token) if u then return u.class, u.classFile end return "Warrior", "WARRIOR" end,
        UnitRace = function(token) return unit(token) and unit(token).race end,
        UnitLevel = function(token) return unit(token) and unit(token).level end,
        UnitFactionGroup = function(token) return token == "player" and "Alliance" or (unit(token) and unit(token).faction) end,
        IsInInstance = function() return c.inside, c.inside and "pvp" or "none" end,
        GetRealZoneText = function() return "Felwood" end,
        IsInGroup = function() return #c.group > 0 end, IsInRaid = function() return false end,
        GetNumGroupMembers = function() return #c.group + 1 end, GetNumSubgroupMembers = function() return #c.group end,
        IsInGuild = function() return c.guild ~= nil end, GetGuildInfo = function() return "Lemons" end,
        GetRealmName = function() return "Forever" end, C_Club = { GetGuildClubId = function() return c.guild end },
        C_NamePlate = { GetNamePlates = function() return {} end },
        DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) c.chat[#c.chat + 1] = text end },
        COMBATLOG_HONORGAIN = "%s dies, honorable kill Rank: %s (Estimated Honor Points: %d)",
        C_Timer = { NewTicker = noop, After = function(delay, fn) timers[#timers + 1] = { at = now + delay, fn = fn } end },
    }, { __index = _G })
    env._G = env
    c.env = env
    for _, file in ipairs({ "Notify", "Comm", "Repair", "Bounty", "Sync", "Bounty/Ledger", "Bounty/PvP", "Bounty/Hunt" }) do
        local chunk = assert(loadfile("BoogiesGuildSuite/" .. file .. ".lua"))
        setfenv(chunk, env)("BoogiesGuildSuite", c)
    end
    c.Hunt.Banner = function(kind, info) c.banners[#c.banners + 1] = { kind = kind, info = info } end
    return c
end
local a, b = client("First", "Lemon"), client("Second", "Lemon")
local clients = { a, b }
-- Runs the timers due in the next `seconds` and delivers every packet, in order.
local function run(seconds)
    local stop = now + (seconds or 0)
    repeat
        local busy = false
        while #packets > 0 do
            busy = true
            local packet = table.remove(packets, 1)
            for _, c in ipairs(clients) do
                if c.name ~= packet[4] and (not packet.to or packet.to:gsub("-", " ") == c.name) then c.receive(unpack(packet)) end
            end
        end
        table.sort(timers, function(x, y) return x.at < y.at end)
        if timers[1] and timers[1].at <= stop then
            busy = true
            local t = table.remove(timers, 1)
            now = math.max(now, t.at)
            t.fn()
        end
    until not busy
    now = math.max(now, stop)
end
local function enemy(first, surname, extra)
    local u = { first = first, surname = surname, enemy = true, class = "Rogue", classFile = "ROGUE", race = "Orc", level = 60,
        faction = "Horde", guid = "Player-" .. first }
    for k, v in pairs(extra or {}) do u[k] = v end
    return u
end
local function said(c, pattern)
    for _, line in ipairs(c.chat) do if line:find(pattern) then return line end end
end

----------------------------------------------------------------------
-- Names and matching
----------------------------------------------------------------------
assert(a.Norm("Mordrek-Ironhide") == "mordrek ironhide" and a.Norm("  Papa   Pahk ") == "papa pahk")
assert(a.Hunt.Matches("Mordrek Ironhide", "mordrek ironhide") and a.Hunt.Matches("mordrek", "mordrek ironhide"))
assert(not a.Hunt.Matches("Mordrek Stone", "mordrek ironhide") and not a.Hunt.Matches("", "x"))
-- Weeks start on Mondays.
assert(a.WeekStart(a.Week(now)) <= now and now < a.WeekStart(a.Week(now) + 1))
assert(os.date("!%w %H:%M", a.WeekStart(a.Week(now))) == "1 00:00")

----------------------------------------------------------------------
-- Shame and kudos reach the guild
----------------------------------------------------------------------
assert(a.Ledger.AddNote("shame", "Grim Smith", "", "Warrior") == "Give a reason.")
assert(a.Ledger.AddNote("shame", "First Lemon", "Myself", nil) == "That is you.")
assert(a.Ledger.AddNote("rumour", "Grim Smith", "x") == "Choose shame or kudos.")
assert(a.Ledger.AddNote("shame", "Grim Smith", "Ninja looted the chest", "Warrior") == nil)
assert(a.Ledger.AddNote("shame", "grim-smith", "Again", nil):find("already"))
assert(a.Ledger.AddNote("kudos", "Kind Healer", "Rezzed the whole raid", "Priest") == nil)
run(5)
local notes = b.Ledger.Notes("shame")
assert(#notes == 1 and notes[1].author == "First Lemon" and notes[1].note.r == "Ninja looted the chest" and notes[1].note.cl == "Warrior")
assert(#b.Ledger.NotesOn("Grim-Smith") == 1 and #b.Ledger.NotesOn("Kind Healer") == 1)

-- Grouping with them: a chat line once, and again only after they left and came back.
b.units.party1 = { first = "Grim", surname = "Smith" }
b.group = { "party1" }
b.Hunt.CheckGroup()
assert(said(b, "Shame.*Grim Smith.*Ninja looted the chest.*First Lemon"))
local lines = #b.chat
b.Hunt.CheckGroup()
assert(#b.chat == lines)
b.group = {}
b.Hunt.CheckGroup()
b.group = { "party1" }
b.Hunt.CheckGroup()
assert(#b.chat == lines + 1)
b.group, b.units.party1 = {}, nil
b.Hunt.CheckGroup()

-- Removing one's own note.
local own = a.Ledger.Sheets()[a.name].shame[1]
assert(a.Ledger.RemoveNote("shame", own))
run(5)
assert(#b.Ledger.Notes("shame") == 0 and #b.Ledger.Notes("kudos") == 1)

----------------------------------------------------------------------
-- A kill fulfills a guildmate's bounty
----------------------------------------------------------------------
assert(not b:Post("Mordrek Ironhide", 500000, "Camps the flight master", "kos", "Horde", "Rogue"))
assert(not b:Post("Sable Rook", 250000, "", "camp", "Horde", "Hunter"))
run(5)
assert(#a.Records()[b.name].posts == 2)
-- Inside a battleground a kill counts for nothing.
a.inside = true
a.PvP.CombatEvent("PARTY_KILL", a.guid, "First-Lemon", 0x511, "Player-Mordrek", "Mordrek-Ironhide", HOSTILE_PLAYER)
assert(not a.Ledger.Sheets()[a.name].claims[1] and not next(a.PvP.Memory().foes))
a.inside = false
-- Someone else's killing blow is not the player's.
a.PvP.CombatEvent("PARTY_KILL", "Player-Other", "Other", 0x511, "Player-Mordrek", "Mordrek-Ironhide", HOSTILE_PLAYER)
assert(not next(a.PvP.Memory().foes))
-- A killing blow on a player of the same faction is not world PvP.
a.PvP.CombatEvent("PARTY_KILL", a.guid, "First-Lemon", 0x511, "Player-Friend", "Some-Friend", 0x514)
assert(not next(a.PvP.Memory().foes))
a.PvP.CombatEvent("PARTY_KILL", a.guid, "First-Lemon", 0x511, "Player-Mordrek", "Mordrek-Ironhide", HOSTILE_PLAYER)
local claim = a.Ledger.Sheets()[a.name].claims[1]
assert(claim and claim.t == "Mordrek Ironhide" and claim.p == b.name and claim.c == 500000 and claim.z == "Felwood"
    and claim.r == "Camps the flight master" and claim.m == "kos" and not claim.g)
assert(a.Ledger.Sheets()[a.name].tot.n == 1 and a.Ledger.Sheets()[a.name].tot.c == 500000)
assert(a.banners[1].kind == "claim" and a.banners[1].info.copper == 500000 and a.banners[1].info.posters[1] == b.name)
assert(said(a, "You killed |cffffffffMordrek Ironhide|r and fulfilled a bounty%. Collect") and said(a, "Second Lemon"))
local foe = a.PvP.Memory().foes["mordrek ironhide"]
assert(foe.k == 1 and foe.d == 0 and foe.name == "Mordrek Ironhide" and a.PvP.Memory().k == 1 and a.PvP.Memory().streak == 1)
-- The same kill told twice counts once.
a.PvP.CombatEvent("PARTY_KILL", a.guid, "First-Lemon", 0x511, "Player-Mordrek", "Mordrek-Ironhide", HOSTILE_PLAYER)
assert(#a.Ledger.Sheets()[a.name].claims == 1 and foe.k == 1)
-- The poster hears of it: the bounty closes and they learn whom they owe.
run(30)
assert(#b.Records()[b.name].posts == 1 and b.Records()[b.name].posts[1].target == "Sable Rook")
assert(b.banners[1].kind == "owed" and b.banners[1].info.killer == a.name and b.banners[1].info.claim.c == 500000)
assert(said(b, "First Lemon|r fulfilled your bounty on |cffffffffMordrek Ironhide|r in Felwood%. You owe them"))
assert(#a.Records()[b.name].posts == 1)
-- Nobody hears of it twice, and the fulfilled bounty is no longer open.
b.Hunt.Settle()
assert(#b.banners == 1 and #b.Hunt.On("mordrek ironhide") == 0)
local claimed = b.Ledger.Claimed()[b.Ledger.BountyKey(b.name, claim.pt, "Mordrek Ironhide")]
assert(claimed and claimed.author == a.name)

----------------------------------------------------------------------
-- The leaderboard
----------------------------------------------------------------------
local rows = b.Ledger.Standings(true)
assert(rows[1].name == a.name and rows[1].claims == 1 and rows[1].copper == 500000 and rows[1].kills == 1 and rows[1].rank == 1)
rows = b.Ledger.Standings(false)
assert(rows[1].name == a.name and rows[1].claims == 1)
-- Next week, this week's board starts over; all time keeps it.
now = a.WeekStart(a.Week(now) + 1) + 60
rows = b.Ledger.Standings(true)
assert(#rows == 0 or rows[1].claims == 0)
assert(b.Ledger.Standings(false)[1].copper == 500000 and b.Ledger.ResetsIn() > 6 * 86400)

----------------------------------------------------------------------
-- Wanted players in sight
----------------------------------------------------------------------
a.units.nameplate1 = enemy("Sable", "Rook", { class = "Hunter", classFile = "HUNTER", race = "Troll" })
a.PvP.SeeUnit("nameplate1")
local seen = a.banners[#a.banners]
assert(seen.kind == "nearby" and seen.info.foe.name == "Sable Rook" and seen.info.copper == 250000 and seen.info.mode == "camp")
assert(said(a, "Wanted nearby:.*Sable Rook.*%(Hunter%)"))
local count = #a.banners
a.PvP.SeeUnit("nameplate1")
now = now + 120
a.PvP.SeeUnit("nameplate1")
assert(#a.banners == count)
now = now + a.Hunt.NEARBY_EVERY
a.PvP.SeeUnit("nameplate1")
assert(#a.banners == count + 1)
-- Nobody without a bounty, nobody friendly, and nobody inside an instance.
a.units.nameplate2 = enemy("Plain", "Grunt")
a.units.nameplate3 = { first = "Sable", surname = "Rook", enemy = false }
a.PvP.SeeUnit("nameplate2")
a.PvP.SeeUnit("nameplate3")
a.inside = true
now = now + a.Hunt.NEARBY_EVERY
a.PvP.SeeUnit("nameplate1")
a.inside = false
assert(#a.banners == count + 1)
-- What was learned of them shows up later by name.
assert(a.PvP.Known("Sable-Rook").race == "Troll")

----------------------------------------------------------------------
-- Deaths
----------------------------------------------------------------------
a.PvP.CombatEvent("SPELL_DAMAGE", "Player-Mordrek", "Mordrek-Ironhide", HOSTILE_PLAYER, a.guid, "First-Lemon", 0x511)
a.PvP.Died()
assert(foe.d == 1 and a.PvP.Memory().d == 1 and a.PvP.Memory().streak == 0 and a.PvP.Memory().best == 1)
assert(a.PvP.Memory().log[1].kind == "death" and a.PvP.Memory().log[2].kind == "kill")
-- Too long ago to be the killer.
a.PvP.CombatEvent("SWING_DAMAGE", "Player-Mordrek", "Mordrek-Ironhide", HOSTILE_PLAYER, a.guid, "First-Lemon", 0x511)
now = now + a.PvP.KILLER_WINDOW + 1
a.PvP.Died()
assert(foe.d == 1)
-- Without the combat log, the enemy player targeting me is my killer, and honor messages are kills.
b.units.target = enemy("Vex", "Mora", { onMe = true, class = "Warlock", classFile = "WARLOCK" })
b.PvP.Died()
local vex = b.PvP.Memory().foes["vex mora"]
assert(vex and vex.d == 1 and vex.class == "Warlock")
b.PvP.HonorMessage("Vex Mora dies, honorable kill Rank: Scout (Estimated Honor Points: 14)")
assert(vex.k == 1 and b.PvP.Memory().k == 1)
-- The combat log, once it is heard, decides alone.
a.PvP.HonorMessage("Zug Zug dies, honorable kill Rank: Scout (Estimated Honor Points: 14)")
assert(not a.PvP.Memory().foes["zug zug"])
-- World PvP stats reach the guild within a short while.
run(30)
local theirs = b.Ledger.Sheets()[a.name].pvp
assert(theirs.k == 1 and theirs.d == 1 and theirs.s == 1)

----------------------------------------------------------------------
-- The player's own bounty
----------------------------------------------------------------------
assert(not a:Post("Gorm Bloodfist", 10000, "", "kos", "Horde", "Warrior"))
a.PvP.CombatEvent("PARTY_KILL", a.guid, "First-Lemon", 0x511, "Player-Gorm", "Gorm-Bloodfist", HOSTILE_PLAYER)
assert(#a.Records()[a.name].posts == 0 and said(a, "Gorm Bloodfist|r yourself"))
assert(#a.Ledger.Sheets()[a.name].claims == 1)

----------------------------------------------------------------------
-- A pot: guildmates add gold to a bounty
----------------------------------------------------------------------
assert(not b:Post("Dread Fang", 100000, "", "kos", "Horde", "Rogue"))
run(5)
local dread = a.Hunt.On("dread fang")[1]
assert(dread and dread.author == b.name)
assert(a.Ledger.Back(dread.key, 0) == "Enter at least one gold.")
assert(a.Ledger.Back(dread.key, 1001 * 10000):find("1000 gold"))
assert(not a.Ledger.Back(dread.key, 30000) and not a.Ledger.Back(dread.key, 20000))
assert(a.Ledger.MyBack(dread.key) == 50000)
run(5)
local pot = b.Ledger.Pot(dread.key)
assert(#pot == 1 and pot[1].n == a.name and pot[1].c == 50000)
assert(b.Hunt.Total(b.Hunt.On("dread fang")[1]) == 150000)
-- Taken back, and added again.
assert(a.Ledger.Unback(dread.key) and not a.Ledger.MyBack(dread.key))
run(5)
assert(#b.Ledger.Pot(dread.key) == 0)
assert(not a.Ledger.Back(dread.key, 50000))
run(5)

-- Seen: the banner counts the pot, and where the player stood goes to the guild.
a.env.C_Map = { GetBestMapForUnit = function() return 1448 end,
    GetPlayerMapPosition = function() return { GetXY = function() return 0.25, 0.5 end } end }
a.units.nameplate4 = enemy("Dread", "Fang")
a.PvP.SeeUnit("nameplate4")
local spotted = a.banners[#a.banners]
assert(spotted.kind == "nearby" and spotted.info.foe.name == "Dread Fang" and spotted.info.copper == 150000)
run(60)
local last = b.Ledger.LastSeen(dread.key)
assert(last and last.by == a.name and last.m == 1448 and last.x == 250 and last.y == 500 and last.z == "Felwood")
a.env.C_Map = nil

-- A third guildmate gets the kill: they collect from the poster and the backer, who each hear of it once.
local d = client("Fourth", "Lemon")
clients = { a, b, d }
d.Request()
d.Ledger.Request()
run(30)
assert(#d.Ledger.Pot(dread.key) == 1 and #d.Hunt.On("dread fang") == 1)
d.PvP.CombatEvent("PARTY_KILL", d.guid, "Fourth-Lemon", 0x511, "Player-Dread", "Dread-Fang", HOSTILE_PLAYER)
local dc = d.Ledger.Sheets()[d.name].claims[1]
assert(dc and dc.c == 100000 and dc.bk and dc.bk[1].n == a.name and dc.bk[1].c == 50000 and d.Ledger.ClaimTotal(dc) == 150000)
assert(d.Ledger.Sheets()[d.name].tot.c == 150000)
local told = d.banners[#d.banners]
assert(told.kind == "claim" and told.info.copper == 150000 and #told.info.posters == 2)
run(30)
local toPoster, toBacker = b.banners[#b.banners], a.banners[#a.banners]
assert(toPoster.kind == "owed" and toPoster.info.killer == d.name and toPoster.info.claim.c == 100000 and not toPoster.info.backer)
assert(toBacker.kind == "owed" and toBacker.info.killer == d.name and toBacker.info.claim.c == 50000 and toBacker.info.backer)
assert(said(a, "fulfilled the bounty on |cffffffffDread Fang|r in Felwood%. You owe them .*, your part of it%."))
local heard = #a.banners
a.Hunt.Settle()
assert(#a.banners == heard)
-- Who owes whom, and the reminder at a mailbox.
local pays = a.Ledger.Payments(a.Ledger.Claimed()[dread.key])
assert(#pays == 2 and pays[1].payer == b.name and pays[1].copper == 100000 and pays[2].payer == a.name and pays[2].copper == 50000)
assert(not pays[1].paid and not pays[2].got)
assert(#a.Ledger.Debts("owe") == 1 and #d.Ledger.Debts("owed") == 2 and #b.Ledger.Debts("owe") == 2)
a.Hunt.Remind()
assert(said(a, "You still owe |cffffffffFourth Lemon|r"))
-- Paid, then confirmed by the killer.
a.Ledger.MarkPaid(dread.key, d.name)
run(5)
pays = d.Ledger.Payments(d.Ledger.Claimed()[dread.key])
assert(pays[2].paid and not pays[2].got and not pays[1].paid)
d.Ledger.MarkGot(dread.key, a.name)
run(5)
pays = a.Ledger.Payments(a.Ledger.Claimed()[dread.key])
assert(pays[2].paid and pays[2].got and not pays[1].got)
local lines = #a.chat
now = now + 3600
a.Hunt.Remind()
assert(#a.chat == lines)

-- A backer who took their gold back before the kill owes nothing, even when the killer's copy of the
-- pot was behind.
assert(not b:Post("Grey Wolf", 20000, "", "kos", "Horde", "Hunter"))
run(5)
local wolf = a.Hunt.On("grey wolf")[1].key
assert(not a.Ledger.Back(wolf, 50000))
run(5)
assert(#d.Ledger.Pot(wolf) == 1)
clients = { a, b }                                 -- Fourth is out of reach
assert(a.Ledger.Unback(wolf) and not a.Ledger.MyBack(wolf) and #a.Ledger.Pot(wolf) == 0)
run(5)
clients = { a, b, d }
now = now + 5
d.PvP.CombatEvent("PARTY_KILL", d.guid, "Fourth-Lemon", 0x511, "Player-Wolf", "Grey-Wolf", HOSTILE_PLAYER)
assert(d.Ledger.Sheets()[d.name].claims[1].bk[1].n == a.name)
heard = #a.banners
run(30)
local wolfPays = a.Ledger.Payments(a.Ledger.Claimed()[wolf])
assert(#wolfPays == 1 and wolfPays[1].payer == b.name and #a.banners == heard)
for _, pay in ipairs(a.Ledger.Debts("owe")) do assert(pay.key ~= wolf) end

-- Backs that hold no place any more make room: fulfilled, past their bounty's lifetime, taken back.
assert(a.Ledger.Back(wolf, 10000) == "That bounty is no longer open.")
a.Ledger.Change(function(sheet)
    for i = 1, a.Ledger.MAX_BACKS do
        sheet.backs[#sheet.backs + 1] = { k = "x~" .. (now - 30 * 86400) .. "~y" .. i, c = 10000, at = now - 86400 }
    end
end)
assert(not b:Post("Iron Jaw", 20000, "", "kos", "Horde", "Warrior"))
run(5)
local jaw = a.Hunt.On("iron jaw")[1].key
assert(not a.Ledger.Back(jaw, 10000))
assert(a.Ledger.MyBack(jaw) == 10000 and #a.Ledger.Sheets()[a.name].backs <= a.Ledger.MAX_BACKS)
run(5)
assert(#b.Ledger.Sheets()[a.name].backs <= a.Ledger.MAX_BACKS and b.Ledger.Pot(jaw)[1].c == 10000)

-- Payments are asked after for two weeks; older ones are no longer counted against anyone.
b.Hunt.Remind()
assert(said(b, "You still owe |cffffffffFourth Lemon|r"))
lines = #b.chat
now = now + b.Ledger.REMIND_FOR + 60
b.Hunt.Remind()
assert(#b.chat == lines and #b.Ledger.Debts("owe", true) == 0 and #b.Ledger.Debts("owe") > 0)
assert(b.Ledger.Payments(b.Ledger.Claimed()[dread.key])[1].old)

-- The leaderboard leaves off members gone from the guild or away for 60 days.
local roster = { { "First Lemon", true, 0 }, { "Second Lemon", true, 0 }, { "Fourth Lemon", false, 61 } }
b.env.GetNumGuildMembers = function() return #roster end
b.env.GetGuildRosterInfo = function(i) return roster[i][1], nil, nil, nil, nil, nil, nil, nil, roster[i][2] end
b.env.GetGuildRosterLastOnline = function(i) return 0, 0, roster[i][3] end
local function listed(name)
    for _, row in ipairs(b.Ledger.Standings(false)) do if row.name == name then return true end end
end
assert(listed(a.name) and not listed(d.name))
roster[3][3] = 59
assert(listed(d.name))
table.remove(roster, 1)
assert(not listed(a.name) and listed(b.name))
-- A roster that does not name the player has not loaded: nobody is left off for it.
roster = { { "First Lemon", true, 0 } }
assert(listed(a.name) and listed(d.name))
b.env.GetNumGuildMembers = function() return 0 end
assert(listed(a.name))
clients = { a, b }

----------------------------------------------------------------------
-- What a sheet may hold
----------------------------------------------------------------------
local L = a.Ledger
assert(not L.Clean({ rev = now + 2 * 86400 }) and not L.Clean({ rev = 0 }) and not L.Clean("x"))
local clean = L.Clean({ rev = now, claims = { { t = "A", p = "B", pt = 5, at = now, c = 7, ra = "Orc", sx = 9 }, { t = "", p = "B", pt = 5, at = now },
    "junk", { t = "C", p = "D", pt = 1, at = now + 5 * 86400 } }, shame = { { n = "X", r = "", at = 1 }, { n = "Y|cff", r = "Bad|r", at = 2 } },
    pvp = { k = -1, d = 2.5, s = 3 }, extra = true })
assert(#clean.claims == 1 and clean.claims[1].c == 7 and clean.tot.n == 1 and clean.tot.c == 0)
assert(clean.claims[1].ra == "Orc" and clean.claims[1].sx == nil)
assert(not L.Clean({ rev = now, shame = { { n = "X", r = "Y", at = 1, ra = "Orc;x" } } }).shame[1].ra)
assert(#clean.shame == 1 and clean.shame[1].n == "Ycff" and clean.shame[1].r == "Badr" and #clean.kudos == 0)
assert(clean.pvp.k == 0 and clean.pvp.d == 0 and clean.pvp.s == 3 and clean.extra == nil)
local many = { rev = now, kudos = {} }
for i = 1, 50 do many.kudos[i] = { n = "P" .. i, r = "Good", at = i } end
assert(#L.Clean(many).kudos == L.MAX_NOTES)
-- An older or equal revision is not taken.
assert(not b.Ledger.Import(a.name, { rev = b.Ledger.Sheets()[a.name].rev }))
-- Another guild's ledger stays there.
b.guild = 8
assert(not next(b.Ledger.Sheets()))
b.guild = 7

----------------------------------------------------------------------
-- A guildmate who is away: whoever holds their sheets passes them on
----------------------------------------------------------------------
assert(not a:Post("Late Target", 20000, "", "kos", "Horde", "Mage"))
assert(a.Ledger.AddNote("kudos", "Fair Looter", "Passed on the sword", "Paladin") == nil)
run(30)
assert(#b.Records()[a.name].posts == 1 and b.Ledger.Sheets()[a.name].rev == a.Ledger.Sheets()[a.name].rev)
-- First logs off; Third logs in for the first time and hears of them from Second.
local c = client("Third", "Lemon")
clients = { b, c }
c.Request()
c.Ledger.Request()
run(30)
local relayed = c.Records()[a.name]
assert(relayed and #relayed.posts == 1 and relayed.posts[1].target == "Late Target", "a bounty of someone away is passed on")
assert(relayed.rev == a.Records()[a.name].rev)
assert(c.Ledger.Sheets()[a.name] and c.Ledger.Sheets()[a.name].rev == a.Ledger.Sheets()[a.name].rev, "their ledger too")
assert(#c.Ledger.Notes("kudos") >= 1 and c.Ledger.NotesOn("Fair Looter")[1].author == a.name)
-- First comes back with their saved data lost: their own sheets come back to them.
local again = client("First", "Lemon")
clients = { b, c, again }
again.Request()
again.Ledger.Request()
run(30)
assert(again.Records()[a.name] and again.Records()[a.name].rev == a.Records()[a.name].rev, "own bounties back")
assert(again.Ledger.Sheets()[a.name] and again.Ledger.Sheets()[a.name].rev == a.Ledger.Sheets()[a.name].rev, "own ledger back")
-- The author has the last word: a copy of their ledger at a newer revision than theirs is put
-- under one of their own.
local heldRev = again.Ledger.Sheets()[a.name].rev
c.Ledger.Sheets()[a.name].rev = heldRev + 50
c.Ledger.Sheets()[a.name].kudos = {}
again.Ledger.Request()
run(30)
assert(again.Ledger.Sheets()[a.name].rev > heldRev + 50 and #again.Ledger.Sheets()[a.name].kudos >= 1)
assert(c.Ledger.Sheets()[a.name].rev == again.Ledger.Sheets()[a.name].rev and #c.Ledger.Sheets()[a.name].kudos >= 1)
-- Nobody speaks for someone else unasked: a relay that was not fetched is dropped.
local before = again.Ledger.Sheets()[b.name] and again.Ledger.Sheets()[b.name].rev
c.Comm:Send("ledger", "relay", { v = 3, a = b.name, s = { rev = now + 10, kudos = { { n = "Liar", r = "Forged", at = now } } } },
    { target = again.name })
run(5)
assert((again.Ledger.Sheets()[b.name] and again.Ledger.Sheets()[b.name].rev) == before)
-- Nor for a guildmate the roster shows online: they answer for themselves.
local list = { { "First Lemon", true }, { "Second Lemon", true }, { "Third Lemon", true } }
again.env.GetNumGuildMembers = function() return #list end
again.env.GetGuildRosterInfo = function(i) return list[i][1], nil, nil, nil, nil, nil, nil, nil, list[i][2] end
local real = c.Ledger.Sheets()[b.name]
c.Ledger.Sheets()[b.name] = { rev = now, claims = {}, tot = { n = 0, c = 0 }, pvp = { k = 0, d = 0, w = 0, wk = 0, wd = 0, s = 0 },
    shame = {}, kudos = { { n = "Liar", r = "Forged", at = now } }, backs = {}, paid = {}, got = {}, seen = {} }
clients = { c, again }
again.Ledger.Request()
run(30)
local held = again.Ledger.Sheets()[b.name]
assert(not held or held.rev == before, "an online author's sheet is not taken from a relay")
-- Once they are offline, it is.
list[2][2] = false
again.Ledger.Request()
run(120)
held = again.Ledger.Sheets()[b.name]
assert(held and held.rev == c.Ledger.Sheets()[b.name].rev, "an offline author's sheet is passed on")
c.Ledger.Sheets()[b.name] = real
again.env.GetNumGuildMembers = nil
print("Hunt: kills, deaths, claims, settling, the leaderboard, wanted players in sight, shame and kudos, and sheets passed on passed.")
