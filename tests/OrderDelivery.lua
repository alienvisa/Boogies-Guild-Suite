-- Run with Lua 5.1 from the repository root. Only the WoW client and transport are mocked.
-- Taking orders, what a trade or a mail delivers, and changing or withdrawing an order.
strmatch = string.match
local function noop() end
dofile("BoogiesGuildSuite/Libs/LibStub.lua")
dofile("BoogiesGuildSuite/Libs/LibSerialize.lua")
dofile("BoogiesGuildSuite/Libs/LibDeflate.lua")
local codec, wire = LibStub("EVRFeatures-LibSerialize"), LibStub("LibDeflate")
local now, packets, pending = 2000000, {}, {}
local FILES = { "Notify", "Debug", "Version", "Comm", "Repair", "Bounty", "Sync", "Crafting/Client", "Crafting/ProfCatalogForever",
    "Crafting/Professions", "Crafting/ProfDirectory", "Crafting/ProfSync", "Crafting/CraftOrders", "Crafting/Sync" }
local function link(id) return "|cffffffff|Hitem:" .. id .. ":0|h[Item]|h|r" end
local function client(first, surname)
    local c = { name = first .. " " .. surname, frames = {}, said = {}, mine = {}, theirs = {}, mail = {}, bags = {} }
    local comm, handlers = {}, {}
    function comm.RegisterComm(_, prefix, callback) handlers[prefix] = callback end
    c.receive = function(prefix, ...) if handlers[prefix] then handlers[prefix](prefix, ...) end end
    function comm:SendCommMessage(prefix, message, channel, target)
        packets[#packets + 1] = { prefix, message, channel, c.name, to = target }
    end
    local cursor
    local env
    env = setmetatable({
        LibStub = function(name) if name == "AceComm-3.0" then return comm end return LibStub(name) end,
        CreateFrame = function()
            local f = { scripts = {}, events = {} }
            function f.RegisterEvent(self, e) self.events[e] = true end
            function f.SetScript(self, k, fn) self.scripts[k] = fn end
            c.frames[#c.frames + 1] = f
            return f
        end,
        print = function(s) c.said[#c.said + 1] = s end,
        GetServerTime = function() return now end,
        UnitFullName = function(unit)
            if unit == "NPC" then return (c.npc or ""):match("^(%S+) (%S+)$") end
            return first, surname
        end,
        IsInGuild = function() return true end, GetGuildInfo = function() return "Zug and the Zugs" end,
        GetRealmName = function() return "Forever" end, C_Club = { GetGuildClubId = function() return 7 end },
        C_AddOns = { GetAddOnMetadata = function() return "0.13.0" end },
        GetProfessions = function() if first == "Second" then return 1 end end,
        GetProfessionInfo = function() return "Alchemy", nil, 150, 150, nil, nil, 171 end,
        IsPlayerSpell = function(id) return id == 2329 end,
        GetNumGuildMembers = function() return 0 end,
        securecallfunction = function(fn, ...) return fn(...) end,
        GetTime = function() return now end, date = os.date,
        C_Timer = { NewTicker = noop, After = function(delay, fn) pending[#pending + 1] = { at = now + delay, fn = fn } end },
        -- The trade window.
        ERR_TRADE_COMPLETE = "Trade complete.",
        GetTradePlayerItemLink = function(i) return c.mine[i] and link(c.mine[i][1]) end,
        GetTradePlayerItemInfo = function(i) if c.mine[i] then return "Item", 1, c.mine[i][2] end end,
        GetPlayerTradeMoney = function() return c.money or 0 end,
        GetTradeTargetItemLink = function(i) return c.theirs[i] and link(c.theirs[i][1]) end,
        GetTradeTargetItemInfo = function(i) if c.theirs[i] then return "Item", 1, c.theirs[i][2] end end,
        -- The mail.
        GetSendMailItem = function(i) if c.mail[i] then return "Item", c.mail[i][1], 1, c.mail[i][2], 1 end end,
        GetSendMailCOD = function() return c.cod or 0 end,
        SendMail = noop,
        hooksecurefunc = function(name, fn)
            local real = env[name]
            env[name] = function(...) real(...); fn(...) end
        end,
        -- One bag.
        NUM_BAG_SLOTS = 0,
        CursorHasItem = function() return cursor ~= nil end,
        ClearCursor = function() cursor = nil end,
        ClickSendMailItemButton = function(i) c.mail[i], cursor = cursor, nil end,
        C_Container = {
            GetContainerNumSlots = function() return 4 end,
            GetContainerItemInfo = function(_, slot)
                local it = c.bags[slot]
                return it and { itemID = it[1], stackCount = it[2], isLocked = false }
            end,
            PickupContainerItem = function(_, slot) cursor = { c.bags[slot][1], c.bags[slot][2] } end,
            SplitContainerItem = function(_, slot, n) cursor = { c.bags[slot][1], n } end,
        },
    }, { __index = _G })
    c.env = env
    for _, file in ipairs(FILES) do
        setfenv(assert(loadfile("BoogiesGuildSuite/" .. file .. ".lua")), env)("BoogiesGuildSuite", c)
    end
    c.Crafting.BindGuild()
    c.O = c.Crafting.CraftOrders
    c.banners = {}
    c.O.uiBanner = function(kind, o) c.banners[#c.banners + 1] = kind .. " " .. o.id end
    function c.fire(event, ...) c.O.frame.scripts.OnEvent(c.O.frame, event, ...) end
    return c
end
local a, b, c = client("First", "Lemon"), client("Second", "Lemon"), client("Third", "Lemon")
local everyone = { a, b, c }
local function acted(packet)
    if packet[1] ~= "EVRSync2" then return nil end
    local ok, m = codec:Deserialize(wire:DecodeForWoWAddonChannel(packet[2]))
    return ok and m.d == "craftorder" and m.a or nil
end
-- Delivers every message but the actions in `lost`, running the timers due in five minutes.
local function deliver(lost)
    while true do
        while #packets > 0 do
            local packet = table.remove(packets, 1)
            for _, p in ipairs(everyone) do
                if not (lost and lost[acted(packet)]) and (not packet.to or packet.to:gsub("-", " ") == p.name) then
                    p.receive(unpack(packet))
                end
            end
        end
        table.sort(pending, function(x, y) return x.at < y.at end)
        if #pending == 0 or pending[1].at > now + 300 then break end
        local timer = table.remove(pending, 1)
        now = math.max(now, math.ceil(timer.at))
        timer.fn()
    end
end
local function heard(who, pattern)
    for _, s in ipairs(who.said) do
        if s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):find(pattern) then return true end
    end
    return false
end
deliver()
local recipe = 2329
local item = a.Crafting.ProfCatalog.recipes[recipe][a.Crafting.ProfCatalog.F.out]
local function place(n, mode, opts)
    opts = opts or {}
    opts.recipe, opts.n, opts.mode = recipe, n, mode or "own"
    local o = assert(a.O:Place(item, opts))
    deliver()
    return o
end
local function taken(n, mode, opts)
    local o = place(n, mode, opts)
    assert(b.O:Act(o.id, "accept"))
    deliver()
    return o
end
local function st(who, o) return who.O:Get(o.id).st end
local function got(who, o) return who.O:Get(o.id).got end
-- A trade between two members, as both clients see it. `only` hears it alone.
local function trade(p, q, gives, takes, only)
    local function side(x, partner, mine, theirs)
        x.npc = partner.name
        x.fire("TRADE_SHOW")
        x.mine, x.theirs = mine, theirs
        x.fire("TRADE_ACCEPT_UPDATE", 1, 1)
    end
    side(p, q, gives, takes)
    side(q, p, takes, gives)
    for _, x in ipairs({ p, q }) do
        x.fire("TRADE_CLOSED")
        x.mine, x.theirs = {}, {}
        x.fire("TRADE_PLAYER_ITEM_CHANGED")      -- the slots empty as the window closes
        if not only or only == x then x.fire("UI_INFO_MESSAGE", 1, "Trade complete.") end
    end
end
-- A mail written by hand. The slots empty with the send when `early`.
local function mail(p, to, items, cod, early)
    p.mail, p.cod = items, cod
    p.fire("MAIL_SEND_INFO_UPDATE")
    if early then p.mail, p.cod = {}, nil end
    p.env.SendMail(to, "hello", "")
    p.mail, p.cod = {}, nil
    p.fire("MAIL_SEND_SUCCESS")
end
local function clear()
    for _, o in ipairs(a.O:Rows("mine")) do if a.O.IsActive(o) then assert(a.O:Act(o.id, "cancel")) end end
    deliver()
    for _, p in ipairs(everyone) do p.said, p.banners = {}, {} end
    now = now + 60
end

-- Every guildmate sees an open order and may take it, whether or not they know the recipe; the
-- author may not. One who does not know it leaves the order's materials as the author had them.
local o = place(2, "mats", { rg = { 999, 3 } })
assert(a.O:Get(o.id).rg[1] == 999 and #c.O:Rows("open") == 0 and c.O:Rows("guild")[1].id == o.id)
assert(c.O:CanAccept(c.O:Get(o.id)) and not a.O:CanAccept(o) and not a.O:Act(o.id, "accept"))
local rg = a.O:Get(o.id).rg[1]
assert(c.O:Act(o.id, "accept"))
deliver()
now = now + 1
for _, p in ipairs(everyone) do assert(p.O:Get(o.id).cr == c.name and p.O:Get(o.id).rg[1] == rg) end
assert(not b.O:CanAccept(b.O:Get(o.id)) and not b.O:Act(o.id, "accept"))
assert(heard(a, "Third Lemon accepted your order"))
-- An order sent to one crafter is not for another to take.
local asked = place(1, "own", { to = b.name })
assert(b.O:CanAccept(b.O:Get(asked.id)) and not c.O:CanAccept(c.O:Get(asked.id)))
clear()

-- The author's trade and mail are filled from the order's materials, so a crafter cannot name any:
-- only those of a recipe that makes the item, with its yield, live or by repair.
local function accept(who, order, rg, y)
    who.Crafting.SyncService:Publish("craftorder", "acc", { id = order.id, at = now, rg = rg, y = y })
    deliver()
    local kept = a.O:Get(order.id)
    assert(kept.cr == who.name)
    return kept
end
local function wants(order)
    local out = {}
    for _, w in ipairs((a.O:ToHand(order, "author"))) do out[#out + 1] = w.itemID .. "x" .. w.need end
    return table.concat(out, " ")
end
for _, forged in ipairs({ { { 19019, 1 } }, { { 2449, 1000, 765, 1, 3371, 1 } }, { { 2449, 1, 765, 1, 3371, 1, 19019, 1 }, 1 },
    { { 2449, 1, 765, 1, 3371, 1 }, 7 }, { nil, 7 }, { "2449,1", "x" } }) do
    local order = accept(c, place(2, "mats"), forged[1], forged[2])
    assert(wants(order) == "2449x2 765x2 3371x2" and order.y == 1, wants(order))
    clear()
end
-- As many as one craft makes: five, whatever the crafter says.
local many = 21560
o = assert(a.O:Place(many, { n = 20, mode = "mats", recipe = 1319154 }))
deliver()
assert(a.O:Get(o.id).y == 5 and wants(accept(c, o, { 4364, 1, 2319, 1 }, 1)) == "4364x4 2319x4")
clear()
-- Another real recipe for the item is the crafter's to choose, and a copy without a yield gets its own.
o = assert(a.O:Place(3577, { n = 2, mode = "mats", recipe = 3308 }))
deliver()
assert(wants(accept(c, o, { 3575, 1 })) == "3575x2")
clear()
o = place(1, "mats")
local told = { id = o.id, who = a.name, item = item, n = 1, mode = "mats", st = "accepted", cr = c.name, ts = now, at = now,
    acc = now, rg = { 19019, 1 }, y = 1 }
a.O:Repair({ told }, c.name)
assert(a.O:Get(o.id).cr == c.name and wants(a.O:Get(o.id)) == "2449x1 765x1 3371x1")
clear()

-- Deliveries add up over trades and mails, whoever wrote the mail; the last item completes the order.
o = taken(5)
trade(b, a, { { item, 2 } }, {})
assert(st(a, o) == "accepted" and got(b, o) == 2)
deliver()
assert(got(a, o) == 2 and got(c, o) == 2 and heard(a, "Second Lemon delivered 2 of 5"))
assert(b.O:ToHand(b.O:Get(o.id), "crafter")[1].need == 3)
mail(b, "first-lemon", { { item, 1 }, { item, 1 } })
deliver()
assert(got(b, o) == 4 and got(a, o) == 4)
mail(b, c.name, { { item, 1 } })                 -- to someone else
mail(b, a.name, { { item + 1, 1 } })             -- something else
mail(b, a.name, { { item, 1 } }, 500)            -- money on delivery: may be refused
deliver()
assert(got(b, o) == 4 and st(b, o) == "accepted")
b.mail = { { item, 1 } }                          -- a mail that failed
b.env.SendMail(a.name, "x", "")
b.fire("MAIL_FAILED")
b.mail = {}
b.fire("MAIL_SEND_SUCCESS")
assert(got(b, o) == 4 and st(b, o) == "accepted")
b.mail = { { item, 1 } }                          -- a mail left unsent, then another with nothing in it
b.fire("MAIL_SEND_INFO_UPDATE")
b.fire("MAIL_CLOSED")
b.mail = {}
b.env.SendMail(a.name, "x", "")
b.fire("MAIL_SEND_SUCCESS")
assert(got(b, o) == 4 and st(b, o) == "accepted")
mail(b, a.name, { { item, 1 } }, 500, true)      -- money on delivery, its slots already empty
assert(got(b, o) == 4 and st(b, o) == "accepted")
mail(b, a.name, { { item, 1 } }, nil, true)      -- slots already empty when the send is seen
deliver()
for _, p in ipairs(everyone) do assert(st(p, o) == "done", p.name) end
assert(heard(b, "Order completed: you delivered") and heard(a, "Second Lemon finished your order"))

-- One trade may complete several orders, the oldest first; what is left over counts toward the next.
local first = taken(2)
now = now + 5
local second = taken(4)
trade(b, a, { { item, 3 }, { item, 1 } }, {})
deliver()
assert(st(a, first) == "done" and st(b, first) == "done")
assert(st(a, second) == "accepted" and got(a, second) == 2 and got(b, second) == 2)
clear()

-- The order picked on the trade bar comes first.
first = taken(1)
now = now + 5
second = taken(1)
b.npc = a.name
b.fire("TRADE_SHOW")
b.mine = { { item, 1 } }
b.fire("TRADE_ACCEPT_UPDATE", 1, 1)
b.O.trade.pick = second.id
b.fire("UI_INFO_MESSAGE", 1, "Trade complete.")
deliver()
assert(st(a, second) == "done" and st(a, first) == "accepted")
b.mine = {}
clear()

-- The author's client completes an order by itself only when one trade brought all of it.
o = taken(3)
trade(b, a, { { item, 2 } }, {}, a)
deliver()
assert(st(a, o) == "accepted" and not got(a, o))
trade(b, a, { { item, 3 } }, {}, a)
deliver()
assert(st(a, o) == "done" and st(b, o) == "done")

-- Both clients see a trade; whichever is heard first, its items count once.
for _, order in ipairs({ { a, b }, { b, a } }) do
    first = taken(2)
    now = now + 5
    second = taken(2)
    trade(b, a, { { item, 2 } }, {}, order[1])
    deliver({ ask = true })
    -- The other side's own event, right after the first side's word.
    local late = order[2]
    now = now + 1
    late.npc = order[1].name
    late.fire("TRADE_SHOW")
    if late == b then late.mine = { { item, 2 } } else late.theirs = { { item, 2 } } end
    late.fire("TRADE_ACCEPT_UPDATE", 1, 1)
    late.fire("UI_INFO_MESSAGE", 1, "Trade complete.")
    late.mine, late.theirs = {}, {}
    deliver()
    assert(st(a, first) == "done" and st(b, first) == "done", order[1].name)
    assert(st(a, second) == "accepted" and st(b, second) == "accepted" and not got(b, second), order[1].name)
    clear()
end

-- Materials in a trade still move an order on, and only they do; a cancelled trade moves nothing.
o = taken(1, "mats")
local needs = a.O:Needs(o)
b.npc = a.name
b.fire("TRADE_SHOW")
b.mine = { { item, 1 } }
b.fire("TRADE_ACCEPT_UPDATE", 1, 1)
b.fire("TRADE_CLOSED")
b.mine = {}
local function all(list, less)
    local out = {}
    for i, w in ipairs(list) do out[i] = { w.itemID, w.need - (less and i == 1 and less or 0) } end
    return out
end
assert(#needs > 1)
-- Part of them is not all of them: the order waits for the rest, and can still be changed.
trade(a, b, { { needs[1].itemID, needs[1].need } }, {})
deliver()
assert(st(a, o) == "accepted" and st(b, o) == "accepted" and a.O:CanModify(a.O:Get(o.id)))
assert(heard(a, "still needs the rest") and #a.O:ToHand(a.O:Get(o.id), "author") == #needs - 1)
trade(a, b, all(a.O:ToHand(a.O:Get(o.id), "author")), {})
deliver()
assert(st(a, o) == "mats" and st(b, o) == "mats")
clear()
-- All of them in one trade, as either client alone saw it.
for _, only in ipairs({ a, b }) do
    o = taken(1, "mats")
    trade(a, b, all(needs), {}, only)
    deliver()
    assert(st(a, o) == "mats" and st(b, o) == "mats")
    clear()
end
o = taken(1, "mats")
trade(a, b, { { needs[1].itemID, needs[1].need } }, {}, b)
deliver()
assert(st(a, o) == "accepted")
clear()
-- What was handed over goes with a change of the order, as long as the same crafter takes it.
o = taken(2, "mats")
trade(a, b, all(needs), {})
deliver()
local changed = assert(a.O:Modify(o.id, { n = 2, mode = "mats" }))
deliver()
assert(changed.sentTo == b.name)
assert(b.O:Act(changed.id, "accept"))
deliver()
for i, w in ipairs((a.O:ToHand(a.O:Get(changed.id), "author"))) do assert(w.need == needs[i].need) end
assert(b.O:Act(changed.id, "release"))
deliver()
assert(c.O:Apply("acc", { id = changed.id, at = now }, c.name) and a.O:Apply("acc", { id = changed.id, at = now }, c.name))
for i, w in ipairs((a.O:ToHand(a.O:Get(changed.id), "author"))) do assert(w.need == 2 * needs[i].need) end
assert(a.O:Act(changed.id, "cancel"))
deliver()
-- Not when the items were an order of their own: they were not handed over as materials.
clear()
o = taken(1, "mats")
local back = assert(b.O:Place(needs[1].itemID, { n = 1, mode = "own" }))
deliver()
assert(a.O:Act(back.id, "accept"))
deliver()
trade(a, b, { { needs[1].itemID, 1 } }, {})
deliver()
assert(st(b, back) == "done" and st(a, back) == "done" and st(a, o) == "accepted")
-- With the tip: it is paid with the trade that delivers the item.
clear()
o = taken(1, "own", { tip = 100 })
a.npc = b.name
a.fire("TRADE_SHOW")
a.O.trade.tipPut = true
a.money = 100
a.theirs = { { item, 1 } }
a.fire("TRADE_ACCEPT_UPDATE", 1, 1)
a.fire("UI_INFO_MESSAGE", 1, "Trade complete.")
a.theirs, a.money = {}, nil
deliver()
assert(st(b, o) == "done" and a.O:Get(o.id).paid)
-- Money put in by the button and taken out again pays nothing; a client that cannot say how much
-- went goes by the button. What both agreed to counts, not what the closing window shows.
local read = a.env.GetPlayerTradeMoney
for _, case in ipairs({ { 0, false }, { nil, true }, { 100, true, 0 } }) do
    clear()
    o = taken(1, "own", { tip = 100 })
    a.money = case[1]
    if not case[1] then a.env.GetPlayerTradeMoney = nil end
    a.npc = b.name
    a.fire("TRADE_SHOW")
    a.O.trade.tipPut = true
    a.theirs = { { item, 1 } }
    a.fire("TRADE_ACCEPT_UPDATE", 1, 1)
    if case[3] then a.money = case[3]; a.fire("PLAYER_TRADE_MONEY") end
    a.fire("UI_INFO_MESSAGE", 1, "Trade complete.")
    a.theirs, a.money, a.env.GetPlayerTradeMoney = {}, nil, read
    deliver()
    assert(st(b, o) == "done" and (a.O:Get(o.id).paid == true) == case[2])
end
clear()
o = taken(1, "own", { tip = 100 })
trade(b, a, { { item, 1 } }, {})
deliver()
assert(st(a, o) == "done" and not a.O:Get(o.id).paid)

-- The mail bar attaches what the bags hold; only what went counts.
clear()
o = taken(3)
b.bags = { { item, 2 } }
local row = b.O:MailRows()[1]
assert(row.o.id == o.id)
b.O:FillMail(row)
assert(b.mail[1][2] == 2)
b.env.SendMail(b.O.mailPending.to, b.O.mailPending.subject, "")
b.mail = {}
b.fire("MAIL_SEND_SUCCESS")
deliver()
assert(st(a, o) == "accepted" and got(a, o) == 2)
-- A client whose mail slots cannot be read counts what the bar attached.
b.bags = { { item, 5 } }
b.O:FillMail(b.O:MailRows()[1])
assert(b.mail[1][2] == 1)
read = b.env.GetSendMailItem
b.env.GetSendMailItem = nil
b.env.SendMail(b.O.mailPending.to, b.O.mailPending.subject, "")
b.mail = {}
b.fire("MAIL_SEND_SUCCESS")
b.env.GetSendMailItem = read
deliver()
assert(st(a, o) == "done")

-- Emptied before it went, a prepared mail delivers nothing.
clear()
o = taken(1)
b.bags = { { item, 1 } }
b.O:FillMail(b.O:MailRows()[1])
b.fire("MAIL_SEND_INFO_UPDATE")
b.mail = {}
b.fire("MAIL_SEND_INFO_UPDATE")
b.env.SendMail(b.O.mailPending.to, b.O.mailPending.subject, "")
b.fire("MAIL_SEND_SUCCESS")
deliver()
assert(st(a, o) == "accepted" and not got(a, o))

-- Materials by mail: what the bags lack follows later, and the tip counts once its money went.
clear()
a.env.GetMoney = function() return 500 end
a.env.GetSendMailMoney = function() return a.copper or 0 end
local function rowOf(o)
    for _, row in ipairs(a.O:MailRows()) do if row.o.id == o.id then return row end end
end
local function post(o, money)
    a.O:FillMail(rowOf(o))
    a.copper = money
    a.env.SendMail(a.O.mailPending.to, a.O.mailPending.subject, "")
    a.mail, a.copper = {}, nil
    a.fire("MAIL_SEND_SUCCESS")
    deliver()
end
o = taken(1, "mats", { tip = 100 })
a.bags = all(needs)
a.bags[1] = nil
for i = 2, #needs do a.bags[i - 1] = { needs[i].itemID, needs[i].need } end
a.bags[#needs] = nil
post(o, 0)                                       -- the money was taken out again
assert(st(a, o) == "accepted" and not a.O:Get(o.id).paid and heard(a, "bags do not hold all of it"))
assert(#a.O:ToHand(a.O:Get(o.id), "author") == 1)
a.bags = { { needs[1].itemID, needs[1].need } }
post(o, 100)
assert(st(a, o) == "mats" and st(b, o) == "mats" and a.O:Get(o.id).paid)
-- Nothing in it: nothing moved. The bar does not write a tip the purse does not hold.
clear()
o = taken(1, "mats", { tip = 900 })
a.bags = all(needs)
a.O:FillMail(rowOf(o))
assert(heard(a, "do not carry enough") and not a.O.mailPending.tip)
a.mail = {}
a.env.SendMail(a.O.mailPending.to, a.O.mailPending.subject, "")
a.fire("MAIL_SEND_SUCCESS")
deliver()
assert(st(a, o) == "accepted")
post(o, 0)
assert(st(a, o) == "mats" and not a.O:Get(o.id).paid)
a.bags, a.env.GetSendMailMoney = {}, nil
assert(a.O:Act(o.id, "cancel"))
deliver()

-- A lost report comes with the next; a report by anyone else, or of fewer, changes nothing; a crafter
-- who gives the order back takes their count with them.
o = taken(6)
mail(b, a.name, { { item, 1 } })
deliver({ dlv = true })
assert(got(b, o) == 1 and not got(a, o))
mail(b, a.name, { { item, 1 } })
deliver()
assert(got(a, o) == 2)
assert(not a.O:Apply("dlv", { id = o.id, n = 4, at = now }, c.name))
assert(not a.O:Apply("dlv", { id = o.id, n = 2, at = now }, b.name))
assert(not a.O:Apply("dlv", { id = o.id, n = 7, at = now }, b.name))
assert(not a.O:CanModify(o))                      -- part delivered
assert(b.O:Act(o.id, "release"))
deliver()
for _, p in ipairs(everyone) do assert(st(p, o) == "open" and not got(p, o)) end
clear()
-- A crafter who loses the order to an earlier acceptance takes their count with them too.
o = place(4)
now = now + 5
assert(a.O:Apply("acc", { id = o.id, at = now }, c.name))
assert(a.O:Apply("dlv", { id = o.id, n = 2, at = now }, c.name) and got(a, o) == 2)
assert(a.O:Apply("acc", { id = o.id, at = now - 1 }, b.name))
assert(a.O:Get(o.id).cr == b.name and not got(a, o))
assert(a.O:Act(o.id, "cancel"))
deliver()
-- Repaired the same way, the count is the winner's own.
o = place(4)
now = now + 5
assert(a.O:Apply("acc", { id = o.id, at = now }, c.name))
assert(a.O:Apply("dlv", { id = o.id, n = 2, at = now }, c.name))
assert(b.O:Act(o.id, "accept") and b.O:Apply("dlv", { id = o.id, n = 1, at = now }, b.name))
a.O:Repair({ b.O:Get(o.id) }, b.name)
assert(a.O:Get(o.id).cr == b.name and got(a, o) == 1)
deliver()
clear()
-- An acceptance that was missed is repaired with what was delivered since.
o = place(4)
assert(b.O:Act(o.id, "accept"))
deliver({ acc = true })
mail(b, a.name, { { item, 3 } })
deliver()
assert(st(a, o) == "open" and not got(a, o))
now = now + 200
b.O:PublishSummary()
deliver()
assert(st(a, o) == "accepted" and got(a, o) == 3)
clear()
-- Progress does not make a copy look newer: a withdrawal the crafter missed still reaches it.
o = taken(4)
now = now + 10
mail(b, a.name, { { item, 1 } })
deliver()
now = now + 10
assert(a.O:Act(o.id, "cancel"))
deliver({ can = true })
now = now + 10
mail(b, a.name, { { item, 1 } })
deliver()
assert(st(b, o) == "accepted")
now = now + 200
a.O:PublishSummary()
deliver()
assert(st(b, o) == "cancelled" and heard(b, "withdrew the order"))
clear()

-- Changing an open order: it keeps its place in the author's list, once, with the new terms.
o = place(2, "own", { tip = 10, note = "old" })
local fresh = assert(a.O:Modify(o.id, { n = 3, mode = "mats", tip = 25, note = "new" }))
deliver()
assert(fresh.id ~= o.id and fresh.n == 3 and fresh.mode == "mats" and fresh.tip == 25 and fresh.note == "new")
for _, p in ipairs(everyone) do
    assert(st(p, o) == "cancelled" and st(p, fresh) == "open" and p.O:Get(fresh.id).n == 3)
    assert(p.O:Current(p.O:Get(o.id)).id == fresh.id)
end
for _, r in ipairs(a.O:Rows("mine")) do assert(r.id ~= o.id) end
-- Once accepted, a change asks the crafter again: nobody is held to terms they did not take.
assert(b.O:Act(fresh.id, "accept"))
deliver()
local third = assert(a.O:Modify(fresh.id, { n = 4, mode = "mats", tip = 25, to = b.name }))
deliver()
assert(st(b, third) == "open" and b.O:Get(third.id).to == b.name and not b.O:Get(third.id).cr)
assert(heard(b, "is changing the order") and heard(b, "changed an order and asks you"))
assert(b.O:Act(third.id, "accept"))
deliver()
-- Not once the materials were handed over, and only by the author.
assert(not b.O:CanModify(b.O:Get(third.id)) and not b.O:Modify(third.id, { n = 1 }))
assert(a.O:Act(third.id, "mats"))
deliver()
local ok, why = a.O:Modify(third.id, { n = 1 })
assert(not ok and why:find("materials") and a.O:CanModify(third) == false)
-- Withdrawing is still possible, and the crafter hears of it.
assert(a.O:Act(third.id, "cancel"))
deliver()
assert(st(b, third) == "cancelled" and heard(b, "withdrew the order"))
-- A tip already paid stays paid. A login answer names the order that replaced a withdrawn one.
o = place(1, "own", { tip = 5 })
o.paid = true
fresh = assert(a.O:Modify(o.id, { n = 2, mode = "own", tip = 5 }))
assert(fresh.paid)
deliver({ can = true })
assert(st(c, o) == "open")
now = now + 10
local copy = {}
for k, v in pairs(o) do copy[k] = v end
copy.at = now
assert(c.O:Merge({ copy }, a.name) and c.O:Current(c.O:Get(o.id)).id == fresh.id)
clear()
-- At the limit of open orders, one can still be changed.
local last
for i = 1, a.O.OPEN_PER do last = place(i) end
assert(not a.O:Place(item, { n = 1 }) and a.O:Modify(last.id, { n = 9, mode = "own" }))
deliver()
-- Orders that name each other do not trap the page.
local x, y = a.O:Rows("mine")[1], a.O:Rows("mine")[2]
x.next, y.next = y.id, x.id
assert(a.O:Current(x))
x.next, y.next = nil, nil
clear()

-- Banners: a request made of one crafter shows to that crafter alone, a change of it too; a
-- completed order shows to its author, however their client learned of it, and only once.
local function banners(p) return table.concat(p.banners, ", ") end
clear()
o = place(1)
assert(banners(a) == "" and banners(b) == "" and banners(c) == "")
o = place(2, "own", { to = b.name, tip = 40 })
assert(banners(b) == "request " .. o.id and banners(a) == "" and banners(c) == "")
fresh = assert(a.O:Modify(o.id, { n = 3, mode = "own", tip = 40, to = b.name }))
deliver()
assert(banners(b) == "request " .. o.id .. ", request " .. fresh.id)
assert(b.O:Act(fresh.id, "accept"))
deliver()
trade(b, a, { { item, 3 } }, {})
deliver()
assert(banners(a) == "done " .. fresh.id and not a.O:Get(fresh.id).paid and banners(c) == "")
clear()
o = taken(1, "own", { tip = 40 })
trade(b, a, { { item, 1 } }, {}, a)              -- the author's client alone saw the trade
assert(banners(a) == "done " .. o.id and heard(a, "Order completed: you got"))
deliver()
assert(banners(a) == "done " .. o.id and banners(b) == "")
clear()
o = taken(1, "own")
mail(b, a.name, { { item, 1 } })
deliver()
assert(banners(a) == "done " .. o.id)
clear()
o = taken(1, "own")
assert(a.O:Act(o.id, "done"))                    -- marked complete by the author
deliver()
assert(banners(a) == "")

-- A request made while its crafter was away is told once, when it arrives with a login answer or a
-- repair; one made of somebody else is not.
clear()
o = assert(a.O:Place(item, { n = 1, mode = "own", to = b.name }))
deliver({ new = true })
assert(not b.O:Get(o.id))
now = now + 200
a.O:PublishSummary()
deliver()
assert(banners(b) == "request " .. o.id and banners(c) == "" and heard(b, "First Lemon asks you to craft"))
now = now + 200
a.O:PublishSummary()
deliver()
assert(#b.banners == 1)
o = assert(a.O:Place(item, { n = 1, mode = "own" }))
deliver({ new = true })
b.said = {}
now = now + 200
a.O:PublishSummary()
deliver()
assert(b.O:Get(o.id) and #b.banners == 1 and #b.said == 0)

-- The tip counts as paid when its money goes with the trade, whoever put it there and whichever
-- client speaks first; less than the tip does not.
for _, case in ipairs({ { 100, true }, { 99, false } }) do
    clear()
    o = taken(1, "own", { tip = 100 })
    a.money = case[1]
    trade(b, a, { { item, 1 } }, {})
    deliver()
    assert(st(a, o) == "done" and (a.O:Get(o.id).paid == true) == case[2])
    clear()
    o = taken(1, "own", { tip = 100 })
    trade(b, a, { { item, 1 } }, {}, b)          -- the crafter's word first
    deliver()
    a.npc = b.name
    a.fire("TRADE_SHOW")
    a.theirs = { { item, 1 } }
    a.fire("PLAYER_TRADE_MONEY")
    a.fire("UI_INFO_MESSAGE", 1, "Trade complete.")
    a.theirs = {}
    assert(st(a, o) == "done" and (a.O:Get(o.id).paid == true) == case[2])
    a.money = nil
end

-- Chat messages: each piece in its own color, and a link that opens the order.
clear()
a.env.RAID_CLASS_COLORS = { MAGE = { colorStr = "ff3fc7eb" } }
a.env.GetNumGuildMembers = function() return 1 end
a.env.GetGuildRosterInfo = function() return b.name, nil, nil, nil, nil, nil, nil, nil, true, nil, "MAGE" end
o = taken(1)
local line = a.said[#a.said]
assert(line:find("^|cffc2d65e%[Boogie's Guild Suite%]|r |cff3fc7ebSecond Lemon|r|cff5fe05f accepted your order for |r"))
local id = line:match("|H(addon:BoogiesGuildSuite:order:[^|]+)|h|cffe8f25a%[View order%]|r|h$")
assert(id and a.Crafting.Compat.OrderFromLink(id) == o.id)
assert(not a.Crafting.Compat.OrderFromLink("addon:Other:order:1") and not a.Crafting.Compat.OrderFromLink("item:1"))
assert(select(2, line:gsub("|c", "")) == select(2, line:gsub("|r", "")))
a.env.issecretvalue = function() return true end
assert(not a.Crafting.Compat.OrderFromLink(id) and not a.Crafting.Compat.RecipeFromLink("spell:2329"))
a.env.issecretvalue = nil
assert(b.O:Act(o.id, "release"))
deliver()
assert(a.said[#a.said]:find("|cffff8040 gave your order", 1, true))
place(3)
assert(b.said[#b.said]:find("|cffffd100 asks the guild's crafters for |r", 1, true) and b.said[#b.said]:find("x3"))
-- Until the client has loaded the item, it goes by its recipe's name.
assert(a.O.ItemName(item) == "item:" .. item)
a.env.C_Spell = { GetSpellInfo = function() return { name = "Elixir of Might" } end }
assert(a.O.ItemName(item) == "Elixir of Might" and a.O.ItemName(1) == "item:1")
b.env.C_Spell = a.env.C_Spell
place(1)
assert(heard(b, "asks the guild's crafters for %[Elixir of Might%]"))
print("Order delivery: accepting, trades and mails counted toward orders, partial and shared deliveries, changing and withdrawing orders passed.")
