local _, board = ...
local log = board.Log or function() end
----------------------------------------------------------------------
-- Boogie's Guild Suite - the hunt
--
-- What the Bounty Board does by itself:
--   - The player's world PvP kill of someone with an open bounty fulfills it: the claim goes into
--     the player's ledger (Ledger.lua), which the guild sees, with the gold guildmates added to it,
--     and a banner says whom to collect from.
--   - A poster hears of a claim on one of their bounties: it closes, and a banner says whom they
--     owe. A backer hears the same of their part. The player's own bounty closes when they get the
--     kill themselves, with a claim only for what backers added.
--   - An enemy player with an open bounty comes into sight in the open world: a banner, once per
--     NEARBY_EVERY seconds for each, and where the player stands goes into their ledger as where
--     the target was last seen (unless switched off: "bountyWhere").
--   - At a mailbox, the player hears what they still owe for bounties fulfilled in the last two
--     weeks (Ledger.REMIND_FOR).
--   - The player groups with someone on the guild's shame or kudos list: a chat message, once
--     each time they join.
-- Banners and chat lines go through Hunt.Notify; Bounty/Banner.lua sets Hunt.Banner to show them.
----------------------------------------------------------------------
local NEARBY_EVERY, TELL_OWED_FOR, REMIND_EVERY = 600, 3 * 24 * 60 * 60, 600
local KEEP_TOLD = 30 * 24 * 60 * 60
local LINK = "addon:BoogiesGuildSuite:bounty:"

local Hunt = { NEARBY_EVERY = NEARBY_EVERY, LINK = LINK }
board.Hunt = Hunt

local function me() return board.Owner() end
local function secret(...)
    local c = board.Crafting and board.Crafting.Compat
    return c and c.IsSecret and c.IsSecret(...) or false
end
local function keyOf(author, post) return board.Ledger.BountyKey(author, post.time, post.target) end

-- Whether a bounty on `target` is one on the player whose key this is. A target written without a
-- surname matches every player of that name.
function Hunt.Matches(target, key)
    local t = board.Norm(target)
    if t == "" or not key or key == "" then return false end
    if t == key then return true end
    return not t:find(" ", 1, true) and key:match("^(%S+)") == t
end

