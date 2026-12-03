-- Run with Lua 5.1 from the repository root. Builds the Crafting Orders page against a mock UI
-- on top of the real two-client crafting sync, and walks its main flows.
strmatch = string.match
local function noop() end

-- Mock widgets: every method exists. Scripts, text, visibility and checked state are kept so the
-- test can click buttons and read what the page shows.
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
function methods:IsVisible() return self.shown end
function methods:SetText(t)
    self.text = t or ""
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.text end
function methods:GetNumber() return tonumber(self.text) or 0 end
function methods:GetHeight() return 300 end
function methods:GetWidth() return 500 end
function methods:GetStringHeight() return 40 end
function methods:GetVerticalScroll() return 0 end
function methods:SetEnabled(v) self.enabled = v end
function methods:CreateFontString() return widget("FontString", nil, self) end
function methods:CreateTexture() return widget("Texture") end
function methods:SetupMenu(fn) self.menu = fn end

local now, packets, pending = 2000000, {}, {}
dofile("BoogiesGuildSuite/Libs/LibStub.lua")
dofile("BoogiesGuildSuite/Libs/LibSerialize.lua")
dofile("BoogiesGuildSuite/Libs/LibDeflate.lua")
local function client(first, surname, ui)
    local c = { guild = 7, name = first .. " " .. surname }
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
        IsInGuild = function() return c.guild ~= nil end, GetGuildInfo = function() return "EVIL" end,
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
        -- As on the client: no global GetCoinTextureString.
        C_CurrencyInfo = { GetCoinTextureString = function(c) return c .. " copper" end },
        C_Item = { GetItemIconByID = function() return 1 end, GetItemCount = function() return 2 end },
        C_Timer = { NewTicker = noop, After = function(delay, fn) pending[#pending + 1] = { at = now + delay, fn = fn } end },
        CreateFrame = ui and function(kind, _, parent, template) return widget(kind, template, parent) end
            or function() return { SetScript = noop, RegisterEvent = noop } end,
        GameTooltip = widget("GameTooltip"),
        MoneyInputFrame_GetCopper = function() return 50 end,
    }, { __index = _G })
    c.env = env
    for _, file in ipairs({ "Debug", "Comm","Repair", "Bounty", "Crafting/Client", "Crafting/ProfCatalogForever", "Crafting/Professions",
        "Crafting/ProfDirectory", "Crafting/ProfSync", "Crafting/CraftOrders", "Crafting/Sync", "Crafting/Page" }) do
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
            now = timer.at
            timer.fn()
        end
        while #packets > 0 do
            local packet = table.remove(packets, 1)
            for _, c in ipairs({ a, b }) do if not packet.to or packet.to:gsub("-"," ")==c.name then c.receive(unpack(packet)) end end
        end
    end
end
deliver()

-- Build the page for the first client.
local page = widget("Frame")
a.Crafting.Build(page)
local function find(pred)
    for _, w in ipairs(widgets) do if pred(w) then return w end end
end
-- Shown along with everything it is in.
local function visible(w)
    while w do
        if not w.shown then return false end
        w = w.parent
    end
    return true
