-- Run with Lua 5.1 from the repository root. The addon's page in the game's Options window.
local function noop() end
local widgets, methods = {}, {}
local function widget(kind)
    local w = setmetatable({ kind = kind, scripts = {}, shown = true },
        { __index = function(_, k) return methods[k] or (type(k) == "string" and k:match("^%u") and noop) or nil end })
    widgets[#widgets + 1] = w
    return w
end
function methods:SetScript(k, fn) self.scripts[k] = fn end
function methods:SetText(t) self.text = t end
function methods:SetEnabled(v) self.enabled = v end
function methods:SetChecked(v) self.checked = v end
function methods:GetChecked() return self.checked end
function methods:SetTexture(t) self.texture = t end
function methods:Hide() self.shown = false end
function methods:CreateFontString() return widget("FontString") end
function methods:CreateTexture() return widget("Texture") end
CreateFrame = function(kind) return widget(kind) end
local function find(caption)
    for _, w in ipairs(widgets) do if w.text == caption then return w end end
end
local function load(addon)
    widgets = {}
    assert(loadfile("BoogiesGuildSuite/Options.lua"))("BoogiesGuildSuite", addon)
    return widgets[1]
end
local function addon()
    local a = { Version = function() return "0.14.0" end }
    a.Crafting = {
        Print = function(_, msg) a.printed = msg end,
        BannerMoving = function() return a.moving == true end,
        MoveBanner = function(on) a.moving = on; a.Crafting.bannerChanged() end,
        ResetBanner = function() a.resets = (a.resets or 0) + 1; a.Options.Set("banner", nil); a.Crafting.bannerChanged() end,
    }
    return a
end

-- Without the client's Settings the addon still loads, and opening does nothing.
local a = addon()
load(a)
a.Options.Open()

-- The page registers under AddOns and opens there, but not in combat.
local registered, opened
local combat = false
InCombatLockdown = function() return combat end
Settings = {
    RegisterCanvasLayoutCategory = function(frame, name)
        registered = { frame = frame, name = name, GetID = function() return 42 end }
        return registered
    end,
    RegisterAddOnCategory = function(c) c.listed = true end,
    OpenToCategory = function(id) opened = id end,
}
a = addon()
local panel = load(a)
local logo
for _, w in ipairs(widgets) do logo = logo or w.texture end
assert(logo == "Interface\\AddOns\\BoogiesGuildSuite\\Logo")
assert(registered.frame == panel and registered.name == "Boogie's Guild Suite" and registered.listed and not panel.shown)
combat = true
a.Options.Open()
assert(not opened and a.printed:find("combat"))
combat = false
a.Options.Open()
assert(opened == 42)

-- Settings are kept for the account, whatever an older version left there.
BoogiesGuildSuiteDB = nil
assert(a.Options.Get("banner") == nil)
a.Options.Set("banner", { x = 1, y = 2 })
assert(BoogiesGuildSuiteDB.options.banner.y == 2 and a.Options.Get("banner").x == 1)
BoogiesGuildSuiteDB = { old = true, options = "none" }
assert(a.Options.Get("banner") == nil and BoogiesGuildSuiteDB.old)

-- Moving the banner and putting it back.
panel.scripts.OnShow(panel)
local move, reset = find("Move banner"), find("Reset position")
assert(move and reset and reset.enabled == false and find("0.14.0"))
move.scripts.OnClick()
assert(a.moving and move.text == "Done moving" and find("Drag the banner where you want it, then right-click it."))
a.Options.Set("banner", { x = 5, y = 5 })
move.scripts.OnClick()
assert(a.moving == false and move.text == "Move banner" and reset.enabled == true)
assert(not find("Drag the banner where you want it, then right-click it."))
reset.scripts.OnClick()
assert(a.resets == 1 and reset.enabled == false)
-- The calls the Options window makes on every page.
panel.OnCommit()
panel.OnRefresh()
a.Options.Set("banner", { x = 5, y = 5 })
panel.OnDefault()
assert(a.resets == 2 and a.Options.Get("banner") == nil)
-- Exchanging bounties with other guilds: on unless switched off.
local boxes = {}
for _, w in ipairs(widgets) do if w.kind == "CheckButton" then boxes[#boxes + 1] = w end end
local box, gold = boxes[1], boxes[2]
assert(#boxes == 2)
a.Update = function() a.updated = true end
BoogiesGuildSuiteDB = nil
panel.scripts.OnShow(panel)
assert(box.checked == true)
box.checked = nil
box.scripts.OnClick(box)
assert(a.Options.Get("network") == false and a.updated)
panel.scripts.OnShow(panel)
assert(box.checked == false)
box.checked = true
box.scripts.OnClick(box)
assert(a.Options.Get("network") == true)
-- Carried gold: the same, and guildmates get an update at once.
local told = 0
assert(gold.checked == true)
gold.checked = nil
gold.scripts.OnClick(gold)                        -- before the profile is loaded
a.Profile = { FundsChanged = function() told = told + 1 end }
gold.scripts.OnClick(gold)
panel.scripts.OnShow(panel)
assert(told == 1 and a.Options.Get("funds") == false and gold.checked == false and a.Options.Get("network") == true)
print("Options: registration, opening, account settings, moving and resetting the banner passed.")
