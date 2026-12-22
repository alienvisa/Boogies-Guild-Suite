local _, board = ...
local noop = function() end
local log, logSync = board.Log or noop, board.LogSync or noop
----------------------------------------------------------------------
-- Boogie's Guild Suite - the guild bank, from anywhere
--
-- The game shows the guild bank only at a guild vault. So whoever opens the vault with this add-on
-- notes what each tab they may see holds, and the bank's gold, and shares that with the guild. The
-- Guild Bank page (GuildBankPage.lua) shows the newest copy of each tab, with who saw it and when.
--
-- Kept per guild in BoogiesGuildSuiteDB.bank[guild]:
--   tabs[i]  { at, by, name, icon, items = { { s = slot, i = item string, n = count, q = quality } } }
--   money    { c = copper, n = number of tabs, at, by }
--   view[character] = { [i] = true }   tabs that character could open at the vault, last time there
--
-- A character sees only the tabs they could open at the vault themselves: a guildmate of higher rank
-- shares tabs a lower rank may not see, and those stay hidden from them. Until a character has been
-- to the vault once, no tab shows.
--
-- The newest copy of a tab wins, by when it was seen. A member who just logged in says "hello";
-- guildmates answer with what they hold ("revs", by one or two members, each waiting a moment and
-- keeping quiet when one heard meanwhile covers theirs), and a member behind asks one of them
-- ("get"), who sends those tabs ("tab", "money"). A fresh look at the vault goes to the guild at once.
-- That one message can be lost on the way, so every ANNOUNCE seconds whoever saw a tab (or the gold)
-- that is still the newest says so ("revs" of those only), and a member behind asks them for it.
----------------------------------------------------------------------
local AREA, VERSION = "guildBank", 1
local MAX_TABS, SLOTS, MAX_ITEMS = 8, 98, 98
local ASK_TIMES, GATHER, REVS_WAIT, AHEAD = 3, 3, 4, 60
local QUERY_GAP, QUERY_WAIT, SHARE_AGAIN = 0.6, 3, 600
local ANNOUNCE = 300

local Bank = { AREA = AREA, VERSION = VERSION, MAX_TABS = MAX_TABS, SLOTS = SLOTS }
board.GuildBank = Bank
local clean = board.Clean

local function me() return board.Owner() end
-- When something was seen, in whole seconds.
local function stamp() return math.floor(GetServerTime()) end
local function guildID() return board.GuildID and board.GuildID() or nil end
local function secret(...)
    local c = board.Crafting and board.Crafting.Compat
    return c and c.IsSecret and c.IsSecret(...) or false
end

----------------------------------------------------------------------
-- What is held
----------------------------------------------------------------------
-- This guild's bank, or nil outside a guild.
function Bank.Data()
    local id = guildID()
    if not id then return end
    if type(BoogiesGuildSuiteDB) ~= "table" then BoogiesGuildSuiteDB = {} end
    if type(BoogiesGuildSuiteDB.bank) ~= "table" then BoogiesGuildSuiteDB.bank = {} end
    local key = tostring(id)
    local data = BoogiesGuildSuiteDB.bank[key]
    if type(data) ~= "table" then data = {}; BoogiesGuildSuiteDB.bank[key] = data end
    data.tabs = type(data.tabs) == "table" and data.tabs or {}
    data.view = type(data.view) == "table" and data.view or {}
    return data
end

local listeners = {}
-- fn() after what is held changed.
function Bank.Listen(fn) listeners[#listeners + 1] = fn end
local function changed()
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn)
        if not ok and board.LogError then board.LogError("Bank", "A listener failed", err) end
    end
end

local function whole(v, max)
    if type(v) == "number" and v >= 0 and v <= (max or 1e15) and v == math.floor(v) then return v end
end
local function text(v, size)
    local s = clean(v, size)
    if s ~= "" then return s end
end
-- "12345", or "12345:0:0:0:0:0:-17:..." for an item with a suffix or enchant.
local function itemString(v)
    if type(v) ~= "string" or #v > 120 or not v:match("^%d+[%-%d:]*$") then return end
    return v
