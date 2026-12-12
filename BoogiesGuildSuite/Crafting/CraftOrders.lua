local _, addon = ...
local craft = addon.Crafting
----------------------------------------------------------------------
-- Boogie's Guild Suite - Craft orders (issue #389)
--
-- A member asks the guild's crafters to make an item. The order is open to every guildmate until
-- one accepts, or sent to one crafter (who may decline it back to everyone). The author brings the
-- materials or the crafter uses their own, with an optional tip on trust. Delivery is by trade or by
-- mail: the crafter's client counts what it hands over, and the last item completes the order.
-- Changing an order withdraws it and places another that names it (`prev`, `next`), so nobody is
-- held to terms they did not accept.
--
-- An enchant makes no item: its order names minus the recipe's ID as its item (ProfDirectory.
-- EnchantRecipe), one at a time, and `on`, the item the author wants enchanted. The two meet: in a
-- trade the author puts that item in the slot that is not traded and the enchanter casts on it, and
-- the trade going through with the enchantment on it completes the order. Either may say they are
-- ready to meet (rdy), which tells the other where they are. Older clients drop such orders.
--
-- Every change goes through one rule (apply), the same for my own clicks and for what guildmates
-- send: the author is always the sender, never what a message says.
--
--   domain "craftorder" (GUILD only)
--   new  { order, prev }  acc { id, at, rg }   dec { id }   rel { id }
--   mats { id }           done { id }          can { id, next }
--   dlv  { id, n }        (new clients only: the crafter has handed over n in all so far)
--   rdy  { id }           (an enchant: its author or enchanter is ready to meet now)
--   ask  {}               have { l = { orders } }
--
-- Repair (new clients only): every SUMMARY_EVERY seconds a member lists the orders it speaks for
-- (placed, taken, released or declined), and a guildmate whose copy differs asks for those orders
-- and replays what changed through the same rule.
--   sum  { l = { { id, at, st, cr, to, acc } } }     get { l = { id } }     fix { l = { orders } }
----------------------------------------------------------------------
local CraftOrders = {}
craft.CraftOrders = CraftOrders

local L = craft.L
local Compat = craft.Compat
local DOMAIN = "craftorder"
local log = addon.Log or function() end

CraftOrders.OPEN_PER  = 5                  -- open orders one member may have
CraftOrders.MAX_N     = 20                 -- items in one order
CraftOrders.NOTE_MAX  = 80                 -- bytes of a note
CraftOrders.TIP_MAX   = 100000 * 10000     -- copper: 100,000 gold
CraftOrders.OPEN_DAYS = 7                  -- an open order nobody took expires
CraftOrders.KEEP_DAYS = 14                 -- a closed order is kept this long
CraftOrders.MAX       = 200                -- orders kept at most
CraftOrders.HAVE_MAX  = 60                 -- orders in one answer to a login
CraftOrders.MAX_RG    = 8                  -- reagents of one recipe
CraftOrders.FUTURE    = 300                -- seconds a peer's clock may run ahead
CraftOrders.ANSWER_EVERY = 120             -- at most one answer to logins every two minutes
CraftOrders.HEARD_FOR    = 900             -- seconds a change applied is known, so its second copy is not
CraftOrders.TAKEOVER  = 60                 -- seconds two acceptances count as "at once"
CraftOrders.SUMMARY_EVERY = 180            -- seconds between summaries of the orders I speak for
CraftOrders.SUM_MAX   = 100                -- orders in one summary or request
CraftOrders.RECENT    = 86400              -- a closed order stays in summaries this long
CraftOrders.GATHER    = 3                  -- requests gathered before one repair answer
CraftOrders.REASK_AFTER = 120              -- an answer that never came is asked for again
CraftOrders.ASK_TIMES = 3                  -- times one difference is asked about at most
-- The shared repair bookkeeping (Repair.lua): which differences were asked about, and the
-- requests waiting for one answer.
CraftOrders.asker = addon.Repair.Asker(CraftOrders.REASK_AFTER, CraftOrders.ASK_TIMES)
CraftOrders.fixes = addon.Repair.Gather(CraftOrders.GATHER, function(ids, target)
    CraftOrders:FlushFix(ids, target)
end)
local MAX_ITEM_ID = 10000000

local STATES = { open = true, accepted = true, mats = true, done = true, cancelled = true }
local ACTIVE = { open = true, accepted = true, mats = true }
CraftOrders.ACTIVE = ACTIVE

local function now() return (GetServerTime and GetServerTime()) or time() end

local function store()
    local db = craft.db
    db.craftOrders = db.craftOrders or {}
    return db.craftOrders
end

-- A member key from a name as a message or the roster says it ("Bob", "Bob-Realm").
function CraftOrders.KeyOf(name)
    if type(name) ~= "string" or name == "" then return nil end
    return addon.Owner(name)
end
local keyOf = CraftOrders.KeyOf

function CraftOrders:MyKey()
    return addon.Owner()
end

-- The name to whisper, mail or trade: the realm only when it is not mine.
function CraftOrders.NameOf(key)
    if type(key) ~= "string" then return "?" end
    local name, realm = key:match("^([^-]+)-(.+)$")
    if not name then return key end
    local mine = craft:RealmName()
    if mine and (realm == mine or realm == mine:gsub("[%s%-]", "")) then return name end
    return key
end

local function cleanText(v, max)
    if type(v) ~= "string" then return nil end
    v = v:gsub("[%c|]", "")
    v = v:match("^%s*(.-)%s*$")
    v = v:sub(1, max)
    if v == "" then return nil end
    return v
end

local function int(v, lo, hi)
    v = tonumber(v)
    if not v or v ~= v or v % 1 ~= 0 or v < lo or v > hi then return nil end
    return v
end

