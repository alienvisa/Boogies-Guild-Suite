-- Run with Lua 5.1 from the repository root. The banner against a mock UI: what it says, how long
-- it stays, and what a click does.
local function noop() end
local now, timers, combat = 100, {}, false
local methods = {}
local frames = {}
local function widget(kind)
    local w = setmetatable({ kind = kind, scripts = {}, events = {}, shown = true, alpha = 1, text = "" },
        { __index = function(_, k) return methods[k] or (type(k) == "string" and k:match("^%u") and noop) or nil end })
    frames[#frames + 1] = w
    return w
end
function methods:SetScript(k, fn) self.scripts[k] = fn end
function methods:RegisterEvent(e) self.events[e] = true end
function methods:RegisterForClicks(...) self.clicks = table.concat({ ... }, " ") end
function methods:ClearAllPoints() self.points = 0 end
function methods:SetPoint(...) self.point, self.points = { ... }, (self.points or 0) + 1 end
function methods:SetFrameStrata(s) self.strata = s end
function methods:RegisterForDrag(b) self.drag = b end
function methods:StartMoving() self.moving = true end
function methods:StopMovingOrSizing() self.moving = false end
function methods:GetCenter() return unpack(self.center or { 500, 400 }) end
function methods:Show() self.shown = true end
function methods:Hide()
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:SetAlpha(a) self.alpha = a end
function methods:SetText(t) self.text = t end
function methods:GetFrameLevel() return 1 end
function methods:CreateTexture() return widget("Texture") end
function methods:CreateFontString() return widget("FontString") end
CreateFrame = function(kind) return widget(kind) end
UIParent = widget("Frame")
UIParent.center = { 960, 540 }
GetTime = function() return now end
InCombatLockdown = function() return combat end
C_Timer = { After = function(d, fn) timers[#timers + 1] = { at = now + d, fn = fn } end }
local orders, opened, known = {}, {}, {}
local O = {
    Get = function(_, id) return orders[id] end, StateOf = function(o) return o.st end, MyKey = function() return "Me" end,
    ItemName = function(id) return "recipe " .. id end, NameOf = function(k) return "<" .. k .. ">" end,
    EnchantOf = function() return nil end, Where = function() return "" end,
    Rows = function() return {} end,
}
local addon = {
    Crafting = { CraftOrders = O, Finite = function(v) return tonumber(v) end, Compat = { IsSecret = function() return false end, Coins = function(c) return c .. "c" end, GetItemInfo = function(id) return known[id] end } },
    ShowOrder = function(id) opened[#opened + 1] = id end,
}
assert(loadfile("BoogiesGuildSuite/Notify.lua"))("BoogiesGuildSuite", addon)
assert(loadfile("BoogiesGuildSuite/Bounty/Theme.lua"))("BoogiesGuildSuite", addon)
assert(loadfile("BoogiesGuildSuite/Crafting/Banner.lua"))("BoogiesGuildSuite", addon)
local function banner() for _, w in ipairs(frames) do if w.kind == "Button" then return w end end end
local function shown() local f = banner() return f ~= nil and f.shown end
-- Time passes, a tenth of a second at a time.
local function pass(seconds)
    for _ = 1, math.floor(seconds * 10 + 0.5) do
        now = now + 0.1
        local due = {}
        for i = #timers, 1, -1 do
            if timers[i].at <= now then table.insert(due, 1, table.remove(timers, i)) end
        end
        for _, t in ipairs(due) do t.fn() end
        if shown() then banner().scripts.OnUpdate(banner(), 0.1) end
    end
end
local function click(mouse) banner().scripts.OnClick(banner(), mouse) end
local function request(id, extra)
    local o = { id = id, st = "open", who = "Asker", to = "Me", item = 7, n = 2, mode = "mats", tip = 0 }
    for k, v in pairs(extra or {}) do o[k] = v end
    orders[id] = o
    O.uiBanner("request", o)
    return o
end
local function done(id, extra)
    local o = { id = id, st = "done", who = "Me", cr = "Smith", item = 7, n = 1, mode = "own", tip = 50 }
    for k, v in pairs(extra or {}) do o[k] = v end
    orders[id] = o
    O.uiBanner("done", o)
    return o
end

-- A request: shown for about five seconds, then it fades.
request("r1", { tip = 30 })
assert(not shown())
pass(1.2)
local f = banner()
assert(shown() and f.title.text == "CRAFTING REQUEST" and f.item.text:find("recipe 7") and f.item.text:find("x2"))
assert(f.who.text:find("<Asker>") and f.who.text:find("brings the materials") and f.note.text:find("Tip: 30c"))
known[7] = "Winter Boots"                        -- the client loads the item's name
f.scripts.OnEvent(f, "GET_ITEM_INFO_RECEIVED")
assert(f.item.text:find("Winter Boots"))
pass(4.5)
assert(shown() and f.alpha == 1)
pass(1)
assert(shown() and f.alpha < 1 and f.alpha > 0)
pass(1)
assert(not shown() and #opened == 0)

-- Left-click opens its order; right-click only dismisses it, at once.
assert(f.clicks:find("LeftButtonUp") and f.clicks:find("RightButtonUp"))
request("r2", { mode = "own" })
pass(1.5)
assert(shown() and f.who.text:find("your materials") and f.note.text:find("No tip"))
click("LeftButton")
assert(not shown() and #opened == 1 and opened[1] == "r2")
request("r3")
pass(1.5)
click("RightButton")
assert(not shown() and #opened == 1)
click("LeftButton")
assert(#opened == 1)
pass(1)

-- The pointer holds it; it fades a little after the pointer leaves.
request("r4")
pass(5.5)
f.scripts.OnEnter(f)
pass(20)
assert(shown() and f.alpha == 1)
f.scripts.OnLeave(f)
pass(1)
assert(shown() and f.alpha == 1)
pass(2)
assert(not shown())
-- A pointer that was over a dismissed one does not hold the next.
request("r4b")
pass(1.5)
f.scripts.OnEnter(f)
click("RightButton")
request("r4c")
pass(9)
assert(not shown())

-- A completed order, with the tip it promised.
done("d1")
pass(1.5)
assert(shown() and f.title.text:find("COMPLETED") and f.who.text:find("<Smith> finished") and f.note.text:find("pay your promised tip: 50c"))
click("LeftButton")
assert(opened[2] == "d1")
local paid = done("d2")
paid.paid = true                                 -- paid in the same trade, a moment later
pass(1.5)
assert(shown() and f.note.text:find("Tip paid: 50c"))
click("RightButton")
pass(1)
done("d3", { tip = 0 })
pass(1.5)
assert(f.note.text:find("No tip was promised"))
click("RightButton")
pass(1)

-- One at a time, in order; the same news is told once; one no longer true is dropped.
request("q1")
request("q1")
request("q2")
request("q3")
pass(1.5)
orders.q2.st = "cancelled"
O.uiBanner("request", orders.q1)
click("LeftButton")
assert(opened[3] == "q1")
pass(1)
click("LeftButton")
assert(opened[4] == "q3")
pass(1)
assert(not shown())
-- Each waits its moment, also right after another was dismissed.
request("s1")
pass(1.5)
local late = done("s2")
click("RightButton")
pass(0.6)
assert(not shown())
late.paid = true
pass(1)
assert(shown() and f.note.text:find("Tip paid"))
click("RightButton")
pass(1)
request("q4")
orders.q4.to = nil
request("q5")
orders.q5 = nil
pass(2)
assert(not shown())

-- None in combat: they wait for its end.
combat = true
request("c1")
pass(10)
assert(not shown())
combat = false
f.scripts.OnEvent(f, "PLAYER_REGEN_ENABLED")
assert(shown() and f.events.PLAYER_REGEN_ENABLED)
click("RightButton")
pass(1)
-- The newest few are kept.
combat = true
for i = 1, 9 do request("m" .. i) end
pass(2)
combat = false
f.scripts.OnEvent(f, "PLAYER_REGEN_ENABLED")
for i = 5, 9 do
    assert(shown())
    click("LeftButton")
    assert(opened[#opened] == "m" .. i)
    pass(1)
end
assert(not shown())

-- The preview shows both, with no order placed.
addon.Crafting.PreviewBanners()
pass(1.5)
assert(shown() and f.title.text == "CRAFTING REQUEST")
click("RightButton")
pass(1)
assert(shown() and f.title.text:find("COMPLETED"))
click("RightButton")
pass(1)

-- Moving it: a stand-in shows, banners wait, and its place is kept once dropped.
local setting, changes = nil, 0
addon.Options = { Get = function(key) return key == "banner" and setting or nil end, Set = function(key, v) assert(key == "banner"); setting = v end }
addon.Crafting.bannerChanged = function() changes = changes + 1 end
local craft = addon.Crafting
local function at(point, x, y) return f.points == 1 and f.point[1] == point and f.point[2] == UIParent and f.point[4] == x and f.point[5] == y end
assert(at("TOP", 0, -110) and not craft.BannerMoving())
f.scripts.OnDragStart(f)
assert(not f.moving, "only while it is being moved")
request("v1")
pass(1.5)
assert(shown() and f.item.text:find("Winter Boots"))
craft.MoveBanner(true)                           -- with a banner up: it waits for its turn again
assert(craft.BannerMoving() and shown() and f.title.text == "CRAFTING BANNER" and f.alpha == 1 and changes == 1)
assert(f.strata == "FULLSCREEN_DIALOG" and f.drag == "LeftButton" and f.hint.text:find("Drag"))
request("v2")
pass(10)
assert(shown() and f.title.text == "CRAFTING BANNER")
local before_click = #opened
click("LeftButton")
assert(craft.BannerMoving() and #opened == before_click, "a click does not open anything")
f.scripts.OnDragStart(f)
assert(f.moving)
f.center = { 1200.4, 699.6 }
f.scripts.OnDragStop(f)
assert(not f.moving and setting.x == 240 and setting.y == 160 and at("CENTER", 240, 160))
click("RightButton")
assert(not craft.BannerMoving() and not shown() and f.strata == "DIALOG" and f.drag == nil)
pass(1)
assert(shown() and f.title.text == "CRAFTING REQUEST" and f.hint.text:find("Left%-click") and at("CENTER", 240, 160))
click("LeftButton")
assert(opened[#opened] == "v1")
pass(1)
click("LeftButton")
assert(opened[#opened] == "v2")
-- Finishing mid-drag keeps where it was let go; resetting puts it back, also mid-drag.
craft.MoveBanner(true)
f.scripts.OnDragStart(f)
f.center = { 960, 100 }
craft.MoveBanner(false)
assert(not f.moving and setting.x == 0 and setting.y == -440)
local before = changes
craft.MoveBanner(false)
assert(changes == before)
craft.MoveBanner(true)
f.scripts.OnDragStart(f)
craft.ResetBanner()
f.scripts.OnDragStop(f)
assert(setting == nil and not f.moving and at("TOP", 0, -110) and craft.BannerMoving())
craft.MoveBanner(false)
-- A place that is not one is ignored.
setting = { x = "left" }
craft.MoveBanner(true)
f.scripts.OnDragStart(f)
addon.Crafting.Compat.IsSecret = function() return true end
f.scripts.OnDragStop(f)
assert(at("TOP", 0, -110) and setting.x == "left")
craft.MoveBanner(false)
print("Order banner: request and completion text, timing, hover, clicks, queueing, combat, preview and moving it passed.")