end
Bank.ItemString = itemString
-- The item string of a link, without its trailing zeros: "item:2589:0:0:0" gives "2589".
function Bank.FromLink(link)
    if type(link) ~= "string" then return end
    local s = link:match("|Hitem:([%-%d:]+)|h") or link:match("^item:([%-%d:]+)$")
    if not s or not s:match("^%d") then return end
    local parts = {}
    for field in (s .. ":"):gmatch("(.-):") do parts[#parts + 1] = field end
    while #parts > 1 and (parts[#parts] == "" or parts[#parts] == "0") do parts[#parts] = nil end
    return itemString(table.concat(parts, ":"))
end

-- A tab as it may be stored: every field checked. nil when it cannot be.
function Bank.CleanTab(t, now)
    now = now or GetServerTime()
    if type(t) ~= "table" then return end
    local at, by = whole(t.at), text(t.by, 72)
    if not (at and by) or at == 0 or at > now + AHEAD then return end
    local icon = whole(t.icon, 1e10) or (type(t.icon) == "string" and #t.icon <= 120 and t.icon:match("^[%w_\\/%-%.]+$") and t.icon) or nil
    local out = { at = at, by = by, name = text(t.name, 32), icon = icon, items = {} }
    local used = {}
    if type(t.items) == "table" then
        for _, v in ipairs(t.items) do
            if type(v) == "table" then
                local s, i, n = whole(v.s, SLOTS), itemString(v.i), whole(v.n, 10000)
                if s and s >= 1 and i and n and n >= 1 and not used[s] then
                    used[s] = true
                    out.items[#out.items + 1] = { s = s, i = i, n = n, q = whole(v.q, 9) }
                    if #out.items >= MAX_ITEMS then break end
                end
            end
        end
    end
    return out
end
function Bank.CleanMoney(m, now)
    now = now or GetServerTime()
    if type(m) ~= "table" then return end
    local c, n, at, by = whole(m.c, 1e13), whole(m.n, MAX_TABS), whole(m.at), text(m.by, 72)
    if not (c and at and by) or at == 0 or at > now + AHEAD then return end
    return { c = c, n = n, at = at, by = by }
end

-- Stores tab `i` when it is newer than the one held. True when it did.
function Bank.ImportTab(i, t)
    local data = Bank.Data()
    i = whole(i, MAX_TABS)
    if not (data and i and i >= 1) then return end
    local fresh = Bank.CleanTab(t)
    if not fresh then return end
    local held = data.tabs[i]
    if type(held) == "table" and (tonumber(held.at) or 0) >= fresh.at then return end
    data.tabs[i] = fresh
    return true
end
function Bank.ImportMoney(m)
    local data = Bank.Data()
    local fresh = data and Bank.CleanMoney(m)
    if not fresh then return end
    if type(data.money) == "table" and (tonumber(data.money.at) or 0) >= fresh.at then return end
    data.money = fresh
    return true
end

-- The tabs the player may see, in order: { { index, tab } }, and whether they were at the vault yet.
-- Tabs past the bank's number of tabs, as last seen, are gone.
function Bank.Visible()
    local data = Bank.Data()
    if not data then return {}, false end
    local view = data.view[me()]
    local count = type(data.money) == "table" and data.money.n or MAX_TABS
    local out = {}
    for i = 1, math.min(count or MAX_TABS, MAX_TABS) do
        if type(view) == "table" and view[i] and type(data.tabs[i]) == "table" then out[#out + 1] = { index = i, tab = data.tabs[i] } end
    end
    return out, type(view) == "table"
end
function Bank.Money()
    local data = Bank.Data()
    return data and type(data.money) == "table" and data.money or nil
end

----------------------------------------------------------------------
-- The guild channel
----------------------------------------------------------------------
local function describe(kind, payload)
    if kind == "hello" then return "hello (asks what is held)" end
    if kind == "revs" and type(payload) == "table" then
        local n = 0
        for _ in pairs(type(payload.t) == "table" and payload.t or {}) do n = n + 1 end
        return "holds " .. n .. " tabs"
    end
    if kind == "get" and type(payload) == "table" then return "get " .. #payload .. " tabs" end
    if kind == "tab" and type(payload) == "table" then
        return string.format("tab %s, %d items", tostring(payload.i), type(payload.t) == "table" and type(payload.t.items) == "table" and #payload.t.items or 0)
    end
    if kind == "money" then return "gold" end
    return tostring(kind)
end
local function send(kind, payload, target)
    if not board.Comm then return end
    local bytes = board.Comm:Send(AREA, kind, payload, { target = target })
    if bytes then
        logSync("out", "Bank", "%s%s  ·  %d bytes", describe(kind, payload), target and ("  ·  to " .. target) or "", bytes)
    end
end

-- What is held: { t = { [i] = when seen }, m = when the gold was seen }, or nil when nothing.
local function revs()
    local data = Bank.Data()
    if not data then return end
    local out, any = { t = {} }, false
    for i, t in pairs(data.tabs) do
        if type(i) == "number" and type(t) == "table" and type(t.at) == "number" then out.t[i], any = t.at, true end
    end
    if type(data.money) == "table" and type(data.money.at) == "number" then out.m, any = data.money.at, true end
    return any and out or nil
end
-- What the player saw themselves and still holds as the newest: { t, m } as revs() gives, or nil.
local function seenByMe()
    local data = Bank.Data()
    if not data then return end
    local out, any, who = { t = {} }, false, me()
    for i, t in pairs(data.tabs) do
        if type(i) == "number" and type(t) == "table" and type(t.at) == "number" and t.by == who then out.t[i], any = t.at, true end
    end
    local m = data.money
    if type(m) == "table" and type(m.at) == "number" and m.by == who then out.m, any = m.at, true end
    return any and out or nil
end
Bank.SeenByMe = seenByMe
local function covers(theirs, mine)
    for i, at in pairs(mine.t) do
        if (tonumber(theirs.t[i]) or 0) < at then return false end
    end
    return not mine.m or (tonumber(theirs.m) or 0) >= mine.m
end

local asker = board.Repair.Asker(50, ASK_TIMES)
local answers = board.Repair.Gather(GATHER, function(_, target, what)
    local data = Bank.Data()
    if not data then return end
    if what == "money" then
        if type(data.money) == "table" then send("money", data.money, target) end
    elseif type(data.tabs[what]) == "table" then
        send("tab", { i = what, t = data.tabs[what] }, target)
    end
end)
-- Answering a hello: one or two members, not everyone.
local waiting
local function answerHello()
    local guild = guildID()
    if not guild or (waiting and waiting.guild == guild) then return end
    local w = { guild = guild, heard = { t = {} } }
    waiting = w
    C_Timer.After(1 + math.random() * REVS_WAIT, function()
        if waiting ~= w then return end
        waiting = nil
        if guildID() ~= w.guild then return end
        local mine = revs()
        if mine and not covers(w.heard, mine) then send("revs", mine) end
    end)
end
local helloSent
function Bank.Request()
    local guild = guildID()
    if not guild or helloSent == guild then return end
    helloSent = guild
    C_Timer.After(1 + math.random(), function()
        if guildID() == guild then send("hello", false) end
    end)
end

local function receive(kind, payload, sender, info)
    logSync("in", "Bank", "%s from %s  ·  %d bytes", describe(kind, payload), sender, info.bytes)
    local data = Bank.Data()
    if not data then return end
    if kind == "hello" then
        answerHello()
    elseif kind == "revs" and type(payload) == "table" and type(payload.t) == "table" then
        local w = waiting
        if w and w.guild == guildID() then
            for i, at in pairs(payload.t) do
                if type(i) == "number" and type(at) == "number" then w.heard.t[i] = math.max(w.heard.t[i] or 0, at) end
            end
            if type(payload.m) == "number" then w.heard.m = math.max(w.heard.m or 0, payload.m) end
        end
        local now, want = GetServerTime(), {}
        for i, at in pairs(payload.t) do
            if whole(i, MAX_TABS) and i >= 1 and whole(at) and at <= now + AHEAD then
                local held = data.tabs[i]
                if at > (type(held) == "table" and tonumber(held.at) or 0) and asker:Want(sender, "tab" .. i, at) then want[#want + 1] = i end
            end
        end
        local m = payload.m
        if whole(m) and m <= now + AHEAD and m > (type(data.money) == "table" and tonumber(data.money.at) or 0)
            and asker:Want(sender, "money", m) then
            want[#want + 1] = "money"
        end
        if #want > 0 then send("get", want, sender) end
    elseif kind == "get" and type(payload) == "table" then
        for n = 1, math.min(#payload, MAX_TABS + 1) do
            local what = payload[n]
            if what == "money" or (whole(what, MAX_TABS) and what >= 1) then answers:Add(sender, nil, what) end
        end
    elseif kind == "tab" and type(payload) == "table" then
        if Bank.ImportTab(payload.i, payload.t) then
            log("Bank", "Stored tab %d of the guild bank, seen by %s", payload.i, tostring(payload.t.by))
            changed()
        end
    elseif kind == "money" then
        if Bank.ImportMoney(payload) then changed() end
    end
end
if board.Comm then
    board.Comm:Register(AREA, { label = "Bank", priority = "BULK", maxBytes = 32000, version = VERSION, defer = true,
        handle = receive })
end
C_Timer.NewTicker(ANNOUNCE, function()
    local mine = seenByMe()
    if mine then send("revs", mine) end
end)

----------------------------------------------------------------------
-- At the vault
----------------------------------------------------------------------
local atVault, queue, current, sharedAt = false, {}, nil, {}
-- The bank's gold and number of tabs, as the vault shows them now.
local function noteMoney()
    local data = Bank.Data()
    if not (data and GetGuildBankMoney and GetNumGuildBankTabs) then return end
    local c, n = GetGuildBankMoney(), GetNumGuildBankTabs()
    if type(c) ~= "number" or type(n) ~= "number" or secret(c, n) then return end
    local m = { c = math.floor(c), n = math.min(math.floor(n), MAX_TABS), at = stamp(), by = me() }
    local old = data.money
    data.money = Bank.CleanMoney(m) or old
    if not (type(old) == "table" and old.c == m.c and old.n == m.n and GetServerTime() - old.at < SHARE_AGAIN) then
        send("money", data.money)
    end
    changed()
end
-- What tab `i` holds now; nil when the client has not loaded it.
local function readTab(i)
    if not (GetGuildBankItemLink and GetGuildBankItemInfo and GetGuildBankTabInfo) then return end
    local name, icon = GetGuildBankTabInfo(i)
    if secret(name, icon) then return end
    local items = {}
    for s = 1, SLOTS do
        local link = GetGuildBankItemLink(i, s)
        if link and not secret(link) then
            local _, count, _, _, quality = GetGuildBankItemInfo(i, s)
            local item = Bank.FromLink(link)
            if item and not secret(count, quality) then
                items[#items + 1] = { s = s, i = item, n = math.max(1, math.floor(tonumber(count) or 1)), q = tonumber(quality) }
            end
        end
    end
    return { at = stamp(), by = me(), name = name, icon = icon, items = items }
end
local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" or #a.items ~= #b.items or a.name ~= b.name then return false end
    for n, v in ipairs(a.items) do
        local w = b.items[n]
        if v.s ~= w.s or v.i ~= w.i or v.n ~= w.n then return false end
    end
    return true
end
-- Notes tab `i` as the vault shows it now, and shares it when it changed or not lately.
function Bank.Scan(i)
    local data = Bank.Data()
    local seen = data and readTab(i)
    if not seen then return end
    local fresh = Bank.CleanTab(seen)
    if not fresh then return end
    local old = data.tabs[i]
    data.tabs[i] = fresh
    local key = tostring(guildID()) .. ":" .. i
    if not same(old, fresh) or GetServerTime() - (sharedAt[key] or 0) >= SHARE_AGAIN then
        sharedAt[key] = GetServerTime()
        log("Bank", "Saw tab %d of the guild bank: %d items", i, #fresh.items)
        send("tab", { i = i, t = fresh })
    end
    changed()
end
local step
-- Asks the client for the next tab in line; the bank's answer (GUILDBANKBAGSLOTS_CHANGED) scans it.
step = function()
    if not atVault or current then return end
    local i = table.remove(queue, 1)
    if not i then return end
    current = i
    if QueryGuildBankTab then pcall(QueryGuildBankTab, i) end
    C_Timer.After(QUERY_WAIT, function()
        if current ~= i then return end
        current = nil
        step()
    end)
end
function Bank.Opened()
    local data = Bank.Data()
    if not (data and GetNumGuildBankTabs and GetGuildBankTabInfo) then return end
    atVault, queue, current = true, {}, nil
    local n = GetNumGuildBankTabs()
    if type(n) ~= "number" or secret(n) then return end
    local view = {}
    for i = 1, math.min(n, MAX_TABS) do
        local _, _, viewable = GetGuildBankTabInfo(i)
        if viewable and not secret(viewable) then
            view[i] = true
            queue[#queue + 1] = i
        end
    end
    data.view[me()] = view
    -- Tabs this character may not see are not kept for them.
    log("Bank", "At the guild vault: %d of %d tabs to look at", #queue, n)
    noteMoney()
    step()
end
function Bank.Closed()
    atVault, queue, current = false, {}, nil
end
local pendingScan
function Bank.SlotsChanged()
    if not atVault then return end
    if current then
        local i = current
        current = nil
        Bank.Scan(i)
        C_Timer.After(QUERY_GAP, step)
        return
    end
    -- Someone moved an item: look at the tab shown again, once things settle.
    if pendingScan then return end
    pendingScan = true
    C_Timer.After(1, function()
        pendingScan = nil
        local i = GetCurrentGuildBankTab and GetCurrentGuildBankTab()
        if atVault and type(i) == "number" and not secret(i) then
            local view = (Bank.Data() or { view = {} }).view[me()]
            if type(view) == "table" and view[i] then Bank.Scan(i) end
        end
    end)
end

local events = CreateFrame("Frame")
local GUILD_BANKER = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.GuildBanker
for _, event in ipairs({ "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED", "GUILDBANKBAGSLOTS_CHANGED", "GUILDBANK_UPDATE_MONEY",
    "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "PLAYER_LOGIN", "PLAYER_GUILD_UPDATE",
    "PLAYER_ENTERING_WORLD" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, kind)
    if event == "GUILDBANKFRAME_OPENED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and GUILD_BANKER and kind == GUILD_BANKER) then
        if not atVault then Bank.Opened() end
    elseif event == "GUILDBANKFRAME_CLOSED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and GUILD_BANKER and kind == GUILD_BANKER) then
        Bank.Closed()
    elseif event == "GUILDBANKBAGSLOTS_CHANGED" then
        Bank.SlotsChanged()
    elseif event == "GUILDBANK_UPDATE_MONEY" then
        if atVault then noteMoney() end
    else
        Bank.Request()
    end
end)
