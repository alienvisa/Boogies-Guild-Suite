-- Run with Lua 5.1 from the repository root. The guild bank from anywhere: what a guildmate sees
-- at a guild vault is kept and shared with the guild, each member sees only the tabs they may open,
-- and the Guild Bank page shows it. Only the WoW API and the transport are mocked.
strmatch = string.match
local function noop() end
CreateFrame = function() return { SetScript = noop, RegisterEvent = noop } end
dofile("BoogiesGuildSuite/Libs/LibStub.lua")
dofile("BoogiesGuildSuite/Libs/LibSerialize.lua")
dofile("BoogiesGuildSuite/Libs/LibDeflate.lua")

local now, packets, timers = 2000000000, {}, {}
-- A guild vault: tabs of { name, icon, viewable, items = { [slot] = { link, count, quality } } }.
local function vault()
    local link = function(id, name) return "|cff1eff00|Hitem:" .. id .. ":0:0:0:0:0:0:0|h[" .. name .. "]|h|r" end
    return { money = 1234567, tabs = {
        { name = "Mats", icon = 133971, viewable = true, items = { [1] = { link(2589, "Linen Cloth"), 20, 1 },
            [9] = { link(2592, "Wool Cloth"), 7, 1 }, [98] = { link(10, "Ten"), 1, 1 } } },
        { name = "Gear", icon = 132644, viewable = true, items = { [3] = { "|cff0070dd|Hitem:15215:0:0:0:0:0:-17:0|h[Sword]|h|r", 1, 3 } } },
        { name = "Officers", icon = 133784, viewable = true, items = { [1] = { link(13444, "Major Mana Potion"), 5, 1 } } },
    } }
