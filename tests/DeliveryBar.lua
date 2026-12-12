-- Run with Lua 5.1 from the repository root. The bars under the trade and mail windows: where they
-- sit, and what their button says and does for the picked order.
local function noop() end
local widgets = {}
local methods = {}
local function widget(kind, parent)
    local w = setmetatable({ kind = kind, parent = parent, scripts = {}, shown = true },
        { __index = function(_, k) return methods[k] or (type(k) == "string" and k:match("^%u") and noop) or nil end })
    widgets[#widgets + 1] = w
    return w
end
function methods:SetScript(k, fn) self.scripts[k] = fn end
function methods:SetText(t) self.text = t end
function methods:SetShown(v) self.shown = v and true or false end
function methods:IsShown() return self.shown end
function methods:SetPoint(point, to, toPoint, x, y) self.point = self.point or { point, to, toPoint, x, y } end
function methods:SetupMenu(fn) self.menu = fn end
CreateFrame = function(kind, _, parent) return widget(kind, parent) end
local rows, filled = {}, nil
local O = { trade = {}, MailRows = function() return rows end, OrdersWith = function() return rows end,
    FillMail = function(_, row) filled = row end, ToHand = function() return {}, 0 end, PutItems = noop,
    SayMissing = noop, Say = function(_, tone) told = tone end,
    ItemName = function(id) return "Item " .. id end, EnchantOf = function(id) return id < 0 and -id or nil end,
    ItemText = function(id) return "[" .. id .. "]" end, NameText = function(k) return k end,
    PutEnchantItem = function(_, o) enchantPut = o.id end }
local addon = { Crafting = { CraftOrders = O, L = setmetatable({}, { __index = function(_, k) return k end }),
    Compat = { Coins = tostring, GetItemInfo = function(id) return "Item " .. id end } } }
GetTradePlayerItemLink, ClickTradeButton, GetMoney = noop, noop, function() return 0 end
assert(loadfile("BoogiesGuildSuite/Crafting/Delivery.lua"))("BoogiesGuildSuite", addon)
local function under(parent)
    local out = {}
    for _, w in ipairs(widgets) do
        if w.parent == parent then out.bar = w end
    end
    for _, w in ipairs(widgets) do
        if w.parent == out.bar and w.kind == "Button" then out.send = w end
        if w.parent == out.bar and w.kind == "DropdownButton" then out.picker = w end
    end
    return out
end

-- The mail bar sits below the window's tabs, not over them, and names what the picked order needs.
O.uiMail(true)                                    -- no mail window yet
MailFrame, MailFrameTab1, TradeFrame = widget("Frame"), widget("Button"), widget("Frame")
O.uiMail(true)
local mail = under(MailFrame)
assert(not mail.bar.shown, "nothing to mail")
assert(mail.bar.point[1] == "TOPLEFT" and mail.bar.point[2] == MailFrameTab1 and mail.bar.point[3] == "BOTTOMLEFT"
    and mail.bar.point[5] < 0)
rows = { { o = { id = "t", item = 1, n = 1 }, role = "author", act = "tip" },
    { o = { id = "m", item = 2, n = 1 }, role = "author", act = "mats" },
    { o = { id = "d", item = 3, n = 1 }, role = "crafter", act = "done" } }
O.uiMail(true)
assert(mail.bar.shown and mail.send.text == "Pay Crafting Tip")
local picks = {}
mail.picker.menu(nil, { CreateRadio = function(_, name, _, choose) picks[name] = choose end })
picks["Item 2 x1"]()
assert(mail.send.text == "Mail Materials")
picks["Item 3 x1"]()
assert(mail.send.text == "Mail Crafted Items")
mail.send.scripts.OnClick()
assert(filled.o.id == "d")
picks["Item 1 x1"]()
mail.send.scripts.OnClick()
assert(filled.o.id == "t" and mail.send.text == "Pay Crafting Tip")
table.remove(rows, 1)                             -- paid: the next order's turn
O.uiMail(true)
assert(mail.send.text == "Mail Materials")
O.uiMail(false)
assert(not mail.bar.shown)

-- The trade window has no tabs.
O.uiTrade(true)
local trade = under(TradeFrame)
assert(trade.bar.shown and trade.send.text == "Fill trade" and trade.bar.point[2] == TradeFrame)
trade.send.scripts.OnClick()
assert(O.trade.pick == "m")
-- A tip the player cannot afford is said, not put in.
O.ToHand = function() return {}, 50 end
SetTradeMoney = function(n) put = n end
trade.send.scripts.OnClick()
assert(told == "warn" and not put and not O.trade.tipPut)
GetMoney = function() return 50 end
trade.send.scripts.OnClick()
assert(put == 50 and O.trade.tipPut)
-- An enchant: the author's button also puts the item in the slot that is not traded; the enchanter's
-- says what to cast and fills nothing.
rows = { { o = { id = "e", item = -7418, n = 1 }, role = "author" }, { o = { id = "c", item = -13646, n = 1 }, role = "crafter" } }
O.ToHand, told = function() return {}, 0 end, nil
O.uiTrade(true)
assert(trade.send.text == "Fill trade")
trade.send.scripts.OnClick()
assert(enchantPut == "e" and O.trade.pick == "e")
picks = {}
trade.picker.menu(nil, { CreateRadio = function(_, name, _, choose) picks[name] = choose end })
assert(picks["Item -7418"] and picks["Item -13646"], "an enchant has no count")
picks["Item -13646"]()
assert(trade.send.text == "What to cast")
enchantPut = nil
trade.send.scripts.OnClick()
assert(told == "info" and enchantPut == nil and O.trade.pick == "c")
O.uiTrade(false)
assert(not trade.bar.shown)
print("Delivery bars: placement, button text for each kind of mail, picking an order, filling and enchants passed.")
