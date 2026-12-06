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
-- A slider for a number setting, below `above` (or, when `beside`, right of the slider whose
-- label `above` is), showing format(value).
local SLIDER_WIDTH, SLIDER_GAP = 200, 40
local function slider(key, caption, lo, hi, step, default, format, above, beside, changed)
    local label = text("GameFontHighlight", caption)
    if beside then
        label:SetPoint("TOPLEFT", above, "TOPLEFT", SLIDER_WIDTH + SLIDER_GAP, 0)
    else
        label:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -16)
    end
    local ok, s = pcall(CreateFrame, "Slider", nil, panel, "BackdropTemplate")
    if not (ok and s) then s = CreateFrame("Slider", nil, panel) end
    s:SetOrientation("HORIZONTAL")
    s:SetSize(SLIDER_WIDTH, 16)
    s:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -6)
    s:SetMinMaxValues(lo, hi)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    if s.SetBackdrop then
        s:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background", edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
            tile = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 } })
    end
    local value = text("GameFontNormal")
    value:SetPoint("LEFT", label, "RIGHT", 8, 0)
    s:SetScript("OnValueChanged", function(self, v)
        if self.loading or type(v) ~= "number" then return end
        v = math.floor(v / step + 0.5) * step
        Options.Set(key, v)
        value:SetText(format(v))
        changed()
    end)
    function s.Load()
        local v = tonumber(Options.Get(key)) or default
        s.loading = true
        s:SetValue(v)
        s.loading = false
        value:SetText(format(v))
    end
    s.label = label
    return s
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
-- Report an issue: addons cannot open a browser, so the button shows the address of the repo's
-- issues, selected, to copy.
----------------------------------------------------------------------
local ISSUES_URL = "https://github.com/alienvisa/Boogies-Guild-Suite/issues"
local copy = CreateFrame("Frame", nil, panel, "BackdropTemplate")
copy:SetSize(360, 62)
copy:SetFrameLevel((panel:GetFrameLevel() or 0) + 20)
if copy.SetBackdrop then
    copy:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    copy:SetBackdropColor(0.08, 0.08, 0.08, 1)
end
copy:EnableMouse(true)
copy:Hide()
local field = CreateFrame("EditBox", nil, copy, "InputBoxTemplate")
field:SetSize(326, 20)
field:SetPoint("TOP", 4, -10)
field:SetAutoFocus(false)
field:SetFontObject("GameFontHighlightSmall")
local hint = copy:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
hint:SetPoint("TOP", field, "BOTTOM", -4, -6)
hint:SetText("Press Ctrl+C to copy, then paste it into your browser.")
local function selectAddress()
    field:SetText(ISSUES_URL)
    field:SetFocus()
    field:HighlightText()
end
-- The address cannot be changed: typing puts it back, selected.
field:SetScript("OnTextChanged", function(_, typed) if typed then selectAddress() end end)
local function close() copy:Hide() field:ClearFocus() end
field:SetScript("OnEscapePressed", close)
field:SetScript("OnEnterPressed", close)
local report = button("Report an issue", 124, function()
    if copy:IsShown() then close() return end
    copy:Show()
    selectAddress()
end)
report:SetHeight(22)
report:SetPoint("LEFT", version, "RIGHT", 12, 2)
copy:SetPoint("TOPRIGHT", report, "BOTTOMRIGHT", 0, -4)
report:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Report an issue")
    GameTooltip:AddLine("Bugs and ideas go on the addon's GitHub page.", 1, 1, 1, true)
    GameTooltip:Show()
end)
report:SetScript("OnLeave", function() GameTooltip:Hide() end)
panel:SetScript("OnHide", close)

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
-- Bounty banners: where they appear, how big, how long
----------------------------------------------------------------------
local function bountyBanner() return addon.BountyBanner end
local aboutBounty = section("Bounty Banners", "Banners appear when you fulfill a bounty, when a guildmate fulfills yours, and when a wanted player comes into sight. Left-click one to open its bounty, right-click to dismiss it.", -190)
local moveBounty = button("Move bounty banner", 150, function()
    local b = bountyBanner()
    if b then b.Move(not b.Moving()) end
end)
moveBounty:SetPoint("TOPLEFT", aboutBounty, "BOTTOMLEFT", 0, -26)
local resetBounty = button("Reset", 80, function()
    local b = bountyBanner()
    if b then b.Reset() end
end)
resetBounty:SetPoint("LEFT", moveBounty, "RIGHT", 8, 0)
local previewBounty = button("Preview", 80, function()
    local b = bountyBanner()
    if b then b.Preview() end
end)
previewBounty:SetPoint("LEFT", resetBounty, "RIGHT", 8, 0)
local bountyStatus = text("GameFontNormal")
bountyStatus:SetPoint("LEFT", previewBounty, "RIGHT", 12, 0)
local function placeBounty()
    local b = bountyBanner()
    if b and b.Place then b.Place() end
    if resetBounty then Options.Refresh() end
end
local size = slider("bountyScale", "Size", 0.6, 1.6, 0.05, 1, function(v) return math.floor(v * 100 + 0.5) .. "%" end,
    moveBounty, false, placeBounty)
local hold = slider("bountyHold", "Stays on screen", 1, 30, 1, 3, function(v) return v == 1 and "1 second" or (v .. " seconds") end,
    size.label, true, placeBounty)
local chat = checkbox("bountyChat", "Also tell me in chat", size, function() end)
local where = checkbox("bountyWhere", "Share where I spot wanted players", chat, function() end)
where:ClearAllPoints()
where:SetPoint("TOPLEFT", chat, "BOTTOMLEFT", 0, -2)

----------------------------------------------------------------------
-- Member profiles
----------------------------------------------------------------------
local aboutProfile = section("Member Profiles", "What guildmates see of your characters beside the member list.", -446)
local funds = checkbox("funds", "Share carried gold with guildmates", aboutProfile, function()
    if addon.Profile then addon.Profile.FundsChanged() end
end)

function Options.Refresh()
    local moving = craft.BannerMoving()
    version:SetText(addon.Version and addon.Version() or "")
    move:SetText(moving and "Done moving" or "Move banner")
    funds:SetChecked(Options.Get("funds") ~= false)
    reset:SetEnabled(Options.Get("banner") ~= nil)
    status:SetText(moving and "Drag the banner where you want it, then right-click it." or "")
    local b = bountyBanner()
    local bountyMoving = b and b.Moving() or false
    moveBounty:SetText(bountyMoving and "Done moving" or "Move bounty banner")
    bountyStatus:SetText(bountyMoving and "Drag it, then right-click it." or "")
    resetBounty:SetEnabled(Options.Get("bountyBanner") ~= nil or Options.Get("bountyScale") ~= nil or Options.Get("bountyHold") ~= nil)
    size.Load()
    hold.Load()
    chat:SetChecked(Options.Get("bountyChat") ~= false)
    where:SetChecked(Options.Get("bountyWhere") ~= false)
end
panel:SetScript("OnShow", Options.Refresh)
craft.bannerChanged = Options.Refresh
if addon.BountyBanner then addon.BountyBanner.changed = Options.Refresh end

-- The game's Options window calls these on every page.
panel.OnCommit, panel.OnRefresh = function() end, function() end
function panel.OnDefault()
    craft.ResetBanner()
    if addon.BountyBanner then addon.BountyBanner.Reset() end
end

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
