-- Run with Lua 5.1 from the repository root. Builds the Crafting Orders board against a mock UI
-- on top of the real two-client crafting sync, and walks its main flows.
strmatch = string.match
local function noop() end

-- Mock widgets: every method exists. Scripts, text, visibility and checked state are kept so the
-- test can click buttons and read what the board shows.
local widgets = {}
local methods = {}
local function widget(kind, template, parent)
    local w = setmetatable({ kind = kind, template = template, parent = parent, scripts = {}, shown = true, text = "" },
        -- Methods are capitalized; a missing field reads as nil, as on a real frame.
        { __index = function(_, k) return methods[k] or (type(k) == "string" and k:match("^%u") and noop) or nil end })
    widgets[#widgets + 1] = w
    return w
end
function methods:SetScript(name, fn) self.scripts[name] = fn end
function methods:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = old and function(...) old(...); fn(...) end or fn
end
function methods:GetScript(name) return self.scripts[name] end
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
function methods:SetText(t)
    self.text = t == nil and "" or tostring(t)
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.text end
function methods:GetNumber() return tonumber(self.text) or 0 end
function methods:GetHeight() return 300 end
function methods:GetWidth() return 400 end
function methods:GetStringHeight() return 14 end
function methods:GetStringWidth() return #self.text * 6 end
function methods:GetVerticalScroll() return 0 end
function methods:GetFrameLevel() return 1 end
function methods:CreateFontString() return widget("FontString", nil, self) end
function methods:CreateTexture() return widget("Texture", nil, self) end
function methods:SetupMenu(fn) self.menu = fn end

local now, packets, pending = 2000000, {}, {}
dofile("BoogiesGuildSuite/Libs/LibStub.lua")
dofile("BoogiesGuildSuite/Libs/LibSerialize.lua")
dofile("BoogiesGuildSuite/Libs/LibDeflate.lua")
local DATA = { "Notify", "Debug", "Comm", "Repair", "Bounty", "Crafting/Client", "Crafting/ProfCatalogForever", "Crafting/Professions",
    "Crafting/ProfDirectory", "Crafting/ProfSync", "Crafting/CraftOrders", "Crafting/Sync" }
local BOARD = { "Bounty/Theme", "Bounty/Window", "Crafting/Window", "Crafting/RecipesPage", "Crafting/CraftersPage",
    "Crafting/OrdersPage" }
local function client(first, surname, ui)
    local c = { guild = 7, name = first .. " " .. surname, chat = {} }
    local comm = {}
    local handlers = {}
    function comm.RegisterComm(_, prefix, callback) handlers[prefix] = callback end
    c.receive = function(prefix, ...) if handlers[prefix] then handlers[prefix](prefix, ...) end end
    function comm:SendCommMessage(prefix, message, channel, target)
        packets[#packets + 1] = { prefix, message, channel, c.name, to = target }
    end
    local env = setmetatable({
        LibStub = function(name) if name == "AceComm-3.0" then return comm end return LibStub(name) end,
        GetServerTime = function() return now end, UnitFullName = function() return first, surname end,
        IsInGuild = function() return c.guild ~= nil end, GetGuildInfo = function() return "Zug and the Zugs" end,
        GetRealmName = function() return "Forever" end, C_Club = { GetGuildClubId = function() return c.guild end },
        GetProfessions = function() if first == "Second" then return 1 end end,
        GetProfessionInfo = function() return "Alchemy", nil, 150, 150, nil, nil, 171 end,
        IsPlayerSpell = function(id) return id == 2329 end,
        GetNumGuildMembers = function() return 2 end,
        GetGuildRosterInfo = function(i)
            local names = { "First Lemon", "Second Lemon" }
            return names[i], nil, nil, nil, nil, nil, nil, nil, i == 2, nil, "PALADIN"
        end,
        securecallfunction = function(fn, ...) return fn(...) end,
        GetTime = function() return now end, date = os.date,
        print = function(text) c.chat[#c.chat + 1] = text end,
        -- As on the client: no global GetCoinTextureString.
        C_CurrencyInfo = { GetCoinTextureString = function(n) return n .. " copper" end },
        C_Item = { GetItemIconByID = function() return 1 end, GetItemCount = function() return 2 end },
        C_Timer = { NewTicker = noop, After = function(delay, fn) pending[#pending + 1] = { at = now + delay, fn = fn } end },
        CreateFrame = ui and function(kind, _, parent, template) return widget(kind, template, parent) end
            or function() return { SetScript = noop, RegisterEvent = noop } end,
        GameTooltip = widget("GameTooltip"),
        MoneyInputFrame_GetCopper = function() return 50 end,
    }, { __index = _G })
    c.env = env
    local files = {}
    for _, f in ipairs(DATA) do files[#files + 1] = f end
    if ui then for _, f in ipairs(BOARD) do files[#files + 1] = f end end
    for _, file in ipairs(files) do
        local chunk = assert(loadfile("BoogiesGuildSuite/" .. file .. ".lua"))
        setfenv(chunk, env)("BoogiesGuildSuite", c)
    end
    c.Crafting.BindGuild()
    return c
end
local a, b = client("First", "Lemon", true), client("Second", "Lemon")
local function deliver()
    while #pending > 0 or #packets > 0 do
        if #pending > 0 then
            table.sort(pending, function(x, y) return x.at < y.at end)
            local timer = table.remove(pending, 1)
            now = math.max(now, timer.at)
            timer.fn()
        end
        while #packets > 0 do
            local packet = table.remove(packets, 1)
            for _, c in ipairs({ a, b }) do if not packet.to or packet.to:gsub("-"," ")==c.name then c.receive(unpack(packet)) end end
        end
    end
end
deliver()

-- The board, attached to a page of its own as the guild window would.
local C = a.Crafting.Board
local host = widget("Frame")
C.Attach(host)
C.Open()
assert(C.Current() == "recipes")
local recipes, crafters, orders = C.pages.recipes, C.pages.crafters, C.pages.orders
assert(recipes.tab.label.text == "Recipes" and crafters.tab.label.text == "Crafters" and orders.tab.label.text == "Orders")

local function find(pred)
    for _, w in ipairs(widgets) do if pred(w) then return w end end
end
local visible = methods.IsVisible
local function buttonText(t) return find(function(w) return w.kind == "Button" and w.text == t and visible(w) end) end
local function shownText(pattern)
    return find(function(w) return w.kind == "FontString" and visible(w) and tostring(w.text):find(pattern) end)
end
local function rowsOf(list)
    local out = {}
    for _, r in ipairs(list.rows) do if visible(r) then out[#out + 1] = r end end
    return out
end
local function press(label) assert(buttonText(label), label).scripts.OnClick(); deliver() end
-- A word of a filter row, as the board writes it.
local function filter(word)
    local b = find(function(w) return w.kind == "Button" and w.label and w.label.text == word:upper() and visible(w) end)
    assert(b, word).scripts.OnClick()
end
-- The choices of the dropdowns in sight: label -> { choose, selected }.
local function menus()
    local radios = {}
    local root = { CreateRadio = function(_, label, selected, choose) radios[label] = { choose = choose, selected = selected } end }
    for _, w in ipairs(widgets) do if w.kind == "DropdownButton" and w.menu and visible(w) then w.menu(nil, root) end end
    return radios
end
local function choose(label) assert(menus()[label], label).choose() end

-- Recipes: the guild's recipe book, at first only what the guild knows, sorted by skill.
assert(menus()["All professions"] and menus()["By skill"].selected(), "sorted by skill at first")
local rows = rowsOf(recipes.list)
assert(#rows == 1, "one recipe the guild knows, got " .. #rows)
assert(rows[1].crafters.text:find("1 crafter") and shownText("^1 recipe$"))
-- All lists every recipe; the sort dropdown orders them, and the filters keep its order.
filter("All")
assert(#rowsOf(recipes.list) > 1 and shownText("recipes$"), "every recipe under All")
choose("Most crafters")
assert(recipes.sort == "crafters" and rowsOf(recipes.list)[1].item.id == 2329, "the known recipe first")
choose("By name")
local named = rowsOf(recipes.list)
for i = 2, #named do assert(not (named[i].item.name < named[i - 1].item.name), "sorted by name") end
choose("By skill")
filter("Known by the guild")
rows = rowsOf(recipes.list)
-- The first recipe of the list shows on the right.
assert(shownText("Who can craft it") == nil and shownText("WHO CAN CRAFT IT") and shownText("Second Lemon"))

-- Shift-click links the recipe in chat instead of choosing it.
local env, linked, shift = a.env, {}, true
env.IsModifiedClick = function(kind) return shift and kind == "CHATLINK" end
env.GetSpellLink = function(id) return "|cff71d5ff|Hspell:" .. id .. ":0|h[Recipe " .. id .. "]|h|r" end
env.ChatEdit_InsertLink = function(link) linked[#linked + 1] = link; return true end
recipes.list.selected = nil
rows[1].scripts.OnClick(rows[1])
assert(#linked == 1 and linked[1]:find("|Hspell:2329:0|h", 1, true) and recipes.list.selected == nil)
shift = false
rows[1].scripts.OnClick(rows[1])
assert(recipes.list.selected == 2329 and shownText("REAGENTS"))
-- The recipe's icon links it too.
local icon = find(function(w) return w.scripts.OnMouseUp ~= nil and visible(w) end)
icon.scripts.OnMouseUp(icon)
assert(#linked == 1)
shift = true
icon.scripts.OnMouseUp(icon)
assert(#linked == 2 and linked[2] == linked[1])
shift = false

-- Order it with a quantity, a tip and a note: the form takes the card's place.
press("Place an order")
assert(shownText("Place an Order") and not buttonText("Place an order"))
local qty = find(function(w) return w.kind == "EditBox" and visible(w) and w.text == "1" end)
qty:SetText("3")
assert(shownText("REAGENTS FOR 3"))
-- Cancel puts the card back, and the form starts afresh.
press("Cancel")
assert(buttonText("Place an order") and not shownText("Place an Order"))
press("Place an order")
assert(qty.text == "1")
qty:SetText("3")
press("Place order")
assert(C.Current() == "orders" and orders.queue == "mine", "the new order opens on the Orders page")
local O, P = a.Crafting.CraftOrders, b.Crafting.CraftOrders
local placed = O:Rows("mine")[1]
assert(placed and placed.n == 3 and placed.tip == 50 and orders.order.id == placed.id)
assert(shownText("^Placed$") and shownText("^OPEN$") and shownText("50 copper"))
assert(buttonText("Withdraw") and buttonText("Modify") and not buttonText("Accept"), "an order of mine")
local coins, native = a.Crafting.Compat.Coins, a.env.C_CurrencyInfo
a.env.C_CurrencyInfo = nil
assert(coins(10205) == "1g 2s 5c" and coins(300) == "3s")
a.env.C_CurrencyInfo = native

-- The crafter accepts and completes it; the requester's open order follows along.
assert(P:Act(placed.id, "accept"))
deliver()
assert(shownText("^ACCEPTED$") and shownText("Trade or mail the materials"))
press("Materials sent")
assert(P:Act(placed.id, "done"))
deliver()
assert(shownText("^COMPLETED$"))
rows = rowsOf(orders.list)
assert(#rows == 1 and rows[1].sub.text:find("Completed"))

-- Crafters: who has which profession, and their recipes.
crafters.tab.scripts.OnClick()
rows = rowsOf(crafters.list)
assert(#rows == 1 and rows[1].name.text:find("Second Lemon") and rows[1].sub.text:find("150/150"))
assert(shownText("^ALCHEMY$") and shownText("THEIR RECIPES") and shownText("Online now"))
filter("Online")
assert(#rowsOf(crafters.list) == 1, "they are online")
filter("Everyone")
local theirs = rowsOf(crafters.recipes)
assert(#theirs == 1)
-- Choosing one of their recipes orders it from them.
theirs[1].scripts.OnClick(theirs[1])
assert(shownText("Place an Order") and menus()["Second Lemon"].selected(), "asks them")
press("Cancel")
assert(shownText("THEIR RECIPES") and not shownText("Place an Order"))

-- A recipe link from chat opens that recipe on the Recipes page, whatever the filters.
local Compat = a.Crafting.Compat
assert(Compat.RecipeFromLink("spell:2329:0") == 2329 and Compat.RecipeFromLink("enchant:2329") == 2329)
assert(Compat.RecipeFromLink(linked[1]) == 2329 and not Compat.RecipeFromLink("item:2329:0"))
recipes.tab.scripts.OnClick()
filter("Nobody knows")
C.ShowRecipe(2329)
assert(C.Current() == "recipes" and recipes.coverage == "all" and recipes.list.selected == 2329)
assert(shownText("REAGENTS") and buttonText("Place an order"))
C.ShowRecipe(1)
assert(recipes.list.selected == 2329, "no such recipe")

-- Any guildmate sees every running order and may take it, with a note when they lack the recipe.
local open = function(o)
    orders.tab.scripts.OnClick()
    for _, r in ipairs(rowsOf(orders.list)) do
        if r.item.id == o.id then r.scripts.OnClick(r) return end
    end
    error("not listed: " .. o.id)
end
local guildOrder = assert(P:Place(placed.item, { n = 2, mode = "own", note = "Thank you" }))
deliver()
orders.tab.scripts.OnClick()
assert(#rowsOf(orders.list) == 1, "my orders")
filter("Guild")
rows = rowsOf(orders.list)
assert(#rows == 1 and rows[1].item.id == guildOrder.id and rows[1].sub.text:find("Second Lemon"))
open(guildOrder)
assert(shownText("do not know this recipe") and shownText("^OPEN$") and shownText("Thank you") and shownText("Any guildmate"))
for _, label in ipairs({ "Decline", "Release", "Complete", "Modify", "Withdraw" }) do assert(not buttonText(label), label) end
assert(buttonText("Whisper Second"))
press("Accept")
assert(P:Get(guildOrder.id).cr == a.name and shownText("Craft it, then trade or mail 2 to") and shownText("0 of 2"))
assert(not buttonText("Accept") and not buttonText("Withdraw") and buttonText("Release") and buttonText("Complete"))
O:OnTradeDone(b.name, { { id = guildOrder.item, n = 1 } }, {})
deliver()
assert(shownText("mail 1 more to") and shownText("1 of 2"))
assert(rowsOf(orders.list)[1].right.text:find("1/2", 1, true) and rowsOf(orders.list)[1].sub.text:find("First Lemon"))
press("Release")
assert(P:Get(guildOrder.id).st == "open" and buttonText("Accept"))
-- Its author changes it while I look at it: the board follows.
assert(P:Modify(guildOrder.id, { n = 6, mode = "own" }))
deliver()
assert(shownText("x6") and buttonText("Accept") and not shownText("withdrew"))

-- My order can be changed: the form opens with its terms, and saves only what changed.
local mine = assert(O:Place(placed.item, { recipe = 2329, n = 2, mode = "mats", tip = 50, note = "Soon" }))
deliver()
filter("Mine")
open(mine)
assert(shownText("Waiting for a guildmate") and not buttonText("Accept") and not buttonText("Save changes"))
press("Modify")
assert(shownText("Change Your Order") and buttonText("Save changes") and buttonText("Keep as it is"))
assert(not buttonText("Modify") and not shownText("Waiting for a guildmate"))
qty = find(function(w) return w.kind == "EditBox" and visible(w) and w.text == "2" end)
local note = find(function(w) return w.kind == "EditBox" and visible(w) and w.text == "Soon" end)
assert(qty and note)
press("Keep as it is")
assert(shownText("Waiting for a guildmate") and not buttonText("Save changes"), "back to the order")
press("Modify")
press("Save changes")
assert(O:Get(mine.id).st == "open" and shownText("Waiting for a guildmate"), "nothing changed")
press("Modify")
qty:SetText("0")
press("Save changes")
assert(shownText("Enter a quantity") and O:Get(mine.id).st == "open")
qty:SetText("4")
note:SetText("Later")
press("Save changes")
local changed = O:Current(O:Get(mine.id))
assert(changed.id ~= mine.id and changed.n == 4 and changed.note == "Later" and changed.mode == "mats" and changed.tip == 50)
assert(shownText("x4") and shownText("Later") and not buttonText("Save changes"))
assert(P:Get(mine.id).st == "cancelled" and P:Get(changed.id).n == 4)
assert(#rowsOf(orders.list) == 2 and orders.list.selected == changed.id, "the changed order is listed once")

-- Accepted while I change it: saving asks that crafter again. Not once the materials went.
press("Modify")
assert(P:Act(changed.id, "accept"))
deliver()
assert(shownText("has accepted this order") and buttonText("Save changes"))
qty:SetText("5")
press("Save changes")
changed = O:Current(O:Get(changed.id))
assert(changed.n == 5 and changed.to == b.name and changed.st == "open" and shownText("to accept"))
assert(P:Act(changed.id, "accept"))
deliver()
press("Modify")
assert(P:Act(changed.id, "mats"))
deliver()
assert(not buttonText("Save changes") and not buttonText("Modify") and shownText("is crafting it"))

-- Withdrawing asks first.
press("Withdraw")
assert(shownText("has your materials") and not buttonText("Complete") and O:Get(changed.id).st == "mats")
press("Keep order")
assert(buttonText("Withdraw") and not shownText("has your materials"))
press("Withdraw")
press("Yes, withdraw")
assert(P:Get(changed.id).st == "cancelled" and shownText("^WITHDRAWN$") and not buttonText("Withdraw"))

-- A banner or a chat link opens one order, in the list it belongs in.
C.ShowRecipe(2329)
C.ShowOrder(guildOrder.id)
assert(C.Current() == "orders" and orders.queue == "guild" and shownText("x6") and buttonText("Accept"))
assert(not buttonText("Place order"))
C.ShowOrder("none")
assert(a.chat[#a.chat]:find("no longer listed") and orders.order.id == O:Current(O:Get(guildOrder.id)).id)
local asked = assert(P:Place(placed.item, { n = 1, mode = "own", to = a.name }))
deliver()
C.ShowOrder(asked.id)
assert(orders.queue == "forme" and buttonText("Decline") and #rowsOf(orders.list) == 1)
assert(orders.tab.label.text:find("^Orders %(%d+%)$"), "waiting on me: " .. orders.tab.label.text)
C.ShowOrder(mine.id)
assert(orders.queue == "mine" and orders.order.id == changed.id and shownText("^WITHDRAWN$"), "a changed order shows as it is now")
-- A recipe opened next is the plain card again.
C.ShowRecipe(2329)
assert(buttonText("Place an order") and not buttonText("Keep as it is") and not shownText("WITHDRAWN"))
-- Another guild: nothing stays chosen.
a.Crafting.ResetPage()
assert(orders.order == nil and crafters.crafter == nil)
print("Crafting board: chat links, tabs, recipe filter, crafters, ordering, live order progress, taking, changing and withdrawing orders passed.")
