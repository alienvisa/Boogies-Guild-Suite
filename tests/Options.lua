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
function methods:Show() self.shown = true end
function methods:IsShown() return self.shown end
function methods:GetText() return self.text end
function methods:SetFocus() self.focused = true end
function methods:ClearFocus() self.focused = false end
function methods:HighlightText() self.highlighted = true end
function methods:CreateFontString() return widget("FontString") end
function methods:CreateTexture() return widget("Texture") end
CreateFrame = function(kind, _, parent)
    local w = widget(kind)
    w.parent = parent
    return w
end
local function find(caption)
    for _, w in ipairs(widgets) do if w.text == caption then return w end end
end
local function load(addon)
    widgets = {}
    assert(loadfile("BoogiesGuildSuite/Notify.lua"))("BoogiesGuildSuite", addon)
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
    a.BountyBanner = {
        Moving = function() return a.bountyMoving == true end,
        Move = function(on) a.bountyMoving = on; a.BountyBanner.changed() end,
        Reset = function() a.bountyResets = (a.bountyResets or 0) + 1 end,
        Preview = function() a.previewed = true end,
        Place = function() a.placed = (a.placed or 0) + 1 end,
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
assert(a.resets == 2 and a.Options.Get("banner") == nil and a.bountyResets == 1)
-- Bounty banners: moved, previewed and reset, and sized and timed by the sliders.
local moveBounty, resetBounty = find("Move bounty banner"), find("Reset")
assert(moveBounty and resetBounty and resetBounty.enabled == false)
moveBounty.scripts.OnClick()
assert(a.bountyMoving and moveBounty.text == "Done moving" and find("Drag it, then right-click it."))
moveBounty.scripts.OnClick()
assert(a.bountyMoving == false and moveBounty.text == "Move bounty banner")
find("Preview").scripts.OnClick()
assert(a.previewed)
local sliders = {}
for _, w in ipairs(widgets) do if w.kind == "Slider" then sliders[#sliders + 1] = w end end
assert(#sliders == 2)
sliders[1].scripts.OnValueChanged(sliders[1], 1.234)
assert(math.abs(a.Options.Get("bountyScale") - 1.25) < 1e-9 and a.placed == 1 and find("125%"))
sliders[2].scripts.OnValueChanged(sliders[2], 11.6)
assert(a.Options.Get("bountyHold") == 12 and find("12 seconds") and resetBounty.enabled == true)
resetBounty.scripts.OnClick()
assert(a.bountyResets == 2)
-- Exchanging bounties with other guilds: on unless switched off.
local boxes = {}
for _, w in ipairs(widgets) do if w.kind == "CheckButton" then boxes[#boxes + 1] = w end end
-- The dark look, What's New after an update, sharing where, a notification's banner, sound and
-- chat line, and carried gold.
local dark, news, whereBox, gold = boxes[1], boxes[2], boxes[3], boxes[7]
assert(#boxes == 7)
panel.scripts.OnShow(panel)
assert(dark.checked == false)
-- What's New after an update: on unless switched off.
assert(news.checked == true)
-- Sharing where wanted players are seen: on unless switched off.
assert(whereBox.checked == true)
whereBox.checked = nil
whereBox.scripts.OnClick(whereBox)
assert(a.Options.Get("bountyWhere") == false)
whereBox.checked = true
whereBox.scripts.OnClick(whereBox)
assert(a.Options.Get("bountyWhere") == true)
BoogiesGuildSuiteDB = nil
panel.scripts.OnShow(panel)
-- Carried gold: the same, and guildmates get an update at once.
local told = 0
assert(gold.checked == true)
gold.checked = nil
gold.scripts.OnClick(gold)                        -- before the profile is loaded
a.Profile = { FundsChanged = function() told = told + 1 end }
gold.scripts.OnClick(gold)
panel.scripts.OnShow(panel)
assert(told == 1 and a.Options.Get("funds") == false and gold.checked == false)
-- Report an issue: the button beside the version shows the issues address, selected, to copy.
local URL = "https://github.com/alienvisa/Boogies-Guild-Suite/issues"
local report = find("Report an issue")
local field
for _, w in ipairs(widgets) do if w.kind == "EditBox" then field = field or w end end
local copy = field and field.parent
assert(report and field and copy and not copy.shown)
report.scripts.OnClick()
assert(copy.shown and field.text == URL and field.focused and field.highlighted)
assert(find("Press Ctrl+C to copy, then paste it into your browser."))
field.text, field.highlighted = "oops", false
field.scripts.OnTextChanged(field, true)
assert(field.text == URL and field.highlighted)
field.scripts.OnEscapePressed(field)
assert(not copy.shown and not field.focused)
report.scripts.OnClick()
assert(copy.shown)
report.scripts.OnClick()
assert(not copy.shown, "a second click closes it")
report.scripts.OnClick()
field.scripts.OnEnterPressed(field)
assert(not copy.shown)
report.scripts.OnClick()
panel.scripts.OnHide(panel)
assert(not copy.shown, "leaving the page closes it")
-- Bounties never leave the guild: there is no setting to share them.
for _, w in ipairs(widgets) do assert(not (w.text or ""):find("other guilds")) end
print("Options: registration, opening, account settings, moving and resetting the banner passed.")