end
local function buttonText(t) return find(function(w) return w.kind == "Button" and w.text == t and visible(w) end) end
local function visibleRows()
    local out = {}
    for _, w in ipairs(widgets) do
        if w.kind == "Button" and w.value ~= nil and visible(w) then out[#out + 1] = w end
    end
    return out
end
local function shownText(pattern)
    return find(function(w) return w.kind == "FontString" and visible(w) and tostring(w.text):find(pattern) end)
end
local tabs = page.Tabs
assert(#tabs == 3 and tabs[1].text == "Recipes" and tabs[1].template == "PanelTopTabButtonTemplate")

-- Recipes: the guild's recipe book, filtered to what the guild knows.
local radios = {}
local root = { CreateRadio = function(_, label, _, choose) radios[label] = choose end }
for _, w in ipairs(widgets) do if w.kind == "DropdownButton" and w.menu then w.menu(nil, root) end end
assert(radios["Known by the guild"] and radios["All professions"])
radios["Known by the guild"]()
local rows = visibleRows()
assert(#rows == 1, "one recipe the guild knows, got " .. #rows)
assert(rows[1].left.text:find("1 crafter") == nil and rows[1].right.text:find("1 crafter"))

-- Shift-click links the recipe in chat instead of opening it.
local env, linked, shift = a.env, {}, true
env.IsModifiedClick = function(kind) return shift and kind == "CHATLINK" end
env.GetSpellLink = function(id) return "|cff71d5ff|Hspell:" .. id .. ":0|h[Recipe " .. id .. "]|h|r" end
env.ChatEdit_InsertLink = function(link) linked[#linked + 1] = link; return true end
rows[1].scripts.OnClick(rows[1])
assert(#linked == 1 and linked[1]:find("|Hspell:2329:0|h", 1, true) and not shownText("Reagents"))
shift = false

-- Open it, then place an order with a quantity, a tip and a note.
rows[1].scripts.OnClick(rows[1])
assert(shownText("Reagents") and shownText("Second Lemon"))
-- The recipe's icon links it too.
local hover = find(function(w) return w.scripts.OnMouseUp ~= nil end)
hover.scripts.OnMouseUp(hover)
assert(#linked == 1)
shift = true
hover.scripts.OnMouseUp(hover)
assert(#linked == 2 and linked[2] == linked[1])
shift = false
local qty = find(function(w) return w.kind == "EditBox" and w.template == "InputBoxTemplate" and w.text == "1" end)
qty:SetText("3")
assert(shownText("for 3"))
buttonText("Place order").scripts.OnClick()
assert(page.Tabs and shownText("Placed"), "the new order opens on the Orders tab")
local placed = a.Crafting.CraftOrders:Rows("mine")[1]
assert(placed and placed.n == 3 and placed.tip == 50)
assert(shownText("50 copper") and buttonText("Withdraw") and buttonText("Modify"), "an order with a tip")
local coins, native = a.Crafting.Compat.Coins, a.env.C_CurrencyInfo
a.env.C_CurrencyInfo = nil
assert(coins(10205) == "1g 2s 5c" and coins(300) == "3s")
a.env.C_CurrencyInfo = native
deliver()

-- The crafter accepts and completes it; the requester's open detail follows along.
assert(b.Crafting.CraftOrders:Act(placed.id, "accept"))
deliver()
assert(shownText("Accepted"))
assert(buttonText("Materials sent"))
buttonText("Materials sent").scripts.OnClick()
deliver()
assert(b.Crafting.CraftOrders:Act(placed.id, "done"))
deliver()
assert(shownText("Completed"))

-- Back to the list: the order shows there with its state.
buttonText("Back").scripts.OnClick()
rows = visibleRows()
assert(#rows == 1 and rows[1].right.text:find("Completed"))

-- Crafters: one crafter's recipes, with a way back to everyone.
tabs[2].scripts.OnClick()
rows = visibleRows()
assert(#rows == 1 and rows[1].left.text:find("Second Lemon"))
rows[1].scripts.OnClick(rows[1])
assert(shownText("Alchemy"))
rows = visibleRows()
assert(#rows == 1)
rows[1].scripts.OnClick(rows[1])
assert(shownText("Reagents"))
buttonText("Back").scripts.OnClick()
assert(#visibleRows() == 1 and buttonText("Back"), "back to the crafter's recipes")
buttonText("Back").scripts.OnClick()
rows = visibleRows()
assert(#rows == 1 and rows[1].left.text:find("Second Lemon"), "back to all crafters")
-- A recipe link from chat opens that recipe on the Recipes tab, ready to order; Back goes to
-- the recipe book.
local C = a.Crafting.Compat
assert(C.RecipeFromLink("spell:2329:0") == 2329 and C.RecipeFromLink("enchant:2329") == 2329)
assert(C.RecipeFromLink(linked[1]) == 2329 and not C.RecipeFromLink("item:2329:0"))
rows = visibleRows()
rows[1].scripts.OnClick(rows[1])                 -- into one crafter's recipes
assert(page:ShowRecipe(2329) and shownText("Reagents") and buttonText("Place order"))
buttonText("Back").scripts.OnClick()
rows = visibleRows()
assert(#rows == 1 and rows[1].right.text:find("1 crafter"), "back to the recipe book")
assert(not page:ShowRecipe(1))
-- Any guildmate sees every running order and may take it, with a note when they lack the recipe.
local O, P = a.Crafting.CraftOrders, b.Crafting.CraftOrders
local function choose(label)
    for _, w in ipairs(widgets) do if w.kind == "DropdownButton" and w.menu then w.menu(nil, root) end end
    assert(radios[label], label)()
end
local function press(label) assert(buttonText(label), label).scripts.OnClick(); deliver() end
local function open(o)
    tabs[3].scripts.OnClick()
    for _, r in ipairs(visibleRows()) do
        if r.value.id == o.id then r.scripts.OnClick(r) return end
    end
    error("not listed: " .. o.id)
end
local theirs = assert(P:Place(placed.item, { n = 2, mode = "own", note = "Thank you" }))
deliver()
tabs[3].scripts.OnClick()
assert(#visibleRows() == 1, "my requests")
choose("All guild orders")
rows = visibleRows()
assert(#rows == 1 and rows[1].value.id == theirs.id and rows[1].right.text:find("Second Lemon"))
open(theirs)
assert(shownText("do not know this recipe") and shownText("Open") and shownText("Thank you") and shownText("Any guildmate"))
assert(not shownText("Change your order"), "the description gives way to the order")
for _, label in ipairs({ "Decline", "Release", "Complete", "Modify", "Withdraw" }) do assert(not buttonText(label), label) end
press("Accept")
assert(P:Get(theirs.id).cr == a.name and shownText("Craft it, then trade or mail 2 to") and shownText("0 of 2"))
assert(not buttonText("Accept") and not buttonText("Withdraw") and buttonText("Release") and buttonText("Complete"))
O:OnTradeDone(b.name, { { id = theirs.item, n = 1 } }, {})
deliver()
assert(shownText("mail 1 more to") and shownText("1 of 2"))
buttonText("Back").scripts.OnClick()
assert(visibleRows()[1].right.text:find("1/2", 1, true) and visibleRows()[1].right.text:find("First Lemon"))
open(theirs)
press("Release")
assert(P:Get(theirs.id).st == "open" and buttonText("Accept"))
-- Its author changes it while I look at it: the page follows.
assert(P:Modify(theirs.id, { n = 6, mode = "own" }))
deliver()
assert(shownText("x6") and buttonText("Accept") and not shownText("withdrew"))

-- My order can be changed: the form opens with its terms, and saves only what changed.
local mine = assert(O:Place(placed.item, { recipe = 2329, n = 2, mode = "mats", tip = 50, note = "Soon" }))
deliver()
choose("My requests")
open(mine)
assert(shownText("Waiting for a guildmate") and not buttonText("Accept") and not buttonText("Save changes"))
press("Modify")
assert(shownText("Change your order") and buttonText("Save changes") and buttonText("Keep as it is"))
assert(not buttonText("Modify") and not shownText("Waiting for a guildmate"))
local note = find(function(w) return w.kind == "EditBox" and w.text == "Soon" end)
assert(qty.text == "2" and note)
press("Back")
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
buttonText("Back").scripts.OnClick()
assert(#visibleRows() == 2, "the changed order is listed once")

-- Accepted while I change it: saving asks that crafter again. Not once the materials went.
open(changed)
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
assert(P:Get(changed.id).st == "cancelled" and shownText("Withdrawn") and not buttonText("Withdraw"))
-- A banner or a chat link opens one order; Back goes to the list it belongs in.
assert(page:ShowRecipe(2329) and page:ShowOrder(theirs.id) and shownText("x6") and buttonText("Accept"))
assert(not buttonText("Place order") and not page:ShowOrder("none"))
press("Back")
assert(#visibleRows() == 1 and visibleRows()[1].value.who == b.name, "running guild orders")
local asked = assert(P:Place(placed.item, { n = 1, mode = "own", to = a.name }))
deliver()
assert(page:ShowOrder(asked.id) and buttonText("Decline"))
press("Back")
assert(visibleRows()[1].value.id == asked.id and #visibleRows() == 1, "for me to craft")
assert(page:ShowOrder(mine.id) and shownText("Withdrawn"), "a changed order shows as it is now")
press("Back")
assert(#visibleRows() == 2, "my requests")
tabs[2].scripts.OnClick()
rows = visibleRows()
rows[1].scripts.OnClick(rows[1])                 -- one crafter's recipes
assert(page:ShowOrder(asked.id))
press("Back")
assert(visibleRows()[1].value.id == asked.id, "the orders, not the crafter's recipes")
assert(page:ShowOrder(changed.id))
-- A recipe opened next is the plain order form again.
assert(page:ShowRecipe(2329) and buttonText("Place order") and not buttonText("Keep as it is") and not shownText("Withdrawn"))
assert(not shownText("withdrew this order") and shownText("Reagents"))
print("Crafting page: chat links, tabs, recipe filter, ordering, live order progress, taking, changing and withdrawing orders and back navigation passed.")