end
local function client(first, surname)
    local c = { guild = 7, name = first .. " " .. surname, chat = {}, handlers = {}, vault = nil, loaded = {}, queried = {}, tickers = {} }
    local comm, prefixes = {}, {}
    function comm.RegisterComm(_, prefix, callback) prefixes[prefix] = callback end
    c.receive = function(prefix, ...) if prefixes[prefix] then prefixes[prefix](prefix, ...) end end
    function comm:SendCommMessage(prefix, message, channel, target)
        packets[#packets + 1] = { prefix, message, channel, c.name, to = target }
    end
    local frames = {}
    local function frame()
        local f = { events = {} }
        function f:SetScript(k, fn) self[k] = fn end
        function f:RegisterEvent(e) self.events[e] = true end
        f.UnregisterEvent = noop
        frames[#frames + 1] = f
        return f
    end
    c.fire = function(event, ...)
        for _, f in ipairs(frames) do
            if f.events[event] and f.OnEvent then f.OnEvent(f, event, ...) end
        end
    end
    local function tab(i) return c.vault and c.vault.tabs[i] end
    local env = setmetatable({
        LibStub = function(name) if name == "AceComm-3.0" then return comm end return LibStub(name) end,
        CreateFrame = frame,
        GetServerTime = function() return now end, GetTime = function() return now end,
        UnitFullName = function(token) if token == "player" then return first, surname end end,
        IsInGuild = function() return c.guild ~= nil end, GetGuildInfo = function() return "Lemons" end,
        GetRealmName = function() return "Forever" end, C_Club = { GetGuildClubId = function() return c.guild end },
        DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) c.chat[#c.chat + 1] = text end },
        C_Timer = { NewTicker = function(every, fn) c.tickers[#c.tickers + 1] = { every = every, fn = fn } end,
            After = function(delay, fn) timers[#timers + 1] = { at = now + delay, fn = fn } end },
        BoogiesGuildSuiteDB = {},
        -- The vault: a tab's slots read only once the client asked for that tab.
        GetNumGuildBankTabs = function() return c.vault and #c.vault.tabs or 0 end,
        GetGuildBankTabInfo = function(i) local t = tab(i) if t then return t.name, t.icon, t.viewable end end,
        GetGuildBankMoney = function() return c.vault and c.vault.money or 0 end,
        QueryGuildBankTab = function(i)
            c.queried[#c.queried + 1] = i
            if not (tab(i) and tab(i).viewable) then return end
            timers[#timers + 1] = { at = now + 0.2, fn = function() c.loaded[i] = true; c.fire("GUILDBANKBAGSLOTS_CHANGED") end }
        end,
        GetCurrentGuildBankTab = function() return c.current or 1 end,
        GetGuildBankItemLink = function(i, s) local t = tab(i) return c.loaded[i] and t and t.items[s] and t.items[s][1] or nil end,
        GetGuildBankItemInfo = function(i, s)
            local t = tab(i)
            local item = c.loaded[i] and t and t.items[s]
            if item then return 134400, item[2], false, false, item[3] end
        end,
    }, { __index = _G })
    env._G = env
    c.env = env
    for _, file in ipairs({ "Comm", "Repair", "Bounty", "GuildBank", "GuildBankPage" }) do
        local chunk = assert(loadfile("BoogiesGuildSuite/" .. file .. ".lua"))
        setfenv(chunk, env)("BoogiesGuildSuite", c)
    end
    return c
end
local a, b = client("First", "Lemon"), client("Second", "Lemon")
local clients = { a, b }
local lost   -- function(packet, receiver): true for a message lost on its way
local function run(seconds)
    local stop = now + (seconds or 0)
    repeat
        local busy = false
        while #packets > 0 do
            busy = true
            local packet = table.remove(packets, 1)
            for _, c in ipairs(clients) do
                if c.name ~= packet[4] and (not packet.to or packet.to:gsub("-", " ") == c.name)
                    and not (lost and lost(packet, c)) then c.receive(unpack(packet)) end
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
local function said(c, pattern)
    for _, line in ipairs(c.chat) do if line:find(pattern) then return line end end
end

----------------------------------------------------------------------
-- Items as they are kept
----------------------------------------------------------------------
local Bank = a.GuildBank
assert(Bank.FromLink("|cffffffff|Hitem:2589:0:0:0:0:0:0:0|h[Linen Cloth]|h|r") == "2589")
assert(Bank.FromLink("|cff0070dd|Hitem:15215:0:0:0:0:0:-17:0|h[Sword]|h|r") == "15215:0:0:0:0:0:-17")
assert(Bank.FromLink("item:10:0:10:0") == "10:0:10")
assert(Bank.FromLink("|Hitem:100|h[x]|h") == "100")
assert(not Bank.FromLink("|Hspell:100|h[x]|h") and not Bank.FromLink(nil) and not Bank.FromLink("|Hitem:|h"))
local t = Bank.CleanTab({ at = now, by = "First Lemon", name = "Mats|r", icon = 133971, items = {
    { s = 1, i = "2589", n = 20, q = 1 }, { s = 1, i = "2590", n = 1 }, { s = 99, i = "1", n = 1 }, { s = 2, i = "x", n = 1 },
    { s = 3, i = "7", n = 0 }, "junk", { s = 4, i = "8", n = 2.5 } } })
assert(t and t.name == "Matsr" and #t.items == 1 and t.items[1].i == "2589")
assert(not Bank.CleanTab({ at = now + 3600, by = "x" }) and not Bank.CleanTab({ at = now }) and not Bank.CleanTab("x"))
assert(Bank.CleanTab({ at = now, by = "x", icon = "Interface\\Icons\\Foo" }).icon == "Interface\\Icons\\Foo")
assert(not Bank.CleanTab({ at = now, by = "x", icon = "|Tbad|t" }).icon)
assert(not Bank.CleanMoney({ c = -1, at = now, by = "x" }) and Bank.CleanMoney({ c = 5, n = 3, at = now, by = "x" }).n == 3)

----------------------------------------------------------------------
-- At the vault: every tab the player may open is read and shared
----------------------------------------------------------------------
for _, c in ipairs(clients) do c.fire("PLAYER_LOGIN") end
run(10)
local list, visited = b.GuildBank.Visible()
assert(#list == 0 and not visited)
a.vault = vault()
a.vault.tabs[3].viewable = false                    -- an officers' tab First may not open
a.fire("GUILDBANKFRAME_OPENED")
run(10)
assert(#a.queried == 2 and a.queried[1] == 1 and a.queried[2] == 2, "only the tabs First may open are asked for")
list, visited = a.GuildBank.Visible()
assert(visited and #list == 2 and list[1].tab.name == "Mats" and #list[1].tab.items == 3 and list[1].tab.by == a.name)
assert(list[1].tab.items[1].s == 1 and list[1].tab.items[1].i == "2589" and list[1].tab.items[1].n == 20)
assert(list[2].tab.items[1].i == "15215:0:0:0:0:0:-17" and list[2].tab.items[1].q == 3)
assert(a.GuildBank.Money().c == 1234567 and a.GuildBank.Money().n == 3)
-- Second holds it too, but has not been to the vault: nothing shows for them yet.
local held = b.env.BoogiesGuildSuiteDB.bank["7"]
assert(held.tabs[1] and held.tabs[2] and not held.tabs[3] and held.money.c == 1234567)
list, visited = b.GuildBank.Visible()
assert(#list == 0 and not visited)
-- Second goes to the vault, where Officers is theirs to open, and First is not.
b.vault = vault()
b.vault.tabs[2].items[5] = { "|cffffffff|Hitem:4306:0:0:0|h[Silk Cloth]|h|r", 12, 1 }
b.fire("GUILDBANKFRAME_OPENED")
run(10)
list = b.GuildBank.Visible()
assert(#list == 3 and list[3].tab.name == "Officers" and #list[2].tab.items == 2)
-- First gets the newer Gear tab, and Officers is kept but stays hidden from them.
list = a.GuildBank.Visible()
assert(#list == 2 and #list[2].tab.items == 2 and list[2].tab.by == b.name)
assert(a.env.BoogiesGuildSuiteDB.bank["7"].tabs[3] and a.env.BoogiesGuildSuiteDB.bank["7"].tabs[3].name == "Officers")
b.fire("GUILDBANKFRAME_CLOSED")
a.fire("GUILDBANKFRAME_CLOSED")

-- Moving items at the vault reads the tab shown again, and shares it only when it changed.
a.vault.tabs[1].items[9] = nil
a.fire("GUILDBANKFRAME_OPENED")
run(10)
assert(#b.env.BoogiesGuildSuiteDB.bank["7"].tabs[1].items == 2)

a.current = 1
a.fire("GUILDBANKBAGSLOTS_CHANGED")
run(5)
assert(#a.env.BoogiesGuildSuiteDB.bank["7"].tabs[1].items == 2)
a.fire("GUILDBANKFRAME_CLOSED")
-- Gold that changes is shared at once.
a.vault.money = 99
a.fire("GUILDBANKFRAME_OPENED")
a.fire("GUILDBANK_UPDATE_MONEY")
run(10)
assert(b.GuildBank.Money().c == 99 and b.GuildBank.Money().by == a.name)
a.fire("GUILDBANKFRAME_CLOSED")
-- Away from the vault, nothing is read.
local asked = #a.queried
a.fire("GUILDBANKBAGSLOTS_CHANGED")
run(5)
assert(#a.queried == asked)

----------------------------------------------------------------------
-- A guildmate who logs in later hears it from whoever holds it
----------------------------------------------------------------------
local c = client("Third", "Lemon")
clients = { a, b, c }
c.fire("PLAYER_LOGIN")
run(30)
local copy = c.env.BoogiesGuildSuiteDB.bank["7"]
assert(copy and copy.tabs[1] and copy.tabs[2] and copy.tabs[3] and copy.money.c == 99, "the bank reaches a guildmate who was away")
assert(copy.tabs[2].at == b.env.BoogiesGuildSuiteDB.bank["7"].tabs[2].at)
-- An older copy does not replace a newer one.
assert(not c.GuildBank.ImportTab(2, { at = now - 9999, by = "Old", items = {} }))
assert(not c.GuildBank.ImportTab(9, { at = now, by = "x", items = {} }))
-- Another guild's bank stays there.
c.guild = 8
assert(not next(c.GuildBank.Data().tabs))
c.guild = 7

-- A fresh look at the vault lost on its way: whoever saw it says so every few minutes, and a
-- guildmate behind asks them for it. Only what they saw themselves, and still the newest.
now = now + 60
a.vault.tabs[1].items[1] = { "|cffffffff|Hitem:2589:0:0:0|h[Linen Cloth]|h|r", 7, 1 }
lost = function(packet, receiver) return receiver == c and packet[4] == a.name end
a.fire("GUILDBANKFRAME_OPENED")
run(10)
a.fire("GUILDBANKFRAME_CLOSED")
lost = nil
local fresh = a.env.BoogiesGuildSuiteDB.bank["7"].tabs[1]
assert(b.env.BoogiesGuildSuiteDB.bank["7"].tabs[1].at == fresh.at and copy.tabs[1].at < fresh.at)
local mine = a.GuildBank.SeenByMe()
assert(mine.t[1] and mine.t[2] and mine.m and not mine.t[3], "only what First saw (not Officers, Second saw it), and still the newest")
assert(not c.GuildBank.SeenByMe(), "Third never went to the vault")
for _, t in ipairs(a.tickers) do if t.every == 300 then t.fn() end end
run(10)
assert(copy.tabs[1].at == fresh.at and copy.tabs[1].items[1].n == 7, "the next announcement repairs it")
-- Back as it was, for the page below.
now = now + 60
a.vault.tabs[1].items[1] = { "|cffffffff|Hitem:2589:0:0:0:0:0:0:0|h[Linen Cloth]|h|r", 20, 1 }
a.fire("GUILDBANKFRAME_OPENED")
run(10)
a.fire("GUILDBANKFRAME_CLOSED")
assert(copy.tabs[1].items[1].n == 20)

----------------------------------------------------------------------
-- The page
----------------------------------------------------------------------
local widgets, methods = {}, {}
local function widget(kind, parent)
    local w = setmetatable({ kind = kind, scripts = {}, shown = true, text = "", parent = parent, alpha = 1 },
        { __index = function(_, k) return methods[k] or (type(k) == "string" and k:match("^%u") and noop) or nil end })
    widgets[#widgets + 1] = w
    return w
end
function methods:SetScript(k, fn) self.scripts[k] = fn end
function methods:HookScript(k, fn) self.scripts[k] = fn end
function methods:SetText(t) self.text = t == nil and "" or tostring(t) end
function methods:GetText() return self.text end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
function methods:SetShown(v) self.shown = v and true or false end
function methods:IsShown() return self.shown end
function methods:IsVisible()
    local w = self
    while w do
        if not w.shown then return false end
        w = w.parent
    end
    return true
end
function methods:SetTexture(t) self.texture = t end
function methods:SetAlpha(v) self.alpha = v end
function methods:GetFrameLevel() return self.level or 1 end
function methods:SetFrameLevel(v) self.level = v end
function methods:CreateFontString() return widget("FontString", self) end
function methods:CreateTexture() return widget("Texture", self) end
local env = b.env
env.CreateFrame = function(kind, _, parent) return widget(kind, parent) end
env.GameTooltip = setmetatable({ lines = {} }, { __index = function() return noop end })
env.C_Item = { GetItemIconByID = function(id) return "icon" .. id end,
    GetItemInfo = function(s)
        local names = { [2589] = "Linen Cloth", [10] = "Ten", [15215] = "Sword", [4306] = "Silk Cloth", [13444] = "Major Mana Potion" }
        local id = tonumber(s:match("^item:(%d+)"))
        if names[id] then return names[id], "[" .. names[id] .. "]" end
    end }
env.ITEM_QUALITY_COLORS = { [1] = { r = 1, g = 1, b = 1 }, [3] = { r = 0, g = 0.4, b = 0.8 } }
b.Crafting = { Compat = { IsSecret = function() return false end, Coins = function(c) return c .. "c" end } }
-- The page is drawn with the boards' theme.
setfenv(assert(loadfile("BoogiesGuildSuite/Bounty/Theme.lua")), env)("BoogiesGuildSuite", b)
local page = widget("Frame")
b.GuildBank.Build(page)
page:Refresh()
local function find(text)
    for _, w in ipairs(widgets) do if w.text == text and w:IsVisible() then return w end end
end
local function has(pattern)
    for _, w in ipairs(widgets) do if type(w.text) == "string" and w.text:find(pattern) and w:IsVisible() then return w end end
end
local function slotsWith()
    local out = {}
    for _, w in ipairs(widgets) do if w.kind == "Button" and w.item and w:IsVisible() then out[#out + 1] = w end end
    return out
end
assert(find("Guild Bank") and find("99c") and find("Mats") and has("^Seen by First Lemon"))
local filled = slotsWith()
assert(#filled == 2 and filled[1].item.i == "2589" and filled[1].icon.texture == "icon2589")
assert(find("20") and filled[1].count.text == "20")
-- The other tabs, Officers too, since Second may open it.
local tabButtons = {}
for _, w in ipairs(widgets) do if w.kind == "Button" and w.tab and w:IsVisible() then tabButtons[#tabButtons + 1] = w end end
assert(#tabButtons == 3)
-- Gear as First saw it last: their later look at the vault is the newest.
tabButtons[2].scripts.OnClick(tabButtons[2])
assert(find("Gear") and #slotsWith() == 1 and has("^Seen by First Lemon"))
for _, s in ipairs(slotsWith()) do
    if s.item.i:match("^15215") then assert(s.border.shown and s.count.text == "") end
end
-- A search marks the items that match, and counts them on the tabs.
local search
for _, w in ipairs(widgets) do if w.kind == "EditBox" then search = w end end
search.text = "cloth"
search.scripts.OnTextChanged(search)
assert(slotsWith()[1].dim.shown, "the sword does not match")
assert(tabButtons[1].label.text:find("^Mats .*%(1%)") and tabButtons[2].label.text == "Gear" and not tabButtons[3].label.text:find("%("))
assert(not tabButtons[1].dim.shown and tabButtons[2].dim.shown and tabButtons[3].dim.shown, "tabs without a match go dark")
tabButtons[1].scripts.OnClick(tabButtons[1])
for _, s in ipairs(slotsWith()) do
    assert((s.item.i == "2589") == not s.dim.shown, "only the cloth stands out")
end
search.text = ""
search.scripts.OnTextChanged(search)
assert(not slotsWith()[1].dim.shown and not tabButtons[2].dim.shown and tabButtons[1].label.text == "Mats")
-- The tab shown is lit, as a board's is.
assert(tabButtons[1].glow.shown and not tabButtons[2].glow.shown)
-- The tabs lie over the bottom border, above the guild window's lifted metal edge: the one shown highest.
assert(tabButtons[1]:GetFrameLevel() > tabButtons[2]:GetFrameLevel() and tabButtons[2]:GetFrameLevel() > page:GetFrameLevel() + b.Theme.EDGE_OVER + 3)
-- Before a character has been to the vault, the page says how to fill it.
b.env.BoogiesGuildSuiteDB.bank["7"].view[b.name] = nil
page:Refresh()
assert(has("^Open the guild vault once"))
print("Guild bank: items kept, reading the vault, tab permissions, sharing, late guildmates and the page passed.")