-- Every bounty on the guild's board: { author, post, key, claim = { author, claim } once fulfilled }.
function Hunt.Bounties()
    local out = {}
    local claimed = board.Ledger.Claimed()
    local oldest = GetServerTime() - (board.LIFETIME or 7 * 24 * 60 * 60)
    for author, sheet in pairs(board.Records() or {}) do
        for _, post in ipairs(sheet.posts) do
            local key = keyOf(author, post)
            if post.time > oldest then
                out[#out + 1] = { author = author, post = post, key = key, claim = claimed[key] }
            end
        end
    end
    return out
end
-- The open bounties on one player.
function Hunt.On(key)
    local out = {}
    for _, b in ipairs(Hunt.Bounties()) do
        if not b.claim and Hunt.Matches(b.post.target, key) then out[#out + 1] = b end
    end
    return out
end

-- A bounty's whole reward: the poster's and every backer's part.
function Hunt.Total(b)
    local copper = b.post.copper or 0
    for _, part in ipairs(board.Ledger.Pot(b.key)) do copper = copper + part.c end
    return copper
end
local function total(list)
    local copper = 0
    for _, b in ipairs(list) do copper = copper + Hunt.Total(b) end
    return copper
end
local function posters(list)
    local names = {}
    for _, b in ipairs(list) do names[#names + 1] = b.author end
    return names
end
local function zone()
    local z = GetRealZoneText and GetRealZoneText()
    return type(z) == "string" and not secret(z) and z ~= "" and z or nil
end
-- Where the player stands: the map, and x and y in thousandths of it; nil where the client won't say.
local function position()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or type(map) ~= "number" or secret(map) then return end
    local got, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
    if not (got and pos and pos.GetXY) then return end
    local x, y = pos:GetXY()
    if type(x) ~= "number" or type(y) ~= "number" or secret(x, y) or x <= 0 or y <= 0 then return end
    return map, math.floor(x * 1000 + 0.5), math.floor(y * 1000 + 0.5)
end
Hunt.Position = position

----------------------------------------------------------------------
-- Telling the player
----------------------------------------------------------------------
local function coins(copper)
    local c = board.Crafting and board.Crafting.Compat
    return c and c.Coins and c.Coins(copper) or (tostring(math.floor(copper / 10000)) .. "g")
end
local function names(list)
    if #list <= 2 then return table.concat(list, " and ") end
    return list[1] .. ", " .. list[2] .. " and " .. (#list - 2) .. " more"
end
-- A line in the chat. `kind` is the notification it belongs to (Notify.lua), which may be off;
-- without one, the "bountyChat" setting says.
local function chat(text, key, kind)
    if kind then
        if not board.Notify.Chats(kind) then return end
    elseif board.Options and board.Options.Get("bountyChat") == false then
        return
    end
    local link = key and (" |cffffd100|H" .. LINK .. key .. "|h[Open]|h|r") or ""
    local frame = DEFAULT_CHAT_FRAME
    local line = "|cffd4a017[Bounty Board]|r " .. text .. link
    if frame and frame.AddMessage then frame:AddMessage(line) else print(line) end
end
Hunt.Chat = chat

-- kind and what the banner and the chat line say:
--   claim   { foe, copper, posters, key }      the player fulfilled bounties by a kill
--   own     { foe, key }                       the player got the kill on their own bounty
--   owed    { killer, claim, key, backer }     a guildmate fulfilled one of the player's bounties, or
--                                              one they added to (backer: claim.c is their part)
--   nearby  { foe, copper, posters, key, mode, count }
--   group   { name, notes }                    chat only
local function white(s) return "|cffffffff" .. tostring(s) .. "|r" end
-- The chat line of notification `kind`, in the player's words (Notify.lua).
local function said(kind, values) return board.Notify.Text(kind, "text", values) end
function Hunt.Notify(kind, info)
    local N = board.Notify
    if kind == "claim" then
        chat(said("claim", { target = white(info.foe.name), gold = coins(info.copper), posters = names(info.posters),
            bounties = #info.posters > 1 and (#info.posters .. " bounties") or "a bounty" }), info.key, "claim")
    elseif kind == "own" then
        chat(string.format("You killed |cffffffff%s|r yourself: your bounty on them is closed.", info.foe.name), nil, "claim")
    elseif kind == "owed" then
        local c = info.claim
        chat(said("owed", { killer = white(info.killer), whose = info.backer and "the" or "your", target = white(c.t),
            where = c.z and (" in " .. c.z) or "", gold = coins(c.c), part = info.backer and ", your part of it" or "" }),
            info.key, "owed")
    elseif kind == "nearby" then
        chat(said("nearby", { target = white(info.foe.name), class = info.foe.class and (" (" .. info.foe.class .. ")") or "",
            gold = coins(info.copper), posters = names(info.posters),
            about = table.concat({ info.foe.level and ("Level " .. info.foe.level) or "", info.foe.race or "", info.foe.class or "" }, " "),
            detail = (info.count or 1) > 1 and (info.count .. " bounties") or ("from " .. names(info.posters)) }), info.key, "nearby")
    elseif kind == "group" then
        for _, item in ipairs(info.notes) do
            local tag = item.kind == "shame" and "|cffff5050Shame|r" or "|cff50e050Kudos|r"
            chat(string.format("%s for |cffffffff%s|r, who joined your group: \"%s\" (%s)", tag, info.name, item.note.r, item.author))
        end
    end
    if kind ~= "group" and kind ~= "own" then
        N.Sound(kind)
        if Hunt.Banner and N.Shows(kind) then Hunt.Banner(kind, info) end
    end
end

----------------------------------------------------------------------
-- Kills: fulfilling bounties
----------------------------------------------------------------------
function Hunt.OnKill(foe)
    local hits = Hunt.On(foe.key)
    if #hits == 0 then return end
    local claims, paid, mine = {}, {}, {}
    local now, where, self = GetServerTime(), zone(), me()
    local race, sex = board.Faces.Get(foe.name)
    for _, b in ipairs(hits) do
        local p = b.post
        -- What guildmates added goes with the claim: each owes the killer their part.
        local bk = {}
        for _, part in ipairs(board.Ledger.Pot(b.key)) do
            if part.n ~= self and #bk < board.Ledger.MAX_BACKERS then bk[#bk + 1] = { n = part.n, c = part.c } end
        end
        local own = b.author == self
        if own then mine[#mine + 1] = p end
        if not own or #bk > 0 then
            claims[#claims + 1] = { t = p.target, p = b.author, pt = p.time, c = own and 0 or (p.copper or 0), at = now, z = where,
                cl = p.class ~= "" and p.class or foe.class, r = p.reason ~= "" and p.reason or nil, m = p.mode,
                ra = race or p.race, sx = race and sex or p.sex, bk = #bk > 0 and bk or nil }
            paid[#paid + 1] = b
        end
    end
    if #mine > 0 then
        board:CloseFulfilled(mine)
        Hunt.Notify("own", { foe = foe })
    end
    if #claims == 0 then return end
    log("Hunt", "Killed %s: %d bounties fulfilled", foe.name, #claims)
    board.Ledger.AddClaims(claims)
    local copper, from, named = 0, {}, {}
    local function payer(name)
        if not named[name] then named[name] = true; from[#from + 1] = name end
    end
    for _, c in ipairs(claims) do
        copper = copper + board.Ledger.ClaimTotal(c)
        if c.c > 0 then payer(c.p) end
        for _, part in ipairs(c.bk or {}) do payer(part.n) end
    end
    Hunt.Notify("claim", { foe = foe, copper = copper, posters = from, key = paid[1].key })
end

-- Bounties the player added to that a guildmate fulfilled: told once each, when it happened in the
-- last TELL_OWED_FOR seconds. Kept per account (BoogiesGuildSuiteDB.bountyTold[key] = when).
local function toldStore()
    if type(BoogiesGuildSuiteDB) ~= "table" then BoogiesGuildSuiteDB = {} end
    if type(BoogiesGuildSuiteDB.bountyTold) ~= "table" then BoogiesGuildSuiteDB.bountyTold = {} end
    return BoogiesGuildSuiteDB.bountyTold
end
local function settleBacks(claimed, now)
    local told, self = toldStore(), me()
    for key, at in pairs(told) do
        if type(at) ~= "number" or now - at > KEEP_TOLD then told[key] = nil end
    end
    for key, item in pairs(claimed) do
        local c = item.claim
        if item.author ~= self and not told[key] and now - c.at <= TELL_OWED_FOR then
            -- The part the player owes: what they held before the kill, not more.
            for _, pay in ipairs(board.Ledger.Payments(item)) do
                if pay.payer == self and pay.payer ~= c.p then
                    told[key] = now
                    Hunt.Notify("owed", { killer = item.author, key = key, backer = true,
                        claim = { t = c.t, c = pay.copper, z = c.z, cl = c.cl, ra = c.ra, sx = c.sx } })
                end
            end
        end
    end
end

-- The player's own bounties that a guildmate fulfilled: they close, and the player hears whom they
-- owe, when it happened in the last TELL_OWED_FOR seconds. Then the bounties they added to.
function Hunt.Settle()
    local claimed = board.Ledger.Claimed()
    settleBacks(claimed, GetServerTime())
    local sheet = (board.Records() or {})[me()]
    if not sheet or #sheet.posts == 0 then return end
    local closing, owed = {}, {}
    for _, post in ipairs(sheet.posts) do
        local key = keyOf(me(), post)
        local item = claimed[key]
        if item and not item.claim.g and item.author ~= me() then
            closing[#closing + 1] = post
            owed[#owed + 1] = { killer = item.author, claim = item.claim, key = key }
        end
    end
    if #closing == 0 then return end
    board:CloseFulfilled(closing)
    local now = GetServerTime()
    for _, info in ipairs(owed) do
        if now - info.claim.at <= TELL_OWED_FOR then Hunt.Notify("owed", info) end
    end
end

----------------------------------------------------------------------
-- Enemies in sight
----------------------------------------------------------------------
local nearbyAt = {}
function Hunt.OnSeen(foe)
    local hits = Hunt.On(foe.key)
    if #hits == 0 then return end
    local now = GetServerTime()
    if nearbyAt[foe.key] and now - nearbyAt[foe.key] < NEARBY_EVERY then return end
    nearbyAt[foe.key] = now
    log("Hunt", "%s is in sight, with %d open bounties", foe.name, #hits)
    Hunt.Notify("nearby", { foe = foe, copper = total(hits), posters = posters(hits), key = hits[1].key,
        mode = hits[1].post.mode, count = #hits })
    if board.Options and board.Options.Get("bountyWhere") == false then return end
    local map, x, y = position()
    local z = zone()
    if not (map or z) then return end
    for _, b in ipairs(hits) do board.Ledger.Saw(b.key, map, x, y, z) end
end

----------------------------------------------------------------------
-- The mailbox: what the player still owes
----------------------------------------------------------------------
local remindedAt
function Hunt.Remind()
    local now = GetServerTime()
    if remindedAt and now - remindedAt < REMIND_EVERY then return end
    local owe = {}
    for _, pay in ipairs(board.Ledger.Debts("owe", true)) do
        if not pay.paid then owe[#owe + 1] = pay end
    end
    if #owe == 0 then return end
    remindedAt = now
    for i = 1, math.min(3, #owe) do
        local pay = owe[i]
        chat(string.format("You still owe |cffffffff%s|r %s for the bounty on |cffffffff%s|r. Mark it paid on the board once sent.",
            pay.killer, coins(pay.copper), pay.target), pay.key)
    end
    if #owe > 3 then chat(string.format("And %d more on the Bounty Board.", #owe - 3)) end
end

----------------------------------------------------------------------
-- The group: shame and kudos
----------------------------------------------------------------------
local greeted = {}
local function groupNames()
    local out = {}
    if not (IsInGroup and IsInGroup()) then return out end
    local raid = IsInRaid and IsInRaid()
    local count = raid and GetNumGroupMembers() or (GetNumSubgroupMembers and GetNumSubgroupMembers() or GetNumGroupMembers() - 1)
    for i = 1, count or 0 do
        local first, surname = UnitFullName((raid and "raid" or "party") .. i)
        if type(first) == "string" and not secret(first, surname) then
            out[#out + 1] = surname and surname ~= "" and (first .. " " .. surname) or first
        end
    end
    return out
end
function Hunt.CheckGroup()
    local present, self = {}, board.Norm(me())
    for _, name in ipairs(groupNames()) do
        local key = board.Norm(name)
        present[key] = true
        if key ~= self and not greeted[key] then
            greeted[key] = true
            local notes = board.Ledger.NotesOn(name)
            if #notes > 0 then
                log("Hunt", "%s joined the group, with %d notes", name, #notes)
                Hunt.Notify("group", { name = name, notes = notes })
            end
        end
    end
    for key in pairs(greeted) do
        if not present[key] then greeted[key] = nil end
    end
end

if board.PvP then
    board.PvP.Listen("kill", function(foe) Hunt.OnKill(foe) end)
    board.PvP.Listen("seen", function(foe) Hunt.OnSeen(foe) end)
end
board.Ledger.Listen(function() Hunt.Settle() end)

local events = CreateFrame("Frame")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(events.RegisterEvent, events, "MAIL_SHOW")
local pending
events:SetScript("OnEvent", function(_, event)
    if event == "MAIL_SHOW" then return Hunt.Remind() end
    if pending then return end
    pending = true
    C_Timer.After(2, function()
        pending = nil
        Hunt.CheckGroup()
    end)
end)
