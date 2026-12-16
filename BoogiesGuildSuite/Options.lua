local _, addon = ...
local craft = addon.Crafting
local log = addon.Log or function() end
----------------------------------------------------------------------
-- Boogie's Guild Suite - the addon's page in the game's Options window, under AddOns.
--
-- Settings are kept for the whole account, in BoogiesGuildSuiteDB.options. Each section below starts with
-- section() and places its controls beneath it, on a page that scrolls inside the Options window.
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
-- Everything is placed on `page`, which scrolls in the panel.
local PAGE_HEIGHT = 1030
local scroll
do
    local ok, made = pcall(CreateFrame, "ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll = ok and made or CreateFrame("ScrollFrame", nil, panel)
end
scroll:SetPoint("TOPLEFT", 0, -2)
scroll:SetPoint("BOTTOMRIGHT", -26, 2)
local page = CreateFrame("Frame", nil, scroll)
page:SetSize(640, PAGE_HEIGHT)
scroll:SetScrollChild(page)
scroll:SetScript("OnSizeChanged", function(_, width)
    if type(width) == "number" and width > 0 then page:SetWidth(width) end
end)

local function text(font, caption)
    local f = page:CreateFontString(nil, "ARTWORK", font)
    f:SetJustifyH("LEFT")
    f:SetText(caption or "")
    return f
end
local function button(caption, width, fn)
    local b = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetText(caption)
    b:SetScript("OnClick", fn)
    return b
end
-- A setting that is on unless switched off, below `above`.
local function checkbox(key, caption, above, changed)
    local box = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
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
    local ok, s = pcall(CreateFrame, "Slider", nil, page, "BackdropTemplate")
    if not (ok and s) then s = CreateFrame("Slider", nil, page) end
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
    local rule = page:CreateTexture(nil, "ARTWORK")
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
local logo = page:CreateTexture(nil, "ARTWORK")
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
local copy = CreateFrame("Frame", nil, page, "BackdropTemplate")
copy:SetSize(360, 62)
copy:SetFrameLevel((page:GetFrameLevel() or 0) + 20)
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
-- What's New: every release's news, in its window (WhatsNew.lua).
local news = button("What's new", 100, function()
    if addon.WhatsNew then addon.WhatsNew.Open() end
end)
news:SetHeight(22)
news:SetPoint("LEFT", report, "RIGHT", 8, 0)
panel:SetScript("OnHide", close)

----------------------------------------------------------------------
-- Appearance: the dark look, and the guild window's place, size and tabs
----------------------------------------------------------------------
-- Applies the look the settings name to the boards and banners.
function Options.SetLook(name)
    if name ~= nil then Options.Set("look", name == "dark" and "dark" or nil) end
    local theme = addon.Theme
    if theme and theme.SetLook then theme.SetLook(Options.Get("look") == "dark" and "dark" or "light") end
    if Options.Refresh then Options.Refresh() end
end
local function guildFrame() return addon.GuildFrame end
local aboutLook = section("Appearance", "Drag the guild window by its edge to move it, and by its bottom right corner to size it. Drag a side tab up or down the column to reorder the tabs.", -58)
local dark = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
dark:SetSize(26, 26)
dark:SetPoint("TOPLEFT", aboutLook, "BOTTOMLEFT", -4, -10)
text("GameFontHighlight", "Dark boards and banners"):SetPoint("LEFT", dark, "RIGHT", 4, 0)
dark:SetScript("OnClick", function(self) Options.SetLook(self:GetChecked() and "dark" or "light") end)
-- After an update that brings something new, the What's New window lists it.
local whatsNew = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
whatsNew:SetSize(26, 26)
whatsNew:SetPoint("LEFT", dark, "LEFT", 280, 0)
text("GameFontHighlight", "Show what's new after an update"):SetPoint("LEFT", whatsNew, "RIGHT", 4, 0)
whatsNew:SetScript("OnClick", function(self) Options.Set("whatsNew", self:GetChecked() and true or false) end)
local resetWindow = button("Reset window", 130, function()
    local g = guildFrame()
    if g then g.ResetWindow() end
    Options.Refresh()
end)
resetWindow:SetPoint("TOPLEFT", dark, "BOTTOMLEFT", 4, -8)
local resetTabs = button("Reset tab order", 130, function()
    local g = guildFrame()
    if g then g.ResetTabs() end
    Options.Refresh()
end)
resetTabs:SetPoint("LEFT", resetWindow, "RIGHT", 8, 0)
-- The look is the player's from the start: their settings are there once the addon has loaded.
local loaded = CreateFrame("Frame")
loaded:RegisterEvent("ADDON_LOADED")
loaded:SetScript("OnEvent", function(self, _, name)
    if name ~= "BoogiesGuildSuite" then return end
    self:UnregisterEvent("ADDON_LOADED")
    Options.SetLook()
end)

----------------------------------------------------------------------
-- Crafting banners: where they appear
----------------------------------------------------------------------
local about = section("Crafting Banners", "Banners appear when a guildmate asks you to craft something, and when an order of yours is completed.", -190)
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
local aboutBounty = section("Bounty Banners", "Banners appear when you fulfill a bounty, when a guildmate fulfills yours, and when a wanted player comes into sight. Left-click one to open its bounty, right-click to dismiss it.", -322)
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
-- Their chat lines are switched with the other notifications, below.
local where = checkbox("bountyWhere", "Share where I spot wanted players", size, function() end)

----------------------------------------------------------------------
-- Notifications: what each one does, and what it says (Notify.lua)
----------------------------------------------------------------------
local N = addon.Notify
local kindIndex = 1
local function kind() return N.KINDS[kindIndex] end
local aboutNotify = section("Notifications", "Choose what each notification does, and write what its banner and chat line say. A word in braces, such as {item}, is filled in when it shows.", -558)
local prevKind = button("<", 28, function()
    kindIndex = (kindIndex - 2) % #N.KINDS + 1
    Options.Refresh()
end)
prevKind:SetPoint("TOPLEFT", aboutNotify, "BOTTOMLEFT", 0, -14)
local kindName = text("GameFontNormalLarge")
kindName:SetWidth(230)
kindName:SetJustifyH("CENTER")
kindName:SetPoint("LEFT", prevKind, "RIGHT", 6, 0)
local nextKind = button(">", 28, function()
    kindIndex = kindIndex % #N.KINDS + 1
    Options.Refresh()
end)
nextKind:SetPoint("LEFT", kindName, "RIGHT", 6, 0)
local kindAbout = text("GameFontDisable")
kindAbout:SetPoint("LEFT", nextKind, "RIGHT", 12, 0)
kindAbout:SetPoint("RIGHT", page, "RIGHT", -14, 0)

local resetNotify
local function changed() resetNotify:SetEnabled(N.Changed(kind().key)) end
-- A switch of the notification in sight.
local function toggle(caption, field)
    local box = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    box:SetSize(26, 26)
    local label = text("GameFontHighlight", caption)
    label:SetPoint("LEFT", box, "RIGHT", 4, 0)
    box:SetScript("OnClick", function(self)
        N.Set(kind().key, field, self:GetChecked() and true or false)
        changed()
    end)
    box.field = field
    return box, label
end
local showBox, showLabel = toggle("Show a banner", "show")
showBox:SetPoint("TOPLEFT", prevKind, "BOTTOMLEFT", -4, -10)
local soundBox, soundLabel = toggle("Play a sound", "sound")
soundBox:SetPoint("LEFT", showLabel, "RIGHT", 24, 0)
local chatBox, chatLabel = toggle("Tell me in chat", "chat")
chatBox:SetPoint("LEFT", soundLabel, "RIGHT", 24, 0)
local boxes = { showBox, soundBox, chatBox }

-- The words: the banner's title and its two lines, and the chat line.
local FIELDS = { { "title", "Banner title" }, { "line1", "First line" }, { "line2", "Second line" }, { "text", "Chat line" } }
local edits = {}
for i, f in ipairs(FIELDS) do
    local label = text("GameFontNormal", f[2])
    label:SetPoint("TOPLEFT", showBox, "BOTTOMLEFT", 4, -14 - (i - 1) * 28)
    local edit = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    edit:SetSize(440, 20)
    edit:SetPoint("LEFT", label, "LEFT", 104, 0)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(N.MAX)
    edit:SetFontObject("GameFontHighlightSmall")
    edit.field = f[1]
    edit:SetScript("OnTextChanged", function(self, typed)
        if not typed then return end
        N.Set(kind().key, self.field, self:GetText())
        changed()
    end)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edits[i] = edit
end
local fills = text("GameFontHighlightSmall")
fills:SetPoint("TOPLEFT", showBox, "BOTTOMLEFT", 4, -14 - #FIELDS * 28 - 2)
fills:SetPoint("RIGHT", page, "RIGHT", -14, 0)
fills:SetWordWrap(true)
local previewNotify = button("Preview", 90, function()
    local def = kind()
    if def.group == "crafting" or def.group == "jobs" or def.group == "games" or def.group == "guild" then
        craft.PreviewBanners(def.key)
    else
        local b = addon.BountyBanner
        if b then b.Preview(def.key) end
    end
end)
previewNotify:SetPoint("TOPLEFT", fills, "BOTTOMLEFT", 0, -10)
resetNotify = button("Reset this notification", 170, function()
    N.Reset(kind().key)
    Options.Refresh()
end)
resetNotify:SetPoint("LEFT", previewNotify, "RIGHT", 8, 0)

local function refreshNotify()
    local def = kind()
    kindName:SetText(def.label)
    kindAbout:SetText(def.about)
    for _, box in ipairs(boxes) do box:SetChecked(N.Get(def.key, box.field) == true) end
    for _, edit in ipairs(edits) do
        if not (edit.HasFocus and edit:HasFocus()) then edit:SetText(N.Get(def.key, edit.field) or "") end
    end
    local parts = {}
    for _, f in ipairs(def.fields) do parts[#parts + 1] = "|cffffd100{" .. f[1] .. "}|r " .. f[2] end
    fills:SetText("Filled in: " .. table.concat(parts, ",  "))
    changed()
end

----------------------------------------------------------------------
-- Member profiles
----------------------------------------------------------------------
local aboutProfile = section("Member Profiles", "What guildmates see of your characters beside the member list.", -940)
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
    where:SetChecked(Options.Get("bountyWhere") ~= false)
    dark:SetChecked(Options.Get("look") == "dark")
    whatsNew:SetChecked(Options.Get("whatsNew") ~= false)
    local g = guildFrame()
    resetWindow:SetEnabled(g ~= nil and g.WindowChanged() == true)
    resetTabs:SetEnabled(g ~= nil and g.TabsChanged() == true)
    refreshNotify()
end
panel:SetScript("OnShow", Options.Refresh)
craft.bannerChanged = Options.Refresh
if addon.BountyBanner then addon.BountyBanner.changed = Options.Refresh end

-- The game's Options window calls these on every page.
panel.OnCommit, panel.OnRefresh = function() end, function() end
function panel.OnDefault()
    craft.ResetBanner()
    if addon.BountyBanner then addon.BountyBanner.Reset() end
    Options.Set("notify", nil)
    local g = guildFrame()
    if g then
        g.ResetWindow()
        g.ResetTabs()
    end
    Options.Set("whatsNew", nil)
    Options.SetLook("light")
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
