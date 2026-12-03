local _, addon = ...
local craft = addon.Crafting
local log = addon.Log or function() end
----------------------------------------------------------------------
-- Boogie's Guild Suite - the addon's page in the game's Options window, under AddOns.
--
-- Settings are kept for the whole account, in BoogiesGuildSuiteDB.options. Each section below starts with
-- section() and places its controls beneath it.
----------------------------------------------------------------------
local Options = {}
addon.Options = Options

local function store()
    if type(BoogiesGuildSuiteDB) ~= "table" then BoogiesGuildSuiteDB = {} end
    if type(BoogiesGuildSuiteDB.options) ~= "table" then BoogiesGuildSuiteDB.options = {} end
    return BoogiesGuildSuiteDB.options
end
function Options.Get(key) return store()[key] end
function Options.Set(key, value) store()[key] = value end

local GOLD = { 1, 0.82, 0 }
local category
local panel = CreateFrame("Frame")
panel:Hide()

local function text(font, caption)
    local f = panel:CreateFontString(nil, "ARTWORK", font)
    f:SetJustifyH("LEFT")
    f:SetText(caption or "")
    return f
end
local function button(caption, width, fn)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetText(caption)
    b:SetScript("OnClick", fn)
    return b
end
-- A setting that is on unless switched off, below `above`.
local function checkbox(key, caption, above, changed)
    local box = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    box:SetSize(26, 26)
    box:SetPoint("TOPLEFT", above, "BOTTOMLEFT", -4, -10)
    local label = text("GameFontHighlight", caption)
    label:SetPoint("LEFT", box, "RIGHT", 4, 0)
    box:SetScript("OnClick", function(self)
        Options.Set(key, self:GetChecked() and true or false)
        changed()
    end)
    return box
end
-- A gold heading over a thin rule, `y` below the top of the page, and what it is about.
local function section(caption, about, y)
    local heading = text("GameFontNormalLarge", caption)
    heading:SetPoint("TOPLEFT", 14, y)
    local rule = panel:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.18)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", 14, y - 22)
    rule:SetPoint("TOPRIGHT", -14, y - 22)
    local note = text("GameFontHighlight", about)
    note:SetPoint("TOPLEFT", 14, y - 32)
    note:SetPoint("TOPRIGHT", -14, y - 32)
    note:SetWordWrap(true)
    return note
end

local title = text("GameFontHighlightHuge", "Boogie's Guild Suite")
title:SetPoint("TOPLEFT", 54, -20)
local logo = panel:CreateTexture(nil, "ARTWORK")
logo:SetTexture("Interface\\AddOns\\BoogiesGuildSuite\\Logo")
logo:SetSize(34, 34)
logo:SetPoint("TOPLEFT", 14, -11)
local version = text("GameFontDisableSmall")
version:SetPoint("LEFT", title, "RIGHT", 10, -2)

----------------------------------------------------------------------
-- Crafting banners: where they appear
----------------------------------------------------------------------
local about = section("Crafting Banners", "Banners appear when a guildmate asks you to craft something, and when an order of yours is completed.", -58)
local move = button("Move banner", 130, function() craft.MoveBanner(not craft.BannerMoving()) end)
move:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -14)
local reset = button("Reset position", 130, function() craft.ResetBanner() end)
reset:SetPoint("LEFT", move, "RIGHT", 8, 0)
local status = text("GameFontNormal")
status:SetPoint("TOPLEFT", move, "BOTTOMLEFT", 0, -10)

----------------------------------------------------------------------
-- Bounties of other guilds
----------------------------------------------------------------------
local aboutNetwork = section("Bounty Board", "Bounties shared with other guilds of your faction, and theirs on your board.", -190)
local network = checkbox("network", "Exchange bounties with other guilds", aboutNetwork, function()
    -- Own bounties stop being shared at once when this is switched off (Bounty.lua).
    if addon.Update then addon.Update() end
end)

----------------------------------------------------------------------
-- Member profiles
----------------------------------------------------------------------
local aboutProfile = section("Member Profiles", "What guildmates see of your characters beside the member list.", -300)
local funds = checkbox("funds", "Share carried gold with guildmates", aboutProfile, function()
    if addon.Profile then addon.Profile.FundsChanged() end
end)

function Options.Refresh()
    local moving = craft.BannerMoving()
    version:SetText(addon.Version and addon.Version() or "")
    move:SetText(moving and "Done moving" or "Move banner")
    network:SetChecked(Options.Get("network") ~= false)
    funds:SetChecked(Options.Get("funds") ~= false)
    reset:SetEnabled(Options.Get("banner") ~= nil)
    status:SetText(moving and "Drag the banner where you want it, then right-click it." or "")
end
panel:SetScript("OnShow", Options.Refresh)
craft.bannerChanged = Options.Refresh

-- The game's Options window calls these on every page.
panel.OnCommit, panel.OnRefresh = function() end, function() end
function panel.OnDefault() craft.ResetBanner() end

if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    category = Settings.RegisterCanvasLayoutCategory(panel, "Boogie's Guild Suite")
    Settings.RegisterAddOnCategory(category)
end

-- Opens the page (/bgs options). The client does not let addons open its Options in combat.
function Options.Open()
    if not (category and Settings.OpenToCategory) then return end
    if InCombatLockdown() then
        craft:Print("The options can be opened once you leave combat.")
        return
    end
    Settings.OpenToCategory(category.GetID and category:GetID() or category)
    log("Window", "Opened the options")
end