-- A reagent list: { itemID, count, itemID, count, … }, or nil.
local function cleanRg(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    for i = 1, math.min(#t, CraftOrders.MAX_RG * 2) - 1, 2 do
        local id, n = int(t[i], 1, MAX_ITEM_ID - 1), int(t[i + 1], 1, 1000)
        if not (id and n) then return nil end
        out[#out + 1] = id
        out[#out + 1] = n
    end
    return #out > 0 and out or nil
end

-- An order as it may be kept, or nil. `who`, when given, is its author (the sender), whatever the
-- message says.
local function clean(v, who)
    if type(v) ~= "table" then return nil end
    local id = cleanText(v.id, 20)
    local item = int(v.item, 1 - MAX_ITEM_ID, MAX_ITEM_ID - 1)
    if item and item <= 0 and not CraftOrders.EnchantOf(item) then item = nil end
    local n = int(v.n, 1, CraftOrders.MAX_N)
    who = who or keyOf(cleanText(v.who, 60))
    if not (id and item and n and who) then return nil end
    local tip = int(v.tip or 0, 0, CraftOrders.TIP_MAX)
    if not tip then return nil end   -- a negative or impossible tip: the order is malformed
    local t = now()
    local o = {
        id = id, who = who, item = item, n = n,
        mode = (v.mode == "own") and "own" or "mats",
        tip = tip,
        note = cleanText(v.note, CraftOrders.NOTE_MAX),
        to = keyOf(cleanText(v.to, 60)),
        rg = cleanRg(v.rg),
        y = int(v.y, 1, 1000),
        st = STATES[v.st] and v.st or "open",
        cr = keyOf(cleanText(v.cr, 60)),
        ts = math.min(craft.Finite(v.ts) or t, t + CraftOrders.FUTURE),
        at = math.min(craft.Finite(v.at) or t, t + CraftOrders.FUTURE),
        acc = craft.Finite(v.acc),
        got = int(v.got, 1, CraftOrders.MAX_N),
        prev = cleanText(v.prev, 20), next = cleanText(v.next, 20),
    }
    if o.to == who then o.to = nil end
    if item < 0 then
        -- One enchant at a time, on the item named, if any.
        o.n, o.y, o.got, o.on = 1, nil, nil, int(v.on, 1, MAX_ITEM_ID - 1)
    end
    if o.st == "open" then o.cr, o.acc, o.got = nil, nil, nil end
    if o.got then o.got = math.min(o.got, o.n) end
    if (o.st == "accepted" or o.st == "mats") and not o.cr then o.st = "open" end
    if o.st == "mats" and o.mode ~= "mats" then o.st = "accepted" end
    return o
end

-- The recipe of an enchant order's item (see the top), or nil for an item.
function CraftOrders.EnchantOf(item)
    local D = craft.ProfDirectory
    return D and D.EnchantRecipe and D.EnchantRecipe(item) or nil
end

-- An order's state as it reads: an open order nobody took in OPEN_DAYS has expired.
function CraftOrders.StateOf(o, t)
    if o.st == "open" and (t or now()) - (o.ts or 0) > CraftOrders.OPEN_DAYS * 86400 then return "expired" end
    return o.st
end

function CraftOrders.IsActive(o, t)
    return ACTIVE[CraftOrders.StateOf(o, t)] == true
end

local function openCount(who)
    local n, t = 0, now()
    for _, o in pairs(store()) do
        if o.who == who and CraftOrders.IsActive(o, t) then n = n + 1 end
    end
    return n
end

-- The acceptance that holds when two crafters accept at once: the earlier, then the lower name.
-- Every client applies the same rule, so they all agree on one crafter.
function CraftOrders.Wins(at1, cr1, at2, cr2)
    at1, at2 = at1 or math.huge, at2 or math.huge
    if at1 ~= at2 then return at1 < at2 end
    return (cr1 or "") < (cr2 or "")
end

----------------------------------------------------------------------
-- The rule: one change, by `by` (a member key). Returns the order changed, or nil when `by` may
-- not make it. Used for my own clicks and for every message alike.
----------------------------------------------------------------------
function CraftOrders:Apply(act, data, by)
    if type(data) ~= "table" or not by then return nil end
    local orders = store()
    local t = now()
    local at = math.min(craft.Finite(data.at) or t, t + self.FUTURE)

    if act == "new" then
        local o = clean(data, by)
        if not o or orders[o.id] or openCount(by) >= self.OPEN_PER then return nil end
        o.st, o.cr, o.acc, o.ts, o.at = "open", nil, nil, math.min(o.ts, t + self.FUTURE), o.ts
        o.got, o.next = nil, nil
        orders[o.id] = o
        self:Prune()
        return o
    end

    local o = orders[cleanText(data.id, 20) or ""]
    if not o then return nil end
    local st = CraftOrders.StateOf(o, t)

    if act == "acc" then
        if by == o.who or (o.to and o.to ~= by) then return nil end
        if at < (o.ts or 0) then return nil end
        -- "At once" means within TAKEOVER of each other AND heard within TAKEOVER of being sent: a
        -- message dated a second before an acceptance but arriving hours later is a takeover.
        local atOnce = function(other) return other and math.abs(at - other) <= self.TAKEOVER and t - at <= self.TAKEOVER end
        if at < (o.rel or 0) then
            -- From before the last release. It counts only when it beat the acceptance that was
            -- released (a crafter who took the order and gave it back before hearing an earlier
            -- one): then every client ends with the earlier crafter, whatever order they heard in.
            if not (st == "open" and o.relBy and by ~= o.relBy and atOnce(o.relAcc)
                    and CraftOrders.Wins(at, by, o.relAcc, o.relBy)) then
                return nil
            end
            o.st, o.cr, o.acc = "accepted", by, at
        elseif st == "open" then
            o.st, o.cr, o.acc = "accepted", by, at
        elseif st == "accepted" and o.cr ~= by and atOnce(o.acc) and CraftOrders.Wins(at, by, o.acc, o.cr) then
            -- Two crafters took it at once: every client keeps the earlier. Never once the materials
            -- went to one of them, and never later: that is not "at once" but a takeover.
            o.cr, o.acc = by, at
        else
            return nil
        end
        o.got = nil
        -- The crafter knows which recipe they use, and so what it takes and how many it makes.
        local rg, y = self:RecipeTerms(o.item, data.rg, data.y)
        if rg then o.rg, o.y = rg, y end
    elseif act == "dec" then
        if st ~= "open" or o.to ~= by then return nil end
        o.to, o.decBy = nil, by
    elseif act == "rel" then
        if o.cr ~= by or not (st == "accepted" or st == "mats") then return nil end
        o.st, o.rel, o.relBy, o.relAcc = "open", math.max(at, o.acc or 0), o.cr, o.acc
        o.cr, o.acc, o.got = nil, nil, nil
        if o.to == by then o.to = nil end
    elseif act == "mats" then
        if st ~= "accepted" or o.mode ~= "mats" or not (by == o.who or by == o.cr) then return nil end
        o.st = "mats"
    elseif act == "done" then
        if not (st == "accepted" or st == "mats") or not (by == o.cr or by == o.who) then return nil end
        o.st = "done"
    elseif act == "can" then
        if by ~= o.who or not ACTIVE[st] then return nil end
        o.st, o.next = "cancelled", cleanText(data.next, 20)
    elseif act == "rdy" then
        if not CraftOrders.EnchantOf(o.item) or not (st == "accepted" or st == "mats")
            or not (by == o.who or by == o.cr) then
            return nil
        end
        -- Kept here only, not in the order's copies: it is news, not a change of terms.
        o.ready = o.ready or {}
        o.ready[by] = at
        return o
    elseif act == "dlv" then
        local n = int(data.n, 1, o.n)
        if not n or not (st == "accepted" or st == "mats") or by ~= o.cr or n <= (o.got or 0) then return nil end
        -- Progress only: `at` stays, or this copy would look newer than a change it missed.
        o.got = n
        return o
    else
        return nil
    end
    o.at = math.max(o.at or 0, at)
    return o
end

-- Closed and expired orders go after KEEP_DAYS; past MAX the closed ones go first, then the oldest.
function CraftOrders:Prune()
    local orders = store()
    local t = now()
    local cutoff = t - self.KEEP_DAYS * 86400
    local list = {}
    for id, o in pairs(orders) do
        if not CraftOrders.IsActive(o, t) and (o.at or 0) < cutoff then
            orders[id] = nil
        else
            list[#list + 1] = o
        end
    end
    if #list > self.MAX then
        table.sort(list, function(a, b)
            local aa, ba = CraftOrders.IsActive(a, t), CraftOrders.IsActive(b, t)
            if aa ~= ba then return not aa end
            return (a.at or 0) < (b.at or 0)
        end)
        for i = 1, #list - self.MAX do orders[list[i].id] = nil end
    end
end

----------------------------------------------------------------------
-- Who can craft what, and what it takes
----------------------------------------------------------------------
local canCache, canCacheAt = {}, 0
local CAN_TTL = 60

-- The guild's crafters of an item: { { playerKey, playerName, class, profName } }, or an empty list.
function CraftOrders:CraftersOf(item)
    return craft.ProfDirectory.CraftersForItem(item) or {}
end

-- Whether `key` (me by default) knows a recipe that makes `item`. Cached for a minute: the Orders
-- tab asks for every open order on every draw.
function CraftOrders:CanCraft(item, key)
    local me = self:MyKey()
    key = key or me
    local t = GetTime and GetTime() or 0
    if t - canCacheAt > CAN_TTL then canCache, canCacheAt = {}, t end
    local tag = tostring(item) .. "|" .. tostring(key)
    if canCache[tag] ~= nil then return canCache[tag] end
    local yes = false
    for _, c in ipairs(self:CraftersOf(item)) do
        if c.playerKey == key then yes = true break end
    end
    canCache[tag] = yes
    return yes
end

function CraftOrders:ForgetCrafters() canCache, canCacheAt = {}, 0 end

-- The catalog recipe that makes `item` for `key` (a member key): the one they know, else the one
-- most of the guild knows, else the lowest id. Seven Forever items have two recipes (a bar smelted
-- or transmuted, Tailoring's or Leatherworking's), each with its own reagents (issue #396): taking
-- the first gave Gold Ore for a transmute. Nil when no catalog recipe makes the item.
function CraftOrders:RecipeFor(item, key)
    local D, P = craft.ProfDirectory, craft.Professions
    local ids = D and D.ItemRecipes and D.ItemRecipes(item) or {}
    if #ids <= 1 then return ids[1] end
    local best, bestN
    for _, id in ipairs(ids) do
        local who = (P and P.CraftersOf and P:CraftersOf(id)) or {}
        if key then
            for _, k in ipairs(who) do if k == key then return id end end
        end
        if not bestN or #who > bestN then best, bestN = id, #who end
    end
    return best
end

-- The catalog row of a recipe, or nil.
local function catalogRecipe(id)
    local cat = craft.ProfCatalog
    return id and cat and cat.recipes and cat.recipes[id], cat
end

-- What one craft of `item` needs: { { itemID, count } }. The order's own list (the crafter's, sent
-- with the acceptance) first, then the catalog's for `recipeId` (the row clicked) or for the recipe
-- the order's crafter, else `key`, would use.
function CraftOrders:Reagents(item, o, recipeId, key)
    local flat = o and o.rg
    if not flat then
        local id = recipeId or self:RecipeFor(item, (o and (o.cr or o.to)) or key)
        return id and craft.ProfDirectory.Reagents(id) or {}
    end
    local out = {}
    for i = 1, #flat - 1, 2 do out[#out + 1] = { itemID = flat[i], count = flat[i + 1] } end
    return out
end

-- How many items one craft makes, from the catalog's recipe; nil when it does not say.
function CraftOrders:KnownYield(item, recipeId, key)
    if CraftOrders.EnchantOf(item) then return 1 end
    local r, cat = catalogRecipe(recipeId or self:RecipeFor(item, key))
    local n = r and tonumber(r[cat.F.outCount])
    if n and n >= 1 then return math.floor(n) end
end

-- How many items one craft makes: the order's own (the crafter's), else what this client knows for
-- that recipe; 1 when nobody knows.
function CraftOrders:Yield(item, o, recipeId, key)
    if o and o.y then return o.y end
    return self:KnownYield(item, recipeId, (o and (o.cr or o.to)) or key) or 1
end

-- The reagents and yield a crafter named for `item`, when a catalog recipe has exactly those; nil
-- otherwise. The author's trade and mail are filled from this list, so it is never taken on trust:
-- a crafter could ask for anything in the author's bags, or for many times what the craft takes.
function CraftOrders:RecipeTerms(item, rg, y)
    rg = cleanRg(rg)
    if not rg then return nil end
    for _, id in ipairs(craft.ProfDirectory.ItemRecipes(item, true)) do
        local flat, yield = cleanRg(self:ReagentsFlat(item, nil, id)), self:KnownYield(item, id)
        if flat and yield and table.concat(flat, ",") == table.concat(rg, ",") and (y == nil or y == yield) then
            return flat, yield
        end
    end
    return nil
end

-- How many crafts make the order's items.
function CraftOrders:Crafts(o)
    return math.ceil(o.n / self:Yield(o.item, o))
end

-- The same as a flat list, to send. `key`: whose recipe (an acceptance sends the crafter's own).
function CraftOrders:ReagentsFlat(item, key, recipeId)
    local flat = {}
    for _, r in ipairs(self:Reagents(item, nil, recipeId, key)) do
        flat[#flat + 1] = r.itemID
        flat[#flat + 1] = r.count
    end
    return #flat > 0 and flat or nil
end

-- What an order needs in all, with how many I carry: { { itemID, need, have } }.
function CraftOrders:Needs(o)
    local out = {}
    local crafts = self:Crafts(o)
    for _, r in ipairs(self:Reagents(o.item, o)) do
        local need = r.count * crafts
        out[#out + 1] = { itemID = r.itemID, need = need, have = Compat.GetItemCount(r.itemID) or 0 }
    end
    return out
end

-- What I could have enchanted with enchant `item`: { { itemID, worn } }, what I wear where it goes
-- first, then what fits there from my bags. When the enchant does not say where, all I wear.
local ANY_GEAR = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
function CraftOrders:EnchantTargets(item)
    local id = CraftOrders.EnchantOf(item)
    if not id then return {} end
    local where = craft.ProfDirectory.EnchantSlot(id)
    local out, seen = {}, {}
    local function add(itemID, worn)
        if type(itemID) == "number" and itemID > 0 and not seen[itemID] then
            seen[itemID] = true
            out[#out + 1] = { itemID = itemID, worn = worn }
        end
    end
    for _, slot in ipairs(where and where.slots or ANY_GEAR) do
        add(GetInventoryItemID and GetInventoryItemID("player", slot), true)
    end
    if where then
        for _, bag in ipairs(Compat.BagIDs()) do
            for slot = 1, Compat.GetContainerNumSlots(bag) do
                local info = Compat.GetContainerItemInfo(bag, slot)
                local loc = info and select(9, Compat.GetItemInfo(info.itemID))
                if loc and where.locs[loc] then add(info.itemID, false) end
            end
        end
    end
    return out
end

----------------------------------------------------------------------
-- Lists
----------------------------------------------------------------------
local function sortRows(rows, t)
    table.sort(rows, function(a, b)
        local aa, ba = CraftOrders.IsActive(a, t), CraftOrders.IsActive(b, t)
        if aa ~= ba then return aa end
        return (a.ts or 0) > (b.ts or 0)
    end)
    return rows
end

-- Whether I may take an order: open, not mine, and sent to me or to everyone. Knowing the recipe is
-- not needed: a member may have it made by another character.
function CraftOrders:CanAccept(o)
    local me = self:MyKey()
    return CraftOrders.StateOf(o) == "open" and o.who ~= me and (o.to == nil or o.to == me)
end

-- The order that took this one's place when its author changed it, or the order itself.
function CraftOrders:Current(o)
    for _ = 1, 10 do
        local after = o.next and o.next ~= o.id and store()[o.next]
        if not after or after.who ~= o.who then return o end
        o = after
    end
    return o
end

-- view: "mine" (orders I placed), "forme" (sent to me, or accepted by me), "open" (open to everyone,
-- for a recipe I know, not mine), "guild" (every running order).
function CraftOrders:Rows(view)
    local me, t, rows = self:MyKey(), now(), {}
    for _, o in pairs(store()) do
        local st = CraftOrders.StateOf(o, t)
        local take
        if view == "mine" then
            take = o.who == me
        elseif view == "forme" then
            take = o.cr == me or (o.to == me and st == "open")
        elseif view == "open" then
            take = st == "open" and not o.to and o.who ~= me and self:CanCraft(o.item)
        elseif view == "guild" then
            take = ACTIVE[st] == true
        end
        -- A changed order shows as the one that replaced it.
        if take and st == "cancelled" and self:Current(o) ~= o then take = false end
        if take then rows[#rows + 1] = o end
    end
    return sortRows(rows, t)
end

function CraftOrders:Get(id) return store()[id] end

----------------------------------------------------------------------
-- My own actions
----------------------------------------------------------------------
local counter = 0
local function newId()
    counter = counter + 1
    return string.format("%X%03X%02X", now(), math.random(0, 0xFFF), counter % 256)
end

-- An item's name: the client's, else its recipe's until the client has loaded the item.
function CraftOrders.ItemName(item)
    local enchant = CraftOrders.EnchantOf(item)
    if enchant then return craft.ProfDirectory.RecipeName(enchant) end
    local name = Compat.GetItemInfo(item)
    if name then return name end
    local id = CraftOrders:RecipeFor(item)
    local recipe = id and craft.ProfDirectory.RecipeName(id)
    return recipe and not recipe:find("^#") and recipe or ("item:" .. tostring(item))
end

local function itemText(item)
    local enchant = CraftOrders.EnchantOf(item)
    if enchant then
        return Compat.RecipeLink(enchant) or ("|cffffffff[" .. CraftOrders.ItemName(item) .. "]|r")
    end
    local _, link = Compat.GetItemInfo(item)
    return link or ("|cffffffff[" .. CraftOrders.ItemName(item) .. "]|r")
end

CraftOrders.ItemText = itemText

-- A member's name in their class color.
function CraftOrders.NameText(key)
    local w = craft.ProfDirectory.Roster()[key]
    local c = w and w.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[w.class]
    return "|c" .. (c and c.colorStr or "ffffffff") .. CraftOrders.NameOf(key) .. "|r"
end

-- Chat messages about an order: the words in the tone's color, names and items in their own, and a
-- link that opens the order. Each piece is colored by itself, so a name's end never drops the tone.
local TONES = { ask = "ffffd100", good = "ff5fe05f", warn = "ffff8040", info = "ff8fd3ff" }
function CraftOrders:Say(tone, o, fmt, ...)
    local hex, args, out, i = TONES[tone], { ... }, {}, 0
    for words, slot in fmt:gmatch("([^%%]*)(%%?[sd]?)") do
        if words ~= "" then out[#out + 1] = "|c" .. hex .. words .. "|r" end
        if slot ~= "" then
            i = i + 1
            out[#out + 1] = slot == "%d" and ("|c" .. hex .. args[i] .. "|r") or tostring(args[i])
        end
    end
    craft:Print(table.concat(out) .. " " .. Compat.OrderLink(o.id, "|cffe8f25a[View order]|r"))
end
-- A chat message about an order in words already colored (Notify.Text), with the link that opens it.
function CraftOrders:SayText(tone, o, text)
    if text == "" then return end
    craft:Print(text .. " " .. Compat.OrderLink(o.id, "|cffe8f25a[View order]|r"))
end

local function banner(kind, o)
    local show = CraftOrders.uiBanner
    if show then craft:SafeCall(function() show(kind, o) end) end
end

-- Redraw the open page once on the next frame. A sync burst (a login's answers, a roster read)
-- changes many records in a row, and each redraw rebuilds the recipe list.
local refreshQueued
function CraftOrders:Refresh()
    if not self.uiRefresh or refreshQueued then return end
    refreshQueued = true
    Compat.After(0, function()
        refreshQueued = false
        if self.uiRefresh then craft:SafeCall(self.uiRefresh) end
    end)
end

local function publish(act, data, options)
    if craft.SyncService then craft.SyncService:Publish(DOMAIN, act, data, options) end
end

-- A guild channel may not carry every member's messages to every other: on Forever, one member's
-- addon messages on it reached nobody, while their whispers and guild chat did. So each change to an
-- order also goes by whisper to the members it concerns; one who hears it twice keeps the first.
local WHISPER_CRAFTERS = 10
-- The guild roster by member key, read once for a round of whispers.
local function readRoster()
    local D = craft.ProfDirectory
    local ok, roster = pcall(function() return D and D.Roster and D.Roster() end)
    return ok and type(roster) == "table" and roster or {}
end
-- Whether `key` can be whispered: known to run this addon, and not offline by the roster.
local function whisperable(key, roster)
    local w = roster[key]
    if w and w.online == false then return false end
    return addon.Comm ~= nil and addon.Comm:WhisperName(key) ~= nil
end
-- Whether order `o` concerns `key`: its author, its crafter, the one asked, or, while it is open to
-- everyone, a guildmate who knows the recipe.
local function concerns(o, key)
    if key == o.who or key == o.cr or key == o.to then return true end
    return not o.to and not o.cr and CraftOrders:CanCraft(o.item, key)
end
-- The members order `o` concerns, but me, that a whisper can reach.
local function concerned(o)
    local me, keys, seen, roster = CraftOrders:MyKey(), {}, {}, readRoster()
    local function add(key)
        if not key or key == me or seen[key] then return end
        seen[key] = true
        if whisperable(key, roster) then keys[#keys + 1] = key end
    end
    add(o.who)
    add(o.cr)
    add(o.to)
    if not o.to and not o.cr then
        local crafters = 0
        for _, c in ipairs(CraftOrders:CraftersOf(o.item)) do
            if crafters >= WHISPER_CRAFTERS then break end
            local before = #keys
            add(c.playerKey)
            if #keys > before then crafters = crafters + 1 end
        end
    end
    return keys
end
-- A change to order `o`: to the guild, and by whisper to whom it concerns.
local function tell(act, data, o, options)
    publish(act, data, options)
    if not o then return end
    for _, key in ipairs(concerned(o)) do publish(act, data, { target = key, newOnly = true }) end
end

-- Place an order. opts = { n, mode ("mats"/"own"), tip (copper), note, to (a member key), recipe (the
-- catalog recipe opened, whose reagents and yield the order carries until a crafter answers), on (an
-- enchant's item to enchant), and from Modify id, prev, rg and y }. Returns the order, or nil and why.
function CraftOrders:Place(item, opts)
    opts = opts or {}
    item = int(item, 1 - MAX_ITEM_ID, MAX_ITEM_ID - 1)
    if item and item <= 0 and not CraftOrders.EnchantOf(item) then item = nil end
    if not item then return nil, L["That names no item."] end
    local me = self:MyKey()
    if openCount(me) >= self.OPEN_PER then
        return nil, string.format(L["You already have %d open craft orders."], openCount(me))
    end
    local t = now()
    local data = {
        id = opts.id or newId(), prev = opts.prev, item = item,
        n = math.max(1, math.min(self.MAX_N, math.floor(tonumber(opts.n) or 1))),
        mode = opts.mode == "own" and "own" or "mats",
        tip = math.max(0, math.min(self.TIP_MAX, math.floor(tonumber(opts.tip) or 0))),
        note = cleanText(opts.note, self.NOTE_MAX),
        to = opts.to ~= me and opts.to or nil,
        rg = opts.rg or self:ReagentsFlat(item, opts.to, opts.recipe),
        y = opts.y or self:KnownYield(item, opts.recipe, opts.to), ts = t, at = t,
        on = item < 0 and int(opts.on, 1, MAX_ITEM_ID - 1) or nil,
    }
    local o = self:Apply("new", data, me)
    if not o then
        log("Orders", "Could not place an order for item %d", item)
        return nil, L["The order could not be placed."]
    end
    log("Orders", "Placed order %s: %d x item %d", o.id, o.n, item)
    tell("new", data, o)
    self:Refresh()
    return o
end

-- Whether I may change order `o`, or false and why not.
function CraftOrders:CanModify(o)
    local st = CraftOrders.StateOf(o)
    if o.who ~= self:MyKey() or not (st == "open" or st == "accepted" or st == "mats") then return false end
    if st == "mats" then return false, L["The materials were handed over: withdraw the order instead."] end
    if (o.got or 0) > 0 then return false, L["Part of this order was delivered: withdraw it instead."] end
    return true
end

-- Change my order `id`: opts = { n, mode, tip, note, to, on (false: no item named) }. It is withdrawn and placed again, so a
-- crafter who took it is asked anew (older copies see just that). Returns the new order, or nil and
-- why.
function CraftOrders:Modify(id, opts)
    local o = self:Get(id)
    if not o then return nil, L["That order is gone."] end
    local ok, why = self:CanModify(o)
    if not ok then return nil, why or L["The order could not be changed."] end
    local me, fresh = self:MyKey(), newId()
    local data = { id = id, at = now(), next = fresh }
    if not self:Apply("can", data, me) then return nil, L["The order could not be changed."] end
    log("Orders", "Changing order %s, now %s", id, fresh)
    tell("can", data, o)
    local on = opts.on
    if on == nil then on = o.on elseif on == false then on = nil end
    local placed, err = self:Place(o.item, { id = fresh, prev = id, n = opts.n, mode = opts.mode, tip = opts.tip,
        note = opts.note, to = opts.to, rg = o.rg, y = o.y, on = on })
    if placed then placed.paid, placed.sent, placed.sentTo = o.paid, o.sent, o.sentTo end
    return placed, err
end

-- accept · decline · release · mats · done · cancel, on order `id`, by me.
local ACTS = { accept = "acc", decline = "dec", release = "rel", mats = "mats", done = "done", cancel = "can" }
local ACT_LOG = { accept = "Accepted", decline = "Declined", release = "Released", mats = "Marked materials sent for",
    done = "Completed", cancel = "Withdrew" }
function CraftOrders:Act(id, what)
    local act = ACTS[what] or what
    local data = { id = id, at = now() }
    local o = self:Get(id)
    -- The crafter tells the order what their own recipe takes and makes (issue #396).
    if act == "acc" and o and self:CanCraft(o.item) then
        local me = self:MyKey()
        data.rg, data.y = self:ReagentsFlat(o.item, me), self:KnownYield(o.item, nil, me)
    end
    local changed = self:Apply(act, data, self:MyKey())
    if not changed then
        log("Orders", "Could not %s order %s", what, tostring(id))
        return false
    end
    log("Orders", "%s order %s", ACT_LOG[what] or tostring(what), tostring(id))
    tell(act, data, changed)
    self:Refresh()
    return true
end

-- An enchant of mine, to give or to get: tell the other side I am ready to meet now.
function CraftOrders:Ready(id)
    local data = { id = id, at = now() }
    local o = self:Apply("rdy", data, self:MyKey())
    if not o then return false end
    log("Orders", "Ready to meet for order %s", tostring(id))
    tell("rdy", data, o, { newOnly = true })
    self:Refresh()
    return true
end

-- Where a member is by the guild roster: " in Ironforge", or "" when it does not say.
function CraftOrders.Where(key)
    local w = readRoster()[key]
    return w and w.online ~= false and w.zone and (" in " .. w.zone) or ""
end

----------------------------------------------------------------------
-- Sync
----------------------------------------------------------------------
local function sound()
    if PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081) end
end

-- What a change from a guildmate means to me, said once in the chat.
function CraftOrders:Notify(act, o, by)
    local me = self:MyKey()
    if by == me then return end
    local who, what = CraftOrders.NameText(by), itemText(o.item) .. (o.n > 1 and (" x" .. o.n) or "")
    local msg, tone
    local N = addon.Notify
    local enchant = CraftOrders.EnchantOf(o.item) ~= nil
    if act == "rdy" then
        if not (o.who == me or o.cr == me) then return end
        if N.Chats("ready") then
            self:SayText("ask", o, N.Text("ready", "text", { name = who, item = what, where = CraftOrders.Where(by) },
                function(words) return "|c" .. TONES.ask .. words .. "|r" end))
        end
        N.Sound("ready")
        if N.Shows("ready") then banner("ready", o) end
        return
    end
    if act == "new" then
        if o.to == me and o.prev then
            if N.Chats("request") then msg, tone = L["%s changed an order and asks you to craft %s."], "ask" end
        elseif o.to == me then
            -- The player's own words (Notify.lua), when they chose them.
            if N.Chats("request") then
                self:SayText("ask", o, N.Text("request", "text", { name = who, item = what, count = o.n,
                    materials = o.mode == "own" and "with your materials" or "and brings the materials",
                    tip = (o.tip or 0) > 0 and Compat.Coins(o.tip) or "no tip", message = o.note or "" },
                    function(words) return "|c" .. TONES.ask .. words .. "|r" end))
            end
        elseif not o.to and self:CanCraft(o.item) then
            msg, tone = enchant and L["%s asks the guild's enchanters for %s."]
                or L["%s asks the guild's crafters for %s."], "ask"
        end
    elseif o.who == me then
        if act == "acc" and o.cr == by and enchant then
            msg, tone = L["%s accepted your order for %s. Meet them and open a trade to have it applied."], "good"
        elseif act == "acc" and o.cr == by then msg, tone = L["%s accepted your order for %s."], "good"
        elseif act == "dec" then msg, tone = L["%s declined your order for %s: it is open to every crafter now."], "warn"
        elseif act == "rel" then msg, tone = L["%s gave your order for %s back: it is open again."], "warn"
        elseif act == "done" then
            if N.Chats("done") then
                self:SayText("good", o, N.Text("done", "text", { crafter = who, item = what, count = o.n,
                    tip = (o.tip or 0) > 0 and Compat.Coins(o.tip) or "no tip" },
                    function(words) return "|c" .. TONES.good .. words .. "|r" end))
            end
        elseif act == "mats" then msg, tone = L["%s got your materials for %s."], "info"
        elseif act == "dlv" then
            self:Say("info", o, L["%s delivered %d of %d: %s."], who, o.got, o.n, itemText(o.item))
        end
    elseif o.cr == me then
        if act == "mats" then msg, tone = L["%s's materials for %s arrived."], "info"
        elseif act == "can" and o.next then
            msg, tone = L["%s is changing the order for %s: it is no longer yours."], "warn"
        elseif act == "can" then msg, tone = L["%s withdrew the order for %s."], "warn"
        elseif act == "done" and enchant then msg, tone = L["%s has %s on their item now."], "good"
        elseif act == "done" then msg, tone = L["%s got the %s you crafted."], "good" end
    end
    if msg then self:Say(tone, o, msg, who, what) end
    if act == "new" and o.to == me then
        N.Sound("request")
        if N.Shows("request") then banner("request", o) end
    elseif act == "new" and msg then
        sound()
    end
    if act == "done" and o.who == me then
        N.Sound("done")
        if N.Shows("done") then banner("done", o) end
    end
end

-- A message as one string: its action, sender and every plain field, so two copies of it match.
local function fingerprint(act, data, by)
    local keys = {}
    for k, v in pairs(data) do
        if type(v) ~= "table" then keys[#keys + 1] = k end
    end
    table.sort(keys, function(x, y) return tostring(x) < tostring(y) end)
    local parts = { tostring(act), tostring(by) }
    for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. tostring(data[k]) end
    return table.concat(parts, "|")
end

function CraftOrders:OnEnvelope(env, sender)
    local by = keyOf(sender)
    local data = env and env.data
    if not by or by == self:MyKey() or type(data) ~= "table" then return end
    if env.act == "ask" then
        self:OnAsk(by)
    elseif env.act == "have" then
        self:Merge(data.l, by)
    elseif env.act == "sum" then
        self:OnSummary(data.l, by, sender)
    elseif env.act == "get" then
        self:OnGet(data.l, sender)
    elseif env.act == "fix" then
        self:Repair(data.l, by)
    else
        -- A change comes twice to whom it concerns: on the guild channel and by whisper (see tell).
        -- One already applied is not applied again; one that was not may still be.
        local tag = fingerprint(env.act, data, by)
        local heard = self.heardChanges
        if heard[tag] then
            log("Orders", "Already heard %s from %s on order %s", tostring(env.act), by, tostring(data.id))
            return
        end
        local known = self:Get(type(data.id) == "string" and data.id or "")
        local before = known and known.cr
        local o = self:Apply(env.act, data, by)
        log("Orders", "%s %s from %s on order %s", o and "Applied" or "Ignored", tostring(env.act), by, tostring(data.id))
        if o then
            local t = now()
            for k, at in pairs(heard) do
                if t - at > self.HEARD_FOR then heard[k] = nil end
            end
            heard[tag] = t
            if env.act == "done" then self.heardDone[o.id] = { by = by, at = now() } end
            if env.act == "acc" and before == self:MyKey() and o.cr ~= before then
                self:Say("warn", o, L["%s accepted the order for %s at the same moment, and keeps it."],
                    CraftOrders.NameText(by), itemText(o.item))
            end
            self:Notify(env.act, o, by)
            self:Refresh()
        end
    end
end

-- My orders still running, newest first, for an answer: the ones I placed or took, which only I
-- speak for.
function CraftOrders:ActiveList()
    local t, me, list = now(), self:MyKey(), {}
    for _, o in pairs(store()) do
        if CraftOrders.IsActive(o, t) and (o.who == me or o.cr == me) then list[#list + 1] = o end
    end
    table.sort(list, function(a, b) return (a.at or 0) > (b.at or 0) end)
    for i = #list, self.HAVE_MAX + 1, -1 do list[i] = nil end
    return list
end

-- Orders from an answer by `by` (a member key). Each counts only where `by` speaks for it: its
-- author, or the crafter this client already knows took it. A forged answer can then say nothing
-- about anyone else's order.
--   * unknown: only from its author, kept while running, within the author's cap, never naming me;
--   * known: the newer state, forward only (open, accepted, materials, done) with the same author
--     and target; the author may also have cancelled it; a crafter speaks only as the crafter.
-- Orders I placed or took are never touched: they come to me live. Returns whether it changed.
local RANK = { open = 1, accepted = 2, mats = 3, done = 4 }
function CraftOrders:Merge(list, by)
    if type(list) ~= "table" or not by then return false end
    local orders, t, changed, me = store(), now(), false, self:MyKey()
    for i = 1, math.min(#list, self.HAVE_MAX) do
        local o = clean(list[i])
        if o then
            local mine = orders[o.id]
            if not mine then
                -- Only its author brings an order I never heard of.
                if by == o.who and CraftOrders.IsActive(o, t) and o.who ~= me and o.cr ~= me
                    and openCount(o.who) < self.OPEN_PER then
                    orders[o.id] = o
                    changed = true
                    -- Asked of me while I was away: say so, once.
                    if o.to == me and o.st == "open" then self:Notify("new", o, by) end
                end
            elseif mine.who == o.who and mine.who ~= me and mine.cr ~= me and o.to == mine.to
                and (o.at or 0) > (mine.at or 0) then
                -- The author speaks for their order; a crafter only for an acceptance this client
                -- already holds (never by naming themselves in the answer).
                local speaks = by == mine.who or (mine.cr ~= nil and by == mine.cr and o.cr == mine.cr)
                local forward = speaks and RANK[o.st] and RANK[mine.st] and RANK[o.st] > RANK[mine.st]
                    and o.cr ~= nil and (mine.cr == nil or mine.cr == o.cr)
                local cancel = o.st == "cancelled" and by == mine.who and ACTIVE[mine.st]
                if forward or cancel then
                    mine.st, mine.at = o.st, o.at
                    if cancel then mine.next = o.next end
                    if forward then mine.cr, mine.acc = o.cr, mine.acc or o.acc end
                    mine.rg, mine.y = mine.rg or o.rg, mine.y or o.y
                    changed = true
                end
            end
        end
    end
    log("Orders", "%s's running orders: %s", by, changed and "updated this client" or "nothing new")
    if changed then
        self:Prune()
        self:Refresh()
    end
    return changed
end

-- A guildmate `by` logged in and asked: I answer for my own orders (placed or taken), after a random
-- wait, on the guild channel at most once every ANSWER_EVERY. Each asker my orders concern also gets
-- theirs by whisper, which reaches them whatever the guild channel carries.
function CraftOrders:OnAsk(by)
    if by then
        self.askers = self.askers or {}
        self.askers[by] = true
    end
    if self.answerPending then return end
    if #self:ActiveList() == 0 then
        self.askers = nil
        return
    end
    self.answerPending = true
    Compat.After(math.random(2, 10), function()
        self.answerPending = false
        local list, askers = self:ActiveList(), self.askers or {}
        self.askers = nil
        if #list == 0 then return end
        if now() - (self.answeredAt or 0) >= self.ANSWER_EVERY then
            self.answeredAt = now()
            publish("have", { l = list })
        end
        local roster = next(askers) and readRoster()
        for key in pairs(askers) do
            local theirs = {}
            for _, o in ipairs(list) do
                if concerns(o, key) then theirs[#theirs + 1] = o end
            end
            if #theirs > 0 and whisperable(key, roster) then
                publish("have", { l = theirs }, { target = key, newOnly = true })
            end
        end
    end)
end

----------------------------------------------------------------------
-- Repair: summaries of the orders each member speaks for, and the orders that differ
----------------------------------------------------------------------
-- Whether `key` speaks for `o`: it placed it, took it, or gave it back or declined it last.
function CraftOrders.SpeaksFor(o, key)
    return key ~= nil and (o.who == key or o.cr == key or o.relBy == key or o.decBy == key)
end

-- { { id, at, st, cr, to } } for the orders I speak for that are running or closed within RECENT,
-- newest first.
function CraftOrders:SummaryList()
    local t, me, list = now(), self:MyKey(), {}
    for _, o in pairs(store()) do
        if CraftOrders.SpeaksFor(o, me) and (CraftOrders.IsActive(o, t) or t - (o.at or 0) <= self.RECENT) then
            list[#list + 1] = o
        end
    end
    table.sort(list, function(a, b) return (a.at or 0) > (b.at or 0) end)
    local out = {}
    for i = 1, math.min(#list, self.SUM_MAX) do
        local o = list[i]
        out[i] = { o.id, o.at or 0, o.st, o.cr or false, o.to or false, o.acc or false }
    end
    return out
end

function CraftOrders:PublishSummary()
    local list = self:SummaryList()
    if #list > 0 then publish("sum", { l = list }, { newOnly = true }) end
end

-- States in which an order has a crafter.
local TAKEN = { accepted = true, mats = true, done = true }

-- Whether a guildmate's crafter `cr`, who accepted at `acc`, beat the one my copy holds: two
-- acceptances at once, settled on every copy alike, the earlier keeping the order, whatever state
-- the order reached meanwhile (a copy that missed one acceptance may have heard the materials or
-- the completion first). Not when my copy saw that acceptance given back: that is a release and a
-- new acceptance, not a race.
function CraftOrders:BeatsMine(mine, cr, acc)
    return cr ~= nil and mine.cr ~= nil and cr ~= mine.cr and acc ~= nil and mine.acc ~= nil
        and TAKEN[mine.st] == true and math.abs(acc - mine.acc) <= self.TAKEOVER
        and not (mine.relBy == cr and mine.relAcc == acc)
        and CraftOrders.Wins(acc, cr, mine.acc, mine.cr)
end

-- A guildmate's summary: ask it for each order my copy lacks or holds in another state. A
-- difference that replaying cannot settle is asked about ASK_TIMES times at most.
function CraftOrders:OnSummary(list, by, sender)
    if type(list) ~= "table" then return end
    local orders, need = store(), {}
    for i = 1, math.min(#list, self.SUM_MAX) do
        local e = list[i]
        if type(e) == "table" then
            local id, at, st, cr, to = cleanText(e[1], 20), craft.Finite(e[2]), e[3], keyOf(e[4]), keyOf(e[5])
            local acc = craft.Finite(e[6])
            if id and at and STATES[st] then
                local mine = orders[id]
                local differs
                if mine then
                    -- As new or newer and different, or its crafter beat mine to the order: the copy
                    -- that missed the earlier of two acceptances may hold the newer change.
                    differs = (at >= (mine.at or 0) and (mine.st ~= st or mine.cr ~= cr or mine.to ~= to))
                        or (TAKEN[st] == true and self:BeatsMine(mine, cr, acc))
                else
                    differs = ACTIVE[st] == true
                end
                if differs and self.asker:Want(by, id, at) then need[#need + 1] = id end
            end
        end
    end
    if #need == 0 then return end
    log("Orders", "%s's summary: %d orders differ here, asking for them", by, #need)
    publish("get", { l = need }, { target = sender, newOnly = true })
end

-- A guildmate asked for orders I speak for: answer every asker at once after GATHER seconds,
-- addressed to one, or to the whole guild for several.
function CraftOrders:OnGet(ids, sender)
    if type(ids) ~= "table" then return end
    local orders, me = store(), self:MyKey()
    for i = 1, math.min(#ids, self.SUM_MAX) do
        local id = cleanText(ids[i], 20)
        local o = id and orders[id]
        if o and CraftOrders.SpeaksFor(o, me) then self.fixes:Add(sender, id) end
    end
end

function CraftOrders:FlushFix(ids, target)
    local orders, list = store(), {}
    for id in pairs(ids) do
        if orders[id] then list[#list + 1] = orders[id] end
    end
    if #list == 0 then return end
    table.sort(list, function(a, b) return a.id < b.id end)
    publish("fix", { l = list }, { target = target, newOnly = true })
end

-- Replays on my copy what `by` did to an order that I missed, through Apply, so the same rules
-- decide: an acceptance, a release, a decline, the materials, completion or a cancellation.
-- Two acceptances at once that this copy heard only one of are settled as Apply settles them
-- live, the earlier one keeping the order, without Apply's "heard just now" condition (a repair
-- is by definition heard late) and in any state the order reached (see BeatsMine). Only the
-- winner itself says so: another copy, even the author's, may predate the winner giving the order
-- back. The order then stands as the winner's copy has it, and materials the author gave stay
-- given.
function CraftOrders:Replay(mine, o, by)
    local acts = {}
    if o.cr == by and TAKEN[o.st] and self:BeatsMine(mine, o.cr, o.acc) then
        local before = mine.cr
        local st = o.st
        if st == "accepted" and mine.mode == "mats" and (mine.st == "mats" or mine.st == "done") then st = "mats" end
        mine.cr, mine.acc, mine.st, mine.at = o.cr, o.acc, st, math.max(mine.at or 0, o.at or 0)
        mine.got = o.got
        log("Orders", "Repaired acc from %s on order %s: %s accepted at the same moment as %s, and keeps it",
            by, o.id, o.cr, before)
        if before == self:MyKey() then
            self:Say("warn", mine, L["%s accepted the order for %s at the same moment, and keeps it."],
                CraftOrders.NameText(o.cr), itemText(mine.item))
        end
        return true
    end
    -- { act, time it happened }
    if o.st == "open" then
        if mine.to == by and o.to == nil then acts[#acts + 1] = { "dec", o.at } end
        if mine.cr == by and o.cr == nil then acts[#acts + 1] = { "rel", o.at } end
    elseif o.st == "cancelled" then
        acts[#acts + 1] = { "can", o.at }
    else
        -- My crafter's own copy names another: it gave the order back, and someone took it since.
        -- The release is dated from the acceptance it ends, so the new acceptance comes after it.
        if mine.cr == by and o.cr ~= by then acts[#acts + 1] = { "rel", mine.acc or o.at } end
        if o.cr == by and mine.cr ~= by then acts[#acts + 1] = { "acc", o.acc } end
        if (o.st == "mats" or o.st == "done") and o.mode == "mats" then acts[#acts + 1] = { "mats", o.at } end
        if o.got and o.cr == by and o.st ~= "done" then acts[#acts + 1] = { "dlv", o.at } end
        if o.st == "done" then acts[#acts + 1] = { "done", o.at } end
    end
    local changed = false
    for _, step in ipairs(acts) do
        local act = step[1]
        local data = { id = o.id, at = step[2], rg = o.rg, y = o.y, n = o.got, next = o.next }
        local r = self:Apply(act, data, by)
        if r then
            changed = true
            log("Orders", "Repaired %s from %s on order %s", act, by, o.id)
            self:Notify(act, r, by)
        end
    end
    return changed
end

-- Orders sent in answer to my request: new ones as a login answer would bring them, known ones by
-- replaying what changed.
function CraftOrders:Repair(list, by)
    if type(list) ~= "table" or not by then return end
    local orders, changed = store(), false
    for i = 1, math.min(#list, self.SUM_MAX) do
        local o = clean(list[i])
        if o then
            local mine = orders[o.id]
            if mine then
                changed = self:Replay(mine, o, by) or changed
            else
                changed = self:Merge({ list[i] }, by) or changed
            end
        end
    end
    if changed then
        self:Prune()
        self:Refresh()
    end
end

----------------------------------------------------------------------
-- Delivery: the trade and the mail
----------------------------------------------------------------------
-- My running orders with `partner` (a member key), oldest first: { { o, role } }, role "author"
-- or "crafter".
function CraftOrders:OrdersWith(partner)
    local out = {}
    if not partner then return out end
    local me, t = self:MyKey(), now()
    for _, o in pairs(store()) do
        local st = CraftOrders.StateOf(o, t)
        if st == "accepted" or st == "mats" then
            local r = (o.who == me and o.cr == partner and "author") or (o.cr == me and o.who == partner and "crafter")
            if r then out[#out + 1] = { o = o, role = r } end
        end
    end
    -- Oldest first; two placed in the same second by their id, so every run and client agrees.
    table.sort(out, function(a, b)
        if (a.o.ts or 0) ~= (b.o.ts or 0) then return (a.o.ts or 0) < (b.o.ts or 0) end
        return a.o.id < b.o.id
    end)
    return out
end

-- The materials of my order that its crafter already has, as totals. They went to one crafter: the
-- next one gets all of them anew.
function CraftOrders:SentSoFar(o)
    return o.sent and o.sentTo == o.cr and o.sent or {}
end

-- What I should hand over in an order: the materials (author, when they bring them and have not
-- yet) or the crafted item (crafter). { { itemID, need } }, and the tip in copper.
function CraftOrders:ToHand(o, role)
    if role == "author" then
        local tip = (o.tip or 0) > 0 and not o.paid and o.tip or 0
        if o.mode == "mats" and o.st == "accepted" then
            local out, crafts, sent = {}, self:Crafts(o), self:SentSoFar(o)
            for _, r in ipairs(self:Reagents(o.item, o)) do
                local need = r.count * crafts - (sent[r.itemID] or 0)
                if need > 0 then out[#out + 1] = { itemID = r.itemID, need = need } end
            end
            return out, tip
        end
        return {}, tip
    end
    -- An enchant is cast in the trade, not handed over.
    if CraftOrders.EnchantOf(o.item) then return {}, 0 end
    return { { itemID = o.item, need = o.n - (o.got or 0) } }, 0
end

-- { { id, n } } as { [id] = total }.
local function totals(items)
    local out = {}
    for _, v in ipairs(items or {}) do out[v.id] = (out[v.id] or 0) + v.n end
    return out
end

-- I handed `items` to the crafter of my order: they count toward its materials, over as many trades
-- and mails as it takes. The order moves on with the last of them. Returns whether any counted.
function CraftOrders:SentMaterials(o, items)
    local left, sent, counted, missing = totals(items), self:SentSoFar(o), false, false
    for _, w in ipairs((self:ToHand(o, "author"))) do
        local n = math.min(left[w.itemID] or 0, w.need)
        if n > 0 then sent[w.itemID], counted = (sent[w.itemID] or 0) + n, true end
        if n < w.need then missing = true end
    end
    if not counted then return false end
    o.sent, o.sentTo = sent, o.cr
    if not missing then
        self:Act(o.id, "mats")
    else
        log("Orders", "Part of the materials for order %s handed over", o.id)
        self:Say("info", o, L["Part of the materials for %s went to %s. The order still needs the rest."],
            itemText(o.item), CraftOrders.NameText(o.cr))
    end
    return true
end

-- Says what a trade or mail bar could not put in: `missing` and `full` from PutItems.
function CraftOrders:SayMissing(o, missing, full)
    if not (missing and next(missing)) then return end
    self:Say("warn", o, full and L["Not all of it fits for %s. Send this, then use the button again for the rest."]
        or L["Your bags do not hold all of it for %s. The rest can follow later."], itemText(o.item))
end

-- Rows of OrdersWith, the picked order first.
local function pickedFirst(list, pick)
    local out = {}
    for _, x in ipairs(list) do if x.o.id == pick then out[1] = x end end
    for _, x in ipairs(list) do if x.o.id ~= pick then out[#out + 1] = x end end
    return out
end

-- What I handed to `partner` (role "crafter") or got from them ("author"), as totals, less what went
-- to an order whose completion they already told this client: both clients see the same trade, and
-- either may speak first.
CraftOrders.heardDone = {}
CraftOrders.heardChanges = {}   -- [fingerprint of a change heard] = when it was applied
CraftOrders.HEARD = 15
function CraftOrders:Handed(partner, items, role)
    local left, me = totals(items), self:MyKey()
    for id, h in pairs(self.heardDone) do
        local o = self:Get(id)
        if not o or now() - h.at > self.HEARD then
            self.heardDone[id] = nil
        elseif h.by == partner and (role == "author" and o.who or o.cr) == me and (left[o.item] or 0) > 0 then
            left[o.item] = math.max(0, left[o.item] - (o.n - (o.got or 0)))
            self.heardDone[id] = nil
        end
    end
    return left
end

-- I handed `items` ({ { id, n } }) to `partner`, by trade or mail: they count toward the orders I
-- took from them, the picked one first, then the oldest. An order is done with its last item; until
-- then the author hears how many came. Returns whether any order moved.
function CraftOrders:Delivered(partner, items, pick)
    local left, moved = self:Handed(partner, items, "crafter"), false
    for _, x in ipairs(pickedFirst(self:OrdersWith(partner), pick)) do
        local o = x.o
        local take = x.role == "crafter" and math.min(left[o.item] or 0, o.n - (o.got or 0)) or 0
        if take > 0 then
            moved = true
            left[o.item] = left[o.item] - take
            local got, who = (o.got or 0) + take, CraftOrders.NameText(o.who)
            if got >= o.n then
                if self:Act(o.id, "done") then
                    self:Say("good", o, L["Order completed: you delivered %s to %s."],
                        itemText(o.item) .. (o.n > 1 and (" x" .. o.n) or ""), who)
                end
            else
                local data = { id = o.id, n = got, at = now() }
                if self:Apply("dlv", data, self:MyKey()) then
                    log("Orders", "Delivered %d of %d on order %s", got, o.n, o.id)
                    tell("dlv", data, o, { newOnly = true })
                    self:Say("info", o, L["Delivered %d of %d to %s: %s."], got, o.n, who, itemText(o.item))
                end
            end
        end
    end
    return moved
end

-- I got `items` from `partner` in a trade. Only their client counts parts (it also knows what they
-- mailed), so mine completes an order only when this one trade brought all of it. Returns the first
-- order it was for, or nil.
function CraftOrders:Received(partner, items, pick)
    local left, first = self:Handed(partner, items, "author"), nil
    for _, x in ipairs(pickedFirst(self:OrdersWith(partner), pick)) do
        local o = x.o
        if x.role == "author" and (left[o.item] or 0) > 0 then
            first = first or o
            if left[o.item] >= o.n then
                left[o.item] = left[o.item] - o.n
                if self:Act(o.id, "done") then
                    self:Say("good", o, L["Order completed: you got %s from %s."],
                        itemText(o.item) .. (o.n > 1 and (" x" .. o.n) or ""), CraftOrders.NameText(o.cr))
                    sound()
                    banner("done", o)
                end
            end
        end
    end
    return first
end

-- A trade with `partner` went through with an enchantment on the item in the slot that is not traded
-- (`enchant` = { mine, theirs }: whether my item, or theirs, carried one, and its item ID): the
-- enchant order it was for is done. The one naming that item, else the picked one, else the oldest.
-- Returns that order, or nil.
function CraftOrders:Enchanted(partner, enchant, pick)
    if type(enchant) ~= "table" then return nil end
    local found, foundRole
    for _, x in ipairs(pickedFirst(self:OrdersWith(partner), pick)) do
        local o, side = x.o, x.role == "author" and enchant.mine or enchant.theirs
        if CraftOrders.EnchantOf(o.item) and side then
            if not found or (o.on and o.on == side and found.on ~= side) then found, foundRole = o, x.role end
        end
    end
    if not found then return nil end
    if self:Act(found.id, "done") then
        if foundRole == "author" then
            self:Say("good", found, L["Order completed: %s enchanted your item with %s."],
                CraftOrders.NameText(found.cr), itemText(found.item))
            sound()
            banner("done", found)
        else
            self:Say("good", found, L["Order completed: you put %s on %s's item."], itemText(found.item),
                CraftOrders.NameText(found.who))
        end
    end
    return found
end

-- The item an enchant order of mine names, from my bags, else from what I wear, into the trade's slot
-- that is not traded. Returns false and says why when it could not.
function CraftOrders:PutEnchantItem(o, drop)
    if not o.on then
        self:Say("info", o, L["Put the item you want enchanted in the trade's Will not be traded slot."])
        return false
    end
    if Compat.CursorHasItem() then Compat.ClearCursor() end
    for _, bag in ipairs(Compat.BagIDs()) do
        for slot = 1, Compat.GetContainerNumSlots(bag) do
            local info = Compat.GetContainerItemInfo(bag, slot)
            if info and info.itemID == o.on and not info.isLocked then
                Compat.PickupContainerItem(bag, slot)
                drop()
                if Compat.CursorHasItem() then Compat.ClearCursor() end
                return true
            end
        end
    end
    local worn = Compat.WornSlot(o.on)
    if worn then
        Compat.PickupInventoryItem(worn)
        drop()
        if not Compat.CursorHasItem() then return true end
        Compat.ClearCursor()
        self:Say("warn", o, L["Take off %s and use the button again: what you wear cannot go in a trade."], itemText(o.on))
        return false
    end
    self:Say("warn", o, L["You do not carry %s. Put the item you want enchanted in the Will not be traded slot."],
        itemText(o.on))
    return false
end

-- Put `wants` ({ { itemID, need } }) from my bags into the free `slots`, through `drop(slot)`.
-- Whole stacks first, a split for the last of each. Returns what is still missing, by item id,
-- and whether it ran out of slots.
function CraftOrders:PutItems(wants, slots, drop)
    if Compat.CursorHasItem() then Compat.ClearCursor() end
    local missing, next, full = {}, 1, false
    for _, w in ipairs(wants) do
        local left = w.need
        for _, bag in ipairs(Compat.BagIDs()) do
            for slot = 1, Compat.GetContainerNumSlots(bag) do
                if left <= 0 then break end
                local info = Compat.GetContainerItemInfo(bag, slot)
                if info and info.itemID == w.itemID and not info.isLocked then
                    local target = slots[next]
                    if not target then full = true break end
                    local count = tonumber(info.stackCount) or 1
                    if count <= left then
                        Compat.PickupContainerItem(bag, slot)
                        left = left - count
                    else
                        Compat.SplitContainerItem(bag, slot, left)
                        left = 0
                    end
                    drop(target)
                    if Compat.CursorHasItem() then Compat.ClearCursor() end
                    next = next + 1
                end
            end
            if left <= 0 or full then break end
        end
        if left > 0 then missing[w.itemID] = left end
    end
    return missing, full
end

-- The trade window: who it is with, and what each side put in, kept until it ends.
function CraftOrders:OnTradeShow()
    local name, realm = Compat.TradePartner()
    self.trade = { partner = name and addon.Owner(name), mine = {}, theirs = {} }
    if self.uiTrade then craft:SafeCall(self.uiTrade, true) end
end

function CraftOrders:SnapshotTrade(accepting)
    local t = self.trade
    -- The slots empty as the window closes: what they held until then is what changed hands.
    if not t or t.closed then return end
    t.mine, t.theirs = Compat.TradeItems(), Compat.TradeTargetItems()
    t.enchant = { mine = Compat.TradeEnchant(false), theirs = Compat.TradeEnchant(true) }
    -- Changing the money takes both sides' agreement back, so what both agreed to is what goes.
    if accepting or not t.agreed then t.money = Compat.TradeMoney() end
end

function CraftOrders:OnTradeClosed()
    if self.trade then self.trade.closed = true end
    if self.uiTrade then craft:SafeCall(self.uiTrade, false) end
end

-- A trade went through: what it means for the order with that partner. `money`: the copper I put
-- in, which pays the tip when it covers it. `tipPut` (the bar's button put it there) only decides on
-- a client that cannot say how much money went.
function CraftOrders:OnTradeDone(partner, mine, theirs, tipPut, pick, money, enchant)
    local list, tips, me = self:OrdersWith(partner), {}, self:MyKey()
    -- My orders this trade may pay the tip of: the running ones, and one whose completion the
    -- partner told this client before the trade did.
    for _, x in ipairs(list) do
        if x.role == "author" then tips[#tips + 1] = x.o end
    end
    for id, h in pairs(self.heardDone) do
        local o = self:Get(id)
        if o and h.by == partner and o.who == me and now() - h.at <= self.HEARD then tips[#tips + 1] = o end
    end
    if #list == 0 and #tips == 0 then return end
    -- Crafted items first. A trade without any may have been the materials of one order: the one
    -- picked on the bar when they fit it, else the oldest they fit.
    local delivered = self:Delivered(partner, mine, pick)
    local received = self:Received(partner, theirs, pick)
    -- An enchant cast in the trade: its materials, if they came along, went with it.
    local enchanted = self:Enchanted(partner, enchant, pick)
    local chosen, chosenRole
    if not (delivered or received or enchanted) then
        local gave, got = totals(mine), totals(theirs)
        for _, x in ipairs(pickedFirst(list, pick)) do
            local side = x.role == "author" and gave or got
            if not chosen and x.o.st == "accepted" and x.o.mode == "mats" then
                for _, r in ipairs(x.role == "author" and self:ToHand(x.o, "author") or self:Reagents(x.o.item, x.o)) do
                    if side[r.itemID] then chosen, chosenRole = x.o, x.role end
                end
            end
        end
    end
    -- The tip went with this trade: it belongs to the picked order, or the only one.
    local tipFor = pick or (#tips == 1 and tips[1].id) or (received and received.id)
        or (enchanted and enchanted.id) or (chosen and chosen.id)
    for _, o in ipairs(tips) do
        local tip = o.tip or 0
        local covered = tip > 0 and ((money and money >= tip) or (money == nil and tipPut))
        if o.id == tipFor and covered then o.paid = true end
    end
    log("Orders", "Trade with %s finished: %s", partner, enchanted and ("enchant of order " .. enchanted.id)
        or (delivered or received) and "items delivered"
        or chosen and ("materials for order " .. chosen.id) or "no order moved")
    if chosen and chosenRole == "author" then
        self:SentMaterials(chosen, mine)
    elseif chosen then
        -- Only the author counts parts: mine moves on when this one trade brought all of it.
        local got, all = totals(theirs), true
        for _, r in ipairs(self:Reagents(chosen.item, chosen)) do
            if (got[r.itemID] or 0) < r.count * self:Crafts(chosen) then all = false end
        end
        if all then self:Act(chosen.id, "mats") end
    end
    self:Refresh()
end

-- Orders I can send by mail now: { { o, role, act } }. The author mails the materials of an order
-- they bring them for (or the tip once it is done); the crafter mails the item.
function CraftOrders:MailRows()
    local me, t, rows = self:MyKey(), now(), {}
    for _, o in pairs(store()) do
        local st = CraftOrders.StateOf(o, t)
        if o.who == me and st == "accepted" and o.mode == "mats" then
            rows[#rows + 1] = { o = o, role = "author", act = "mats" }
        elseif o.who == me and st == "done" and (o.tip or 0) > 0 and not o.paid and o.cr then
            rows[#rows + 1] = { o = o, role = "author", act = "tip" }
        elseif o.cr == me and (st == "mats" or (st == "accepted" and o.mode == "own"))
            and not CraftOrders.EnchantOf(o.item) then
            rows[#rows + 1] = { o = o, role = "crafter", act = "done" }
        end
    end
    table.sort(rows, function(a, b) return (a.o.ts or 0) < (b.o.ts or 0) end)
    return rows
end

-- Write the mail for a MailRows row: the recipient, a subject, the items and the money. The order
-- moves on once the game says the mail went (MAIL_SEND_SUCCESS).
function CraftOrders:FillMail(row)
    local o = row.o
    local short = row.role == "author" and (select(2, self:ToHand(o, "author"))) > Compat.PlayerMoney()
    if short then
        self:Say("warn", o, L["You do not carry enough for the tip of %s."], Compat.Coins(o.tip))
        if row.act == "tip" then return {}, false end
    end
    Compat.ShowSendMail()
    local to = CraftOrders.NameOf(row.role == "author" and o.cr or o.who)
    local subject = string.format(L["Craft order: %s"], CraftOrders.ItemName(o.item))
    local wants, tip = {}, 0
    if row.act == "mats" then
        wants, tip = self:ToHand(o, "author")
    elseif row.act == "tip" then
        tip = o.tip or 0
    else
        wants = self:ToHand(o, "crafter")
    end
    if short then tip = 0 end
    Compat.FillSendMail(to, subject, tip)
    local missing, full = self:PutItems(wants, Compat.MailFreeSlots(), Compat.ClickSendMailItemButton)
    self.mailPending = { id = o.id, act = row.act, tip = tip > 0, to = to, subject = subject }
    -- What was attached, for a client whose mail slots cannot be read.
    local items = {}
    for _, w in ipairs(wants) do
        local n = w.need - (missing[w.itemID] or 0)
        if n > 0 then items[#items + 1] = { id = w.itemID, n = n } end
    end
    self.mailPending.items = items
    self:SayMissing(o, missing, full)
    self.lastSend = nil
    return missing, full
end

-- What the mail being written holds, kept as it changes: the slots may already be empty once the
-- game has the mail.
function CraftOrders:SnapshotMail()
    local items, cod, read = Compat.SendMailItems()
    self.mailItems, self.mailCOD = read and items or nil, cod
end

-- The game is sending a mail (hooked SendMail): to whom, under what subject and with what. `items`
-- stays nil when the client cannot say.
function CraftOrders:OnSendMail(to, subject)
    local items, cod, read = Compat.SendMailItems()
    if #items == 0 and self.mailItems then
        items, cod = self.mailItems, cod or self.mailCOD
    elseif #items == 0 and not read then
        items = nil
    end
    self.lastSend = { to = type(to) == "string" and to or "", subject = type(subject) == "string" and subject or "",
        items = items, cod = cod, money = Compat.SendMailMoney() }
end

-- The author of an order I took whom a mail to `name` reaches, in any letter case.
function CraftOrders:AuthorNamed(name)
    local key = keyOf(name)
    if not key then return nil end
    local me = self:MyKey()
    for _, o in pairs(store()) do
        if o.cr == me and o.who:lower() == key:lower() then return o.who end
    end
end

-- A mail went. Items of an order I took, sent to its author, count as delivered whoever wrote the
-- mail; materials and tips only in the mail the bar wrote (same recipient and subject), and only
-- what it still held when it went. Money on delivery is not a delivery yet: the author may refuse it.
function CraftOrders:OnMailSent()
    local p, sent = self.mailPending, self.lastSend
    self.lastSend, self.mailItems = nil, nil
    Compat.ForgetMailMoney()
    if not sent then return end
    local subj = sent.subject
    local prepared = p and sent.to:lower() == p.to:lower() and subj ~= ""
        and (p.subject:sub(1, #subj) == subj or subj:sub(1, #p.subject) == p.subject)
    if prepared then
        log("Orders", "Mail for order %s sent to %s", p.id, p.to)
        self.mailPending = nil
        local o = self:Get(p.id)
        if o and p.tip and not sent.cod then
            if sent.money == nil or sent.money >= (o.tip or 0) then
                o.paid = true
            else
                log("Orders", "The tip of order %s was not all in that mail", o.id)
            end
        end
        if o and p.act == "mats" and not sent.cod then
            if #self:Reagents(o.item, o) == 0 then
                self:Act(p.id, "mats")   -- nobody knows what it takes: the author's word
            else
                self:SentMaterials(o, sent.items or p.items)
            end
        end
    elseif p then
        log("Orders", "Mail sent, but not the one prepared for order %s", p.id)
    end
    local author = self:AuthorNamed(sent.to)
    if author and sent.cod then
        log("Orders", "Mail to %s asks for money on delivery: no order moved", author)
    elseif author then
        self:Delivered(author, sent.items or (prepared and p.items) or {}, prepared and p.id or nil)
    end
    self:Refresh()
end

----------------------------------------------------------------------
-- Start
----------------------------------------------------------------------
function CraftOrders:Initialize()
    store()
    self:Prune()
    if craft.SyncService then
        craft.SyncService:On(DOMAIN, function(env, sender) CraftOrders:OnEnvelope(env, sender) end)
    end
    local f = CreateFrame("Frame")
    self.frame = f
    for _, ev in ipairs({ "TRADE_SHOW", "TRADE_CLOSED", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED",
                          "TRADE_ACCEPT_UPDATE", "TRADE_MONEY_CHANGED", "PLAYER_TRADE_MONEY", "UI_INFO_MESSAGE", "MAIL_SHOW", "MAIL_CLOSED",
                          "MAIL_SEND_INFO_UPDATE", "MAIL_SEND_SUCCESS", "MAIL_FAILED" }) do
        Compat.RegisterEvent(f, ev, true)
    end
    f:SetScript("OnEvent", function(_, event, a, b)
        if event == "TRADE_SHOW" then
            CraftOrders:OnTradeShow()
        elseif event == "TRADE_CLOSED" then
            CraftOrders:OnTradeClosed()
        elseif event == "TRADE_PLAYER_ITEM_CHANGED" or event == "TRADE_TARGET_ITEM_CHANGED" or event == "TRADE_ACCEPT_UPDATE"
            or event == "TRADE_MONEY_CHANGED" or event == "PLAYER_TRADE_MONEY" then
            local t, accepting = CraftOrders.trade, event == "TRADE_ACCEPT_UPDATE"
            if t and accepting then t.agreed = a == 1 and b == 1 end
            CraftOrders:SnapshotTrade(accepting)
        elseif event == "UI_INFO_MESSAGE" then
            if Compat.IsTradeComplete(a, b) then
                local t = CraftOrders.trade
                CraftOrders.trade = nil
                if t and t.partner then
                    craft:SafeCall(function() CraftOrders:OnTradeDone(t.partner, t.mine, t.theirs, t.tipPut, t.pick, t.money, t.enchant) end)
                end
            end
        elseif event == "MAIL_SHOW" then
            if CraftOrders.uiMail then craft:SafeCall(CraftOrders.uiMail, true) end
        elseif event == "MAIL_CLOSED" then
            CraftOrders.mailPending, CraftOrders.mailItems = nil, nil
            Compat.ForgetMailMoney()
            if CraftOrders.uiMail then craft:SafeCall(CraftOrders.uiMail, false) end
        elseif event == "MAIL_SEND_INFO_UPDATE" then
            CraftOrders:SnapshotMail()
        elseif event == "MAIL_SEND_SUCCESS" then
            craft:SafeCall(function() CraftOrders:OnMailSent() end)
            if CraftOrders.uiMail then craft:SafeCall(CraftOrders.uiMail, true) end
        elseif event == "MAIL_FAILED" then
            CraftOrders.mailPending, CraftOrders.lastSend = nil, nil
            Compat.ForgetMailMoney()
        end
    end)
    Compat.HookSendMail(function(to, subject) CraftOrders:OnSendMail(to, subject) end)
    -- A login asks once what is running; the reply comes from one member. The window's tab and the
    -- bars are painted once the answers had time to come in.
    Compat.After(math.random(8, 20), function() publish("ask", {}) end)
    Compat.NewTicker(self.SUMMARY_EVERY, function() CraftOrders:PublishSummary() end)
    Compat.After(30, function() CraftOrders:Refresh() end)
end
